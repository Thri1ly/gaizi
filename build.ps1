[CmdletBinding()]
param([string]$OutputDirectory = (Join-Path $PSScriptRoot 'release'))
$ErrorActionPreference = 'Stop'
$framework = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
if (!(Test-Path -LiteralPath $framework)) { $framework = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319' }
$compiler = Join-Path $framework 'csc.exe'
$null = New-Item -ItemType Directory -Force -Path $OutputDirectory
$out = (Resolve-Path -LiteralPath $OutputDirectory).Path
$manual = Join-Path $PSScriptRoot 'manual\使用手册.html'
$license = Join-Path $PSScriptRoot 'licenses\tween.js-LICENSE.txt'
$assets = Join-Path $PSScriptRoot 'assets'
$appFile = Join-Path $out '盖.exe'
$arguments = @('/nologo','/utf8output','/langversion:5','/codepage:65001','/target:winexe','/optimize+','/platform:anycpu',"/out:$appFile",
    "/win32icon:$assets\cat.ico","/win32manifest:$PSScriptRoot\src\app.manifest","/resource:$manual,Mistpaw.guide.html","/resource:$license,Mistpaw.tween.LICENSE",
    '/reference:System.dll','/reference:System.Core.dll','/reference:System.Drawing.dll','/reference:System.Windows.Forms.dll','/reference:System.Xaml.dll','/reference:System.Xml.dll')
foreach ($file in 'WindowsBase','PresentationCore','PresentationFramework') {
    $arguments += "/reference:$framework\WPF\$file.dll"
}
foreach ($file in Get-ChildItem -LiteralPath $assets -File | Sort-Object Name) {
    $arguments += "/resource:$($file.FullName),Mistpaw.$($file.Name)"
}
foreach ($file in Get-ChildItem -LiteralPath "$PSScriptRoot\src" -Filter '*.cs' | Sort-Object Name) {
    $arguments += $file.FullName
}
& $compiler @arguments
if ($LASTEXITCODE -ne 0) { throw "C# compilation failed ($LASTEXITCODE)." }
Copy-Item -LiteralPath $manual -Destination $out -Force
Copy-Item -LiteralPath $license -Destination $out -Force
Write-Output $appFile
