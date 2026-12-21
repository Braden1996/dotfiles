# GitHub credentials

Use a unique machine name for each computer. GitHub issues the credentials and
can revoke each one independently. 1Password delivers them to the right machine.
There are three different lifetimes to keep in mind.

| Credential | Where it lives | When it expires |
| --- | --- | --- |
| GitHub API token for `gh` | Machine-specific 1Password API Credential, read into process memory for each invocation | The GitHub form requests 365 days by default. GitHub or the organization can set an earlier date. |
| SSH authentication and signing keys for Git | 1Password and the Mac’s SSH agent. Public halves and routing files are local. | Work agent copies last nine hours. Personal copies last until logout. |
| Work Mac’s 1Password service account token | Login Keychain, entered through `identity store-token` | Governed independently by 1Password. The work machine needs this to reload credentials. |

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

To finish later, run `braden-dots identity token-setup --repo .` in the
repository. Interactive `braden-dots doctor` checks dotfiles API access too.
A read check covers the account, repository, Actions and pull requests.
Public repositories can be readable even without an explicit selection.
Review actual grants on [GitHub](https://github.com/settings/personal-access-tokens).

## Work Mac

Use one dedicated vault and one [read-only service account](https://developer.1password.com/docs/service-accounts/)
per machine. Put only credentials approved for that machine in its vault.
A service account can read those items unattended. Anyone with access to the
unlocked Keychain may be able to use it. This setup does **not** prompt for
approval per Git operation. Leave personal credentials out if that is required.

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
vault above. Use `braden-dots identity store-token` for the **1Password service
account**. Then run `braden-dots init`. The work profile only reads provisioned
items. It does not open GitHub, create items or require a personal login.
A legacy plaintext service account file is ignored on macOS. Migrate to the
Keychain and verify access before removing an old file.

## Extra Git identity or GitHub account

If you explicitly want a work Mac to access a personal repository with a
separate login, run these steps **on the trusted personal Mac**. Use the
previous work machine name and vault. Use an exact repository scope.

```sh
gh auth switch -h github.com -u Braden1996
braden-dots identity add personal 'your-email' 'Braden1996/dotfiles' --vault "$vault"
braden-dots identity provision "$machine" --identity personal \
  --vault "$vault" --github-user Braden1996
braden-dots identity provision-token "$machine" --identity personal \
  --vault "$vault" --github-user Braden1996 --target Braden1996/dotfiles
```

Never reuse a personal computer’s keys. Git’s repository scope chooses an
identity locally. **An account SSH key can access more than that repository.**
A fine-grained token limits the API only. For strict single-repository access,
avoid installing an account SSH key and use a repository deploy key or API-only
access as appropriate.

On the work Mac, init syncs identities and sets the source remote. To refresh
an existing installation, run `braden-dots identity sync`, `braden-dots identity ensure`
and `braden-dots source remote --fix`. Check `identity status --repo . --json`
and use the reported SSH host (for example `github-personal`). The wrapper
rejects mismatched routes. For API-only use without a checkout, specify
`braden-dots identity gh --identity personal -- api user --jq .login`.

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

* **Agent timeout** — The next SSH connection or Git signing operation runs
  preflight and fetches the same keys from 1Password. No other computer has
  to be online. Failed reloads back off for five minutes. Use
  `braden-dots identity ensure` to retry immediately.
* **API token** — Each invocation reads `GitHub Machine PAT (<machine>)` or
  `GitHub Machine PAT (<machine> <slug>)` and verifies GitHub’s login against
  the item’s `username`. No PAT goes into the wrapper’s Keychain cache.
  `identity sync` and `identity unload` remove entries left by older releases.
  Missing, revoked or mismatched credentials stop the command.
* **Renewal** — Mac calls warn within 14 days of the item’s recorded expiry.
  The default `ci-reader` profile requests read access to Actions, contents,
  pull requests and statuses. `--expires-in DAYS` customizes the requested
  lifetime. Use `--profile pr-maintainer` only when issue and PR writes are
  approved. If you change the date on GitHub, update the expiry in 1Password.
  From any trusted device signed into GitHub, regenerate or replace the
  token and update the concealed `credential` and expiry in the same API
  Credential item. The next command reads the replacement. A read-only
  service account cannot mint a new personal GitHub token.
* **Retirement** — Revoke the [machine token](https://github.com/settings/personal-access-tokens)
  and remove its [authentication and signing keys](https://github.com/settings/keys)
  on GitHub. Revoke the machine’s 1Password service account and remove its
  vault items. Run `braden-dots identity unload` on an available Mac. Revoking
  vault access alone cannot recall a loaded key or a copied token.
