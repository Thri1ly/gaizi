param([string]$Executable, [switch]$DrivingOnly)
$ErrorActionPreference = 'Stop'
if (!$Executable) {
    $release = Join-Path (Split-Path $PSScriptRoot -Parent) 'release'
    $files = @(Get-ChildItem -LiteralPath $release -File -Filter '*.exe')
    if ($files.Count -ne 1) { throw 'Provide the path of the release executable with -Executable.' }
    $Executable = $files[0].FullName
}
$product = (Resolve-Path -LiteralPath $Executable).Path
$testId = 'Mistpaw-check-' + [Guid]::NewGuid().ToString('N')
$tempParent = [IO.Path]::GetTempPath()
$work = Join-Path $tempParent $testId
New-Item -ItemType Directory -Path $work | Out-Null
$framework = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
if (!(Test-Path -LiteralPath $framework)) { $framework = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319' }
$wpf = Join-Path $framework WPF
$probe = Join-Path $work 'Integration.exe'
$compiler = Join-Path $framework 'csc.exe'
$source = Join-Path $PSScriptRoot 'Integration.cs'
try {
    & $compiler /nologo /codepage:65001 /target:exe "/out:$probe" "/r:$wpf\PresentationCore.dll" "/r:$wpf\PresentationFramework.dll" "/r:$wpf\WindowsBase.dll" "/r:$framework\System.Xaml.dll" /r:System.Drawing.dll /r:System.Windows.Forms.dll $source
    if ($LASTEXITCODE) { throw 'Test probe compilation failed.' }
    # All workers must verify the same executable, even while a developer rebuilds the release.
    $snapshot = Join-Path $work 'Product.exe'
    Copy-Item -LiteralPath $product -Destination $snapshot
    Write-Output ('Testing SHA256 ' + (Get-FileHash -LiteralPath $snapshot -Algorithm SHA256).Hash)
    $checks = @($snapshot, $work)
    if ($DrivingOnly) { $checks += '--driving' }
    Write-Output 'Running on an isolated Windows desktop.'
    & $probe @checks
    if ($LASTEXITCODE) { throw 'Integration checks failed.' }
}
catch {
    Write-Output "Diagnostics retained in $work"
    throw
}
$resolved = (Resolve-Path -LiteralPath $work).Path
if ([IO.Path]::GetFullPath((Join-Path $tempParent $testId)) -eq $resolved -and
    (Split-Path -Leaf $resolved) -eq $testId) {
    Remove-Item -LiteralPath $resolved -Recurse -Force
}
