# Set up a computer

[Personal or work Mac](#mac) · [Windows PC](#windows) · [Everyday commands](#everyday-commands)

## Mac

Use Terminal on an Apple silicon Mac with macOS 15 or later. On a work Mac, finish company enrolment, check the software list and [prepare the work keys](#prepare-a-work-mac) first.

**1. Install Apple’s tools.** Run `xcode-select --install` and wait for it to finish. Continue if they’re already installed.

**2. Install the dotfiles.** Have your Git name, email, GitHub login and 1Password vault name or ID ready. Give the Mac a unique name such as `personal-mac-01`.

```sh
sh -c "$(curl -fsLS https://get.chezmoi.io)" -- init --apply \
  https://github.com/Braden1996/dotfiles.git
```

Choose `personal` or `work`. Personal Macs disable idle sleep on battery and mains. At work, enter your work email, the machine name and vault from preparation, and keep the default Keychain service name.

**3. Switch to Fish.** On a new Mac, run these commands once. If your employer manages the login shell, select Fish in Rex instead.

```sh
fish_path=/opt/homebrew/bin/fish
grep -Fxq "$fish_path" /etc/shells || echo "$fish_path" | sudo tee -a /etc/shells
chsh -s "$fish_path"
```

Open a new terminal window. Press Tab on an empty line to open Yazi, or after typing to complete a command. Use Ctrl-Y to pick a file and `z` to jump to a directory.

Follow just your profile.

- **Personal** — Unlock 1Password and enable **Settings → Developer → Integrate with 1Password CLI**. Use a writable vault. Run the commands below with the GitHub login from step 2.
- **Work** — Skip the login commands below and go to step 4 with your phone handy. `braden-dots init` guides you through [one-view AirDrop links](docs/credentials.md#transfer-the-service-credential), first for the work vault and then, if [configured](docs/credentials.md#personal-github-on-a-work-mac), for personal GitHub. Each item has its own hidden prompt. Only personal GitHub uses the nine-hour Touch ID session.

```sh
op whoami
gh auth login --hostname github.com --web --git-protocol ssh --skip-ssh-key \
  --scopes write:public_key,admin:ssh_signing_key
```

**4. Finish both profiles.** Check that GitHub reports the right login.

```sh
braden-dots init
braden-dots identity test
braden-dots app list
```

On a personal Mac, init checks for this Mac’s GitHub token in 1Password. If it is missing, review the prefilled GitHub form, select only `dotfiles` and paste the generated token at the hidden prompt. The default requests read access for a year. Work Macs only verify credentials prepared in their dedicated vault. See [machine credentials and renewal](docs/credentials.md).

The first apply installs Flow Dim in Zed. During `braden-dots init`, approve the one-time [Flow Icons Premium prompt](docs/secrets.md#flow-icons) to use the licence in your chosen vault. Restart Zed if it was already open.

On a personal Mac, finish the Battle.net installer in `/Applications` when it opens. Setup also installs Steam and CurseForge.

Sign in to the stores shown in the list. Install the named apps through Setapp or Battle.net. For App Store purchases, sign in and run `brew install mas`, then `braden-dots app store`. Run `braden-dots app list` again to check what’s left. [App details](docs/apps.md)

## Prepare a work Mac

On a trusted personal Mac, make a dedicated work vault and a [read-only service account](https://developer.1password.com/docs/service-accounts/get-started/) with access only to that vault. Save its token in your private 1Password vault as `Service Account Auth Token: Work`. If you have multiple work Macs, label each item for its machine and check the vault ID before sharing. Replace the example values below. If the work GitHub login is new to this Mac, sign in with the GitHub command above first.

```sh
machine='work-mac-01'
vault='replace-with-work-vault-id'
login='replace-with-work-github-login'
gh auth switch -h github.com -u "$login" &&
  braden-dots identity provision "$machine" --vault "$vault" --github-user "$login"
```

Prepare an API token for the account that will access the dotfiles. For Braden1996, follow the [separate vault instructions](docs/credentials.md#personal-github-on-a-work-mac). Only use the following example for a work login.

```sh
braden-dots identity provision-token "$machine" --vault "$vault" \
  --github-user "$login" --target Braden1996/dotfiles
```

Switch back to your usual GitHub account. On the work Mac, [start at step 1](#mac). Never sign in to personal GitHub there.

## Windows

Use PowerShell and [App Installer](https://learn.microsoft.com/windows/package-manager/winget/). If Git is missing, run `winget install --id Git.Git --exact --source winget`, then reopen PowerShell.

```powershell
git clone https://github.com/Braden1996/dotfiles.git "$HOME\dotfiles"
cd "$HOME\dotfiles"
.\windows\braden-dots.ps1 plan -Machine gaming
.\windows\braden-dots.ps1 init -Machine gaming
```

Choose `gaming` for the PC, `personal` for a development PC with games, or `work` for development without games. Use the same name on both lines. Read the plan before running init. [Windows packages and troubleshooting](docs/apps.md#windows)

Sign in to the intended 1Password account and turn on CLI integration. Open a new PowerShell window and go to `$HOME\dotfiles`. Development profiles install Flow Dim in Zed. If you signed in after setup, run `.\windows\braden-dots.ps1 apply -Vault 'your vault name or ID'` and approve [premium activation](docs/secrets.md#flow-icons). Run `.\windows\braden-dots.ps1 doctor` to check the account. On personal and gaming PCs, sign in to Steam and Battle.net, install your games, then open CurseForge to find them.

For a development PC, [prepare a GitHub credential](docs/credentials.md#windows-development-pcs) named for `$env:COMPUTERNAME`. Add `-GitHubUser 'your-login' -Vault 'your-vault'` to init or apply to verify and remember the account. Gaming skips GitHub setup.

## Everyday commands

| Task | Mac | Windows, from the repo |
| --- | --- | --- |
| See status | `braden-dots status` | `.\windows\braden-dots.ps1 status` |
| Apply local changes | `braden-dots apply` | `.\windows\braden-dots.ps1 apply` |
| Get the latest setup | `braden-dots sync` | `.\windows\braden-dots.ps1 sync` |
| Check for problems | `braden-dots doctor` | `.\windows\braden-dots.ps1 doctor` |

On Mac, preview upgrades with `braden-dots update --check`. Run `braden-dots update` to install them. If you have local edits, sync applies your local copy. Check `braden-dots source diff` before publishing. If all changes are intended, use `braden-dots source publish -m "Describe the correction"` to validate, sign and push.

## Project tools

Use the repo's lockfiles and setup commands. For a trusted mise project, run `mise install` from its root. Keep JavaScript tools in the workspace and Python packages in a local virtual environment. Node 22 and Python 3.14 are the Mac fallbacks for shell and editor helpers.

Edit [shared agent instructions](.chezmoitemplates/agent-guidance.md.tmpl) once. Setup copies them to the home folder and supported coding tools. Each repo can add its own instructions.

<details>
<summary>Homebrew and mise defaults</summary>

<!-- generated:software -->
<!-- Do not edit by hand: run `mise run docs`. -->
| Scope | Installed |
| --- | --- |
| Homebrew formulae · both | `bat`, `chezmoi`, `eza`, `fish`, `fzf`, `gh`, `git`, `jq`, `mise`, `neovim`, `ripgrep`, `starship`, `yazi`, `zoxide` |
| Homebrew casks · both | `1password`, `1password-cli`, `blender`, `claude`, `cursor`, `font-atkinson-hyperlegible`, `font-fira-code-nerd-font`, `google-chrome`, `grok-bot`, `linear`, `notion`, `orbstack`, `raycast`, `rex-app`, `setapp`, `slack`, `t3-code`, `thebrowsercompany-dia`, `zed` |
| Homebrew · personal only | `battle-net`, `curseforge`, `discord`, `mullvad-vpn`, `signal`, `steam` |
| Homebrew · work only | — |
| mise runtimes · both | `node 22`, `python 3.14.4` |

Extensions/plugins: [Cursor](dot_config/cursor/extensions.txt) 18 · [Neovim](dot_config/nvim/lazy-lock.json) 46
<!-- /generated:software -->

</details>

[Apps and changes](docs/apps.md) · [GitHub keys](docs/credentials.md) · [App secrets](docs/secrets.md) · [Displays](docs/displays.md) · [Dock](docs/dock.md)
