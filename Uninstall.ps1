[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'
$startup = [Environment]::GetFolderPath('Startup')
if (-not $startup) { throw 'The current user Startup folder is unavailable.' }
$linkPath = Join-Path $startup 'DreamSkin AutoStart Helper.lnk'
if (Test-Path -LiteralPath $linkPath) {
    $shell = New-Object -ComObject WScript.Shell
    if ($shell.CreateShortcut($linkPath).Description -cne 'DreamSkin AutoStart Helper - managed login launcher') {
        throw 'Shortcut ownership does not match. Nothing was removed.'
    }
    if ($PSCmdlet.ShouldProcess($linkPath, 'Disable helper at Windows sign-in')) {
        Remove-Item -LiteralPath $linkPath
    }
}
Write-Output 'Helper login shortcut disabled (or already absent). Themes and logs are retained.'
Write-Output 'An already running helper may finish its bounded attempt. Dream Skin itself is not uninstalled.'
