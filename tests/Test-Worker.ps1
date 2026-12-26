$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\Worker.ps1')
$fixture = Join-Path $root ('.test-output\' + [guid]::NewGuid().ToString('N'))
$scripts = Join-Path $fixture 'upstream\engine\scripts'
$logs = Join-Path $fixture 'logs'
New-Item -ItemType Directory -Path $scripts,$logs -Force | Out-Null
$skin = Join-Path $fixture 'upstream'
function Assert($Condition, $Message) { if (-not $Condition) { throw $Message }; Write-Output "PASS: $Message" }
foreach ($file in Get-ChildItem -LiteralPath $root -Filter '*.ps1' -Recurse) {
    if ($file.FullName -like '*\.test-output\*') { continue }
    $tokens = $null; $errors = $null
    [void][Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
    Assert ($errors.Count -eq 0) "Parses: $($file.Name)"
}
Set-Content -LiteralPath (Join-Path $scripts 'tray-dream-skin.ps1') -Value 'throw "Tray must not be launched by tests"' -Encoding UTF8
$mockStart = @'
param([switch]$RequireUnpaused,[int]$OperationLockTimeoutMilliseconds)
if (-not $RequireUnpaused -or $OperationLockTimeoutMilliseconds -ne 15000) { exit 9 }
$counter = Join-Path $PSScriptRoot 'count.txt'
$count = 0
if (Test-Path $counter) { $count = [int](Get-Content $counter) }
$count++
Set-Content $counter $count
if ((Test-Path (Join-Path $PSScriptRoot 'fail-once')) -and $count -eq 1) { exit 7 }
exit 0
'@
Set-Content -LiteralPath (Join-Path $scripts 'start-dream-skin.ps1') -Value $mockStart -Encoding UTF8
Set-Content -LiteralPath (Join-Path $scripts 'verify-dream-skin.ps1') -Encoding UTF8 -Value @'
Write-Output '{"targets":[{"result":{"pass":true,"installed":true,"stylePresent":true}}]}'
'@
$checked = Invoke-AutoTheme -DreamSkinRoot $skin -LogRoot $logs -CheckOnly
Assert ($checked.Status -eq 'Checked' -and $checked.StartScriptFound) 'CheckOnly finds dependencies without invoking them'
$paused = Join-Path $skin 'paused'
Set-Content $paused ''
$result = Invoke-AutoTheme -DreamSkinRoot $skin -LogRoot $logs -DelaySeconds 0 -NoTray
Assert ($result.Status -eq 'Paused' -and -not (Test-Path (Join-Path $scripts 'count.txt'))) 'Pause prevents application'
Remove-Item -LiteralPath $paused
Set-Content (Join-Path $scripts 'fail-once') ''
$result = Invoke-AutoTheme -DreamSkinRoot $skin -LogRoot $logs -DelaySeconds 0 -NoTray
Assert ($result.Status -eq 'Failed' -and [int](Get-Content (Join-Path $scripts 'count.txt')) -eq 1) 'Failed application runs exactly once without retrying'
$result = Invoke-AutoTheme -DreamSkinRoot $skin -LogRoot $logs -DelaySeconds 0 -NoTray
Assert ($result.Status -eq 'Applied' -and $result.Attempt -eq 1) 'Successful application verifies real child output'
Set-Content -LiteralPath (Join-Path $scripts 'verify-dream-skin.ps1') -Value 'Write-Output "not JSON"; exit 0' -Encoding UTF8
$countBefore = [int](Get-Content (Join-Path $scripts 'count.txt'))
$result = Invoke-AutoTheme -DreamSkinRoot $skin -LogRoot $logs -DelaySeconds 0 -NoTray
Assert ($result.Status -eq 'Failed') 'Exit zero alone never claims a rendered theme'
Assert ([int](Get-Content (Join-Path $scripts 'count.txt')) -eq ($countBefore + 1)) 'Failed verification never relaunches the application'
Assert (-not (Test-RenderedTheme '{"targets":[{"result":{"pass":true}}]}')) 'Incomplete renderer evidence is rejected'
Assert (-not (Test-RenderedTheme '{"targets":[{"result":{"pass":false,"installed":true,"stylePresent":true}}]}')) 'Failed verification is rejected'
$result = Invoke-AutoTheme -DreamSkinRoot (Join-Path $fixture 'missing') -LogRoot $logs -DelaySeconds 0 -NoTray
Assert ($result.Status -eq 'MissingDependency') 'Missing installation fails clearly'
Set-Content -LiteralPath (Join-Path $scripts 'timeout.ps1') -Value 'Start-Sleep -Seconds 10' -Encoding UTF8
$result = Invoke-ThemeChild -Script (Join-Path $scripts 'timeout.ps1') -ExtraArguments @() -LogRoot $logs -Label timeout -TimeoutSeconds 1
Assert $result.Timeout 'Child timeout is bounded'
Write-Output 'All tests passed. Fixtures contain no real user configuration.'
