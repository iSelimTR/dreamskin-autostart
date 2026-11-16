# Windows PowerShell 5.1 compatible. Only invoke the locally installed upstream.
function Invoke-ThemeChild {
    param([string]$Script, [string[]]$ExtraArguments, [string]$LogRoot,
          [string]$Label, [int]$TimeoutSeconds = 180)
    if ($Script -match '["\r\n]') { throw 'Invalid script path.' }
    $stdout = Join-Path $LogRoot ($Label + '.stdout.log')
    $stderr = Join-Path $LogRoot ($Label + '.stderr.log')
    $shell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments = '-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "' + $Script + '"'
    foreach ($argument in $ExtraArguments) {
        # Arguments are constants provided by this project, never shell input.
        if ($argument -notmatch '^[-A-Za-z0-9]+$') { throw 'Invalid child argument.' }
        $arguments += ' ' + $argument
    }
    $child = Start-Process -FilePath $shell -ArgumentList $arguments -WindowStyle Hidden `
        -RedirectStandardOutput $stdout -RedirectStandardError $stderr -PassThru
    try {
        # Retain the native handle before the fast child can exit (PowerShell
        # 5.1 otherwise sometimes returns a null ExitCode after WaitForExit).
        $null = $child.Handle
        if (-not $child.WaitForExit($TimeoutSeconds * 1000)) {
            # End only the exact launcher we created. Never kill Codex or another
            # injector. Do not retry an indeterminate, partially applied operation.
            $child.Kill()
            $child.WaitForExit()
            return @{ ExitCode = -1; Timeout = $true; Output = '' }
        }
        $child.WaitForExit()
        return @{ ExitCode = $child.ExitCode; Timeout = $false;
                  Output = (Get-Content -LiteralPath $stdout -Raw -ErrorAction SilentlyContinue) }
    } finally { $child.Dispose() }
}

function Test-RenderedTheme {
    param([string]$Output)
    try {
        $payload = $Output | ConvertFrom-Json -ErrorAction Stop
        foreach ($target in @($payload.targets)) {
            if ($target.result.pass -eq $true -and
                $target.result.installed -eq $true -and
                $target.result.stylePresent -eq $true) { return $true }
        }
    } catch { }
    return $false
}

function Invoke-AutoTheme {
    param([string]$DreamSkinRoot, [string]$LogRoot, [int]$DelaySeconds = 20,
          [int]$Attempts = 3, [int]$RetrySeconds = 20, [switch]$CheckOnly, [switch]$NoTray)
    $scripts = Join-Path $DreamSkinRoot 'engine\scripts'
    $start = Join-Path $scripts 'start-dream-skin.ps1'
    $verify = Join-Path $scripts 'verify-dream-skin.ps1'
    $tray = Join-Path $scripts 'tray-dream-skin.ps1'
    $paused = Join-Path $DreamSkinRoot 'paused'
    if ($CheckOnly) {
        return @{ Status = 'Checked'; StartScriptFound = (Test-Path -LiteralPath $start);
                  VerifyScriptFound = (Test-Path -LiteralPath $verify);
                  TrayScriptFound = (Test-Path -LiteralPath $tray);
                  Paused = (Test-Path -LiteralPath $paused); DreamSkinRoot = $DreamSkinRoot }
    }
    New-Item -ItemType Directory -Path $LogRoot -Force | Out-Null
    $log = Join-Path $LogRoot 'autostart.log'
    if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).Length -gt 1048576) {
        Copy-Item -LiteralPath $log -Destination ($log + '.previous') -Force
        Set-Content -LiteralPath $log -Value '' -Encoding UTF8
    }
    function Write-AutoLog([string]$Message) {
        Add-Content -LiteralPath $log -Value ((Get-Date -Format o) + ' ' + $Message) -Encoding UTF8
    }
    Write-AutoLog 'Beginning logon theme application.'
    foreach ($dependency in @($start,$verify,$tray)) {
        if (-not (Test-Path -LiteralPath $dependency -PathType Leaf)) {
            Write-AutoLog "Missing upstream script: $dependency"
            return @{ Status = 'MissingDependency' }
        }
    }
    if ($DelaySeconds -gt 0) { Start-Sleep -Seconds $DelaySeconds }
    if (Test-Path -LiteralPath $paused) {
        Write-AutoLog 'Paused by user; no tray or theme was started.'
        return @{ Status = 'Paused' }
    }
    if (-not $NoTray) {
        if ($tray -match '["\r\n]') { throw 'Invalid tray path.' }
        $shell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        Start-Process -FilePath $shell -WindowStyle Hidden -ArgumentList (
            '-NoProfile -STA -ExecutionPolicy RemoteSigned -File "' + $tray + '"') | Out-Null
        # Upstream owns the tray mutex; an existing tray is reused.
    }
    for ($attempt = 1; $attempt -le $Attempts; $attempt++) {
        if (Test-Path -LiteralPath $paused) {
            Write-AutoLog 'User paused; stopping retries.'
            return @{ Status = 'Paused' }
        }
        Write-AutoLog "Apply attempt $attempt/$Attempts."
        $run = Invoke-ThemeChild -Script $start -ExtraArguments @(
            '-RequireUnpaused','-OperationLockTimeoutMilliseconds','15000') `
            -LogRoot $LogRoot -Label 'apply'
        if ($run.Timeout) {
            Write-AutoLog 'Apply timed out; no automatic retry of an uncertain operation.'
            return @{ Status = 'Timeout' }
        }
        if (Test-Path -LiteralPath $paused) { return @{ Status = 'Paused' } }
        if ($run.ExitCode -eq 0) {
            $checked = Invoke-ThemeChild -Script $verify -ExtraArguments @() `
                -LogRoot $LogRoot -Label 'verify' -TimeoutSeconds 60
            if ($checked.Timeout) {
                Write-AutoLog 'Verification timed out; inspect upstream state before retrying.'
                return @{ Status = 'Timeout' }
            }
            if ($checked.ExitCode -eq 0 -and (Test-RenderedTheme -Output $checked.Output)) {
                Write-AutoLog 'Rendered theme verified successfully.'
                return @{ Status = 'Applied'; Attempt = $attempt }
            }
            Write-AutoLog 'Renderer verification failed; see verify stdout/stderr logs.'
        } else { Write-AutoLog "Apply exited $($run.ExitCode); see apply stdout/stderr logs." }
        if ($attempt -lt $Attempts -and $RetrySeconds -gt 0) { Start-Sleep -Seconds $RetrySeconds }
    }
    Write-AutoLog 'Stopped after bounded retries. Existing Codex was never forcibly restarted.'
    return @{ Status = 'Failed'; Attempts = $Attempts }
}
