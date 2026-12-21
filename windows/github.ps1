#Requires -Version 5.1
# A PC has one explicit GitHub API identity per development profile.
# Supply -GitHubArgs as an array so PowerShell never parses gh's switches.
[CmdletBinding()]
param(
    [string]$Vault,
    [string]$GitHubUser,
    [string[]]$GitHubArgs
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$settings = Join-Path $env:LOCALAPPDATA 'braden-dots'
$profileName = (Get-Content -Raw -LiteralPath (Join-Path $settings 'profile.txt')).Trim()
$pc = $env:COMPUTERNAME
if ($profileName -notin 'personal','work' -or $pc -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]*$') {
    throw 'Run init with a development profile on a named PC first.'
}
$config = Join-Path $settings "github-$profileName.json"
$configure = $Vault -or $GitHubUser
if (!$configure) {
    $route = Get-Content -Raw -LiteralPath $config | ConvertFrom-Json
    if ($route.computer -ne $pc) { throw 'PC name changed. Configure its own GitHub credential.' }
    $Vault = $route.vault
    $GitHubUser = $route.login
}
if (!$Vault -or $Vault.StartsWith('-') -or $GitHubUser -notmatch '^[a-z0-9][a-z0-9_-]*$') {
    throw 'Specify -Vault and -GitHubUser together.'
}
if ($GitHubArgs -and $GitHubArgs[0] -eq 'auth') { throw 'Use the machine credential for API commands only.' }
$title = "GitHub Machine PAT ($pc)"
$previous = @{}
foreach ($name in 'OP_CONNECT_HOST','OP_CONNECT_TOKEN','OP_SERVICE_ACCOUNT_TOKEN','OP_CACHE','GH_HOST','GH_TOKEN','GITHUB_TOKEN') {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name)
    [Environment]::SetEnvironmentVariable($name, $null)
}
try {
    if ($profileName -eq 'work') {
        # Work PCs require a dedicated read-only service account. Never
        # quietly fall back to an unlocked personal desktop session.
        $env:OP_SERVICE_ACCOUNT_TOKEN = $previous.OP_SERVICE_ACCOUNT_TOKEN
        if (!$env:OP_SERVICE_ACCOUNT_TOKEN) {
            $inputToken = Read-Host '1Password service account token for this PC' -AsSecureString
            if (!$inputToken -or !$inputToken.Length) { throw 'A work service account is required.' }
            $env:OP_SERVICE_ACCOUNT_TOKEN = [Net.NetworkCredential]::new('', $inputToken).Password
        }
    }
    $env:OP_CACHE = 'false'
    try {
        $item = op item get $title --vault $Vault --format json --reveal 2>$null | ConvertFrom-Json
        if ($LASTEXITCODE -ne 0 -or !$item) { throw 'Missing credential.' }
    } catch {
        throw "Cannot read '$title' in '$Vault'. Provision it on a trusted device for $GitHubUser."
    } finally {
        $env:OP_SERVICE_ACCOUNT_TOKEN = $null
    }
    $user = @($item.fields | Where-Object label -eq 'username')
    $credential = @($item.fields | Where-Object label -eq 'credential')
    if ($user.Count -ne 1 -or $user[0].value -ne $GitHubUser -or $credential.Count -ne 1 -or
        !$credential[0].value -or $credential[0].value -match '\s') {
        throw "Review the username and credential in '$title'."
    }
    $env:GH_TOKEN = $credential[0].value
    $env:GH_HOST = 'github.com'
    $actual = gh api user --jq .login
    if ($LASTEXITCODE -ne 0 -or $actual -ne $GitHubUser) { throw "GitHub could not verify $GitHubUser." }
    if ($configure) {
        @{computer=$pc; login=$GitHubUser; vault=$Vault} | ConvertTo-Json |
            Set-Content -LiteralPath $config -Encoding UTF8
    }
    if ($GitHubArgs) {
        & gh @GitHubArgs
        if ($LASTEXITCODE -ne 0) { throw "GitHub command failed ($LASTEXITCODE)." }
    } else {
        Write-Host "[ok] GitHub verified $GitHubUser for $pc"
    }
} finally {
    foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name, $previous[$name]) }
}
