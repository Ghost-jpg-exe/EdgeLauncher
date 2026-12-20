param([string]$FrameworkInstaller = '')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$output = Join-Path $root 'outputs'
$launcher = Join-Path $root 'work\Launcher.cs'
$installer = Join-Path $root 'work\Installer.cs'
$manifest = Join-Path $root 'work\installer.manifest'
$hash = '304659962D5F69CE9E649F28282FCC24F8098DDB032CB6FB3D1FB1FB0B58A85B'
if (!$FrameworkInstaller) {
    $dependencies = Join-Path $root 'work\dependencies'
    New-Item -ItemType Directory -Path $dependencies -Force | Out-Null
    $FrameworkInstaller = Join-Path $dependencies 'ndp48-web.exe'
    if (!(Test-Path -LiteralPath $FrameworkInstaller)) {
        Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/?LinkId=2085154' -OutFile $FrameworkInstaller
    }
}
$FrameworkInstaller = (Resolve-Path -LiteralPath $FrameworkInstaller).Path
$signature = Get-AuthenticodeSignature -LiteralPath $FrameworkInstaller
if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'Microsoft Corporation' -or (Get-FileHash -LiteralPath $FrameworkInstaller).Hash -ne $hash) {
    throw 'Microsoft .NET Framework installer signature or SHA-256 does not match the verified package.'
}
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (!(Test-Path -LiteralPath $compiler)) { $compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$launcherExe = Join-Path $output 'EdgeLauncher.exe'
$launcherScript = Join-Path $output 'EdgeLauncher.ps1'
$setupExe = Join-Path $output 'EdgeLauncherSetup.exe'
$icon = Join-Path $root 'assets\EdgeLauncher.ico'
& $compiler /nologo /target:winexe /codepage:65001 /reference:System.Windows.Forms.dll "/win32icon:$icon" "/out:$launcherExe" $launcher
if ($LASTEXITCODE -ne 0) { throw 'Launcher compilation failed.' }
& $compiler /nologo /target:winexe /codepage:65001 /reference:System.Windows.Forms.dll /reference:System.Management.dll /reference:Microsoft.CSharp.dll "/win32icon:$icon" "/win32manifest:$manifest" "/resource:$launcherExe,EdgeLauncher.exe" "/resource:$launcherScript,EdgeLauncher.ps1" "/resource:$FrameworkInstaller,DotNet48.exe" "/out:$setupExe" $installer
if ($LASTEXITCODE -ne 0) { throw 'Installer compilation failed.' }
if ((Get-Item -LiteralPath $launcherExe).VersionInfo.ProductVersion -ne (Get-Item -LiteralPath $setupExe).VersionInfo.ProductVersion) { throw 'Launcher and installer versions do not match.' }
$embeddedVersion = [regex]::Match([IO.File]::ReadAllText($launcherScript), '(?m)^\$appVersion = \[version\]''([^'']+)''').Groups[1].Value
if ($embeddedVersion -ne (Get-Item -LiteralPath $launcherExe).VersionInfo.ProductVersion) { throw 'Launcher script version does not match the build.' }
Compress-Archive -LiteralPath $launcherExe,$launcherScript -DestinationPath (Join-Path $output 'EdgeLauncher.zip') -Force