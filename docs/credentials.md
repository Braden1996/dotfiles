# GitHub credentials

Use a unique machine name for each computer. GitHub issues the credentials and
can revoke each one independently. 1Password delivers them to the right machine.
There are three different lifetimes to keep in mind.

| Credential | Where it lives | When it expires |
| --- | --- | --- |
| GitHub API token for `gh` | Machine-specific 1Password API Credential, read into process memory for each invocation | The GitHub form requests 365 days by default. GitHub or the organization can set an earlier date. |
| SSH authentication and signing keys for Git | 1Password and the Mac’s SSH agent. Public halves and routing files are local. | Work agent copies last nine hours. Personal copies last until logout. |
| Work Mac’s 1Password service account token | Login Keychain, set up by `braden-dots init` | Governed independently by 1Password. The work machine needs this to reload credentials. |

## Personal Mac

Follow the [Mac setup](../README.md#mac). The initial personal GitHub CLI
login publishes the machine’s SSH public keys. For API commands the wrapper
requires a machine token even when the CLI already has a valid login.

```sh
braden-dots init
braden-dots identity status --repo . --json
braden-dots identity token-check --repo .
braden-dots identity gh --repo . -- run list --branch master
```

During init, `identity token-setup` checks the dotfiles origin and its expected
SSH route. On a personal Mac with a missing default token it asks for
confirmation before opening GitHub. Review the owner, choose **Only select
repositories**, select the intended repository and confirm the permissions.
Paste the result at the hidden prompt. The helper verifies the login and
pipes the item to 1Password. It keeps existing items and never creates a
token without confirmation during init.

A personal Mac requests the `pr-maintainer` profile for its own token, so `gh`
can open pull requests and edit issues. Pass `--profile ci-reader` to
`token-setup` for read access only. Setup never changes an existing token.
To upgrade one, edit its permissions on GitHub. The token value stays the same,
so 1Password needs no change.

To finish later, run `braden-dots identity token-setup --repo .` in the
repository. Interactive `braden-dots doctor` checks dotfiles API access too.
A read check covers the account, repository, Actions and pull requests.
Public repositories can be readable even without an explicit selection.
Review actual grants on [GitHub](https://github.com/settings/personal-access-tokens).

## Work Mac

Use one dedicated vault and one [read-only service account](https://developer.1password.com/docs/service-accounts/)
per machine. Put only credentials approved for that machine in its vault.
A service account can read those items unattended. Anyone with access to the
unlocked Keychain may be able to use it. Keep personal GitHub credentials out
of this vault. Use the [Touch ID setup](#personal-github-on-a-work-mac) below.

On a trusted personal Mac, select the intended GitHub account for publishing
the public keys. Prepare the work Mac’s default pair and an API credential
for the relevant repository. Substitute the correct owner and repository.

```sh
machine=work-mac-01
vault=work-vault-id
login=work-login
gh auth switch -h github.com -u "$login"
braden-dots identity provision "$machine" --vault "$vault" --github-user "$login"
braden-dots identity provision-token "$machine" --vault "$vault" \
  --github-user "$login" --target owner/repo
```

On the work Mac choose the work profile, machine name, default work login and
vault above. Run `braden-dots init` in Terminal and follow the
[phone handoff](#transfer-the-service-credential) for each missing credential.
The work profile only reads provisioned items. It does not open GitHub,
create items or require a personal login.

Setup reuses the existing work credential. If authentication fails, check
network access and the configured vault first. Use `braden-dots identity store-token`
to deliberately replace a revoked work credential. If an environment token is
set, it takes precedence over Keychain. Unset it before persistent setup.

A legacy plaintext service account file is ignored on macOS. Migrate to the
Keychain and verify access before removing an old file.

## Extra Git identity or GitHub account

### Personal GitHub on a work Mac

Use the `personal` identity for Braden1996 and keep the default `github.com`
login set to the work account. The first personal SSH connection, Git signature
or wrapped API call requests Touch ID. One approval lasts **nine hours** across
these operations, including sleep. Activity cannot extend the window. Denial,
missing enrollment or unavailable Touch ID stops the personal request. Work
keys continue to reload automatically. Personal Macs keep their existing keys
and agent behaviour.

**Prepare two separate vaults on a trusted device.** Keep the default work
keys, work API token and the non-secret `Git Identity (personal)` routing
metadata in the work vault. Create a second vault just for this work Mac’s
personal GitHub credentials. Give a separate read-only service account access
to just that vault. The ordinary work service account must have no access to
it. On a trusted device, save the second service account token in a private
1Password item named `Service Account Auth Token: Personal GitHub - <machine> - Touch ID`.
Replace `<machine>` with the work Mac’s configured name. Keep this item limited
to the dedicated credential and non-secret labels.

For an existing setup, run `braden-dots identity unload` on the work Mac
before migration. On the trusted device move the three work-Mac-specific
`GitHub Machine Auth`, `GitHub Machine Sign` and `GitHub Machine PAT` items
with the suffix `(<machine> personal)` out of the work vault. Remove any
readable copies and check vault grants. Moving items cannot invalidate old
copies. Rotate those work-Mac credentials on GitHub if previously exposed.
Keep the personal Mac’s own keys where they are.

For a new setup use the work machine name and work vault from above.
Run the following on the trusted personal Mac after approving provisioning.
Choose the actual personal repository scope and the new vault ID.

```sh
personal_vault=replace-with-separate-vault-id
gh auth switch -h github.com -u Braden1996
braden-dots identity add personal 'your-email' 'Braden1996/dotfiles' --vault "$vault"
op item edit 'Git Identity (personal)' --vault "$vault" \
  "personalVault-${machine}[text]=$personal_vault" >/dev/null
braden-dots identity provision "$machine" --identity personal \
  --vault "$personal_vault" --github-user Braden1996
braden-dots identity provision-token "$machine" --identity personal \
  --vault "$personal_vault" --github-user Braden1996 --target Braden1996/dotfiles
```

**Enroll on the work Mac.** Choose the ordinary work vault by name or ID
when initializing Chezmoi. The work routing note holds only the separate
vault ID and the git identity, so the work account cannot fetch the second
service credential.

If the checkout predates the gate and its previous keys have been retired,
use the public repository for this one-time update on a **clean master**
checkout. Check `braden-dots source diff` first. The command leaves origin
intact and refuses divergent histories. Skip this step for a fresh checkout.

```sh
chezmoi git -- pull --ff-only https://github.com/Braden1996/dotfiles.git master
braden-dots apply
```

### Transfer the service credential

After installing the dotfiles, run `braden-dots init` in Terminal. Keep your
phone handy. Setup prompts only for missing credentials, in this order.

- **Work vault** — Find `Service Account Auth Token: Work` in your private
  1Password vault. Match the configured work vault and machine. Setup checks
  that the token sees only that vault and finds this machine’s default SSH
  pair before saving the token in the login Keychain. macOS may ask you to
  allow Keychain access when the `security` tool first reads it.
- **Personal GitHub** — If configured, setup discovers the separate vault ID
  and displays `Service Account Auth Token: Personal GitHub - <machine> - Touch ID`.
  Only this credential uses the Secure Enclave and Touch ID. If you cancel
  here, rerun `braden-dots init` to resume with the saved work credential.

Use a **fresh link for each item**. Wait for its hidden prompt before sharing.

1. On your phone or trusted Mac, open that item in 1Password. Check it
   contains only the dedicated service credential and safe metadata.
   [Share a copy](https://support.1password.com/share-items/) with your own
   email address. Choose one view and the shortest available expiry.
2. If allowed, use **Share Link → AirDrop** to the work Mac. Verify the
   recipient device before sending. If AirDrop is blocked, use an approved
   channel for the restricted link. Verify your email using the code from
   your phone. No personal 1Password or GitHub sign-in is needed on the Mac.
3. Pause clipboard history before copying. Copy only the credential from
   the shared page, close it and paste at the matching hidden prompt. Press
   Return. Approve Touch ID for personal GitHub. The helper tries to clear
   the clipboard if it still matches. It cannot erase clipboard
   history. Delete the link in 1Password’s sharing history if still active.

The single view limits the link. Anyone who kept the credential can reuse
it independently of Touch ID. If exposed, revoke the service account and
re-enroll with a replacement. Keep both tokens out of the shared work vault,
shell commands and environment variables. Never store the personal token
in the ordinary work Keychain entry.

The personal Touch ID approval starts the first session. If the personal
routing note lacks the separate vault ID, run
`braden-dots identity personal-setup 'replace-with-separate-vault-id'`
first. Use this explicit command to replace an existing enrollment.

```sh
braden-dots init
braden-dots source status
braden-dots identity personal-status
```

Setup checks the vault split, verifies Touch ID and saves public keys plus
a Secure Enclave encrypted credential in `~/.ssh/braden-personal`. This needs
a Touch ID Mac, enrolled fingerprints, Apple’s Command Line Tools and the
Homebrew 1Password CLI. Re-enroll after changing fingerprints, rotating the
service account token or replacing the SSH keys. For a new PAT, update its
1Password item. The next wrapped API call reads it again.

Use the generated SSH host `github-personal` and the usual `identity gh --repo`
wrapper. For API use without a checkout, use `identity gh --identity personal`.
The personal session uses a separate SSH agent. `personal-status` never
unlocks it. Run `personal-lock` to end it immediately. `ensure` cannot
unlock it. No personal GitHub sign-in or second computer is needed during
daily use.

For everyday updates run `braden-dots sync`. It keeps uncommitted changes.
To publish corrections, check the source diff first. Publish only if all
listed changes belong in the commit. Fetch and push must both use the same
personal SSH route through origin. The read-only API token checks CI while
SSH handles the signed push.

```sh
braden-dots source diff
braden-dots source publish -m 'Describe the correction'
chezmoi cd
braden-dots identity gh --repo . -- run list --branch master
```

The approval controls new access through these helpers. Processes running
as your user can use the session while it is open. Expiration cannot stop
an already running operation or revoke a copied token. Keep the work Mac
free of other personal logins, private key files and credential helpers.
Git repository scopes select the local identity. An account SSH key can
access more repositories than a fine-grained API token.

## Windows development PCs

Prepare a token on a trusted device using the Windows computer name
(`$env:COMPUTERNAME`) and the same `provision-token` command as above.
You can also use GitHub’s fine-grained token form and create the matching
1Password item manually. The Windows helper supports one explicit API login
per development profile. It leaves Git SSH configuration alone.

```powershell
.\windows\braden-dots.ps1 apply -Vault 'vault-id' -GitHubUser 'your-login'
.\windows\github.ps1 -GitHubArgs @('run','list','--branch','master')
```

Personal PCs use desktop CLI integration. A work PC prompts for its separate
1Password service account token if the session has none. Keep it out of shell
history and persistent environment variables. The helper saves only the PC
name, login and vault, verifies the login on each call and restores the
previous environment. Run `doctor` to check a configured profile. Gaming
profiles skip this setup.

## Renewal and revocation

* **Ordinary agent timeout** — The next SSH connection or Git signing operation runs
  preflight and fetches the same keys from 1Password. No other computer has
  to be online. Failed reloads back off for five minutes. Use
  `braden-dots identity ensure` to retry immediately.
* **API token** — Each invocation reads `GitHub Machine PAT (<machine>)` or
  `GitHub Machine PAT (<machine> <slug>)` and verifies GitHub’s login against
  the item’s `username`. No PAT goes into the wrapper’s Keychain cache.
  `identity sync` and `identity unload` remove entries left by older releases.
  Missing, revoked or mismatched credentials stop the command.
* **Renewal** — Mac calls warn within 14 days of the item’s recorded expiry.
  The `ci-reader` profile requests read access to Actions, contents, pull
  requests and statuses. `pr-maintainer` adds issue and pull request writes.
  A personal Mac’s own token defaults to `pr-maintainer`. Tokens provisioned
  for any other machine default to `ci-reader`. Pass `--profile pr-maintainer`
  for those only when the writes are approved. `--expires-in DAYS` customizes
  the requested lifetime. If you change the date on GitHub, update the expiry
  in 1Password.
  From any trusted device signed into GitHub, regenerate or replace the
  token and update the concealed `credential` and expiry in the same API
  Credential item. The next command reads the replacement. A read-only
  service account cannot mint a new personal GitHub token.
* **Retirement** — Revoke the [machine token](https://github.com/settings/personal-access-tokens)
  and remove its [authentication and signing keys](https://github.com/settings/keys)
  on GitHub. Revoke both service accounts if enrolled and remove the machine’s
  vault items. Run `braden-dots identity unload` on an available Mac. Revoking
  vault access alone cannot recall a loaded key or a copied token.
