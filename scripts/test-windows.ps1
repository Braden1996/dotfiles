# Offline tests. Shadow WinGet and keep all state under a disposable directory.
$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path (Split-Path $PSScriptRoot) 'windows/braden-dots.ps1'
$oldLocal = $env:LOCALAPPDATA
$oldRoaming = $env:APPDATA
$root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$oldPrograms = ${env:ProgramFiles(x86)}
${env:ProgramFiles(x86)} = Join-Path $root 'Program Files (x86)'
$battlePath = Join-Path ${env:ProgramFiles(x86)} 'Battle.net'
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
        if ($package -eq 'Blizzard.BattleNet') {
            $expected = Join-Path ${env:ProgramFiles(x86)} 'Battle.net'
            if ($args[7] -ne '--location' -or $args[8] -ne $expected) { throw 'Wrong Battle.net location.' }
            New-Item -ItemType Directory -Force -Path $expected | Out-Null
            New-Item -ItemType File -Path (Join-Path $expected 'Battle.net Launcher.exe') | Out-Null
            return
        }
        if ($args.Count -ne 7) { throw 'Unexpected installer arguments.' }
        if (!$seen.ContainsKey('cancel')) { $seen[$package] = $true }
    } else { throw 'Unexpected WinGet operation.' }
}
try {
    $work = @(& $scriptPath plan -Machine work)
    $gaming = @(& $scriptPath plan -Machine gaming)
    $personal = @(& $scriptPath plan -Machine personal)
    foreach ($app in 'Valve.Steam','Blizzard.BattleNet','Overwolf.CurseForge') {
        if ($work -contains $app -or $personal -cnotcontains $app -or $gaming -cnotcontains $app) { throw "Wrong profile for $app" }
    }
    if ($work -notcontains 'AgileBits.1Password' -or $gaming -contains 'Anysphere.Cursor') { throw 'Profile leak.' }
    if ($events.Count) { throw 'Plan changed installed apps.' }
    & $scriptPath init -Machine gaming
    & $scriptPath apply
    & $scriptPath status
    if ($events.Count -ne $gaming.Count) { throw 'Repeated install or skipped app.' }
    $seen.Remove('Overwolf.CurseForge')
    $seen['cancel'] = $true
    try { & $scriptPath apply; throw 'Accepted an incomplete install.' }
    catch { if ($_ -notmatch 'Check these packages.*Overwolf.CurseForge') { throw } }
    $seen.Remove('cancel')
    & $scriptPath apply
    & {
        # Shadow the read-only PowerShell home variable in this test scope.
        Set-Variable -Name HOME -Scope Local -Force -Value (Join-Path $root 'home')
        New-Item -ItemType Directory -Force -Path $HOME | Out-Null
        $custom = Join-Path $HOME 'AGENTS.md'
        Set-Content -LiteralPath $custom -Value 'Local instructions'
        & $scriptPath init -Machine personal
        & $scriptPath apply
        & $scriptPath status
        if ($events.Count -ne $personal.Count + 2) { throw 'Unexpected personal install count.' }
        foreach ($app in 'Valve.Steam','Overwolf.CurseForge') { $seen.Remove($app) }
        Remove-Item -LiteralPath (Join-Path $battlePath 'Battle.net Launcher.exe')
        $beforeWork = $events.Count
        & $scriptPath init -Machine work
        & $scriptPath apply
        if ($events.Count -ne $beforeWork) { throw 'Work installed a personal app.' }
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
    ${env:ProgramFiles(x86)} = $oldPrograms
    $env:LOCALAPPDATA = $oldLocal
    $env:APPDATA = $oldRoaming
    if (Test-Path $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
