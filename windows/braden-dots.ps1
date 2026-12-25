#Requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('plan','init','apply','status','doctor','sync')]
    [string]$Action = 'plan',
    [Alias('Profile')][ValidateSet('personal','work','gaming')]
    [string]$Machine,
    [string]$Vault,
    [string]$GitHubUser
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$repo = Split-Path -Parent $PSScriptRoot
$settings = Join-Path $env:LOCALAPPDATA 'braden-dots'
$selection = Join-Path $settings 'profile.txt'
if ($Machine -and $Action -notin 'plan','init' -and (Test-Path -LiteralPath $selection) -and
    $Machine -ne (Get-Content -Raw -LiteralPath $selection).Trim()) {
    throw 'Use plan and then init to change the saved profile.'
}
if (!$Machine -and (Test-Path -LiteralPath $selection)) {
    $Machine = (Get-Content -Raw -LiteralPath $selection).Trim()
}
if (!$Machine) {
    if ($Action -ne 'plan') { throw 'Choose a profile first. Run init -Machine gaming, personal or work.' }
    $Machine = 'gaming'
}
if ($Machine -notin 'personal','work','gaming') { throw 'Invalid saved profile.' }

if ($GitHubUser -and ($Machine -eq 'gaming' -or $Action -notin 'init','apply' -or !$Vault)) {
    throw 'Configure GitHub with init or apply, a development profile and -Vault.'
}

if ($Action -eq 'sync') {
    $dirty = git -C $repo status --porcelain
    if ($LASTEXITCODE -ne 0 -or $dirty) { throw 'Review local Git changes before syncing.' }
    git -C $repo pull --ff-only
    if ($LASTEXITCODE -ne 0) { throw 'Sync stopped. Resolve the Git error first.' }
    & (Join-Path $PSScriptRoot 'braden-dots.ps1') apply -Machine $Machine -Vault $Vault
    return
}

$catalog = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'packages.json') | ConvertFrom-Json
$ids = @(foreach ($group in $catalog.profiles.$Machine) { $catalog.$group })
if (!$ids.Count -or ($ids | Group-Object | Where-Object Count -gt 1)) { throw 'Empty or duplicate package selection.' }
foreach ($id in $ids) {
    if ($id -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]+$') { throw "Invalid package ID $id" }
}
if ($Action -eq 'plan') { $ids; return }

if (!(Get-Command winget -ErrorAction SilentlyContinue)) { throw 'Install or update App Installer from Microsoft Store, then reopen PowerShell.' }
$apply = $Action -in 'apply','init'
# Battle.net requires an explicit installation path. Some WinGet versions
# register the launcher separately from the setup package.
$battlePath = $null
if ($ids -contains 'Blizzard.BattleNet') {
    $programs = ${env:ProgramFiles(x86)}
    if (!$programs) { $programs = $env:ProgramFiles }
    $battlePath = Join-Path $programs 'Battle.net'
}
function Test-PackageInstalled([string]$PackageId) {
    winget list --id $PackageId --exact --source winget | Out-Null
    $code = $LASTEXITCODE
    if ($code -eq 0) { return $true }
    # Only APPINSTALLER_CLI_ERROR_NO_APPLICATIONS_FOUND means missing.
    if ($code -ne -1978335212) { throw "WinGet lookup for $PackageId failed ($code). Check winget source list." }
    if ($PackageId -eq 'Blizzard.BattleNet') {
        return Test-Path -LiteralPath (Join-Path $battlePath 'Battle.net Launcher.exe') -PathType Leaf
    }
    return $false
}
$failed = @()
foreach ($id in $ids) {
    if (Test-PackageInstalled $id) { Write-Host "[ok] $id"; continue }
    if (!$apply) {
        Write-Host "[missing] $id"
        $failed += $id
        continue
    }
    Write-Host "[install] $id"
    $installArgs = @('--id', $id, '--exact', '--source', 'winget', '--no-upgrade')
    if ($id -eq 'Blizzard.BattleNet') { $installArgs += @('--location', $battlePath) }
    winget install @installArgs
    if ($LASTEXITCODE -ne 0) { $failed += $id; continue }
    if (!(Test-PackageInstalled $id)) {
        Write-Warning "WinGet did not find $id after installation. Finish any open installer and retry."
        $failed += $id
    }
}
if ($failed.Count) { throw "Check these packages and rerun the command: $($failed -join ', ')" }
if ($Action -eq 'init') {
    New-Item -ItemType Directory -Force -Path $settings | Out-Null
    Set-Content -Encoding Ascii -LiteralPath $selection -Value $Machine
}
# Reuse the plain Markdown that chezmoi renders on Macs. Only update copies
# that still match the last version installed by this script.
if ($Machine -ne 'gaming') {
    $guide = Join-Path $repo '.chezmoitemplates/agent-guidance.md.tmpl'
    $digest = (Get-FileHash -LiteralPath $guide).Hash
    $record = Join-Path $settings 'agent-guide.sha256'
    $previous = if (Test-Path -LiteralPath $record) { (Get-Content -Raw $record).Trim() }
    foreach ($path in @('AGENTS.md', '.codex/AGENTS.md', '.claude/CLAUDE.md', '.grok/GROK.md',
                        '.kimi-code/AGENTS.md', '.gemini/GEMINI.md', '.config/opencode/AGENTS.md', 'Zed/AGENTS.md')) {
        $base = if ($path -eq 'Zed/AGENTS.md') { $env:APPDATA } else { $HOME }
        $dest = Join-Path $base $path
        $exists = Test-Path -LiteralPath $dest
        if ($exists) {
            $current = (Get-FileHash -LiteralPath $dest).Hash
            if ($current -eq $digest) { continue }
            if ($current -ne $previous) { Write-Warning "Kept local instructions in $dest"; continue }
        }
        if (!$apply) { Write-Warning "Agent instructions need updating in $dest"; continue }
        New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
        [IO.File]::Copy($guide, $dest, $exists)
    }
    if ($apply) { Set-Content -Encoding Ascii -LiteralPath $record -Value $digest }
}
# Use the same Git exclusions as macOS. Never overwrite an existing user file.
if ($Machine -ne 'gaming') {
    $source = Join-Path $repo 'dot_config/private_git/ignore'
    $target = Join-Path $HOME '.config/git/ignore'
    if ($apply -and !(Test-Path -LiteralPath $target)) {
        New-Item -ItemType Directory -Force -Path (Split-Path $target) | Out-Null
        [IO.File]::Copy($source, $target, $false)
    }
    if (!(Test-Path -LiteralPath $target) -or (Get-FileHash $source).Hash -ne (Get-FileHash $target).Hash) {
        Write-Warning 'Review your Git ignore file. Existing settings were kept.'
    }
}
# Start Chrome with secure DNS set to Cloudflare. A policy would lock the
# setting, so seed Chrome's own file and never replace an existing choice.
# Insert text instead of re-serialising JSON that belongs to Chrome.
if ($apply -and $Machine -ne 'work') {
    $chromeState = Join-Path $env:LOCALAPPDATA 'Google/Chrome/User Data/Local State'
    # Chrome creates this file the first time it opens.
    if (Test-Path -LiteralPath $chromeState -PathType Leaf) {
        $json = [IO.File]::ReadAllText($chromeState)
        if ($json -notmatch '"dns_over_https"\s*:') {
            if (Get-Process -Name chrome -ErrorAction SilentlyContinue) {
                Write-Warning 'Quit Chrome, including its tray icon, then run apply to set its secure DNS to Cloudflare.'
            } elseif ($json -match '^\s*\{\s*"') {
                Write-Host 'Setting Chrome secure DNS to Cloudflare'
                $dns = '{"dns_over_https":{"mode":"secure","templates":"https://chrome.cloudflare-dns.com/dns-query"},'
                [IO.File]::WriteAllText($chromeState, $dns + $json.Substring($json.IndexOf('{') + 1))
            } else {
                Write-Warning 'Chrome settings were not recognised. Set secure DNS in Chrome.'
            }
        }
    }
}
if ($apply -and $Machine -ne 'gaming') {
    & (Join-Path $PSScriptRoot 'flow-icons.ps1') -Machine $Machine -Vault $Vault
}
if ($Machine -ne 'gaming') {
    $github = Join-Path $PSScriptRoot 'github.ps1'
    if ($GitHubUser) {
        & $github -Vault $Vault -GitHubUser $GitHubUser
    } elseif (Test-Path -LiteralPath (Join-Path $settings "github-$Machine.json")) {
        if ($Action -in 'init','doctor') { & $github }
    } elseif ($Action -in 'init','doctor') {
        Write-Warning "Provision GitHub Machine PAT ($env:COMPUTERNAME) in 1Password, then run apply -Vault <vault> -GitHubUser <login>."
    }
}
if ($Action -eq 'doctor' -and $Machine -ne 'work') {
    if (!(Get-Command op -ErrorAction SilentlyContinue)) { throw 'Reopen PowerShell to refresh PATH, then retry.' }
    op whoami | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Unlock the intended 1Password account and enable CLI integration.' }
}
if ($apply) {
    if ($Machine -eq 'work') {
        Write-Host 'Use a dedicated 1Password service account for GitHub. Reopen PowerShell and run doctor.'
    } else {
        Write-Host 'Open 1Password and enable CLI integration for the intended account. Reopen PowerShell and run doctor.'
    }
    if ($Machine -ne 'work') { Write-Host 'Sign in to Steam and Battle.net. Install your games, then open CurseForge to find them.' }
}
