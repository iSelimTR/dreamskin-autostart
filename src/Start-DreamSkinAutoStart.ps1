[CmdletBinding()]
param(
    [string]$DreamSkinRoot = (Join-Path $env:LOCALAPPDATA 'CodexDreamSkin'),
    [string]$LogRoot = (Join-Path $env:LOCALAPPDATA 'DreamSkinAutoStart'),
    [ValidateRange(0,300)][int]$DelaySeconds = 20,
    [ValidateRange(1,6)][int]$Attempts = 3,
    [ValidateRange(0,120)][int]$RetrySeconds = 20,
    [switch]$CheckOnly,
    [switch]$NoTray
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Worker.ps1')
$mutex = New-Object Threading.Mutex($false, 'Local\DreamSkinAutoStart.Worker')
$owned = $false
try {
    try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
    if (-not $owned) { exit 0 }
    $result = Invoke-AutoTheme -DreamSkinRoot $DreamSkinRoot -LogRoot $LogRoot `
        -DelaySeconds $DelaySeconds -Attempts $Attempts -RetrySeconds $RetrySeconds `
        -CheckOnly:$CheckOnly -NoTray:$NoTray
    Write-Output ($result | ConvertTo-Json -Compress)
    if ($result.Status -in @('Failed','Timeout','MissingDependency')) { exit 1 }
    exit 0
} catch {
    Write-Error $_
    exit 1
} finally {
    if ($owned) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
