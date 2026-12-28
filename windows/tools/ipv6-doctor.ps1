# ============================================================
# Windows IPv6 体检与修复（校园网通用版 v2.0）
# ============================================================
# 适用：Win8 / Win10 / Win11 / Server 2012+，Windows PowerShell 5.1
#
# 设计思路来自一次真实排查：
#   宿主机的 IPv6 明明能出网（纯 IPv6 服务返回了正确的出口地址），
#   但浏览器里的 IPv6 检测站全报"不通"，而虚拟机里同一个站点却是通的。
#   最后发现网络一点没坏，是"浏览器进程"自己把 IPv6 降级了。
#
#   所以本工具的铁律是：**先证明到底哪一层坏了，再决定动谁。**
#   绝不因为"浏览器说不通"就去重装协议栈。
#
# 诊断分七层，从下往上，任意一层不通，上面的层不必再看：
#   1 系统策略   DisabledComponents / ms_tcpip6 绑定 / 隧道适配器
#   2 接口       物理网卡是否 Up、IPv6 是否在该网卡上启用
#   3 地址       有没有全局地址、是 Preferred 还是 Deprecated、来自 RA 还是 DHCPv6
#   4 路由       有没有 ::/0；多个默认网关时是否按目的地址哈希分流到坏网关（v2.0）
#   5 DNS        能否解析出 AAAA 记录
#   6 出网       ★ 金标准：访问纯 IPv6 服务回显源地址 + 多目标裸 TCP 探测（v2.0）
#   7 浏览器     长寿命 Chromium 进程是否把 IPv6 标记成不可用
#
# 修复分五级，从轻到重，默认只做到第 3 级：
#   L0 固定路由  把默认路由持久化固定到可达网关（优先 VRRP），不中断连接（v2.0）
#   L1 清缓存    DNS/ND 缓存，无感，不影响任何连接
#   L2 重装绑定  禁用再启用 ms_tcpip6，实测 IPv4 全程不断
#   L3 重启网卡  Restart-NetAdapter，IPv4 断 5~15 秒，重新获取 RA/DHCPv6
#   L4 换租约    ipconfig /release6 + renew6，配合 L3
#
# v2.0 新增（2026-12-28，双默认网关排查）：
#   校园网 IPv6 会同时收到两个 RA 默认网关：
#     正常：fe80::200:5eff:fe00:102（VRRP 虚拟网关，MAC 00-00-5E-00-01-02）
#     故障：fe80::1c:da46:c41:2（物理网关，MAC 8C-1C-DA-46-0C-41，转发面时好时坏/常坏）
#   两条默认路由 metric 相同时，Windows 按“目的地址哈希”把不同目标分给不同网关——
#   表现就是有些 IPv6 站点能开、有些超时，Tailscale 打洞也会单向不通退回 DERP 中继。
#   本版新增：多网关/坏网关识别、按目标逐一选路检查、多目标裸连探测、L0 路由固定修复。
#   两个坑（都已实测）：
#     - 接口 IgnoreDefaultRoutes=Enabled 在 Server 2022 上会连静态默认路由也一并忽略
#       （除更具体前缀外全部不可达），不能靠它绕开坏 RA；要用“静态默认路由 + 低 metric”。
#     - Windows 网络面板的“无 Internet 访问权限”对 IPv6 不准确：NCSI 只做 IPv4 探测
#       （msftconnecttest 没有 AAAA 记录），IPv6 正常时也会显示 LocalNetwork，以本工具实测为准。
#
#
# 用法：
#   只体检不改动：  ipv6-doctor.bat -Diag
#   先看要改什么：  ipv6-doctor.bat -Fix -DryRun     ← 演练，不执行任何改动
#   体检 + 按需修复：ipv6-doctor.bat
#   修复上限 L2：   ipv6-doctor.bat -Fix -MaxLevel 2
#   顺带重启浏览器：ipv6-doctor.bat -Fix -RestartBrowser
#   无人值守：      ipv6-doctor.bat -Fix -Yes -NoWait
#
# 返回码：0 正常 1 有故障已修复 2 有故障未修复 3 需人工处理
# ============================================================

param(
    [switch]$Diag,
    [switch]$Fix,
    [ValidateSet(1, 2, 3, 4)]
    [int]$MaxLevel = 3,
    [switch]$RestartBrowser,
    [switch]$Yes,
    [switch]$DryRun,
    [switch]$NoWait,
    [string]$LogPath = ''
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'

# ---------- 路径与全局状态 ----------
if ($PSScriptRoot) { $baseDir = $PSScriptRoot } else { $baseDir = (Get-Location).Path }
if ([string]::IsNullOrWhiteSpace($LogPath)) { $LogPath = Join-Path $baseDir 'ipv6-doctor.log' }

$script:Items = New-Object System.Collections.ArrayList
$script:Actions = New-Object System.Collections.ArrayList
$script:IsAdmin = $false
try {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    $script:IsAdmin = $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
} catch { $script:IsAdmin = $false }

# ---------- 已知校园网网关（2026-12 实测）----------
# VRRP 虚拟网关（MAC 00-00-5E-00-01-02）转发正常；该物理网关（MAC 8C-1C-DA-46-0C-41）
# 转发面时好时坏/常坏。同 metric 多默认路由时 Windows 按目的地址哈希分流，约一半目标会踩到坏网关。
$script:KnownVrrpGw  = 'fe80::200:5eff:fe00:102'
$script:KnownBadGw   = 'fe80::1c:da46:c41:2'
$script:KnownBadMac  = '8c:1c:da:46:0c:41'
$script:VrrpMac      = '00-00-5e-00-01-02'
# 裸 TCP 探测目标（TCP 53，不依赖 DNS/代理）：分布在不同的“哈希桶”，用于识别“部分目标通”
$script:RawTargets   = @('2400:3200::1', '2400:3200:baba::1', '2001:4860:4860::8888', '2001:4860:4860::8844', '2606:4700:4700::1111')

# ============================================================
# 输出
# ============================================================

function Write-Log([string]$msg) {
    try {
        $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        Add-Content -Path $LogPath -Value "$ts $msg" -Encoding UTF8
    } catch { }
}

function Say([string]$text, [string]$color = 'Gray') {
    Write-Host $text -ForegroundColor $color
    Write-Log $text
}

function Rule([string]$title = '') {
    $line = '=' * 62
    Say $line 'DarkGray'
    if ($title) { Say "  $title" 'White' }
}

# 记录一条诊断结论，并立即打印
# level: OK / WARN / FAIL / INFO
function Add-Item([string]$level, [string]$title, [string]$detail = '', [string]$advice = '') {
    [void]$script:Items.Add([pscustomobject]@{
        Level  = $level
        Title  = $title
        Detail = $detail
        Advice = $advice
    })

    switch ($level) {
        'OK'   { $tag = '[通过]'; $c = 'Green' }
        'WARN' { $tag = '[注意]'; $c = 'Yellow' }
        'FAIL' { $tag = '[故障]'; $c = 'Red' }
        default { $tag = '[信息]'; $c = 'Cyan' }
    }
    Write-Host "$tag " -ForegroundColor $c -NoNewline
    Write-Host $title -ForegroundColor $(if ($level -eq 'FAIL') { 'Red' } else { 'White' })
    if ($detail) { Write-Host "       $detail" -ForegroundColor Gray }
    if ($advice) { Write-Host "       -> $advice" -ForegroundColor DarkYellow }

    Write-Log "$tag $title | $detail | $advice"
}

function Add-Action([string]$text) {
    [void]$script:Actions.Add($text)
    Write-Host "  + $text" -ForegroundColor Cyan
    Write-Log "ACTION: $text"
}

# ============================================================
# 基础判定
# ============================================================

function Test-IPv6Global([System.Net.IPAddress]$ip) {
    # 只认可用于访问公网的全局单播地址
    if (-not $ip) { return $false }
    if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetworkV6) { return $false }
    if ($ip.IsIPv6LinkLocal) { return $false }
    if ($ip.IsIPv6SiteLocal) { return $false }
    if ($ip.IsIPv6Multicast) { return $false }
    if ($ip.IsIPv6Teredo) { return $false }
    if ($ip -eq [System.Net.IPAddress]::IPv6Loopback) { return $false }
    $b = $ip.GetAddressBytes()
    if ($b.Length -ne 16) { return $false }
    # ULA fc00::/7：企业内网地址，不是公网可达，单独处理
    if (($b[0] -band 0xFE) -eq 0xFC) { return $false }
    return $true
}

function Test-IPv6ULA([System.Net.IPAddress]$ip) {
    if (-not $ip -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetworkV6) { return $false }
    $b = $ip.GetAddressBytes()
    return (($b[0] -band 0xFE) -eq 0xFC)
}

function Test-TunAdapter($adapter) {
    # 只排真正的代理隧道/容器网桥。
    # 注意：不能因为名字带 vEthernet 就排除——Hyper-V 主机的真实网络
    # 就在 vEthernet 上，物理网卡反而是没有地址的空壳。
    if (-not $adapter) { return $false }
    $d = '' + $adapter.InterfaceDescription + ' ' + $adapter.Name
    if ($d -match '(?i)wintun|\btun\b|\btap\b|wireguard|openvpn|sing-?box|clash|mihomo|loopback|Npcap|docker|tailscale|zerotier|vethernet \(default switch\)') { return $true }
    return $false
}

function Test-TunAddress {
    # FlClash / Clash 系 TUN 的 fake-IP 与隧道网段
    foreach ($n in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($n.OperationalStatus -ne 'Up') { continue }
        foreach ($u in $n.GetIPProperties().UnicastAddresses) {
            $s = $u.Address.ToString()
            if ($s -match '^198\.1[89]\.' -or $s -match '^(fdfe|fdff):') { return $true }
        }
    }
    return $false
}

# ============================================================
# 第 6 层：出网探测（金标准）
# ============================================================

function Invoke-EgressProbe {
    <#
      访问一个只有 AAAA 记录的服务，读它回显的源地址。
      这一步绕开浏览器、绕开代理、绕开系统代理设置，纯粹用 Socket 发请求。
      它通了，就说明"网络层没问题"，后面所有异常都只可能出在应用层。
    #>
    param(
        [string]$HostName = 'api6.ipify.org',
        [int]$TimeoutMs = 6000
    )
    $res = [pscustomobject]@{
        Ok = $false; Echo = ''; Peer = ''; Detail = ''; Ms = 0
    }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $client = $null
    try {
        $addrs = @([System.Net.Dns]::GetHostAddresses($HostName))
        $v6 = $addrs | Where-Object { $_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6 } | Select-Object -First 1
        if (-not $v6) {
            $res.Detail = 'DNS 未返回 AAAA 记录'
            $res.Ms = [int]$sw.ElapsedMilliseconds
            return $res
        }
        $res.Peer = $v6.ToString()

        $client = New-Object System.Net.Sockets.TcpClient([System.Net.Sockets.AddressFamily]::InterNetworkV6)
        $iar = $client.BeginConnect($v6.ToString(), 443, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs)) {
            $res.Detail = "TCP 连接超时（${TimeoutMs}ms）"
            $res.Ms = [int]$sw.ElapsedMilliseconds
            return $res
        }
        $client.EndConnect($iar)

        $ssl = New-Object System.Net.Security.SslStream($client.GetStream(), $false, ([System.Net.Security.RemoteCertificateValidationCallback] { $true }))
        $ssl.AuthenticateAsClient($HostName)

        $req = "GET / HTTP/1.1`r`nHost: $HostName`r`nConnection: close`r`nUser-Agent: ipv6-doctor/1.0`r`nAccept: */*`r`n`r`n"
        $bytes = [System.Text.Encoding]::ASCII.GetBytes($req)
        $ssl.Write($bytes, 0, $bytes.Length)
        $ssl.Flush()

        $reader = New-Object System.IO.StreamReader($ssl)
        $all = $reader.ReadToEnd()
        $sw.Stop()

        $parts = $all -split "`r`n`r`n", 2
        $body = ''
        if ($parts.Count -gt 1) { $body = $parts[1].Trim() }

        if ($body -match '^[0-9a-fA-F:]{6,45}$') {
            $res.Ok = $true
            $res.Echo = $body
        } else {
            $status = ($all -split "`r`n")[0]
            $res.Detail = "响应不是地址回显（$status）"
        }
        $res.Ms = [int]$sw.ElapsedMilliseconds
    } catch {
        $sw.Stop()
        $res.Ms = [int]$sw.ElapsedMilliseconds
        $res.Detail = $_.Exception.GetBaseException().Message
    } finally {
        if ($client) { $client.Close() }
    }
    return $res
}

function Invoke-TcpProbe([string]$ip, [int]$port = 443, [int]$TimeoutMs = 4000) {
    # 不依赖 DNS 的纯连通性测试，用于 DNS 也坏了的时候
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $c = $null
    try {
        $c = New-Object System.Net.Sockets.TcpClient([System.Net.Sockets.AddressFamily]::InterNetworkV6)
        $iar = $c.BeginConnect($ip, $port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs)) {
            return [pscustomobject]@{ Ok = $false; Ms = [int]$sw.ElapsedMilliseconds; Detail = '超时' }
        }
        $c.EndConnect($iar)
        $sw.Stop()
        return [pscustomobject]@{ Ok = $true; Ms = [int]$sw.ElapsedMilliseconds; Detail = '可达' }
    } catch {
        $sw.Stop()
        return [pscustomobject]@{ Ok = $false; Ms = [int]$sw.ElapsedMilliseconds; Detail = $_.Exception.GetBaseException().Message }
    } finally {
        if ($c) { $c.Close() }
    }
}

function Test-IPv4Reach([int]$TimeoutMs = 3000) {
    # 判断"是不是整体没网"。IPv4 也不通时，IPv6 不通只是结果，不是病因。
    $c = $null
    try {
        $c = New-Object System.Net.Sockets.TcpClient([System.Net.Sockets.AddressFamily]::InterNetwork)
        $iar = $c.BeginConnect('223.5.5.5', 443, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs)) { return $false }
        $c.EndConnect($iar)
        return $true
    } catch {
        return $false
    } finally {
        if ($c) { $c.Close() }
    }
}

# ============================================================
# 诊断
# ============================================================

function Get-PolicyState {
    $r = [pscustomobject]@{
        Disabled = $null
        Blocked = $false
        PreferV4 = $false
        TunnelOff = $false
        BindEnabled = $true
    }

    $dc = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters' -Name DisabledComponents).DisabledComponents
    if ($null -ne $dc) {
        $r.Disabled = [int]$dc
        if ($r.Disabled -band 0x10) { $r.Blocked = $true }
        if ($r.Disabled -band 0x20) { $r.PreferV4 = $true }
        if ($r.Disabled -band 0x01) { $r.TunnelOff = $true }
        # 0xFF 是全禁用，包含 0x10 位，上面已覆盖
    }

    # 绑定状态不在这里判：必须先知道"哪张网卡在承载流量"才有意义。
    # Hyper-V 主机的物理网卡绑定关闭是正常的，见第 2 层。
    return $r
}

function Get-ActiveAdapters {
    <#
      判据不是"物理网卡"，而是"真正在承载流量"：
      有 IPv4/IPv6 全局地址，或持有默认路由。
      原因：Hyper-V / VM 宿主机的物理网卡只是虚拟交换机的成员，
      它们没有 IP，真正的地址配在 vEthernet 上。按 Physical 筛选会
      选到一张空壳网卡，后面所有地址判定都会错。
    #>
    $all = @(Get-NetAdapter -ErrorAction SilentlyContinue |
        Where-Object { $_.Status -eq 'Up' -and -not (Test-TunAdapter $_) })

    $real = @()
    foreach ($a in $all) {
        $v4 = @(Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $a.ifIndex -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress -notlike '169.254.*' })
        $v6 = @(Get-NetIPAddress -AddressFamily IPv6 -InterfaceIndex $a.ifIndex -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress -notlike 'fe80*' })
        $r4 = @(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -InterfaceIndex $a.ifIndex -ErrorAction SilentlyContinue)
        $r6 = @(Get-NetRoute -AddressFamily IPv6 -DestinationPrefix '::/0' -InterfaceIndex $a.ifIndex -ErrorAction SilentlyContinue)
        if ($v4.Count -gt 0 -or $v6.Count -gt 0 -or $r4.Count -gt 0 -or $r6.Count -gt 0) { $real += $a }
    }
    if ($real.Count -gt 0) { return $real }
    return @($all)
}

function Get-AddressInfo([int]$ifIndex) {
    $out = [pscustomobject]@{
        Global = @()
        ULA = @()
        LinkLocal = $null
        Best = $null
        HasDeprecated = $false
        HasTentative = $false
    }
    $addrs = @(Get-NetIPAddress -AddressFamily IPv6 -InterfaceIndex $ifIndex -ErrorAction SilentlyContinue)
    foreach ($a in $addrs) {
        $ip = $null
        [System.Net.IPAddress]::TryParse($a.IPAddress, [ref]$ip) | Out-Null
        if (-not $ip) { continue }
        if ($ip.IsIPv6LinkLocal) {
            $out.LinkLocal = $a
            continue
        }
        if (Test-IPv6Global $ip) {
            $out.Global += $a
            if ($a.AddressState -eq 'Deprecated') { $out.HasDeprecated = $true }
            if ($a.AddressState -eq 'Tentative' -or $a.AddressState -eq 'Duplicate') { $out.HasTentative = $true }
            if (-not $out.Best -or ($a.AddressState -eq 'Preferred' -and $out.Best.AddressState -ne 'Preferred')) {
                $out.Best = $a
            }
        } elseif (Test-IPv6ULA $ip) {
            $out.ULA += $a
        }
    }
    return $out
}

function Get-RouteInfo([int]$ifIndex, [switch]$Strict) {
    # Strict：只认这张网卡自己的默认路由，用于"哪张网卡真正在承载 IPv6"的判定。
    # 不加 Strict 时允许回退到全表，用于最终展示。
    $r = [pscustomobject]@{ HasDefault = $false; NextHop = ''; Metric = 0; Count = 0 }
    $routes = @(Get-NetRoute -AddressFamily IPv6 -DestinationPrefix '::/0' -ErrorAction SilentlyContinue)
    if ($ifIndex -gt 0 -and $Strict) {
        $routes = @($routes | Where-Object { $_.InterfaceIndex -eq $ifIndex })
    } elseif ($ifIndex -gt 0) {
        $mine = @($routes | Where-Object { $_.InterfaceIndex -eq $ifIndex })
        if ($mine.Count -gt 0) { $routes = $mine }
    }
    $r.Count = $routes.Count
    if ($routes.Count -gt 0) {
        $sorted = $routes | Sort-Object { $_.RouteMetric + $_.InterfaceMetric }
        $first = $sorted | Select-Object -First 1
        $r.HasDefault = $true
        $r.NextHop = $first.NextHop
        $r.Metric = ($first.RouteMetric + $first.InterfaceMetric)
    }
    return $r
}

function Get-GatewayReach([string]$gw, [int]$ifIndex) {
    # ping6 链路本地网关（必须带 %接口索引）
    if (-not $gw -or $gw -notmatch ':') { return $false }
    $out = & ping.exe -6 -n 1 -w 1200 "$gw%$ifIndex" 2>$null
    return (($out -join "`n") -match '(TTL=|时间[=<]|time[=<])')
}

function Get-GatewayMac([string]$gw, [int]$ifIndex) {
    # 从邻居表取网关 MAC（ND 解析过才有；只用于展示与标注 VRRP/已知坏网关）
    $n = Get-NetNeighbor -AddressFamily IPv6 -InterfaceIndex $ifIndex -IPAddress $gw -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($n -and $n.LinkLayerAddress) { return ($n.LinkLayerAddress -replace '-', ':').ToLower() }
    return ''
}

function Get-RouteSelection([string[]]$targets, [int]$ifIndex) {
    # 对每个目标模拟一次内核选路（Find-NetRoute），看是否被分流到不同网关。
    # 这是 v2.0 的核心检查：两条同 metric 默认路由时，Windows 按目的地址哈希挑网关。
    $rows = @()
    foreach ($t in $targets) {
        $fr = Find-NetRoute -RemoteIPAddress $t -ErrorAction SilentlyContinue |
              Where-Object { $_.DestinationPrefix } | Select-Object -First 1
        $hop = if ($fr) { $fr.NextHop } else { '' }
        $mt  = if ($fr) { $fr.RouteMetric } else { 0 }
        $rows += [pscustomobject]@{ Target = $t; NextHop = $hop; Metric = $mt }
    }
    $groups = @($rows | Where-Object { $_.NextHop } | Group-Object NextHop)
    return [pscustomobject]@{ Rows = $rows; Groups = $groups; Distinct = $groups.Count }
}

function Get-DnsInfo {
    $r = [pscustomobject]@{ HasV6Server = $false; AaaaOk = $false; Sample = ''; Error = '' }
    $servers = @(Get-DnsClientServerAddress -AddressFamily IPv6 -ErrorAction SilentlyContinue |
        Where-Object { $_.ServerAddresses -and $_.ServerAddresses.Count -gt 0 })
    if ($servers.Count -gt 0) { $r.HasV6Server = $true }

    try {
        $ans = @(Resolve-DnsName -Name 'ipv6.baidu.com' -Type AAAA -DnsOnly -ErrorAction Stop)
        $aaaa = @($ans | Where-Object { $_.Type -eq 'AAAA' })
        if ($aaaa.Count -gt 0) {
            $r.AaaaOk = $true
            $r.Sample = $aaaa[0].IPAddress
        }
    } catch {
        $r.Error = $_.Exception.Message
    }
    return $r
}

function Get-BrowserState {
    <#
      找出运行时间很长的 Chromium 浏览器。
      关键点：浏览器只在"收到网络变化通知"时才重新探测 IPv6。
      如果网卡地址一直没变（SLAAC 地址常年不变），中途 IPv6 断过又恢复，
      浏览器内部会一直认为 IPv6 不可用，持续走 IPv4 —— 这就是
      "百度 IPv6 站能开、检测站却说不通"的来由。
    #>
    $r = [pscustomobject]@{
        Running = @()
        LongLived = @()
        V6Conns = 0
        V4Conns = 0
        Names = @()
    }
    # 国产品牌浏览器大多也是 Chromium 内核，同样会"记住 IPv6 不可用"，
    # 所以按进程名正则全量匹配，不写死英文名。
    $rx = '(?i)^(chrome|msedge|brave|vivaldi|opera|thorium|chromium|arc|quark|' +
          '360se|360chrome|360chromex|qqbrowser|sogou|sogouexplorer|maxthon|' +
          'ucbrowser|2345explorer|liebao|edge|firefox|waterfox)$'
    $procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $rx })

    foreach ($g in @($procs | Group-Object ProcessName)) {
        $n = $g.Name
        # 主进程 = 启动最早的那个
        $main = $g.Group | Sort-Object StartTime | Select-Object -First 1
        $ageH = 0
        try { $ageH = [math]::Round(((Get-Date) - $main.StartTime).TotalHours, 1) } catch { }

        $pids = @($g.Group.Id)
        $conns = @(Get-NetTCPConnection -State Established -ErrorAction SilentlyContinue | Where-Object { $_.OwningProcess -in $pids })
        $v6 = @($conns | Where-Object { $_.RemoteAddress -match ':' -and $_.RemoteAddress -notmatch '^::' })
        $v4 = @($conns | Where-Object { $_.RemoteAddress -match '^\d+\.\d+\.\d+\.\d+$' -and $_.RemoteAddress -ne '127.0.0.1' })

        $entry = [pscustomobject]@{
            Name = $n
            Pid = $main.Id
            StartTime = $main.StartTime
            AgeHours = $ageH
            Count = $g.Count
            V6 = $v6.Count
            V4 = $v4.Count
        }
        $r.Running += $entry
        $r.Names += $n
        $r.V6Conns += $v6.Count
        $r.V4Conns += $v4.Count

        # 超过 12 小时视为"长寿命"，它的 IPv6 认知可能已经过期
        if ($ageH -ge 12) { $r.LongLived += $entry }
    }
    return $r
}

function Invoke-Diagnosis {
    $d = [pscustomobject]@{
        Policy = $null
        Adapters = @()
        Addr = $null
        Route = $null
        Dns = $null
        Egress = $null
        Browser = $null
        TunSeen = $false
        TunIP = $false
        Verdict = ''
        ExitCode = 0
        PriIndex = 0
        RouteIssue = $false
        Gateways = @()
        Selection = $null
        RawProbe = $null
    }

    Rule '第 1 层  系统策略'
    $d.Policy = Get-PolicyState
    $p = $d.Policy
    if ($p.Blocked) {
        Add-Item 'FAIL' 'IPv6 协议栈被注册表禁用' "DisabledComponents = 0x$('{0:X}' -f $p.Disabled)（含 0x10 位）" `
            '需改回 0 并重启；本工具不自动改注册表，避免把网络弄坏'
    } elseif ($p.PreferV4) {
        Add-Item 'WARN' 'IPv6 未被禁用，但被设为"优先使用 IPv4"' "DisabledComponents = 0x$('{0:X}' -f $p.Disabled)（含 0x20 位）" `
            '浏览器会先试 IPv4，检测站容易判成没有 IPv6；可改回 0'
    } elseif ($null -eq $p.Disabled) {
        Add-Item 'OK' 'IPv6 协议栈已启用' 'DisabledComponents 未设置（等价于 0）'
    } else {
        Add-Item 'OK' 'IPv6 协议栈已启用' "DisabledComponents = 0x$('{0:X}' -f $p.Disabled)"
    }
    if (-not $p.BindEnabled) {
        Add-Item 'FAIL' 'IPv6 在网卡上被取消绑定' 'ms_tcpip6 处于 Disabled' '可用 L2 修复重装绑定'
    }

    # 隧道适配器（Teredo / 6to4 / ISATAP）会造成"看着有 IPv6 实际不通"
    $tunnel = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -match '(?i)Teredo|6to4|ISATAP' -and $_.Status -eq 'Up' })
    if ($tunnel.Count -gt 0) {
        Add-Item 'WARN' '隧道适配器处于活动状态' ($tunnel.Name -join ', ') '校园网直连 IPv6 时应停用这些隧道，避免抢路由'
    }

    Rule '第 2 层  接口'
    $d.Adapters = @(Get-ActiveAdapters)
    if ($d.Adapters.Count -eq 0) {
        Add-Item 'FAIL' '没有处于 Up 状态的物理网卡' '所有网卡都是断开状态' '先确认网线/Wi-Fi 已连接'
        $d.Verdict = '无网络连接'
        $d.ExitCode = 3
        return $d
    }
    foreach ($a in $d.Adapters) {
        Add-Item 'INFO' "活动网卡：$($a.Name)" "$($a.InterfaceDescription) / $($a.LinkSpeed)"
    }

    # 绑定状态：只对"真正承载流量的网卡"判断。
    # 被虚拟交换机接管的物理网卡显示 Disabled 属正常，不能据此报故障。
    foreach ($a in $d.Adapters) {
        $bind = Get-NetAdapterBinding -Name $a.Name -ComponentID 'ms_tcpip6' -ErrorAction SilentlyContinue
        if ($bind -and $bind.Enabled -eq $false) {
            Add-Item 'FAIL' "IPv6 在 $($a.Name) 上被取消绑定" 'ms_tcpip6 处于 Disabled' '可用 L2 修复重装绑定'
        }
    }

    $d.TunSeen = Test-TunAddress
    if ($d.TunSeen) {
        Add-Item 'WARN' '检测到代理软件的 TUN/隧道地址' '存在 198.18/198.19 或 fdfe/fdff 段地址' `
            '代理软件可能劫持 IPv6 流量，导致探测结果失真；建议先退出代理再测'
    }

    Rule '第 3 层  地址'
    $priIndex = $d.Adapters[0].ifIndex
    # 多网卡时选真正持有 IPv6 默认路由的那张
    $withRoute = @($d.Adapters | Where-Object { (Get-RouteInfo $_.ifIndex -Strict).HasDefault })
    if ($withRoute.Count -gt 0) { $priIndex = $withRoute[0].ifIndex }
    $d.Addr = Get-AddressInfo $priIndex
    $priName = ($d.Adapters | Where-Object { $_.ifIndex -eq $priIndex } | Select-Object -First 1).Name

    if ($d.Addr.Global.Count -eq 0 -and $d.Addr.ULA.Count -eq 0) {
        Add-Item 'FAIL' '网卡上没有全局 IPv6 地址' "$priName 只有链路本地地址" '路由器通告（RA）没送到，或交换机未开 IPv6'
    } else {
        $best = $d.Addr.Best
        if (-not $best -and $d.Addr.ULA.Count -gt 0) {
            Add-Item 'WARN' '只有 ULA 内网地址（fc00::/7）' ($d.Addr.ULA[0].IPAddress) 'ULA 不能访问公网，校园网应下发公网段地址'
        } elseif ($best) {
            $life = '未知'
            if ($best.ValidLifetime) { $life = "$([math]::Round($best.ValidLifetime.TotalHours, 1)) 小时" }
            $detail = "$($best.IPAddress)  状态=$($best.AddressState)  来源=$($best.PrefixOrigin)  剩余=$life"
            if ($best.AddressState -eq 'Deprecated') {
                Add-Item 'FAIL' '全局地址已过期（Deprecated）' $detail `
                    '地址还在手上，但网关已经不认这个租约，所有出网包会被丢弃 —— 这是最典型的"假连通"'
            } elseif ($best.AddressState -eq 'Tentative' -or $best.AddressState -eq 'Duplicate') {
                Add-Item 'FAIL' "地址状态异常（$($best.AddressState)）" $detail '地址冲突或重复检测未完成'
            } else {
                Add-Item 'OK' '已获得全局 IPv6 地址' $detail
            }
        }
    }

    Rule '第 4 层  路由'
    $d.PriIndex = $priIndex
    $d.Route = Get-RouteInfo $priIndex
    if ($d.Route.HasDefault) {
        Add-Item 'OK' '存在 IPv6 默认路由' "下一跳 $($d.Route.NextHop)  度量 $($d.Route.Metric)（共 $($d.Route.Count) 条）"
    } else {
        Add-Item 'FAIL' '没有 IPv6 默认路由（::/0）' '路由器通告里没有默认网关' '通常需要 L3 重启网卡重新接收 RA'
    }

    # ---- v2.0：多默认网关 / 按目的地址哈希分流 / 坏网关检查 ----
    $routes6 = @(Get-NetRoute -AddressFamily IPv6 -DestinationPrefix '::/0' -InterfaceIndex $priIndex -ErrorAction SilentlyContinue)
    $hops6 = @($routes6 | ForEach-Object { $_.NextHop } | Where-Object { $_ } | Select-Object -Unique)
    $d.Gateways = $hops6
    foreach ($h in $hops6) {
        $first = @($routes6 | Where-Object { $_.NextHop -eq $h } | Sort-Object RouteMetric | Select-Object -First 1)[0]
        $mac = Get-GatewayMac $h $priIndex
        $tag = ''
        if ($h -eq $script:KnownVrrpGw -or $mac -eq $script:VrrpMac) { $tag = '（VRRP 虚拟网关）' }
        elseif ($h -eq $script:KnownBadGw -or $mac -eq $script:KnownBadMac) { $tag = '（已知故障物理网关）' }
        $alive = Get-GatewayReach $h $priIndex
        Add-Item 'INFO' "默认网关：$h$tag" "metric=$($first.RouteMetric)  MAC=$(if ($mac) { $mac } else { '未知' })  ping=$(if ($alive) { '通' } else { '不通' })"
    }

    if ($routes6.Count -gt 1) {
        Add-Item 'INFO' "存在 $($routes6.Count) 条 IPv6 默认路由（$($hops6.Count) 个网关）" '同 metric 的多个网关会被 Windows 按目的地址哈希分流，低 metric 的静态路由（如 L0 固定的 metric 10）优先'
    }

    $ipif = Get-NetIPInterface -InterfaceIndex $priIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue
    if ($ipif -and $ipif.IgnoreDefaultRoutes -eq 'Enabled') {
        Add-Item 'WARN' 'IgnoreDefaultRoutes=Enabled' '本机实测启用后会连静态默认路由也一并忽略（除更具体前缀外 IPv6 全部不可达）' '改回 Disabled，改用“静态默认路由 + 低 metric”固定网关'
    }

    $sel = Get-RouteSelection $script:RawTargets $priIndex
    $d.Selection = $sel
    if ($sel.Distinct -gt 1) {
        $parts = @($sel.Groups | ForEach-Object { "$($_.Name) ← $($_.Count) 个目标" })
        Add-Item 'FAIL' '默认路由按目的地址哈希分流' ("$($sel.Rows.Count) 个测试目标被分到 $($sel.Distinct) 个网关：" + ($parts -join '；')) `
            '同 metric 的多条默认路由会被 Windows 按目的地址分摊，落在坏网关的目标全不通（含 Tailscale 打洞）；L0 可固定到可达网关'
        $d.RouteIssue = $true
    } elseif ($sel.Distinct -eq 1) {
        $only = $sel.Groups[0].Name
        $onlyMac = Get-GatewayMac $only $priIndex
        if ($only -eq $script:KnownBadGw -or $onlyMac -eq $script:KnownBadMac) {
            Add-Item 'FAIL' '全部测试目标都走已知故障网关' "$only（MAC $onlyMac）" '按 L0 把默认路由固定到 VRRP 虚拟网关'
            $d.RouteIssue = $true
        } else {
            Add-Item 'OK' '全部测试目标走同一个可达网关' "$only"
        }
    }

    Rule '第 5 层  DNS'
    $d.Dns = Get-DnsInfo
    if ($d.Dns.AaaaOk) {
        Add-Item 'OK' 'AAAA 记录解析正常' "ipv6.baidu.com -> $($d.Dns.Sample)"
    } else {
        Add-Item 'FAIL' '无法解析 AAAA 记录' "$($d.Dns.Error)" 'DNS 不通时 IPv6 站点根本不会被尝试'
    }
    if (-not $d.Dns.HasV6Server) {
        Add-Item 'WARN' '未配置 IPv6 DNS 服务器' '仅用 IPv4 DNS 也能解析 AAAA，通常不影响使用'
    }

    Rule '第 6 层  出网（金标准）'
    $probe = Invoke-EgressProbe -HostName 'api6.ipify.org'
    if (-not $probe.Ok) {
        $probe2 = Invoke-EgressProbe -HostName 'ipv6.icanhazip.com'
        if ($probe2.Ok) { $probe = $probe2 }
    }
    $d.Egress = $probe
    if ($probe.Ok) {
        Add-Item 'OK' 'IPv6 可以正常出网' "服务器看到的源地址：$($probe.Echo)（对端 $($probe.Peer)，$($probe.Ms)ms）"
    } else {
        # 再用不依赖 DNS 的地址测一次，区分"DNS 坏"和"网络坏"
        $raw = Invoke-TcpProbe -ip '2400:3200::1' -port 53 -TimeoutMs 4000
        $extra = if ($raw.Ok) { '不依赖 DNS 的裸连可以通，问题在 DNS 或应用层' } else { '裸连也不通，问题在链路或网关' }
        Add-Item 'FAIL' 'IPv6 无法出网' "$($probe.Detail) / $extra"

        # IPv4 对照：都不通就不用再折腾 IPv6 了
        if (Test-IPv4Reach) {
            Add-Item 'INFO' 'IPv4 出网正常' '属于 IPv6 单栈问题，下面的修复针对性有效'
        } else {
            Add-Item 'WARN' 'IPv4 也不通' '多半是还没完成校园网认证，或整体断网' '先打开浏览器确认能上普通网站，再回来测 IPv6'
        }
    }

    # ---- v2.0：多目标裸 TCP 探测（不依赖 DNS），识别“部分目标通”的分流/坏网关故障 ----
    $rawRows = @()
    foreach ($t in $script:RawTargets) {
        $rr = Invoke-TcpProbe -ip $t -port 53 -TimeoutMs 2000
        $rawRows += [pscustomobject]@{ IP = $t; Ok = $rr.Ok; Ms = $rr.Ms }
    }
    $d.RawProbe = $rawRows
    $rawOk = @($rawRows | Where-Object { $_.Ok }).Count
    $rawBad = @($rawRows | Where-Object { -not $_.Ok } | ForEach-Object { $_.IP })
    if ($rawOk -eq $rawRows.Count) {
        Add-Item 'OK' "多目标 IPv6 裸连 $rawOk/$($rawRows.Count) 全部可达" '固定目标 TCP 53，不依赖 DNS/代理'
    } elseif ($rawOk -gt 0) {
        Add-Item 'FAIL' "多目标 IPv6 裸连部分可达（$rawOk/$($rawRows.Count)）" ("不通：" + ($rawBad -join ', ')) `
            '典型的“多默认网关按目的地址分流到坏网关”：先按 L0 固定默认路由，再复测'
        $d.RouteIssue = $true
    } else {
        Add-Item 'FAIL' "多目标 IPv6 裸连全部不通（0/$($rawRows.Count)）" ("目标：" + ($rawRows.IP -join ', ')) '可能是坏网关，也可能是校园网 IPv6 出口整体故障；先按 L0 固定路由再复测'
        $d.RouteIssue = $true
    }

    # ---- 澄清面板提示：NCSI 只测 IPv4，IPv6 那栏永远是 LocalNetwork ----
    $cp = Get-NetConnectionProfile -InterfaceIndex $priIndex -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cp) {
        Add-Item 'INFO' "Windows 网络面板 IPv6 状态：$($cp.IPv6Connectivity)" '该状态由 NCSI 的 IPv4 探测决定，仅作参考；显示 LocalNetwork / “无 Internet 访问权限”不代表 IPv6 不通，以本层实测为准'
    }

    Rule '第 7 层  浏览器'
    $d.Browser = Get-BrowserState
    if ($d.Browser.Running.Count -eq 0) {
        Add-Item 'INFO' '未发现运行中的浏览器' '跳过浏览器层检查'
    } else {
        foreach ($b in $d.Browser.Running) {
            $mark = ''
            if ($b.AgeHours -ge 12) { $mark = '（已运行较久）' }
            Add-Item 'INFO' "$($b.Name) 已运行 $($b.AgeHours) 小时$mark" `
                "PID $($b.Pid)，共 $($b.Count) 个进程，连接 IPv6 $($b.V6) / IPv4 $($b.V4)"
        }

        # 逐个判断：网络通、但这个浏览器一条 IPv6 都没走，且已经跑了很久
        $stale = @($d.Browser.LongLived | Where-Object { $probe.Ok -and $_.V6 -eq 0 })
        if ($stale.Count -gt 0) {
            foreach ($b in $stale) {
                Add-Item 'WARN' "$($b.Name) 完全没有走 IPv6" `
                    "已连续运行 $($b.AgeHours) 小时，跨越过 IPv6 中断" `
                    '浏览器只在收到网络变化通知时才重新探测；重启这个浏览器即可，不要去动网卡和协议栈'
            }
        } elseif ($probe.Ok -and $d.Browser.V6Conns -eq 0) {
            Add-Item 'WARN' '浏览器当前没有 IPv6 连接' '可能是页面刚好加载完、连接已关闭' `
                '打开 https://api6.ipify.org 观察；若显示 IPv6 地址即为正常'
        }
    }

    # ---------- 汇总结论 ----------
    $fails = @($script:Items | Where-Object { $_.Level -eq 'FAIL' })
    $warns = @($script:Items | Where-Object { $_.Level -eq 'WARN' })

    Rule '结论'
    $rawTotal = 0; $rawOkCount = 0
    if ($d.RawProbe) {
        $rawTotal = @($d.RawProbe).Count
        $rawOkCount = @($d.RawProbe | Where-Object { $_.Ok }).Count
    }
    $rawAllOk = ($rawTotal -eq 0 -or $rawOkCount -eq $rawTotal)
    if ($fails.Count -eq 0 -and $probe.Ok -and $rawAllOk) {
        $d.Verdict = 'IPv6 正常'
        $d.ExitCode = 0
        Say '  IPv6 工作正常。' 'Green'
        $staleNow = @($d.Browser.LongLived | Where-Object { $_.V6 -eq 0 })
        if ($staleNow.Count -gt 0) {
            Say "  但 $($staleNow[0].Name) 仍在用 IPv4，重启它之后再去看检测站。" 'Yellow'
        }
    } elseif ($probe.Ok -and $rawAllOk) {
        $d.Verdict = '网络层正常'
        $d.ExitCode = 0
        Say '  网络层（地址/路由/出网）正常，问题在上层。' 'Yellow'
    } else {
        $d.Verdict = $(if ($probe.Ok) { 'IPv6 部分不通' } else { 'IPv6 不通' })
        $d.ExitCode = 2
        Say "  共 $($fails.Count) 项故障，$($warns.Count) 项告警。" 'Red'
        if ($d.RouteIssue) {
            Say '  检测到 IPv6 默认路由被分流到坏网关/全部不可用：可用 -Fix（L0 自动把默认路由固定到可达网关）。' 'Yellow'
        }
    }
    return $d
}

# ============================================================
# 修复（分级）
# ============================================================

function Test-AdminForFix([int]$level) {
    if ($script:IsAdmin) { return $true }
    if ($level -ge 2) {
        Write-Host '  ! 该修复需要管理员权限，已跳过。' -ForegroundColor Yellow
        Write-Log "SKIP: L$level 需要管理员权限"
        return $false
    }
    return $true
}

function Invoke-FixL0($d) {
    # v2.0 新增：把 IPv6 默认路由持久化固定到可达网关。
    # 只动 ::/0，不中断连接、不影响 IPv4；优先级：已知 VRRP 虚拟网关 > ping 得通的网关。
    Say '  L0  把 IPv6 默认路由固定到可达网关（不中断连接）' 'Cyan'
    if (-not $script:IsAdmin) {
        Say '     需要管理员权限，已跳过' 'Yellow'
        Write-Log 'SKIP: L0 需要管理员权限'
        return $false
    }
    $ifIndex = $d.PriIndex
    if (-not $ifIndex) {
        $ad = @(Get-ActiveAdapters) | Where-Object { (Get-RouteInfo $_.ifIndex -Strict).HasDefault } | Select-Object -First 1
        if ($ad) { $ifIndex = [int]$ad.ifIndex }
    }
    if (-not $ifIndex) { Say '     找不到持有 IPv6 默认路由的网卡' 'Yellow'; return $false }

    $routes = @(Get-NetRoute -AddressFamily IPv6 -DestinationPrefix '::/0' -InterfaceIndex $ifIndex -ErrorAction SilentlyContinue)
    $cands = @($routes | ForEach-Object { $_.NextHop } | Where-Object { $_ } | Select-Object -Unique)
    $good = ''
    # 1) 候选里有已知 VRRP 虚拟网关 → 直接选它
    if ($cands -contains $script:KnownVrrpGw) { $good = $script:KnownVrrpGw }
    # 2) 其它网关里挑 ping 得通的（跳过已知坏网关）
    if (-not $good) { foreach ($g in $cands) { if ($g -eq $script:KnownBadGw) { continue }; if (Get-GatewayReach $g $ifIndex) { $good = $g; break } } }
    # 3) 候选里没有好网关（VRRP 的 RA 路由被删、只剩坏网关）→ 直接试 VRRP VIP 是否可达
    if (-not $good -and (Get-GatewayReach $script:KnownVrrpGw $ifIndex)) { $good = $script:KnownVrrpGw }
    if ($good -eq $script:KnownBadGw) { $good = '' }
    if (-not $good) {
        Say "     没有可达的 IPv6 网关（现有：$($cands -join ', ')），不动路由" 'Yellow'
        return $false
    }

    # IgnoreDefaultRoutes=Enabled 实测会连静态默认路由一起忽略，必须关掉
    $ipif = Get-NetIPInterface -InterfaceIndex $ifIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue
    if ($ipif -and $ipif.IgnoreDefaultRoutes -eq 'Enabled') {
        Set-NetIPInterface -InterfaceIndex $ifIndex -AddressFamily IPv6 -IgnoreDefaultRoutes Disabled -ErrorAction SilentlyContinue
        Add-Action '接口 IgnoreDefaultRoutes 已改回 Disabled（Enabled 会连静态默认路由一起忽略）'
    }

    # 同网关的旧条目（RA 学来的）会让 add 报“对象已存在”，先删掉；其它网关的 RA 路由保留当备选
    foreach ($r in @($routes | Where-Object { $_.NextHop -eq $good })) {
        & netsh.exe interface ipv6 delete route '::/0' $ifIndex $good 2>$null | Out-Null
    }
    & netsh.exe interface ipv6 add route '::/0' $ifIndex $good 'metric=10' 'store=persistent' 2>$null | Out-Null
    & netsh.exe interface ipv6 delete destinationcache 2>$null | Out-Null
    Start-Sleep -Milliseconds 500

    $chk = @(Get-NetRoute -AddressFamily IPv6 -DestinationPrefix '::/0' -InterfaceIndex $ifIndex -ErrorAction SilentlyContinue |
             Where-Object { $_.NextHop -eq $good -and $_.RouteMetric -le 10 })
    if ($chk.Count -gt 0) {
        Add-Action "已把默认路由固定到 $good（metric 10，store=persistent）"
        return $true
    }
    Say '     写入持久默认路由失败' 'Yellow'
    return $false
}

function Invoke-FixL1 {
    Say '  L1  清理 DNS 与邻居缓存（不影响任何连接）' 'Cyan'
    try { Clear-DnsClientCache -ErrorAction Stop; Add-Action '已清空 DNS 客户端缓存' } catch { Say "     DNS 缓存清理失败：$($_.Exception.Message)" 'Yellow' }
    try {
        if ($script:IsAdmin) {
            Remove-NetNeighbor -AddressFamily IPv6 -Confirm:$false -ErrorAction Stop
            Add-Action '已清空 IPv6 邻居（ND）缓存'
        }
    } catch { }
}

function Invoke-FixL2 {
    Say '  L2  重置 IPv6 协议绑定（IPv4 不受影响）' 'Cyan'
    $adapters = @(Get-ActiveAdapters)
    if ($adapters.Count -eq 0) { Say '     没有活动网卡，跳过' 'Yellow'; return }
    foreach ($a in $adapters) {
        try {
            Disable-NetAdapterBinding -Name $a.Name -ComponentID 'ms_tcpip6' -ErrorAction Stop
            Start-Sleep -Milliseconds 800
            Enable-NetAdapterBinding -Name $a.Name -ComponentID 'ms_tcpip6' -ErrorAction Stop
            Add-Action "已重装 $($a.Name) 的 IPv6 绑定"
        } catch {
            Say "     $($a.Name) 重置失败：$($_.Exception.Message)" 'Yellow'
        }
    }
    Start-Sleep -Seconds 3
}

function Invoke-FixL3 {
    Say '  L3  重启网卡，重新接收路由器通告（IPv4 会中断 5~15 秒）' 'Cyan'
    $adapters = @(Get-ActiveAdapters)
    if ($adapters.Count -eq 0) { Say '     没有活动网卡，跳过' 'Yellow'; return }
    foreach ($a in $adapters) {
        try {
            Restart-NetAdapter -Name $a.Name -Confirm:$false -ErrorAction Stop
            Add-Action "已重启网卡 $($a.Name)"
        } catch {
            Say "     $($a.Name) 重启失败：$($_.Exception.Message)" 'Yellow'
        }
    }
    # 等地址重新生成
    for ($i = 0; $i -lt 15; $i++) {
        Start-Sleep -Seconds 1
        $ok = $false
        foreach ($a in $adapters) {
            $info = Get-AddressInfo $a.ifIndex
            if ($info.Best -and $info.Best.AddressState -eq 'Preferred') { $ok = $true; break }
        }
        if ($ok) { Add-Action "网卡恢复，等待 $($i + 1) 秒拿到地址"; break }
    }
}

function Invoke-FixL4 {
    Say '  L4  释放并重新申请 DHCPv6 租约' 'Cyan'
    $ipconfig = Join-Path $env:SystemRoot 'System32\ipconfig.exe'
    try {
        & $ipconfig /release6 | Out-Null
        Start-Sleep -Seconds 1
        & $ipconfig /renew6 | Out-Null
        Add-Action '已执行 release6 / renew6'
    } catch {
        Say "     租约刷新失败：$($_.Exception.Message)" 'Yellow'
    }
    Start-Sleep -Seconds 3
}

function Invoke-RestartBrowser {
    Say '  重启浏览器，让它重新探测 IPv6' 'Cyan'
    $state = Get-BrowserState
    if ($state.Running.Count -eq 0) {
        Say '     没有正在运行的浏览器' 'Gray'
        return
    }
    $restarted = @()
    foreach ($b in $state.Running) {
        $procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -eq $b.Name })
        if ($procs.Count -eq 0) { continue }
        $exe = $null
        try { $exe = $procs[0].Path } catch { }
        $procs | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
        if ($exe) {
            try { Start-Process -FilePath $exe -ErrorAction Stop } catch { }
        }
        $restarted += "$($b.Name)($($procs.Count) 个进程)"
    }
    if ($restarted.Count -gt 0) {
        Add-Action "已重启：$($restarted -join '、')"
        Say '     提示：多数浏览器可从「恢复上次会话」找回标签页' 'DarkGray'
    }
}

function Test-RawAllOk {
    # v2.0：裸 TCP 探测目标是否全部可达（判断分流/坏网关是否真的修好）
    foreach ($t in $script:RawTargets) {
        if (-not (Invoke-TcpProbe -ip $t -port 53 -TimeoutMs 2000).Ok) { return $false }
    }
    return $true
}

function Invoke-Repair($d) {
    Rule '修复'

    # 决策：按诊断结果选最小必要动作，能不动网卡就不动
    $routeIssue = [bool]$d.RouteIssue
    $needNetFix = (-not $d.Egress.Ok) -or $routeIssue
    $stale = @($d.Browser.LongLived | Where-Object { $_.V6 -eq 0 })
    $needBrowserFix = ($d.Egress.Ok -and -not $routeIssue -and $stale.Count -gt 0)

    # 演练模式：只说明打算怎么做，一个字节都不改
    if ($DryRun) {
        Say '  [演练] 根据当前诊断，修复会这样做（每步之间都会复测，通了就停）：' 'Yellow'
        if ($needBrowserFix -and -not $needNetFix) {
            Say '    网络层已通，只需重启浏览器让它重新探测 IPv6'
        } elseif (-not $needNetFix) {
            Say '    各项都正常，什么都不用做'
        } else {
            if ($routeIssue) { Say '    L0  固定 IPv6 默认路由到可达网关      只动 ::/0，不中断连接（先做）' }
            Say '    L1  清空 DNS 与 ND 缓存              无感，不断网'
            if ($MaxLevel -ge 2) { Say '    L2  重装 ms_tcpip6 绑定              实测 IPv4 全程不断' }
            if ($MaxLevel -ge 3) { Say '    L3  重启网卡，重新接收路由器通告      IPv4 会断 5~15 秒' }
            if ($MaxLevel -ge 4) { Say '    L4  释放并重新申请 DHCPv6 租约        配合 L3 使用' }
            if ($RestartBrowser) { Say '    此外：重启浏览器                    让它重新探测 IPv6' }
        }
        Say '  演练结束，没有做任何改动。去掉 -DryRun 才会真正执行。' 'Green'
        return $script:Items
    }

    if (-not $Fix -and -not $Yes) {
        # 交互确认
        Write-Host ''
        Write-Host '  即将按诊断结果做修复。继续吗？(Y/n) ' -ForegroundColor Yellow -NoNewline
        $ans = Read-Host
        if ($ans -and $ans -notmatch '^(y|Y|yes|YES)$') {
            Say '  已取消。' 'Yellow'
            return $script:Items
        }
    }

    if ($needBrowserFix -and -not $needNetFix) {
        Say '  网络层没问题，只需要重启浏览器。' 'Green'
        if ($RestartBrowser) {
            Invoke-RestartBrowser
        } else {
            Say '  加 -RestartBrowser 参数可自动执行，或手动关闭浏览器再打开。' 'Yellow'
        }
        return $script:Items
    }

    if (-not $needNetFix) {
        Say '  网络层已通，无需修复。' 'Green'
        return $script:Items
    }

    # L0：先修“多默认网关按目的地址分流/坏网关”（只动 ::/0，不中断连接）
    if ($routeIssue) {
        if (Invoke-FixL0 $d) {
            $p0 = $null; $r0ok = 0
            # 刚改完路由，ND/路由收敛可能要一两秒：最多重试 4 轮再下结论
            for ($k = 0; $k -lt 4; $k++) {
                $p0 = Invoke-EgressProbe
                $r0ok = 0
                foreach ($t in $script:RawTargets) { if ((Invoke-TcpProbe -ip $t -port 53 -TimeoutMs 2000).Ok) { $r0ok++ } }
                if ($p0.Ok -and $r0ok -eq $script:RawTargets.Count) { break }
                Start-Sleep -Seconds 1
            }
            if ($p0 -and $p0.Ok -and $r0ok -eq $script:RawTargets.Count) {
                Say '  L0 之后已恢复。' 'Green'
                Invoke-RestartBrowserIfAsked
                return $script:Items
            }
            Say "  L0 已固定路由，但仍有目标不通（裸连 $r0ok/$($script:RawTargets.Count)），继续后续修复尝试" 'Yellow'
        }
    }

    Invoke-FixL1
    $probe = Invoke-EgressProbe
    if ($probe.Ok -and (-not $routeIssue -or (Test-RawAllOk))) {
        Say '  L1 之后已恢复。' 'Green'
        Invoke-RestartBrowserIfAsked
        return $script:Items
    }

    if ($MaxLevel -ge 2 -and (Test-AdminForFix 2)) {
        Invoke-FixL2
        $probe = Invoke-EgressProbe
        if ($probe.Ok -and (-not $routeIssue -or (Test-RawAllOk))) {
            Say '  L2 之后已恢复。' 'Green'
            Invoke-RestartBrowserIfAsked
            return $script:Items
        }
    }

    if ($MaxLevel -ge 3 -and (Test-AdminForFix 3)) {
        Invoke-FixL3
        $probe = Invoke-EgressProbe
        if ($probe.Ok -and (-not $routeIssue -or (Test-RawAllOk))) {
            Say '  L3 之后已恢复。' 'Green'
            Invoke-RestartBrowserIfAsked
            return $script:Items
        }
    }

    if ($MaxLevel -ge 4 -and (Test-AdminForFix 4)) {
        Invoke-FixL4
        $probe = Invoke-EgressProbe
        if ($probe.Ok -and (-not $routeIssue -or (Test-RawAllOk))) {
            Say '  L4 之后已恢复。' 'Green'
            Invoke-RestartBrowserIfAsked
            return $script:Items
        }
    }

    Say '  所有自动修复都做了，IPv6 仍然不通。' 'Red'
    Say '  这通常说明问题不在本机：路由器通告没下发、交换机未开 IPv6、或需要先完成校园网认证。' 'Yellow'
    Say '  建议把本工具生成的日志发给网络中心，或先确认 IPv4 是否已认证上网。' 'Yellow'
    return $script:Items
}

function Invoke-RestartBrowserIfAsked {
    if ($RestartBrowser) { Invoke-RestartBrowser }
}

# ============================================================
# 主流程
# ============================================================

$host.UI.RawUI.WindowTitle = 'IPv6 体检与修复'

Rule 'Windows IPv6 体检与修复  v2.0'
Say "  时间     $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Say "  计算机   $env:COMPUTERNAME"
Say "  管理员   $(if ($script:IsAdmin) { '是' } else { '否（修复能力受限）' })"
Say "  模式     $(if ($Diag) { '仅体检' } else { "体检+修复（上限 L$MaxLevel）" })"
Say "  日志     $LogPath"

$diagResult = Invoke-Diagnosis

if (-not $Diag) {
    # 有故障才进修复；浏览器层告警单独处理
    $hasFail = @($script:Items | Where-Object { $_.Level -eq 'FAIL' }).Count -gt 0
    $browserStale = $false
    if ($diagResult.Egress -and $diagResult.Egress.Ok -and $diagResult.Browser) {
        $browserStale = @($diagResult.Browser.LongLived | Where-Object { $_.V6 -eq 0 }).Count -gt 0
    }

    if ($hasFail -or $browserStale -or $RestartBrowser -or $DryRun) {
        Invoke-Repair $diagResult | Out-Null

        if ($DryRun) {
            # 演练没改任何东西，不做复检，免得看起来像"修好了"
            $script:ExitCodeFinal = 0
        } else {
            Rule '修复后复检'
            $script:Items.Clear()
            $after = Invoke-Diagnosis
            if ($after.Egress.Ok -and -not $after.RouteIssue) {
                Say ''
                Say '  结果：IPv6 已恢复可用。' 'Green'
                $script:ExitCodeFinal = 1
            } else {
                Say ''
                Say '  结果：仍然不通，见上方日志。' 'Red'
                $script:ExitCodeFinal = 2
            }
        }
    } else {
        Say ''
        Say '  未发现需要修复的问题。' 'Green'
        $script:ExitCodeFinal = 0
    }
} else {
    $script:ExitCodeFinal = $diagResult.ExitCode
}

Say ''
Rule '日志已保存'
Say "  $LogPath" 'DarkGray'
if (-not $NoWait) {
    Say ''
    Write-Host '  按任意键退出...' -ForegroundColor DarkGray
    try { [void]$host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { }
}

exit $script:ExitCodeFinal
