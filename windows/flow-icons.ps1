#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('personal','work')][string]$Machine,
    [string]$Vault
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$repo = Split-Path -Parent $PSScriptRoot
$state = Join-Path $env:LOCALAPPDATA 'braden-dots'
$extensions = Join-Path $env:LOCALAPPDATA 'Zed/extensions'
$target = Join-Path $extensions 'installed/flow-icons'
$marker = Join-Path $target '.braden-dots'
$theme = 'icon_themes/flow-icons.json'
$defaults = Join-Path $repo 'dot_config/zed/private_settings.json.tmpl'
$settings = Join-Path $env:APPDATA 'Zed/settings.json'
$helpers = Join-Path $repo 'dot_local/libexec/braden-dots'
$approval = Join-Path $state "flow-icons-$Machine-consent-v1.txt"
New-Item -ItemType Directory -Force -Path $state | Out-Null

# Use the same immutable source as chezmoi and the same Node version as Mac.
$data = Get-Content -Raw -LiteralPath (Join-Path $repo '.chezmoidata.toml')
if ($data -cnotmatch '(?m)^\[flowIcons\]\s+revision = "([a-f0-9]{40})"\s+archiveSha256 = "([a-f0-9]{64})"') {
    throw 'Missing Flow Icons source pin.'
}
$revision = $Matches[1]
$checksum = $Matches[2]
function Get-FlowNode {
    $lock = Get-Content -Raw -LiteralPath (Join-Path $repo 'dot_config/mise/mise.lock')
    if ($lock -notmatch '\[\[tools.node\]\]\s+version = "(\d+\.\d+\.\d+)"') { throw 'Missing Node pin.' }
    $tool = "node@$($Matches[1])"
    # WinGet may just have installed mise in this session.
    $mise = 'mise'
    if (!(Get-Command mise -ErrorAction SilentlyContinue)) {
        $mise = Join-Path $env:LOCALAPPDATA 'Microsoft/WinGet/Links/mise.exe'
    }
    Push-Location $state
    try {
        & $mise install --yes $tool | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Unable to install the pinned Node runtime.' }
        $dir = & $mise where $tool
        if ($LASTEXITCODE -ne 0 -or !$dir) { throw 'Unable to locate Node.' }
        return Join-Path $dir $(if ($env:OS -eq 'Windows_NT') { 'node.exe' } else { 'node' })
    } finally { Pop-Location }
}

function Install-FlowExtension([bool]$Premium) {
    $stage = Join-Path $extensions ([guid]::NewGuid().ToString())
    $next = Join-Path $stage 'next'
    $previous = Join-Path $stage 'previous'
    $archive = Join-Path $stage 'flow.tar.gz'
    New-Item -ItemType Directory -Force -Path $next | Out-Null
    try {
        $url = "https://codeload.github.com/BenjaminHalko/flow-icons-zed/tar.gz/$revision"
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $archive
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash -ne $checksum) {
            throw 'Flow Icons archive checksum mismatch.'
        }
        tar -xzf $archive --strip-components 1 -C $next
        if ($LASTEXITCODE -ne 0) { throw 'Unable to extract Flow Icons.' }
        if ($Premium) {
            Push-Location $next
            try {
                # Vault names can include characters that op:// references reject.
                op item get 'Flow Icons License' --vault $Vault --fields 'label=license key' --reveal |
                    & $node (Join-Path $helpers 'flow-updater.cjs') premium
                if ($LASTEXITCODE -ne 0) { throw 'Premium activation failed. Check the vault and network.' }
            } finally { Pop-Location }
        }
        if (!(Test-Path -LiteralPath (Join-Path $next $theme) -PathType Leaf)) { throw 'Missing Flow Icons theme.' }
        Set-Content -Encoding Ascii -LiteralPath (Join-Path $next '.braden-dots') -Value "$revision $Premium"
        New-Item -ItemType Directory -Force -Path (Split-Path $target) | Out-Null
        if (Test-Path -LiteralPath $target) { [IO.Directory]::Move($target, $previous) }
        [IO.Directory]::Move($next, $target)
    } finally {
        if ((Test-Path -LiteralPath $previous) -and !(Test-Path -LiteralPath $target)) {
            [IO.Directory]::Move($previous, $target)
        }
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}

if ((Test-Path -LiteralPath $target) -and !(Test-Path -LiteralPath $marker)) {
    Write-Warning 'Kept the existing unmanaged Flow Icons extension.'
    return
}
$installed = if (Test-Path -LiteralPath $marker) { (Get-Content -Raw -LiteralPath $marker).Trim() }
if (!(Test-Path -LiteralPath (Join-Path $target $theme))) { $installed = '' }
if (!$installed) {
    Install-FlowExtension $false
    $installed = "$revision False"
}
if (!(Test-Path -LiteralPath $settings)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $settings) | Out-Null
    [IO.File]::Copy($defaults, $settings, $false)
} elseif ((Get-FileHash $settings).Hash -ne (Get-FileHash $defaults).Hash) {
    $node = Get-FlowNode
    & $node (Join-Path $helpers 'jsonc-setting.cjs') set-zed-icons $settings $defaults
    if ($LASTEXITCODE -ne 0) { throw 'Check your Zed settings.' }
}

# Consent is per profile and vault. An offline apply must never downgrade
# premium or try a different vault when the intended one is unavailable.
$approved = if (Test-Path -LiteralPath $approval) { (Get-Content -Raw -LiteralPath $approval).Trim() }
if (!$Vault) { $Vault = $approved }
if (!$Vault -and (Get-Command op -ErrorAction SilentlyContinue) -and ![Console]::IsInputRedirected) {
    $Vault = Read-Host "1Password vault name or ID for $Machine Flow Icons (Enter for public icons)"
}
if (!$Vault) {
    Write-Host 'Zed has Flow Dim. After signing in, run apply -Vault <vault-name-or-id> for premium.'
    return
}
if ($Vault -match '[\r\n]' -or !$Vault.Trim()) { throw 'Use a vault name or ID, not a secret reference.' }
if ($approved -ceq $Vault -and $installed -eq "$revision True") { return }
if ($approved -cne $Vault) {
    $answer = Read-Host 'Send the licence and MD5-derived hostname ID to https://legit-i9lq.onrender.com/flow-icons and remember this vault on this PC? [y/N]'
    if ($answer -notin 'y','yes') { return }
}
if (!(Get-Command op -ErrorAction SilentlyContinue)) { throw 'Reopen PowerShell after installing 1Password CLI and retry apply -Vault.' }
$node = Get-FlowNode
Install-FlowExtension $true
Set-Content -Encoding UTF8 -LiteralPath $approval -Value $Vault
Write-Host 'Flow Icons Premium is ready. Restart Zed if it was open.'
