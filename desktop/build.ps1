$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$cache='..\build\qr56'
$package='..\build\qr56.zip'
New-Item -ItemType Directory -Force ..\build | Out-Null
if (!(Test-Path $package)) {
    Invoke-WebRequest -UseBasicParsing -Uri https://api.nuget.org/v3-flatcontainer/qrcoder/1.6.0/qrcoder.1.6.0.nupkg -OutFile $package
}
if ((Get-FileHash $package).Hash -ne 'D84BFFE9DECF1FA2B8755610407959F998209029C3B6B95A1B282CEB9983A36F') {
    throw 'Unexpected QRCoder package hash'
}
Expand-Archive -LiteralPath $package -DestinationPath $cache -Force
$compiler="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$qr="$cache\lib\net40\QRCoder.dll"
$flags=@('/nologo','/platform:x64','/codepage:65001','/r:System.Web.Extensions.dll','/r:System.Security.dll',"/r:$qr","/resource:$qr,QRCoder.dll",'/resource:QRCoder-LICENSE.txt,LICENSE.txt','/resource:..\docs\atlas.png,Atlas.png','/resource:..\assets\Inter.ttf,Inter.ttf','/resource:..\assets\OFL.txt,OFL.txt','/resource:..\assets\LUCIDE-LICENSE.txt,Lucide.txt','/resource:..\assets\MORPHICONS-LICENSE.txt,Morphicons.txt','/resource:icons.json,icons.json','AtlasLink.cs','Desktop.cs','Remote.cs')
& $compiler /target:winexe /out:..\build\AtlasLink.exe /win32icon:Atlas.ico @flags
if ($LASTEXITCODE) {throw 'Compilation failed'}
& $compiler /target:exe /main:Checks /out:..\build\AtlasChecks.exe @flags Checks.cs
if ($LASTEXITCODE) {throw 'Test compilation failed'}
Set-Location ..
& .\build\AtlasChecks.exe
if ($LASTEXITCODE) {throw 'Tests failed'}
