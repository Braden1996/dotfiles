# Braden’s dotfiles

Use these files to set up a personal or work computer. Windows also has a gaming profile.

- **Mac** — Chezmoi applies the selected profile to your home folder. Homebrew installs apps and tools. `braden-dots` manages updates, Git identities, SSH signing and 1Password access.
- **Windows** — PowerShell installs packages with WinGet. Development profiles also set up Zed, Git ignore rules and coding assistant instructions.

[Recover a work Mac](#recover-a-work-mac) · [New Mac](#mac) · [Windows](#windows) · [Software](#software) · [Daily use](#daily-use)

## Recover a work Mac

Use this procedure if the old personal SSH keys were revoked. Have your phone ready. Check Touch ID. In Terminal, check the dotfiles checkout.

```sh
chezmoi git -- status --short --branch
```

Continue only on a clean `master` branch. `behind` is OK. Stop if you see `ahead`, another branch or changed files. Review local edits with `braden-dots source diff`.

Use HTTPS for this update. It needs no SSH key and keeps the configured remote.

```sh
chezmoi git -- pull --ff-only https://github.com/Braden1996/dotfiles.git master &&
  braden-dots apply &&
  braden-dots init
```

Follow [the phone prompts](#connect-a-work-mac). Setup removes the old personal keys from the work agent during enrolment. Use `braden-dots sync` for future updates.

## Mac

Use an Apple silicon Mac with macOS 15 or later. Review the [software](#software) before you start.

| Profile | Prepare before installation |
| --- | --- |
| [Personal](#connect-a-personal-mac) | Choose a writable 1Password vault. Setup changes the Dock, Finder, keyboard, scrolling, appearance and UK locale settings. **It disables idle sleep for the Mac and display on battery and mains power.** |
| [Work](#prepare-a-work-mac) | Complete company enrolment. Check your employer’s software and transfer policies. Prepare the credentials below. Work Macs keep their system settings. |

### Prepare a work Mac

Do this once on a **trusted personal Mac**. Skip this section if the credentials already exist.

1. Choose a unique name for the work Mac. Use this name when you provision its credentials.
2. [Prepare the work vault](docs/credentials.md#work-mac). Create a read-only 1Password service account for this vault alone. Provision the work login’s SSH keys and API token.
3. To push changes to this repository from work, [prepare personal GitHub access](docs/credentials.md#personal-github-on-a-work-mac). Use a second vault and a second read-only service account for this Mac. Put the personal SSH pair and read-only GitHub token there. Add the vault ID to the work identity note.
4. Save the service account tokens in your private 1Password vault. Check that you can open the items on your phone.

The work account reads its vault without a prompt. Keep personal credentials out of it. Give neither service account access to your main vault.

### Install on either Mac

In Terminal, install Apple’s Command Line Tools. Wait for the installer to finish.

```sh
xcode-select --install
```

Run the [Chezmoi installer](https://www.chezmoi.io/quick-start/) as your normal user.

```sh
sh -c "$(curl -fsLS https://get.chezmoi.io)" -- init --apply \
  https://github.com/Braden1996/dotfiles.git
```

Select `personal` or `work`. Enter your Git author name, email, GitHub login, machine name and 1Password vault name or ID. At work, use the prepared work values and keep the default Keychain service name.

The first health check can report missing credentials. Complete the steps below before you troubleshoot them.

To make Fish your login shell, run this in zsh. If your employer manages the shell, select Fish in Rex.

```zsh
fish_path=/opt/homebrew/bin/fish
grep -Fxq "$fish_path" /etc/shells || echo "$fish_path" | sudo tee -a /etc/shells
chsh -s "$fish_path"
```

Open a new terminal window. Follow **only** the section for your profile.

### Connect a personal Mac

Unlock 1Password. Enable **Settings → Developer → Integrate with 1Password CLI**. Use the GitHub login you selected during installation.

```sh
op whoami
gh auth login --hostname github.com --web --git-protocol ssh --skip-ssh-key \
  --scopes write:public_key,admin:ssh_signing_key
braden-dots init
```

Setup registers separate SSH keys for authentication and signing. These keys stay in the agent until logout.

If prompted, review the GitHub API token request. Select **Only select repositories** and choose `Braden1996/dotfiles`. Check the read permissions. Paste the token at the hidden prompt. Setup verifies the login and saves the token in 1Password.

Run `braden-dots identity test` and `braden-dots doctor`. Continue to [finish setup](#finish-setup).

### Connect a work Mac

Keep personal GitHub and 1Password accounts signed out on this Mac. Enrol a fingerprint in **System Settings → Touch ID & Password**. If setup is already running, go to the prompts. Otherwise, run this in Terminal.

```sh
braden-dots init
```

| Prompt | Item to open on your phone | Local storage |
| --- | --- | --- |
| Work | `Service Account Auth Token: Work` | Login Keychain |
| Personal GitHub, if configured | `Service Account Auth Token: Personal GitHub - <machine> - Touch ID` | Credential encrypted with the Secure Enclave |

Setup skips saved credentials. Wait for each hidden prompt. Use a fresh link each time.

1. Open the matching item in 1Password on your phone. Check the machine name and vault.
2. Share a copy with your own email address. Select one view and the shortest expiry.
3. AirDrop the link to the work Mac if permitted. Open the link. Get the verification code on your phone.
4. Pause clipboard history. Copy only the token. Close the page. Paste at the hidden prompt and press Return.
5. Approve Touch ID for personal GitHub.

The token remains valid after the link expires. Keep it out of shell commands. Run `braden-dots init` again to resume. See [transfer and recovery](docs/credentials.md#transfer-the-service-credential) for errors.

Check the connection to this repository.

```sh
braden-dots identity personal-status
braden-dots source status
braden-dots source fetch
braden-dots doctor
```

For personal access, expect `seconds remaining` above zero, the host `github-personal` and a successful fetch. Work repositories use `github.com`.

Touch ID grants **nine hours** of access, including sleep. After expiry, the next personal SSH connection, signature or API call requests Touch ID again. Run `braden-dots identity personal-lock` to end the session early.

## Windows

Use native PowerShell and [App Installer](https://learn.microsoft.com/windows/package-manager/winget/). If Git is missing, run `winget install --id Git.Git --exact --source winget`. Reopen PowerShell.

Set `$machine` to `personal` for development and games, `work` for development or `gaming` for games.

```powershell
git clone https://github.com/Braden1996/dotfiles.git "$HOME\dotfiles"
Set-Location "$HOME\dotfiles"
$machine = 'personal'
.\windows\braden-dots.ps1 plan -Machine $machine
```

Review the plan. Install in the same window. The script saves the profile under `%LOCALAPPDATA%\braden-dots`.

```powershell
.\windows\braden-dots.ps1 init -Machine $machine
```

On personal and gaming PCs, unlock 1Password and enable CLI integration. On work PCs, use a dedicated service account. Keep Mac service tokens and SSH keys off the PC.

For development, [prepare a GitHub token](docs/credentials.md#windows-development-pcs) for `$env:COMPUTERNAME`. Replace the vault and login below. Windows leaves SSH and Git signing settings alone.

```powershell
Set-Location "$HOME\dotfiles"
.\windows\braden-dots.ps1 apply -Vault 'your-vault' -GitHubUser 'your-login'
```

Run `.\windows\braden-dots.ps1 doctor` from the repository. See [Windows troubleshooting](docs/apps.md#windows).

## Finish setup

- **Zed** — Development profiles include Flow Dim icons. For premium icons, put `Flow Icons License` in the selected vault. Use the concealed field `license key`. [Activation](docs/secrets.md#flow-icons) asks once per machine before sending the licence and a hash of the hostname. Restart Zed if it was open.
- **Mac** — Run `braden-dots app list`. Install the missing [companion apps](#manual-installs) from the indicated stores.
- **Games** — Sign in to Steam and Battle.net. Install World of Warcraft before you open CurseForge. Check the game folder and edition.

## Software

The lists use the package names from the [Brewfile](dot_config/homebrew/Brewfile.tmpl), [mise configuration](dot_config/mise/config.toml) and [WinGet groups](windows/packages.json). Setup installs missing packages. Removing an entry leaves the installed app in place.

<!-- generated:software -->
<!-- Do not edit by hand: run `mise run docs`. -->
### Mac packages

| Profile | Packages |
| --- | --- |
| Both · command line | `bat`, `chezmoi`, `eza`, `fish`, `fzf`, `gh`, `git`, `jq`, `mise`, `neovim`, `ripgrep`, `starship`, `yazi`, `zoxide` |
| Both · apps and fonts | `1password`, `1password-cli`, `antigravity-cli`, `blender`, `claude`, `claude-code`, `cursor`, `font-atkinson-hyperlegible`, `font-fira-code-nerd-font`, `google-chrome`, `grok-bot`, `linear`, `notion`, `orbstack`, `raycast`, `rex-app`, `setapp`, `slack`, `t3-code`, `thebrowsercompany-dia`, `zed` |
| Both · mise runtimes | `node 22`, `python 3.14.4` |
| Personal only | `battle-net`, `curseforge`, `discord`, `mullvad-vpn`, `signal`, `steam` |
| Work only | — |

### Windows packages

| Profiles | WinGet IDs |
| --- | --- |
| gaming, work, personal | `Git.Git`, `AgileBits.1Password`, `AgileBits.1Password.CLI`, `Google.Chrome` |
| work, personal | `GitHub.cli`, `jdx.mise`, `Anthropic.Claude`, `Anysphere.Cursor`, `BlenderFoundation.Blender`, `LinearOrbit.Linear`, `Notion.Notion`, `SlackTechnologies.Slack`, `T3Tools.T3Code`, `ZedIndustries.Zed` |
| gaming, personal | `Discord.Discord`, `MullvadVPN.MullvadVPN`, `OpenWhisperSystems.Signal`, `Readdle.Spark`, `Overwolf.CurseForge`, `Valve.Steam`, `Blizzard.BattleNet` |

<details>
<summary>Mac editor extensions and repository tools</summary>

| Source | Packages |
| --- | --- |
| [Cursor extensions](dot_config/cursor/extensions.txt) | `aaron-bond.better-comments`, `alefragnani.project-manager`, `anysphere.remote-ssh`, `biomejs.biome`, `catppuccin.catppuccin-vsc`, `dbaeumer.vscode-eslint`, `eamodio.gitlens`, `esbenp.prettier-vscode`, `hashicorp.terraform`, `naumovs.color-highlight`, `oxc.oxc-vscode`, `pflannery.vscode-versionlens`, `prisma.prisma`, `redhat.vscode-yaml`, `shardulm94.trailing-spaces`, `streetsidesoftware.code-spell-checker`, `thang-nm.flow-icons`, `typescriptteam.native-preview` |
| [Neovim plugins](dot_config/nvim/lazy-lock.json) | `AstroNvim`, `LuaSnip`, `aerial.nvim`, `astrocore`, `astrolsp`, `astrotheme`, `astroui`, `better-escape.nvim`, `blink.cmp`, `blink.compat`, `cmp-dap`, `codewindow.nvim`, `friendly-snippets`, `gitsigns.nvim`, `guess-indent.nvim`, `heirline.nvim`, `lazy.nvim`, `lazydev.nvim`, `mason-lspconfig.nvim`, `mason-null-ls.nvim`, `mason-nvim-dap.nvim`, `mason-tool-installer.nvim`, `mason.nvim`, `mini.icons`, `neo-tree.nvim`, `neoconf.nvim`, `none-ls.nvim`, `nui.nvim`, `nvim-autopairs`, `nvim-dap`, `nvim-dap-ui`, `nvim-highlight-colors`, `nvim-lspconfig`, `nvim-nio`, `nvim-treesitter`, `nvim-treesitter-textobjects`, `nvim-ts-autotag`, `nvim-window-picker`, `plenary.nvim`, `resession.nvim`, `smart-splits.nvim`, `snacks.nvim`, `todo-comments.nvim`, `toggleterm.nvim`, `vim-illuminate`, `which-key.nvim` |
| [Repository checks only](.mise.toml) | `actionlint 1.7.12`, `biome 2.5.3`, `chezmoi 2.71.0`, `gitleaks 8.30.1`, `jq 1.8.1`, `shellcheck 0.11.0`, `shfmt 3.13.1`, `starship 1.26.0`, `stylua 2.5.2`, `taplo 0.10.0`, `zizmor 1.26.1`, `aqua:Kampfkarren/selene 0.31.0` |

</details>
<!-- /generated:software -->

### Manual installs

| Profile | Source | Apps |
| --- | --- | --- |
| Both Macs | App Store | Apple Developer, Xcode |
| Personal Mac | App Store | BrightIntosh, RocketSim, Spark Desktop |
| Both Macs | Setapp | CleanMyMac, CleanShot X, iStat Menus, Sip, TablePlus |
| Personal Mac and personal or gaming PC | Battle.net | Warcraft III, World of Warcraft |
| Personal Mac | Original installer | Fizzwick’s Compass |

On a personal Mac, finish the Battle.net installer in `/Applications`. To restore previous App Store purchases, sign in and run `brew install mas`, then `braden-dots app store`. See [app notes](docs/apps.md) for store requirements and the Cursor to Grok Build migration.

### Editor and shell settings

- **Zed** — New settings use Catppuccin Macchiato, the Cursor keymap and the HTML and Catppuccin extensions. Zed lists Claude, Cursor, GitHub Copilot CLI and Codex as agent servers. Windows keeps existing settings except the icon theme.
- **Mac editors** — Chezmoi applies Cursor and Neovim settings. Cursor installs missing extensions. Neovim uses the plugin versions in its lockfile.
- **Fish** — Press Tab on an empty line for Yazi. Press Ctrl-Y to select a file. Use `z` to jump to a directory. Starship displays the prompt.
- **Projects** — Project versions override the Mac runtime defaults. Use `mise install` in a trusted project. Keep JavaScript tools in the project and Python packages in a virtual environment. Edit [shared agent instructions](.chezmoitemplates/agent-guidance.md.tmpl) in one place.
- **Hardware** — The [display manager](docs/displays.md) runs on personal `Mac17,2` machines. [CalDigit TS3 Plus diagnostics](docs/dock.md) also support work `Mac17,8` machines.

## Daily use

| Task | Mac | Windows, from the repository |
| --- | --- | --- |
| Show status | `braden-dots status` | `.\windows\braden-dots.ps1 status` |
| Apply local changes | `braden-dots apply` | `.\windows\braden-dots.ps1 apply` |
| Fetch and apply updates | `braden-dots sync` | `.\windows\braden-dots.ps1 sync` |
| Check the installation | `braden-dots doctor` | `.\windows\braden-dots.ps1 doctor` |

If you have local edits, Mac sync applies the local copy. Windows requires a clean checkout. Preview Mac upgrades with `braden-dots update --check`. Install them with `braden-dots update`.

### Publish a change from a Mac

Run `chezmoi cd` to enter the source directory. Edit the source files. Regenerate the inventory after package changes.

```sh
mise run docs
mise run check
braden-dots source diff
braden-dots identity status --repo . --json
```

Check the account and SSH host. Publish only if every listed change belongs in the commit. Replace the example message. Git uses SSH for signed pushes. The GitHub wrapper reads the machine token from 1Password to check CI.

```sh
braden-dots source publish -m "Describe the change"
braden-dots identity gh --repo . -- run list --branch master
```

See [credential renewal and revocation](docs/credentials.md#renewal-and-revocation) to replace a token or retire a machine.
