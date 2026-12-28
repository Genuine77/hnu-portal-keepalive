@echo off
chcp 936 >nul 2>&1
title HNU 校园网自动保活
set "BASE=%ProgramData%\HNU-Portal"
set "PS1=%BASE%\keepalive.ps1"
set "TASKNAME=HNU Portal Keepalive"

rem ==================== 管理员自提权 ====================
net session >nul 2>&1
if not errorlevel 1 goto ELEVATED
echo.
echo   需要管理员权限，正在请求提权，请在弹窗中点"是"...
powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
exit /b

:ELEVATED
pushd "%~dp0"

rem ==================== 内嵌核心脚本（gzip + base64） ====================
rem 这里只做分片赋值（每片一行）。写文件和拼接都在 :EXTRACT_PS1 里逐行进行，
rem 绝不能把整段 base64 拼进同一条命令：cmd.exe 单条命令行上限 8191 字符，
rem 脚本稍大一点就会整行溢出，报"输入行太长"+"命令语法不正确"。
set "P1=H4sIAAAAAAAEAOV9a3cTV5bod/+Ks4TSshMkSwYccEY9TQgk3OHhhU0ydxEmI2xhNNiSRpJ53MBaNsRYNhJ2eOMHxsQGQsA24WUsjNean9KtKkmf8hfufpyqOlUqyYZkem6v605jq3TqPPb77LP3Pr8V1jaJrw4cFvq9WW3yaWn1x/LwY230UXFtWn9R+O1tVhtbLD0s6HP50khWnNr+29uRhk2idP0ZvuRvT6Qykd7AsUhGVIZH9evvtOyS+Kg9lehJRfq+iGQiH31rNftWaONX4M3ywqyWvVosFLTR2WJhXnT8747O3ftFeeWXYmG1vHSxdP3R3wYuwCjFNzMwupa/Ubr8pLw2Xp7N/fZ2Qr85XCy80kcGtKlHpckFbfWGln9eXF7RXs8XV6f4CU57+KmeX/jbwKB+a15bu1W5uIqzm3qkjeeMNiM0CoxTXpgrLw7qN99ob8dwhJ8G9JeXYSX6lZHSyhpM+re3OZ6XCaTKrUd69nVp4ofSnQJ0pl+Z18Z+0hZyena8MpzXby5xn7wO+e3UkjY9UH44WFy+DGMJb/JEIp0RzfBHEuDz29vJ8uV57lfLD5dWHmqLb8vDL/g1PXuz/HpRe/eDNnZby92ECenX35TX7hSX57S5HwACAChzOYuj+s2n+qNZWk62uJznSQIw4G94D0BfXL1RXJ4qz69BT9rYY33kmpZf0rJz8GJ5bbj06DKAB0ABvQmRTJyOptInor29wn8gAcg9HuuNCv/uM9Gu/kwsEW9P9Ma6zorPzyYj6bTw78FvT0ajyUhv7FQ0kEyHhP+LWKSH5nZqq4AV6JMvYGL6wMPyxVVloFAAQHUfYK+PjSP4pwa0kXxl+j7MsSW4VZQmXwAkKwMD2vAKrFW7MlOZXdFWxvTbi9pQVhucALxo+VltYaK4mtcu5bkvXCABUl8c05/MImlce6wP3EDyWVljcqYfIJHyg0Ft9F55dVUciGY6d7XvbRcIxulb2MnCXaSK/A3oROxqPyxKKw9ES6BFlB5eBchql4a0p7dFqDUo9n/OaBfwtahMDUCvQBOSyG4B6eZ5ijxd6Lq4fB2xsrxSWlkUgQO7Ow2A0M/hL9pFVyIej3ZlhP7sggdG0u8ta1cKTCvACUCYQIn6yrjY2+5hjGtjP2q5IVjdJ7iU04nUyb3xTDR1PNIVFfrdieLyO23spti/cxcMbwyFr13KF99Nl1/eFHti8W4/vHoo0Z+JApF+Gc3gx53dkST0Yz3Y276zuzsVTaeNNW8BJN7I6nenYBEMYx2gY4GtcicPuEXghZq3IDYIrvqNJWBXYA6x66udB77cve/glwqDntpmUQ0QemX6HtCOK+FcXsNVgBBCggFgyzUtD2jvLmur10BCAIUD4HFyQ1kE3NtrgDcAH0MTICiYDSR0gbbGH8CY5XfvFFDxA23pWWnooba8bPDXheLagjaX93xxoEOU7/+i52ab4Zc2Cn8R5m+8KK8ulF8/BxYDkimvzcB/yJKD9/EthWrKD3/S7yIP2Ce2NlSZLcDLIIYqj3PIQleuVu7MaZN3S1eA/Qcr196BlNCnnoDQgI+lwg/61afF5SsitGN7ILQ9EAwEm0PbROmpSfTFwk+l8Uvl1UWQqeJ45GTUjzS/8JKAm9Omx1j8wCSLALFLd8prkwwxBd2SsrPj2ugMCMviMgj2R9r1ucqlq+IbIKPE6bSAdZQHryPFZ+eA+mHqB3Z17OVRKoNr2hBxw+tfKwMTKKZIN+j3xoqFvH77XWluhbFm0kOrIkUI8YznUmEMoCMA/ApxaG8HStMD4uv2"
set "P2=A0C16noBI8TXF4uFJ7A6fXQU+qpczWozsIw8owBW5QAeCN3Ss4IBK4MmyouvgTcrE2MgigHllYmHlcFrIK1KC7Mw6VLhGjAE0NLfBnI4DxB7MGH6d1Sbu0krg/lf1YaGiiuXoJGlZwaAV/MElbyxIPNL/dbPABd4A9UBTR3IUb/3GugB6R+11g8TSA1LzwCNLDhJ3AwAM4JylVgFSVKlsoQoXVkC9uVuQToBq2iTK4A6begJDI3kCPK4vHYXQfjmFX59La+tXK8M5wDXIhXtS2Si38WSgKi8PjPPfGQyg4nITy1EStVn0Bvyz7NZfeaanc/VViw0PUyQxbe3gaNB/E3wZ54INwQNB0K4vHYbQA7mDVLr7UXZE/Aw6RVYAcEG6Qg6qtxaQDoyoIF0dGVGn8aF4HPBwyGT0Wja0JS2AjZFjr4DAN+yFgtsDE+Ky489+r23oJO18az+/IbHnB1LbJRRCxPl8VWAujGkpLwzkhuXnjGZ8pDlB5dKkzfBRsFpv7kMnMcajoURaDPQAZXrd2AMsDYU2YKYZvEyvGJBiERLaWoGGXXtOlAQg6cy+5IUcFZbfiB2sx0nSiNvtHeDMClUZUOD5YVlVTLYxORjkla4apZZaIws3AJpb1LAdosCOg8ji5aeF0qFGWZUMJUQZUSY1Sy9p3dXbyR9QrKkytpIgtgbG0HM6MEA/a85iKK5fGdCvzzDGthkU1ZF5cV5fk5DIcRzI+WHP2jZOyxtRcjoaTugP/RpSyDUysKhBT/vwM9SWrSiqC09HNSnRpBdUazmQF+D0Su1y9QTsHp5nEK+9MMrZilD3UwCPvSnP4EURksUNPztRQAI4KO4PAJWH1sOwu+PJ5KpxJmzwvexT2iLb1iiaUOPKhcf6bfugTb+68B1+A+eA0K0oecMw5XryLTPLoivOjvbpWCELgEUSI0rl0jjPLvANIxKBEmbP1n2CWteEBHll0ss9NCAJuuZJ+yRaKmSeB7mNmhSLezIKF2k1gMAEkueWVZRceUKvkoWOkyWpRmIMoNWsgBb2LGAQpawA5Np7SJwdeX+baKkSdkXcAQwAtjnuF6U4dfvwBJUo4slnhQ5t16x/VUq3IHXpJxfGedvLVURQuELAmD1GmgQZdZomS0W12b15aHSzyiMWfiIAwdhdLYMkChWF6wJgoaV9oSloK+/AY6DaUoZRgpLH7xapbPOIMEtLZfXpkzLCGiKJ2uIBAYU0E3p6U0XxCJYTI0G1gVu4FjysPocvYfibnpWNG9pEXpuGI2RkZ8B5QizoecwimEDAB+BSV+5sQZWfentgJZ7UxnK25CKXYAkAkZg8QpI5nGRn5tDwF7N24mlDGYC+qdN0AAQqsr/BOcLQLTapeewLOTtMdzVQmNtGCb82BqTtRrsCfV7w0ySpftLlcJtJCRaLW+b4CEgHgbmsbHH0Xuw4UMFOpcHgkBI/zpbuj4D/AaSGnorLywxCE2sW9rETnWkx0Dts95hpJLCN5XiIx4cBzGIjQEFTGCBGzY/UqOM2ODKFqGUdmT9gyGMe2ZDazGJW7O9JMFnTXiLqXqJ2BCc4z/ypIg8QceXF0lRsH2Az5Dt6DFsusEsAVCZhGTIEYUR0eZgzU1qAjnBsN+17D0QvFKK0d/Y18LPIA0B92hTg9AcuFMZGOH1427/11mQuri01QKsUZt7hsJh+LH+QxbkijY6aS1tq0HqFncaA8OeRDi3nrz3RuiNSzdAefEGdMBmlcWUk3c9YNDyFsgDZqF+/ZX2et4adhsMa3gapBy59YpFAGMKrDJtfFGayoIN"
set "P3=atVihk07msXXSZOAmoCRaCPIjNDMfZp6doelZ/e2gwENIANJC/so7fUszINE7o/a8kVy84QCqOQUjcumBTthcNe9/ADHkttVufkSW0C+PWZ+EjSGwVVZ2EuLbVuYveQGEwik2VQ6WvYSDA0rQLCPo+FGo/51AB06lpFyDcyQnD776q8D07w7xGUvL6NQXsihwpu+A5wLJAVLAfsVXgcVCH3zPGC5zawVWctALyzD2OMFhpVoawPzgJmfzXqSAKj/3gxpuZvSAs4usYZmCYfmG0kr8fWhQyArTcti6Lk4Ht0ebGtrCQbbtkWPH287HoW/QsEWGLMvmknFusCWUHgVZDrA7etWsWfvvzZ/s/PQgeYvDn4DRgx5sNC+y42gEfpysPTocqnwsFR4alBT+WJOv4Ok0hJsafWHQIqSKcMINPUryirgRCTuywCh4vIc4Esc2ilXbCwHIAktnrLNqspyGoqXFOpq645sbW3r2hpqg+Vk9+/cJbbv8od2+b/Y6d/a6g/u8m8FHThSXn2CZuj0fcTR/Cr+Oz3WDDiDX4AnmAKoDoYyTE1IqEAzGkvRHNV0AHgFUKAKXXmAGiA/ymg2TIhsZyTWm+6K9EYFcsqLu2gjAAQm7+lP57T8DWBfY2s1iJwNRsYXuw+1G24HJPrnj/Qf0CO4tyeeSEW/iB6P9PeyRyQd3h2PHOuNdgvcJE090adWGOQomICzpu/o0KuiRchAGYCdkra2Wroxj6L9zhywozb0urh6TWrEuZs0LvGOSamGNTjC7APSqzINmuciIoqsdnTV5gbFF7E0zQhn35CMpCJ9jQ0oZ46kT8cyXSeOeskJ19TQ4N2dSiVSO7vId5eKHo+movGuqAgLX0esNxrP9J7dlYhnYvH+qK8B5uM3fwS7IJUnDbHjotHb3tHRlYolATKJTJP4XniPRdLYn+0LcV5Ee+Gx9bVvV9u3iqtY8RT7xPkGb/9xEpNh8b8Ssbi/PZI5Id/09aejqUDmTMbX4E3WbITOSNkoxq3cGrH/OpaEVr2JnhqtLGcmtMFBU4lj0X2xdAYa/6XRdyKTSbY1N7e0bAlsw/81+zYL42EotCPQIv9r9jU1eNMEkDbYt2TasRsa0eczv6C+O1P96QzQFoAwk+qPml9m+sEi7e2IRuP0mvd4BCDaIB3J2M/p6LHAiXh/INrdH+iK41RxhfTV9mAIP/MOLiw8coL88r+3ccvmKDdo9jQ0HO+PE4mIb1KxTNS/L9HTeCQN7BnvOertS/cAoom8vJk0dIfeQEBiVPj3JFJ9kYzwnYUf//79/u5u8dVXbX19bem0j17Y2d3tRwIDShMSzAh6/9eR3v6o8GB/2L9H+HfHuxLdMJ443Llne8N5JEYQEiyX9LHx0twK8sODQVBOAkRe9lLl6oyWfY0mAR4VoGObLSdt4Q37zVHDLiyxpnZZ4EHgA/dFIr4YUfgRqb4zms5Y0yeyl40aERjGCnltKIpEqEn4/wNoC3oB+jb64bdgD5cBsHWdEEdS0Z7omaNtbbtBdiWjjTQN7N6cJYEHeiCAhH/HD8JzZqU0O8BOud/bmwVQhg1R0t52C6CxpAHPTegaoGORW2xxmVsSF28dGv/mzocUNjtg0BXi8NXJzu0eu+Kby6VnBTSM1qZLN+6A9W5YyTn0HDzMGz4n9No4PBnsTGHvHmw8YEMC6gwaVAo/gkZBUWvg0VhlW9ve9IH+3t6DqW9OAMI6khGgKVw64jAVzfSn4pJxJRF4E8jKsWSgI9kbyzT6AiAmTOJIBHYl+pFR4lGxtVYPx0E5RYB0"
set "P4=Gr1nBJCXN2GA2ezmjEJgvn/7tvv70OYt572+Wh2aa4rFM0fx5Z6MaNm2rVZzuY4IrIPfSBwJHv0MpKfyIHTUWlRE+KP/KYLCn0jhW/6eqGhpqbk65ZVQy6cbadW6Q/gj8W6cAH5u2bahvndst96CGYWUj2BChHbU6sN4RpL6vJMLOklk1+ICm/sdHVYqrTcLufmlHac6FtKT8BvohJl/Gwgd2b7j6LdIO1VTaE/FToFoBqtiq9ssEAZIHYZIk2wrPoRm35cGQkF1BISgC2I+bbEjptWGmC2hDXSxo8VGEaHW7TVesi3WBkoU6hKZ8e7omWjaRKK1DaKttfQi1zhHzOLJ1/ag6EtLQ9MUh6jIyE+Im/Qc/i3lWDP92iFUwaUtPQPTEjahbHuWfxoCqeniATVG8Ma6z5C1wnjKpM4qIsKSH3GUH0c6zoL10ReAuQfMw8PjpNYBEAHneSJIPIDNzt5e5xfpxiZVEJk4iQcOJqMp6izS25GJZPrTJN98h5Mkkbqk9akII+Vd5yidZ5NRQqpvXyKRPBbpOlmvEy/IZMtyUr+xgNBPQjQe+BJPN8FIg8lmYriawOF4rAu0tTzxjKadyzOn2R+QbYzfeyJ9sd6zvEyaulxGvbkavdnkiFD67kx0EDcTnM2lITV/Jo7Bak46OnSBJ7zjtgjvqa3YlRsM6MmpreozdxicIqlLhPeJIQNObQ0Q99ScmFQoootk2/c2pvxLI3V2TnREe6NdGf/BY/+B7lk/YOU/+6NNVdwKIN6VOWOyKZ/Eu3Bk5cFNPDYBvgwGPhVpedhCtmO1g0YfyVshKgSqrgxx1veCUcRc9pnYe5xXGhbBz8TO3lgkTfbjZ+JLkMWnI2flJ5hI2DIIsbOA0k+V0FFMA6upYSOgUlXlGs4MgEIdR4Bm0sLsVD25F347kSJ6wfi2NonCuS+Uwj5FO2G1T44W+JAO5fJBSHOHcsLnxDcnYH9q4NqiVO93LNGdSuu7gLmuJtlCBSoqOmS3SCyeljQJbxiyhIDMizsvp7RJnvTpuR89IJJtW/rl69IB+fo5W7F4pmdEdUyayhvdsq9/5cMj6QJjT+jASHH5qcOCi5DwITiojOntTiFDSojXhAr+uK+KqIO/ilR9BaPZpeR3gS8ArLF4xPARxLgDn3mI5nN960D0TOarRJLlnGzrq4Uo2dgSH+ereXtPLAW7o5Ddmu1OOWUWodjiOPd1Vr/BbElbaaUxPXXpvp0/cGODyKrbWfwNEzUWaWum8KdT8BmyaoC2I0/n0X1HnmyV8JCIVi+Z55TF5VFogEcv4z8yHZpkiae55itvZtDzvXpNOvM2Rnd/Z7Jbn4AsY/Z30dA/Cgl9GAWp36tqkaK6SEjX3JVrYzel13t6tjS5APrRHgpmOpE5TEAei8q2I7Zdiv1F/yGKCbHUDm1i6mkFcc62aDvxuQup2ui32wcdZ+NdfnLA8eRUAEw98shomtkFbeGuI5zHgz7s0Uf6yGVpJYzKIBmOxlRPQBTz/soMHXRM1D0LBYUAoIdu656DGiIYj0NDRiQCnoriMQIPVx6wnYyic50OreXx7ewj7dJzisLKuR6aOkwby5Z6H+ODN1WMuU1CCjEZISCjlXDvMj3PETjltbv23aiNH9FTYD2V7KFysOUc8xw6eLhzNz81zTdepjk8SE995J08D6cDDj6MbTaPQDBu4vkN3F9xSBihlMHnMQe1bxaZ++T2+KTpu8XPzr2F6UC2iVpghzA18aeiyV6M1PT9G3pp0//c1kw+ZZ/yTXPgYy89s0Sft6sfpbXF49il"
set "P5=TepJEPanyDLnSdLkP1P3IHZBWd94gr6c5pNDrgLxv/61VMAoXTNgDOBfLJDnFhBEwWEcCcKRBKzJ9FsPGRt47HPxpba0jOEB1TsYnIG7seKB5cMrHrn1x4aqerFJWvcmpgZy2yOhODsVVeRb9SysGThUnwvchN8Y2T4NEIbHY6m+Nul/qSswq+Z4IHr6Qyeocp81MxVk1Ot+eY4p/BwG3pEBWhc4v1NR/nsdES8O9oN46e/trZp8DZ7mqBTkFowvuPXQMHCyptUjvI0qDJtAL+FJ/Nwz/UaWT++BxKiRIkw8tvHt+9MuJ3wVJtkkHAqCQ4v15SH9ijTKTNkNipPlvaEvcxjcMHpPkX92cZFCcWHfXNXFYt09lpOIfxcB1yHf30u8Fuz/Icm3IxNJZfwdvdEoAGB/rLc3lo4CAcG+dkswaNGNN3IcA+nrymvZZkPbWGrqlMVOlK/LUhhfMPVECebLIecYYQ8Gz5B524TOTA5zcLAS8JvFTcax7/vNA9WDk61sxgrHB6KTFO1YMPdoj9Jcuf1rafAX7f4d7e2Kln1lvgqLqsy+Ya1eKtworw3b+V1VhnUt6sTJP+TcjSNm/rgTNxQRZM7uSnRb1iyb6BjBFOY4JNEMRNgSBsnEcZLwORgMhjkOAj50Hj4Q5mB1MxYKsAzkUFwxracR2bm0jLIF/Ycxl+hwskFRqfMRHUpF+sMMjqYzPtvZnoxqzFkDAIxQbC49w9il7Lg5CzbXEK9GbEtp9BXmmVAYkMwHGF4B69KwZUGmojwFWxWP1UOfCfk3HiG0GJ8++aTJ1S2eqW218VQ5v4UnzJQJC8R9+fJycfk+gnvtLtAih6VirMibV/rUY45exXgcikyR2AKEsAtSvzGkL47J2KXhfHnxhoNkYSF/EqDoegPRMyCotjpCgf1p4e8TrfBURrL6M7G+KLCJ2AIGtThweJ/49yqlK/ynhe+j79Hu/K4LaOn8uY++N4P5+UN3LAWdfQfjnveBkSta/uyNO/X3+ieiCXZa4yJ8sORz53xOV31S4E7Z4014Ap2pWF9jk3HadM5ndzl7u6ilN3kkeNT+RYpsahKlSWOj0oObQRw6eSR01IpK8VWNnyKfW9XLLfLllrovxyN9FAKTeT9r3t5JVbAIgoN69v8ZV82ICeMyPQ1V8IcG7LMLBp3HDNVtEVKkZ1yPAlN8FlhFLUD5lPUBjFYefmxPIMqVF1/ot6/IXejYj1bs5/gySxQ8X7cLm+qDiPcAAXCXlZVjdHxfe3vRpo+cPTsDbqpPhvCnygLEn+rzFN5gufTsDjwZ+PbsQmX6Pu6SZuYtaCnx9NrCRZSTLWfOoH8CtCDs4JWwehlQ/96wQ/1dGENHtn13XKUAXKC3AXiQYcwy3YzLr8y+hEmY6seFDIHnjIPtxn+ONTWeiPd/i+FM3wa64udkdNK5072ROAaBAVWqMQw+0G1ORgQ1cnkNt/kkRjHS8/Uz9NJPzWgLd5l4MWzSiN0SKIG3Uq5BKED/oydbghjMGMaYbTyNp6hTN4ecD1StxcP2YApT4UgRYrMTO6SJGLIZHeuRlDks6G2f3VAhrneJBSAAHkK9hsGCNaIS1CBdM0cBdHz97MgJ/oPZXqYiEqRkjvHtxfLabf3XWQX3HxR70PX79Z5TyfkUTegHsZxO9J7CWLTvKTrufBv8gaQHf4CkFUYUnar41ld4XTVXZPhLPd4uQ9VJ9wNK7lpI3NsNW5FY5qw7DkuzCwhnFCePZeb5xRzm31OKF+KCGZLw+JtpfLQEg4D+65z2VZ3zZQtY4IwuSmDg"
set "P6=DC9y42hzOADH6su8FSPYP6tnbxq5Kkva/CrmzU09YpOxvLDESfkc4WVSIsX6cdoc2XacPGeGAnPCI5+ncbKNsaKcazzXhhLlPpgyU5HTG6LN7a60aTPGgEI9/x7fhLlZKqFu8vwO+mRRApOsuYDMGQoWbaSVcLAizMIjz3txBlYQpLcPj0mMaMX9KLMbsQMwY2jajd92f7/lfNMmNZytL9DR39VFZ7Pfm/3B0y9BNibTYI8FKAr0M55JmH9ZZhL1S91uYgtKifShzsjeARqWR0b8uqJOJDX7qh3Vxp5j6rGZqC/zOMicl2laoGAEKhOmnNmXVE0AdUhx9Rrm72NK1wjHFeIxwdhjjtbGrI7VJ6yCWH66zZu0l/u8peKDedPPB4Qu7Yr0JfvTX8Rdwpa0sZt8kCgTXtHGoEhJK72HfFpPzA9Z7cEFEBUtgdCOTwM7WgMh2rKY6T6GiJh6RDFtmG2gJADJdPjsuJJDXbm1wEl8pTur8Ld5AIGM8Y8dtWTNsrtmWBFgZf2Qou7fG0rkTdORtBI15DpQ9SkrMyui4pMw9vKBsTvYwYZidw6xeLNkrqLTtIUJNQPczPbmczLOXQHRrlJuTr+5pCY5OxLAMYf50h2rqIGUA0bqR3VK2scfq0lpH3+MHJO9BzYt65bqnDQ1G83Sa6CbOJH8zYyVKb70rFa6GjDdqU8FlYOQKazWKR3QF+1d3KPTY8njLG2NZvb4dEyO8B8CnWBYHnJ3yMKJ36kO4JC2h9GrTSXKl85XxfQ0OQ7Duk3vtimdbLwHcyOatXkX7EJAaWaQDfRygPY49K9MjgADO3UqmgL6F36KGNwpsOHBOHLSe5xBy5/qo2grDHGnz+0UeveZJMBBsj2GRDkP/x18Y6IAFlfHi4sUJH+UZExc5Z/RK4uQkTkHoC8dZxwSM59QuBUO4+r43CQT8jn9WyaMZg25PvdQf3ChdGUYyyJY4pwFPeeqU+41Gop6bpaKFYy4yHJv+iyiUJXhgB2W0V8llIjLRsZnUzVaqlHikJeIG5u8RDQ5e9mTSO0G4rT1Y+LKkJyKzLPBEBbR5JSBDpLvIpKXb9WShs7wfVc7tKuec18hC7OUDO/4UXaBzU07+3LuooYJoeTjl2lpjr2+y8mXOjN3keCcWIcibyyhZGT8oJvKzPTZ2bFr714XT5Yih8wPdIbrpi8VQLQfPNS5cx89VfUG1i8z+uFkXoaOfuuhVBXqeaGpP17/CnTMpSjqHReagtAFahtCEqgOqggyKlVU9iai7eKYubepRth5I1yRtQ3y2+0rsP0ur/wCWoztOVmqhNeyes2DBbbGr7DjCcu8XX/kkaFlDwb1ZxfKw8+1pR+NmkIjhrPE0GHaUF57dwtzcKjUmmg/2NEpzFon+r036OomvadP5bXRWSq+9sTcuakbrZp6xnRUqIrGDZYKnnmVFnphFk9m0a43ar/IpG0qN8fr5TWaVZ6w6lBupLw4L0G1NF1evFEd9sEDONw1xjxtCVt1podWwniOhev0MDvdqBRNFvDCaKPjq8dsbiC+5WjkejZ+6o9mVu+YHoaemIaxeoXCER6H+8hXtYPY3YMyUM1k4U3JXsXrgPXJrEKCtJHijT1qATr5wBJlihdh6Hnl+oI8Mb+8pk6ICpwtcNwSexM+tBbCpHEaNpBTS3mobj+MELB2K6y+pHM2ax2FWsPRaZS92ocxCNhylE1n+k/R36AU/uLdIVaIuL0oaxMO57j+BwJpeh5GMU277nRGNZ34LMKCumyAZrnxVBEEaqWkqcfA4+RamZBOeADj1Aoa"
set "P7=nFRzQo2CYuiZrlITWiguqPiaTFmXKBx/gKVxRvKYQ51dsg4AsfDTswsmzKh022OUBiCdlGh6AGTpl8uGWUArrMp2tRmFrkFpFvtRmKUdNjL0UrVqNhaRZfTwgUFZJiqkoJXG00R1OQ5AuFE46IyoDExgUQOwqL4CozLl/1o0y6oCJuEb/V65SlL1ChdJZIlsesJMRmQEMEX1Jroivf/ge+o/JBPo/818H96ku6X4uA7sNAqNnAfFYrQSh9J84soU8AFbeZMdwNTlTpwB4ZSVoSSaAk1/i0T9bcCHCRXv0UmNHpwbyHSG7WnqdCPmtMvuMZ3owtgPjDWSLypU3wFfRjNp+buxCglHXNraSAAPAxT8b95QD/wb6Rle/wILJGzsPSDeTKIr0SvfPNydbKpea2AXe54JapvF9qCjDR2Zc8t9iKDdsG2FHWRmPZqUnfcm0tFGNR5f0pDs2HZSbjml6ejCjTHq++Frv+Ogfezf+HF9xzDqZARWPWPoUDQZiaVQ+6DIqnGGphS+9PAxGcYqESnEoxmPswymTAoinYv1pGbm+dwXxDubUehcGsmj2TA6iuEuhSlDB3Chqey4hxPc2Ddt1g31mIcerH3Z1OWCj7DBwPiTERwan7y8jCVMqbAaRvkPr5SuLHFZzlJhDIuzYW3KQcOFZdTo1PIvuEybWqlTm3wHE0OD5uKQdgnLZYHRgyUZrz/i6gtqiSPcQxA8uMaRbWdQ1xYAI4c6UK0+Wcmzqh4S2xzomnv5misnocZ8dwvttME12OxRLdBBLDhNc69MvCtNXXbbaxzY3dnRuZOC1moFmLuWcVKrNpnBVM5thUJ9dlnlelxsxUN7IzLF0CW9z5FysW5yXiaRdHV71UisqJX2sv6RKM1Z9R2qjhWQUoqdxzKLQj9l/Wn7qAYA3teZt5FcIZqK9D3AnwEEmTGhU+jysHxLwNs+1/W40w/2FPY2undLAZbke+NTKbTOX//KZXSBcv566apB/rzdyb5GTwUxkkVVh0AOIuEotZulY1TCq26IbkbJO3KPVwgqGGuR+DIDEe3YbPk7oHM9fLqjgWJnw7gAFSEt1Rjx2O2idbqVGJl7Vn6B4hy6/S6w+0xXNEnW837gwUhP1OjzDwkrda/slpX13LD0q3b/Ltc8/50jbaziGE9og3XHZKU5GTIyUbN2WraqzhpIXCxAFgz64b9tu/HfYMiPbbnQtX5jqDIxZfbpLF6m1jiTXbnUMsvVr2WGI6nlzIxaZqXJZVg8vK6kfrnWtcNydKOjsgCePCq+VCrckU+M2eEwpKLXL3tWq+AZVaHFimhK2TOY+9NS4aFZ/cysB2oWv1OTc9T6dxiaxnXzqOiZmY6hVrjTrlzGwtyAcufXLdtazTH/0HprpOgNJ2ntSmmbqDgmMQrn/snqa28vEBVmXQoIGkAcoWKwd2R5vjevuPg7AteoSsjjcVVCKstmmDOx5KlWkpKdkVRPVPp4fC1bgcS3IMW3hdCNAH+F2rZubw3yP23b4YeetwZb27Z+Cu3on7YQ/Ci1xbDzr1OppJHpgFZ3DWbyCTSiXPiJ4pTN2Gqw/h7ntIG3SOXqKJ9Hus1BrFFs7OWTEpLTwGbmmRXtHJd15SwczO6BRMzsi8VPVoUwcIlWR8kVpN0RvJBEH1nD51yR0krQz6JPe+iR9mzAvGKD29ilEvulvMeiVNvrSDLd1Z/OJPoSpGCO/uV7cYAjfamYg1LxgcoXyFoQEkjysxFsk+7C/BJo/f+3IwZ9b/Kct9oFY2/Zc1r1hlbDqsfw5SXTRjLK+r6bnjq+"
set "P8=m/fd3n/dup5/B5dAHsUel/204kr8qDq/k80EW29ArfXg0a/A4w/xZf3x8IjY/F3uM4oE9qYN3ieXhKwcJh/vByVBa7M/7gCTzKV1ZzQV7U6sN61jnKOPXMQz+/xspmapm0bvsSPBo8J/DLcIwTN7djdxOvSZPbvs4wgUWof37RRcBt/0lZ9qrZ4BoPYTmkMNd4sLJ55qVZOx5Y4FCM6Zol2LEdNdpjSq0W9PhnvApjC7FrdZKAM6mofcmsNXmIPD0rDe7LiClX16JDSNrzgPTnI/VSlqtXlzZeUh0yHlMhnsCGezDphYbsMf9i/W1REoK+EvS1HggKquAFA71QVJjFquzdouW0dQIE6tOpCY+EFaIGYFhDevQBcLrtgsc7C4ZjobomC7qnWY0Yh1q/iM4VIvlziicJA/GNWepUYF9uxzjwvidKsappLtgCbhDm4qquTNfCZ29cYw6EDGEAHcdx6yPpD3DklKMmYwXHo6or0bEqEwZsO1hHnnVs93nAiYI9T3H3d2Jbll4weIUOeYchXG4IHPoz2xuOnVzWwGxG3mRcpfru7YRMAAgMrGEi0oehKKL8rbHY1098biUcPDhMVem3DiaoZrY2hbULqTT5/AXX2j1ZYSH8xubFhMRuMU/FGVfWORRIJIgubmasAYi0ElVY95q3GodAFwBSWxK9GX7I3WyNmxYT2wO95tgp1er9YP8gUD1KGqBlZZZAUMSljvhjHn5laXXSJAnAXhaqcpbw26HpTaUWCWJyVI4AMpi03gyJMAVSTh/5icKN0Ww86I2lyOgAx8YrVG8+zoWKR7g68BGYQoDM89oMvsMd3f1xdJnaXMKFjOSdZcTc1eOYb8LC/88lh+aZhKtZaTnQHzyGvYQI60YRweTlyJw1OiOKSAdhFinQmu1KxO5DNx8CSPivx50nj4OcEFRwGpZq7InM95d8kv1Yx1ftFzerNUorHjtloem0QSGsDOSLlfzNy8VaYGMFHkI77lsPTivvb2hnqcz5TYUzvpgIO8/0RjcNZEKyAQc/JPi1AwGATU9Jz+yJiTx5bWYKTOcHixkrFghc93du4Ln6Nw/hdHwv909BwmXOAfTT5n2DEd6yBkZIUkFRQAGRNMiUS3BRm8NkDZNm7sxoBJLhxEfhP0TpCiQf26+ky7licvpMum0BtLAkDD1tV71p1+VQUQYkbxgypvf+sGyzDI6FP4xYYk/hlw8czwTk+6Z6oqpWySjkFh+G825rBxr47Pzhe1ID77dQCm+pUR27gdvxdGbis1HEfvUYVF8QzT1Q5c7sA8NxJ1XF10scQEB4itB68RDgrEdEt06Ml5elyUgzflUrHRFQLV9TZ8SK++OoBcv2ikpAnDocklXMxSY4d2Cu3pA316Hp7jqejbiWJhTkS6u4HN5tHyXHxTfobVFDl1jO4BwVtzOACfL75C7hp6hTmzpnvS9DtiECTFPmpzw5WBERdDgyqugIZxqT1pq08HNE+CADSJk+T/JOJg1J0gURYzqQ/tWNEdRctCUK0KA5om9Lg/Kd3cKotYSKwzBAKrXv8+dryGQ/CVL40lTsKwRUrH0hie66s3/Prr6rYohsIb6/VWz/5QD5VOnPyfIVe3w6WN0AMLy+8CankZKiAeNIwO/DELecP6bHaEYxfnVJiqwtobP5WgiPtTrd8o51HeXnSRhm0eU4cyxhYBQ8Pbzyr5SgL8nnalLg4F+tLYotao/sYbKvbT67/O8lE8Ozp4jkmZj+7chlpzoBYBw9wh+PIjsouqxzKOjSg5Rzrljfg7urzEcOlPWLfv0oEK"
set "P9=5tCvLeDlimsLHKSIMXXUmO87wQwhp2t5hG4/YXlaowru7yRSC0cbqsVrZdn8pdGq1+lm/Roke75JfEJRWCo+m1zDsVzyWYzELRqcCN/MP9qE9TVk6tNwDr3s5Pl3uR4Jj7CNq7VG6Eobl3MHWQDhkaxYqB4dOI8LTOJhaPjNEkk1jkbIapeTr3V6YmTBtMCaFLWCK8v9SDar0N7dAkOfVFaWIz9kTP30mP0UQTGHFRvSroB63AuxmkvrYV5wPYVZx1XvtPxhGk5ZYEKjp7qEuD0raIuKYwrzB1RYN2K9u4w5ooRymwam+Oh7eGE28NnIzyqILGooL96gLILL3MHXmGKulBpwgaWaOmBbYQ2sqsveOBUwAmi4ujiwGKKqkIMT8ba7Z6SNSLd+Cdw3ssSTWzrYNk7qt+5xggAClT1uBsi9JtlbG02K+IdXZOoGWomlmz8W3751nNBz4LdxTJ5jwU3J/D8As9WIUTIchhwedhUj6FUSYDvjn8J8AJx/gcUfqEIAOtcQ11wfyRxUy/6ijeUx+G30dnnondQTsXg8Kjf9NaoQf6gaZi1D/Tt28h+KHNU8t5dNwylZZ95eY9wjwaPqBNEvUCzklS3OH40tL2gcAqdzs2vTNzRdbm8UqePFGh4hANxJPuaE3+jXa8W/7NWzatt3rap9ZwzgagiYaOLidqYx0JMRdvtAcXAJpbAOUCbdx4lymZKZjOudH5UGnyJVLj3TBqcUsbbRwaopRFLHnr3/io/lhYhVREJ0j6SxdMlGLLUoBXknZzoT5DZvLi/75okafRuxSY5ye240jHcLCnnPXK2pyiwzyn3i+dlmrMyVb34PM23Vn+NGKNoWD6VcPodegNUFrhjrvIKOI4Q5rxlGAta3SnBsqCamhUff7kOHDh5i2JlFgs3u2N9lRveCNAltD275RDQLmWDcEgzt+ASAwKZQ9EwMo89gKc44ZsqC7D9OyodagVxyb5R0NGrwYumjqjzufnsad4MXL8CrauVI9m5YP0YTB2uiI9T67XA4x0Q3yasry6+GqLDMv3wuzNoSnBKDJTFFeTbXoCQzWFeqsU6nBezNRPv4aWBfNN4DTagUW3Dr9mDQRGKNe9dwjHO2JFT+0uV6OYXcSk+eVCZfcQl+mTJF4lUlPbMIInuhxvL67XsmZZvXNWIqtBqCXPip/AjTHx2Xi3AuFrOarCgu7x++0ODN9Mf3yht8XO4EcbkfEEMM+CX79rJ+UHWNomiOaulVsCovjuo3n/Jl61W3Q+K1k3Y2O9ifSfZnhM8ZVii+OnBYWJLhv17LjqtiFX3VnTV62MWr2rxtwgNbHPMIqv7dhE1Nbp1qr+eLqxisp63esHdLd0O6vqNe/CGkr0G+01gT/MJAsWG9+ZTqgmDCYfqLsdVzS4BzzEHN53PMu9HKkzO9/HT6YVV2Fca0w15HSxFLms/a4WPP6bCzjrI676nH5cVLYNhZs3fC1ypa4Jiloy6EatWaW94/uO6FGy4piULm7LrC0Uz3NetemMsv/bxSc+HcpZqQrFBs3UobjmO5/9aK8nXqE3tPxSJGeUyqJ+9RaKa6KDw9rPJ+2Knl1j2WeGqKkJPJFcFo4YPSGv5MU1JQYxZONjjLUTHZrVqy8HG9WzM/w2cv8tnUpFiLm+R2VR+5puWXOFVZW7hbuTME22LeoynprxOoCrDwzBW1yCMXY1MTWHifxBN4D1xvuBqsewW8c+lUV/ij7ykljyq9dqczYbX0qw9MjKpSr3wIbCW7O/CEJRbHflTw1E9oSniabM4EoxBYde6Aa69cn1Lp"
set "P10=lV4XgtOtw0QBbnrsE2AuAeAvFS7ZGpn1Md0lFMtQ4+oWu1oxcuId3Ok91drr5oF1dG3u30FPuIgW6CRgE9D4AOOH7PLZauYqepuxdgD5Xy3yreq+FrsZN1GbQbJuc1QcxSQHzWeKzK6lzGqNqcbguo1p9z+bw5qRUxsb2Ztq/cP9tiZY160c3wEC3vBiqF6ADQDGFIA2wKRaLXDgJzcHsIeyUIybEWSSQpgeqnPwoHtYAlF8tg4UY8dbN3gqrQDng8+lnVCpPkC1AQUmR+QBv11Pr20sU5qZX582ZRFY3jfbdbbiwGgyN72KpKtv/67/o+wqg1VWeP3kH3lmIS1z59lR9eanaN4/RgvFKmdUQp6v6yGX/QBAgooIT2tzD7W5Cf3GUnltHLZzoNewAuL0LOzyyqsFvoVMe/eDfQ7uYr+qmONWM6aASgpyxfTy5XnVNCsu3+d60pXZFX3kcnl2Xpu8q09TEi3Vp9CWLmFpDSq4XrnwE6rfbMGs0MayzaVOW3kgpw8uwX/wDoxKdiqXwcBTozczZr0WBM/rX/H+VjmfvDaIObXaXN4oGSTLM3DtUV4IQwvGNZY3N0H5UVhAh++cxgMpbkoAlBXsXj3X5mYAsEoVOFfXQYx9BxanWu4/e4k9u0KnVutVsCm9XZFJs69/tdAyO19ZHVcrj8gxPTaFbxGwV9Yy7W43LqYHY95BAljcWIm3IRvA9X4IoBXBW27YsxWXVzw8L0/x3bSex6KSXOoJb2ThEkCLN6A3TDyT2L48L1OL8KDnLr9N1SmxNaVS3UWnKllM4Rau0WO0GuELKoqF18XCEOc4MwoNDDkcce2HDn4u772Qa3L4CYxloWO/ylKRNwTAegqSEbSV66Wn17m6qMdmVhEAG847wSrLwhsBXthtGKOtgIiLy3N4LToV3JXpZ0YmtwUtIUIBIcsJ32SHx6T5VUuAixsq9YzU0qq8yeeaRMvLWCc8N/u3gUFMwcFbIfTRUVkRq7pWqHJpMkgp0SJwpsQWpcLDUuEp578jXRLjI9YujuFlUiNZZOJ7WOwYS2PdvsI1qc1i5PhK/oVaqocilzGzHS+yGLwPvPzfV3NRroirTQ7nzNxAvI1l5RcQNfLCk9uLeGRGR4365Du8RoNk0rNZfeYaVRciuhgZALrgoxbkygeD2qU85/xzXWimT7UeJXKNNnkP2IPFD47C5cKo5ACDBakrO87YVgVP3YpdNQp2KeRv0R7W4jKr7uIBSFb2It3KsrLSiok0ENCV6bsG/eVUEqjhD6+WOPWFob15nZp7ritC6aHAHZ19tvKlWUf/H7xO17W6kqolhp1nk2oVNlkruubiXbPBtylxO7W2dCZgq3S85Tmu0U6VWFUIYKl6YHenPKBTqWpZ1g5TTtayHMvKVzyaGZ18mmYKAHuRP6m1nDB0cRwXV3JsO7lVrM06KtYi7y38LE2LETzJeztRfnCpNHnTYS4luTKLHSfWmQF+z1eTULuqKrrnq5rahI52lavQsRWEdattJQTxxnmc6YNBvE+BAu20KwWmQDK9smotUG1w2FjuiON85YOq05l4QQwuP1Dr8hlM4IaG5REVDVK3m/t5FbZ9Zwlo9j09QEk5uKE2VedFkuwOmv6BY1H014SZbOWFU27De6pMeYwbXhk3SqfNyNt9tbGbYv/OXTDFSBczsRUU/PfJEv3QDNHfnR3qPUEVTWomhXx44a76iY7VlWI5msCtLBeHHEjSMGeM+Ru1AmjM8U9EuLI2I7aRF9J+4mwa5t4rR4K1WGPh3/sSp6MpzClWOwchpFSc"
set "P11=NSTEzlSPTK+SoQ48Rce3PvM+Ad9m1xsF4D3y11UFHgL1x+JW9kCfAWQZl7e+M7IlKPxfmrcV/EWZmHobR3ckE/FDT9E4sZSvKyyL+NdtFQn34vTqNwI49yIBhrtToWBwS/3G1N93fdHMiUR3OFS3rQcPTb+LdHWhNya8ObiZTlE967+Ch6hAcd1hOk6t/wJegvMdvYVnMkiBG20PBAcv1G3to9aRLuy7PliMhniv0DpN/yP9NUYaJ+LhrXird73JngrLE6BDwHmJvqam+rOFOfSE/88Jf9c6CAee7ouBAPsuA0IIkWg4tJFtzFgXbEtclBQscb0ocgVlnyImu/cbohh5tz3SI2/FaODQmEgGhHASc1rwmjnjEwYfbbE+W8EydI8GdqREoBjvgGxpsRe84ouLUCPQ9UqXr/J9KbAz5fqbrDUrsy+51gqGiaXTIVEszJVGctrAW5sIknqN1+CUkd4Tmb7eDR0qhFpszOvBU4W25mYu1d3scb0gzou+Rd4a8UDO20bMhn1u94zw25uFDxYX9jQeCfp3RPzHd/r3HP2+dfP5Jo8jbZ4vH7HfPmKhDr9x3EBiSdra8tuCm4VD6tFpXdcPnOhrMntAC9f8MU7BiPjCJuHwM4sKvX38hMg1bJPNxneutvoWfs0g+mpDXb2A1LDSpSKscRuVqpLM+rOTd/82ABbdPNk1FCrIHpO/DeTDwroNkQtFk3+ObMkJLT9Ku3PKPx7EnOTy4iJsjGzFZ/X8fWIF2N5izOibGQoTzfEWFt0hVI9FntJdf6W9nle3rY0egpqSLOYxvDueb9Mft8H/W3zOhdkZtDeDgbA1LvPaxrsDb/oEKCyidEKS4Vb3GdEY+LUa1hJqlfmE8j3ZoqP/GBNSY3AzNcG++RTWcJq5RxZwGw88DZ+NptEV1/DeyHVa8Yd27zzc+ZU4+C/CYfLKWlrcN5BumOjXUFGCdI9Bvaz5w7Rj4e2am6+LF4CgCzMkPIa/jrbG8npxCkLjct5cNE06aQt5rkvoAVvcrL8omgVXS9Sv5YurUx4uylwZBsopaKOPuA4hO0l4L04jOgo/stnXwLvu96Entx2EhGfHvwCb1IanCcY4XnoovZh0c5fpieRT8AabL6Aab3t27t33P4C38w3/F/6fAUhwrAAA"

:MENU
cls
echo ============================================================
echo    湖南大学 校园网自动保活   v1.10.0
echo ============================================================
if exist "%PS1%" (echo    状态: 已安装) else (echo    状态: 尚未安装)
echo ------------------------------------------------------------
echo    [1] 安装 / 首次配置 (输入校园网账号和密码)
echo    [2] 修改账号或密码
echo    [3] 卸载 (清除本机上的脚本、凭据和计划任务)
echo    [4] 查看日志 (重新认证记录)
echo    [5] 立即检测并重连一次
echo    [0] 退出
echo ============================================================
echo.
set "CH="
set /p "CH=请输入序号后回车: "
if "%CH%"=="1" goto INSTALL
if "%CH%"=="2" goto CHANGE
if "%CH%"=="3" goto UNINSTALL
if "%CH%"=="4" goto SHOWLOG
if "%CH%"=="5" goto RUNTEST
if "%CH%"=="0" goto BYE
goto MENU

rem ==================== 释放核心脚本 ====================
:ENSURE_PS1
if exist "%PS1%" goto :EOF

:EXTRACT_PS1
if not exist "%BASE%" mkdir "%BASE%" >nul 2>&1
set "B64F=%TEMP%\hnu-portal-payload.b64"
del "%B64F%" >nul 2>&1
>>"%B64F%" echo %P1%
>>"%B64F%" echo %P2%
>>"%B64F%" echo %P3%
>>"%B64F%" echo %P4%
>>"%B64F%" echo %P5%
>>"%B64F%" echo %P6%
>>"%B64F%" echo %P7%
>>"%B64F%" echo %P8%
>>"%B64F%" echo %P9%
>>"%B64F%" echo %P10%
>>"%B64F%" echo %P11%
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText('%B64F%');$b=[Convert]::FromBase64String($s);$ms=New-Object IO.MemoryStream(,$b);$gz=New-Object IO.Compression.GzipStream($ms,[IO.Compression.CompressionMode]::Decompress);$o=New-Object IO.MemoryStream;$gz.CopyTo($o);$gz.Dispose();[IO.File]::WriteAllBytes('%PS1%',$o.ToArray())"
del "%B64F%" >nul 2>&1
if exist "%PS1%" goto :EXTRACT_OK
echo.
echo   [X] 释放核心脚本失败
echo       常见原因：杀毒软件拦截、%TEMP% 不可写
echo       可手动核对：%%ProgramData%%\HNU-Portal\keepalive.ps1 是否存在
echo.
pause
goto :EOF
:EXTRACT_OK
echo   [OK] 核心脚本已就绪
goto :EOF

rem ==================== 1 / 2 输入账号密码 ====================
:INSTALL
call :EXTRACT_PS1
if not exist "%PS1%" (pause & goto MENU)
goto PROMPT_CRED

:CHANGE
call :ENSURE_PS1
if not exist "%PS1%" (pause & goto MENU)
echo.
set "OLD="
if exist "%BASE%\user.txt" set /p "OLD=<%BASE%\user.txt"
if defined OLD echo   当前账号: %OLD%
echo.

:PROMPT_CRED
set "U="
set /p "U=请输入校园网账号（直接回车取消）: "
if not defined U goto MENU
powershell -NoProfile -Command "[IO.File]::WriteAllText('%BASE%\user.txt','%U%',[Text.Encoding]::ASCII)"
echo   账号已保存: %U%
echo.
echo   请输入校园网密码（输入时不回显，输完回车）:
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=Read-Host -AsSecureString '  密码';$p=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($s);$t=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($p);[IO.File]::WriteAllText('%BASE%\pass.txt',$t,[Text.Encoding]::ASCII);[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p);Write-Host ('  [OK] 密码已保存，长度 ' + $t.Length + ' 个字符')"
echo.
call :CREATE_TASK
call :SET_ACL
call :RUN_ONCE
echo.
echo ============================================================
echo   安装完成。此后每 2 分钟自动检测一次，掉线会自动重连。
echo   本窗口可以关闭。
echo ============================================================
pause
goto MENU

rem ==================== 创建计划任务 ====================
:CREATE_TASK
powershell -NoProfile -ExecutionPolicy Bypass -Command "$a=New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File %PS1%';$t=New-ScheduledTaskTrigger -Once -At ((Get-Date).AddMinutes(1)) -RepetitionInterval (New-TimeSpan -Minutes 2);$b=New-ScheduledTaskTrigger -AtStartup;$b.Delay='PT45S';$s=New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 10) -MultipleInstances IgnoreNew;$r=New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest;Register-ScheduledTask -TaskName 'HNU Portal Keepalive' -Action $a -Trigger @($t,$b) -Settings $s -Principal $r -Force | Out-Null;if ($?) {Write-Host '  [OK] 计划任务已创建（SYSTEM 身份，每 2 分钟 + 开机 45 秒）'} else {Write-Host '  [X] 计划任务创建失败'}"
goto :EOF

:SET_ACL
icacls "%BASE%" /inheritance:r /grant:r "SYSTEM:(OI)(CI)F" "Administrators:(OI)(CI)F" >nul 2>&1
goto :EOF

rem ==================== 立即跑一次 ====================
:RUN_ONCE
echo.
echo   正在立即执行一次检测...
powershell -NoProfile -Command "Start-ScheduledTask -TaskName 'HNU Portal Keepalive';Start-Sleep -Seconds 10;$i=Get-ScheduledTaskInfo -TaskName 'HNU Portal Keepalive';Write-Host ('  退出码: ' + $i.LastTaskResult + '  (0 = 正常)')"
echo.
echo   当前网络状态:
curl.exe -4 -s -m 8 -o NUL -w "    generate_204 => %%{http_code}   [204=OK  302=NOT LOGGED IN]\n" http://connect.rom.miui.com/generate_204
goto :EOF

:RUNTEST
call :ENSURE_PS1
call :RUN_ONCE
if exist "%BASE%\keepalive.log" (
  echo.
  echo   最近的日志:
  powershell -NoProfile -Command "Get-Content '%BASE%\keepalive.log' -Tail 10 -ErrorAction SilentlyContinue"
)
echo.
pause
goto MENU

rem ==================== 4 查看日志 ====================
:SHOWLOG
if not exist "%BASE%\keepalive.log" (
  echo.
  echo   暂无日志。
  echo   没有日志是好事，说明从未发生过掉线重连。
  echo.
  pause
  goto MENU
)
start "" notepad "%BASE%\keepalive.log"
goto MENU

rem ==================== 3 卸载 ====================
:UNINSTALL
echo.
echo   将删除以下内容:
echo     - 计划任务 "HNU Portal Keepalive"
echo     - 目录 %BASE% （含凭据、脚本、日志）
echo.
set "YN="
set /p "YN=确认卸载请输入 Y 后回车（其他任意键取消）: "
if /i not "%YN%"=="Y" goto MENU
powershell -NoProfile -Command "Unregister-ScheduledTask -TaskName 'HNU Portal Keepalive' -Confirm:$false -ErrorAction SilentlyContinue"
if exist "%BASE%" rd /s /q "%BASE%"
echo.
if exist "%PS1%" (echo   [X] 删除失败，可能文件被占用) else (echo   [OK] 已卸载，本机不再自动保活)
echo.
pause
goto MENU

:BYE
popd
endlocal
exit /b 0
