[CmdletBinding(SupportsShouldProcess)]
param([ValidateRange(0,300)][int]$DelaySeconds = 20)
$ErrorActionPreference = 'Stop'
$destination = Join-Path $env:LOCALAPPDATA 'DreamSkinAutoStart'
$scripts = Join-Path $env:LOCALAPPDATA 'CodexDreamSkin\engine\scripts'
foreach ($name in @('start-dream-skin.ps1','verify-dream-skin.ps1','tray-dream-skin.ps1')) {
    if (-not (Test-Path -LiteralPath (Join-Path $scripts $name) -PathType Leaf)) {
        throw "Install Dream Skin first. Missing: $name"
    }
}
$startup = [Environment]::GetFolderPath('Startup')
if (-not $startup) { throw 'The current user Startup folder is unavailable.' }
$linkPath = Join-Path $startup 'DreamSkin AutoStart Helper.lnk'
$description = 'DreamSkin AutoStart Helper - managed login launcher'
$shell = New-Object -ComObject WScript.Shell
if (Test-Path -LiteralPath $linkPath) {
    if ($shell.CreateShortcut($linkPath).Description -cne $description) {
        throw 'An unrelated shortcut already uses our name. Nothing was overwritten.'
    }
}
if ($PSCmdlet.ShouldProcess($destination, 'Install helper and current-user login shortcut')) {
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    foreach ($name in @('Start-DreamSkinAutoStart.ps1','Worker.ps1')) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot ('src\' + $name)) -Destination $destination -Force
    }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Uninstall.ps1') -Destination $destination -Force
    $link = $shell.CreateShortcut($linkPath)
    $link.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $link.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "' +
        (Join-Path $destination 'Start-DreamSkinAutoStart.ps1') + '" -DelaySeconds ' + $DelaySeconds
    $link.WorkingDirectory = $destination
    $link.WindowStyle = 7
    $link.Description = $description
    $link.Save()
    if (-not (Test-Path -LiteralPath $linkPath)) { throw 'Startup shortcut was not created.' }
    Write-Output "Installed. Next Windows sign-in: apply last active theme after $DelaySeconds seconds."
    Write-Output "Logs: $destination"
    Write-Output 'No application was restarted. Keep this repository or use the installed Uninstall.ps1 to disable.'
}
