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
$flow = Join-Path $root 'Zed/extensions/installed/flow-icons'
$zedSettings = Join-Path $env:APPDATA 'Zed/settings.json'
$downloads = [Collections.Generic.List[string]]::new()
$reads = [Collections.Generic.List[string]]::new()
$pin = Get-Content -Raw (Join-Path (Split-Path $PSScriptRoot) '.chezmoidata.toml')
if ($pin -notmatch 'archiveSha256 = "([a-f0-9]{64})"') { throw 'Missing test pin.' }
$hash = $Matches[1]
function Invoke-WebRequest([switch]$UseBasicParsing, $Uri, $OutFile) {
    if ($Uri -notmatch '^https://codeload.github.com/BenjaminHalko/flow-icons-zed/tar.gz/[0-9a-f]{40}$') { throw 'Unexpected archive.' }
    $downloads.Add($Uri)
    Set-Content -LiteralPath $OutFile -Value 'fixture'
}
function Get-FileHash($Path, $LiteralPath, $Algorithm) {
    if (!$LiteralPath) { $LiteralPath = $Path }
    if ($LiteralPath -like '*flow.tar.gz') {
        if ($seen.ContainsKey('badHash')) { return @{Hash='bad'} }
        return @{Hash=$hash}
    }
    Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $LiteralPath
}
function tar {
    $dir = $args[-1]
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'icon_themes') | Out-Null
    Set-Content -Encoding Ascii -LiteralPath (Join-Path $dir 'icon_themes/flow-icons.json') -Value 'public'
    Set-Content -Encoding Ascii -LiteralPath (Join-Path $dir 'update-icons.cjs') -Value @'
if (process.argv[2] !== "fixture-flow-secret") process.exit(1);
require("fs").writeFileSync("icon_themes/flow-icons.json", "premium");
'@
    $global:LASTEXITCODE = 0
}
function mise {
    if ($args[0] -eq 'where') { Split-Path (Get-Command node -CommandType Application | Select-Object -First 1).Source }
    $global:LASTEXITCODE = 0
}
$github = Join-Path (Split-Path $PSScriptRoot) 'windows/github.ps1'
$ghCalls = [Collections.Generic.List[string]]::new()
function gh {
    if ($env:OP_SERVICE_ACCOUNT_TOKEN -or $env:GH_HOST -ne 'github.com' -or $env:GH_TOKEN -ne 'fixture-api') {
        throw 'Wrong authentication context.'
    }
    $ghCalls.Add(($args -join '|'))
    $global:LASTEXITCODE = 0
    if ($args[0] -eq 'api') {
        if ($seen.ContainsKey('wrongLogin')) { return 'wrong-login' }
        return 'developer'
    }
}
function op {
    if ($args[2] -like 'GitHub Machine PAT*') {
        if (($args -join '|') -cne 'item|get|GitHub Machine PAT (CI-PC)|--vault|Test<>Vault|--format|json|--reveal' -or
            $env:OP_SERVICE_ACCOUNT_TOKEN -ne 'fixture-service' -or $env:OP_CACHE -ne 'false') {
            throw 'Wrong work account, machine or vault.'
        }
        $global:LASTEXITCODE = 0
        if ($seen.ContainsKey('revoked')) { $global:LASTEXITCODE = 1; return }
        return '{"fields":[{"label":"username","value":"developer"},{"label":"credential","value":"fixture-api"}]}'
    }
    if (($args -join '|') -cne 'item|get|Flow Icons License|--vault|Test<>Vault|--fields|label=license key|--reveal') {
        throw 'Wrong vault or field selection.'
    }
    $reads.Add('read')
    $global:LASTEXITCODE = 0
    'fixture-flow-secret'
}
function Read-Host($Prompt) {
    if ($Prompt -like '1Password vault*') { return '' }
    if ($seen.ContainsKey('consent')) { return 'y' }
    return 'n'
}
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
function Get-Process($Name) {
    if ($Name -ne 'chrome') { throw 'Unexpected process lookup.' }
    if ($seen.ContainsKey('chromeOpen')) { return @{Name='chrome'} }
}
$chromeState = Join-Path $root 'Google/Chrome/User Data/Local State'
function Set-ChromeState($Text) {
    New-Item -ItemType Directory -Force -Path (Split-Path $chromeState) | Out-Null
    [IO.File]::WriteAllText($chromeState, $Text)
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
    if ($downloads.Count -or (Test-Path $flow)) { throw 'Gaming installed editor assets.' }
    if (Test-Path -LiteralPath $chromeState) { throw 'Created Chrome settings before Chrome.' }
    $fresh = '{"browser":{"id":12345678901234567890},"os":"x"}'
    Set-ChromeState $fresh
    $seen['chromeOpen'] = $true
    & $scriptPath apply
    if ([IO.File]::ReadAllText($chromeState) -cne $fresh) { throw 'Edited Chrome settings while Chrome was open.' }
    $seen.Remove('chromeOpen')
    & $scriptPath status
    if ([IO.File]::ReadAllText($chromeState) -cne $fresh) { throw 'Status edited Chrome settings.' }
    & $scriptPath apply
    $seeded = [IO.File]::ReadAllText($chromeState)
    $dns = ($seeded | ConvertFrom-Json).dns_over_https
    if ($dns.mode -cne 'secure' -or $dns.templates -cne 'https://chrome.cloudflare-dns.com/dns-query') { throw 'Missing secure DNS.' }
    if (!$seeded.EndsWith($fresh.Substring(1))) { throw 'Changed other Chrome settings.' }
    & $scriptPath apply
    if ([IO.File]::ReadAllText($chromeState) -cne $seeded) { throw 'Repeated the secure DNS edit.' }
    $chosen = '{"dns_over_https":{"mode":"off","templates":""}}'
    Set-ChromeState $chosen
    & $scriptPath apply
    if ([IO.File]::ReadAllText($chromeState) -cne $chosen) { throw 'Replaced a secure DNS choice.' }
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
        $icons = Join-Path $flow 'icon_themes/flow-icons.json'
        if ($downloads.Count -ne 1 -or !(Test-Path $icons)) { throw 'Missing or repeated setup.' }
        if ((Get-Content -Raw $zedSettings | ConvertFrom-Json).icon_theme.dark -ne 'Flow Dim') { throw 'Missing Flow Dim.' }
        Set-Content -Encoding Ascii -LiteralPath $zedSettings -Value "{ // local preferences
            ""tab_size"": 6,
        }"
        & $scriptPath apply -Vault 'Test<>Vault'
        if ($reads.Count) { throw 'Read licence without consent.' }
        $localSettings = Get-Content -Raw $zedSettings
        if ($localSettings -notmatch 'local preferences' -or $localSettings -notmatch 'Flow Dim' -or $localSettings -notmatch 'tab_size') { throw 'JSONC preference lost.' }
        $seen['consent'] = $true
        $seen['badHash'] = $true
        try { & $scriptPath apply -Vault 'Test<>Vault'; throw 'Unverified archive accepted.' }
        catch { if ($_ -notmatch 'checksum mismatch') { throw } }
        if ($reads.Count -or (Get-Content -Raw $icons).Trim() -ne 'public') { throw 'Bad archive affected previous install.' }
        $seen.Remove('badHash')
        & $scriptPath apply -Vault 'Test<>Vault'
        & $scriptPath apply
        if ($reads.Count -ne 1 -or (Get-Content -Raw $icons).Trim() -ne 'premium') { throw 'Premium setup failed or repeated.' }
        $seen.Remove('consent')
        if ($events.Count -ne $personal.Count + 2) { throw 'Unexpected personal install count.' }
        foreach ($app in 'Valve.Steam','Overwolf.CurseForge') { $seen.Remove($app) }
        Remove-Item -LiteralPath (Join-Path $battlePath 'Battle.net Launcher.exe')
        $beforeWork = $events.Count
        Set-ChromeState $fresh
        & $scriptPath init -Machine work
        & $scriptPath apply
        if ([IO.File]::ReadAllText($chromeState) -cne $fresh) { throw 'Work changed Chrome DNS.' }
        $oldComputer = $env:COMPUTERNAME
        $oldService = $env:OP_SERVICE_ACCOUNT_TOKEN
        $oldToken = $env:GH_TOKEN
        try {
            $env:COMPUTERNAME = 'CI-PC'
            $env:OP_SERVICE_ACCOUNT_TOKEN = 'fixture-service'
            $env:GH_TOKEN = 'fixture-ambient'
            & $scriptPath apply -Vault 'Test<>Vault' -GitHubUser developer
            & $github -GitHubArgs @('run','list')
            $seen['wrongLogin'] = $true
            try { & $github -GitHubArgs @('run','list'); throw 'Accepted incorrect account.' }
            catch { if ($_ -notmatch 'could not verify') { throw } }
            $seen.Remove('wrongLogin')
            $seen['revoked'] = $true
            try { & $github -GitHubArgs @('run','list'); throw 'Accepted missing credential.' }
            catch { if ($_ -notmatch 'Cannot read') { throw } }
            $seen.Remove('revoked')
            $config = Join-Path $root 'braden-dots/github-work.json'
            if ((Get-Content -Raw $config) -match 'fixture-' -or $env:GH_TOKEN -ne 'fixture-ambient' -or
                $env:OP_SERVICE_ACCOUNT_TOKEN -ne 'fixture-service') { throw 'Leaked a credential or changed the environment.' }
            if (($ghCalls -join ',') -ne 'api|user|--jq|.login,api|user|--jq|.login,run|list,api|user|--jq|.login') {
                throw 'Unexpected GitHub calls.'
            }
        } finally {
            $env:COMPUTERNAME = $oldComputer
            $env:OP_SERVICE_ACCOUNT_TOKEN = $oldService
            $env:GH_TOKEN = $oldToken
        }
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
    # Verify recovery and leave the runner with a real successful lookup.
    # GitHub Actions propagates LASTEXITCODE, including the fake failure above.
    $seen.Remove('fail')
    & $scriptPath status
    if ($LASTEXITCODE -ne 0) { throw 'Lookup did not recover.' }
    if ($events.Count -ne $installed) { throw 'Install after failed lookup.' }
    Write-Host 'Windows profile and repeat-run tests passed.'
} finally {
    ${env:ProgramFiles(x86)} = $oldPrograms
    $env:LOCALAPPDATA = $oldLocal
    $env:APPDATA = $oldRoaming
    if (Test-Path $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
