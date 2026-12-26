# Builds src\LidLock.cs into dist\LidLock.exe using the .NET Framework 4.x C# compiler.
# No SDK required: csc.exe ships with Windows.
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path $csc)) { throw 'csc.exe (.NET Framework 4.x) not found' }

$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$out = Join-Path $dist 'LidLock.exe'

& $csc -nologo -target:winexe -optimize+ -out:"$out" `
    -r:System.Windows.Forms.dll -r:System.Drawing.dll `
    (Join-Path $root 'src\LidLock.cs')
if ($LASTEXITCODE -ne 0) { throw "build failed with exit code $LASTEXITCODE" }

Get-FileHash $out -Algorithm SHA256 | Format-List
