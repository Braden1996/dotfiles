# App setup

## Mac

The [Brewfile template](../dot_config/homebrew/Brewfile.tmpl) contains the shared list followed by personal additions. Homebrew Bundle installs missing packages when the list changes. Ordinary setup skips upgrades and never runs cleanup. Removing a line leaves installed software in place.

- **Terminal** — Open Rex and try a new shell, split and Git command. Existing terminal preferences stay on this Mac. Setup skips tmux and its plugins.
- **Editor** — Homebrew now resolves [Cursor to Grok Build](https://formulae.brew.sh/cask/grok-build-app). It still ships the cursor command. Confirm that this editor is approved for work. Check extension and settings paths after migration. Grok Bot is a separate app.
- **Existing apps** — Vendor copies of Raycast and Grok Bot keep their own updater. If another cask conflicts with an existing app, inspect the existing copy before retrying. Avoid forced adoption or removal.
- **App Store** — Apple Developer and Xcode go on both profiles. Personal adds BrightIntosh, RocketSim and Spark Desktop. The optional [mas](https://github.com/mas-cli/mas) command only installs missing, previously acquired apps. If one is new, get it from the App Store first.
- **Setapp** — On both profiles, open Setapp and install CleanMyMac, CleanShot X, Sip and TablePlus. You need an active subscription.
- **Menu bar and tracking** — Setup hides the CleanMyMac, Setapp, OrbStack, Rex, Grok Bot and ChatGPT icons, keeps CleanShot X and Sip in the menu bar, turns off Sip’s side dock and disables the tracking switches those apps expose. Edit [the preferences hook](../run_onchange_after_21-app-preferences.sh.tmpl) to change them. Restart an app if its icon stays. Raycast encrypts its settings, so turn off **Settings > General > Show Raycast in Menu Bar** by hand. On macOS 26, use **System Settings > Menu Bar** for any other app. `braden-dots doctor` reports settings that an app has turned back on.
- **Secure DNS** — On personal Macs, setup starts Chrome and Dia with secure DNS set to Cloudflare. It keeps any choice you have already made in the browser and skips a browser that is open or has never been opened. Quit it and run `braden-dots apply`. Secure DNS has no fallback, so names that only your router or VPN knows stop working in the browser. Change it in **Settings > Privacy and security > Security > Use secure DNS**. Work Macs keep the browser default.
- **Sensei** — Homebrew installs it on personal Macs. A new Mac starts with the Combined menu bar panel and all linked resource panels enabled (so hovering any section reveals its detail panel and top processes), from [this layout](../dot_config/sensei/monitor.json). Setup leaves an existing layout alone. Open it and enter your licence. macOS blocks its background service until you approve it, so turn on Sensei in **System Settings > General > Login Items & Extensions**. Until then its menu bar item says “Live data unavailable”.
- **Games** — Personal Macs get Steam, Battle.net and CurseForge. Finish the Battle.net installer in `/Applications`. If you closed it early, run `brew reinstall --cask battle-net` only if the app is missing. Install Warcraft III and World of Warcraft from Battle.net. Open CurseForge after installing WoW and select the correct game folder and edition. Install Fizzwick’s Compass from your trusted original source. Its installer is not automated.

Run `braden-dots app list` for missing companion apps and `braden-dots doctor` for the Homebrew and shell checks. If a tool is missing on the first run, fix the reported issue and rerun `chezmoi apply`. If you removed a managed cask later, reinstall it explicitly with `brew install --cask NAME`.

To add a Mac app, run `chezmoi cd`, edit the template, run `mise run docs` and review `braden-dots source diff`. Use `braden-dots apply` to try it locally. Publish only the intended edits with `braden-dots source publish -m "Describe the change"`. For a stopped rebase, inspect `braden-dots source conflicts`, resolve the files, then use `braden-dots source continue` or `braden-dots source abort`.

## Windows

The [PowerShell script](../windows/braden-dots.ps1) reads [the package groups](../windows/packages.json) directly. Run it from a native PowerShell session. It does not run Mac shell scripts, change sleep settings or require WSL.

- `plan` prints exact WinGet IDs. It works before you pick a profile.
- `init -Machine gaming` installs missing packages and saves the choice under the current user’s LocalAppData. Substitute `work` or `personal` to change profiles. This never removes existing apps.
- `apply` checks installed packages first. WinGet handles installer and agreement prompts. A failed query stops setup. A failed install is reported by name so you can fix it and rerun the command.
- `status` lists missing packages. `doctor` also checks 1Password CLI access. Use Windows Hello and the intended desktop account. Do not transfer a Mac service token or private SSH keys.
- On personal and gaming PCs, `init` and `apply` start Chrome with secure DNS set to Cloudflare. They keep an existing choice and skip Chrome while it is open or before its first launch. Quit Chrome and run `apply` again.
- `sync` requires a clean checkout and only fast-forwards. Use `git status` to check local edits.

Personal and gaming PCs get Steam, Battle.net and CurseForge. The script installs the Battle.net launcher under Program Files (x86). Pick the game libraries separately in Steam and Battle.net. Open CurseForge after installing WoW and check the game folder and edition. Work PCs skip all three apps.

Development profiles seed Git’s global ignore file when absent. Existing files are kept. Configure work Git identity and signing according to your employer’s policy. Mac Keychain and SSH helpers are Mac-specific. The [Windows Rex client](https://www.superlogical.com/rex/docs/installation) is still in alpha, so use your existing Windows terminal.

If PowerShell policy blocks a script, use your organisation’s approved script signing or execution process. If WinGet is missing or out of date, update App Installer. Check specific entries with `winget show --source winget --exact --id PACKAGE.ID`.
