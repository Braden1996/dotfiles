# Offline tests. Shadow WinGet and keep all state under a disposable directory.
$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path (Split-Path $PSScriptRoot) 'windows/braden-dots.ps1'
$oldLocal = $env:LOCALAPPDATA
$oldRoaming = $env:APPDATA
$root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$env:LOCALAPPDATA = $root
$env:APPDATA = Join-Path $root 'roaming'
$seen = @{}
$events = [Collections.Generic.List[string]]::new()
function winget {
    $verb = $args[0]
    $package = $args[2]
    if ($args[1] -ne '--id' -or $args[3] -ne '--exact' -or $args[4] -ne '--source' -or $args[5] -ne 'winget') { throw 'Expected an exact WinGet ID.' }
    $global:LASTEXITCODE = 0
    if ($verb -eq 'list') {
        if (!$seen.ContainsKey($package)) { $global:LASTEXITCODE = -1978335212 }
        if ($seen.ContainsKey('fail')) { $global:LASTEXITCODE = 1 }
    } elseif ($verb -eq 'install' -and $args[6] -eq '--no-upgrade') {
        $events.Add($package)
        $seen[$package] = $true
    } else { throw 'Unexpected WinGet operation.' }
}
try {
    $work = @(& $scriptPath plan -Machine work)
    $gaming = @(& $scriptPath plan -Machine gaming)
    $personal = @(& $scriptPath plan -Machine personal)
    if ($work -contains 'Valve.Steam' -or $work -notcontains 'AgileBits.1Password' -or $gaming -contains 'Anysphere.Cursor') { throw 'Profile leak.' }
    if ($gaming -notcontains 'Valve.Steam' -or $personal.Count -le $work.Count) { throw 'Incomplete selection.' }
    & $scriptPath init -Machine gaming
    & $scriptPath apply
    & $scriptPath status
    if ($events.Count -ne $gaming.Count) { throw 'Repeated install or skipped app.' }
    & {
        # Shadow the read-only PowerShell home variable in this test scope.
        Set-Variable -Name HOME -Scope Local -Force -Value (Join-Path $root 'home')
        New-Item -ItemType Directory -Force -Path $HOME | Out-Null
        $custom = Join-Path $HOME 'AGENTS.md'
        Set-Content -LiteralPath $custom -Value 'Local instructions'
        & $scriptPath init -Machine work
        & $scriptPath apply
        if ((Get-Content -Raw $custom).Trim() -ne 'Local instructions') { throw 'Replaced local instructions.' }
        $source = Join-Path (Split-Path $PSScriptRoot) '.chezmoitemplates/agent-guidance.md.tmpl'
        if ((Get-FileHash (Join-Path $env:APPDATA 'Zed/AGENTS.md')).Hash -ne (Get-FileHash $source).Hash) { throw 'Zed path mismatch.' }
        foreach ($file in @('.codex/AGENTS.md', '.claude/CLAUDE.md', '.gemini/GEMINI.md')) {
            if ((Get-FileHash (Join-Path $HOME $file)).Hash -ne (Get-FileHash $source).Hash) { throw 'Guide mismatch.' }
        }
    }
    $installed = $events.Count
    $seen['fail'] = $true
    try { & $scriptPath apply; throw 'Expected a lookup failure.' }
    catch { if ($_ -notmatch 'WinGet lookup') { throw } }
    if ($events.Count -ne $installed) { throw 'Install after failed lookup.' }
    Write-Host 'Windows profile and repeat-run tests passed.'
} finally {
    $env:LOCALAPPDATA = $oldLocal
    $env:APPDATA = $oldRoaming
    if (Test-Path $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
