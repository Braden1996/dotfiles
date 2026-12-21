# Application secrets

Application secrets use 1Password at runtime. The repository stores only each
secret’s alias, item title, field and allowed profiles in
`.chezmoidata.toml`.

## Commands

```sh
braden-dots secret list
braden-dots secret status [alias]
braden-dots secret read <alias>                 # secret only on stdout
braden-dots secret set <alias> [--vault <vault>] \
  [--from-keychain <service>] [--account <account>]
```

`set` prompts without echoing. Both write paths build a 1Password item as JSON
on stdin, so the value is absent from shell history, process arguments and
managed files.

Consumers should prefer a pipe:

```sh
braden-dots secret read <alias> | consumer
```

Use an environment variable or local file only when the consumer has no
stdin-based option. A file projection becomes a plaintext copy that must be
permissioned and rotated separately.

## Flow Icons

Personal and work profiles install the bundled Flow Dim theme for Zed before
login. The gaming profile skips editors. Automatic setup keeps the licence
out of editor settings. The first premium download on each machine asks
permission to send the licence and a hash of the hostname to
`https://legit-i9lq.onrender.com/flow-icons`. Declining keeps the current icons.

- **Mac** — Chezmoi registers the local extension in Zed. After 1Password setup,
  `braden-dots init` upgrades it. To retry or refresh Zed alone, run
  `braden-dots app flow-icons --zed`.
- **Windows** — During init or apply, enter the intended 1Password vault when
  prompted. If the CLI is not ready, sign in, reopen PowerShell and run
  `.\windows\braden-dots.ps1 apply -Vault 'your vault name or ID'`.
  The script remembers the approved vault for this profile. It checks the
  same archive checksum as Chezmoi and uses mise with the pinned Node version.
  New Zed installations use the shared settings. For an existing file, only
  `icon_theme` changes. An unmanaged Flow Icons folder is left alone.

Restart Zed if it was open during setup.

Each machine vault should contain:

- item: `Flow Icons License`
- concealed field: `license key`

On Mac, the following optional command also writes the licence into installed
VS Code and Cursor settings.

```sh
braden-dots secret status flow-icons
braden-dots app flow-icons
```

The operation updates only the Flow Icons setting:

- VS Code and Cursor receive `flow-icons.licenseKey` in their local
  `settings.json`. Existing JSONC comments and unrelated settings are
  preserved, the setting is added to `settingsSync.ignoredSettings`, and the
  file is written atomically with mode `0600`.
- Zed’s pinned extension builder receives the licence through stdin. The key is
  not stored in the generated extension.

VS Code and Cursor require the key in editor settings, so those two projections
are necessarily plaintext local copies. They remain outside the Chezmoi source,
outside Settings Sync, and below the user-private `~/Library` tree. Zed does not
persist the key.

After rotating the item in 1Password, rerun:

```sh
braden-dots app flow-icons
```

`braden-dots secret set flow-icons` remains available for secure prompted entry.
It creates or updates those same item coordinates without placing the value in
shell history or process arguments. Work service accounts remain read-only, so
create or rotate a work-vault item from a trusted desktop-authenticated Mac.

Verify each work Mac can read its copy, then approve the upstream disclosure:

```sh
braden-dots secret status flow-icons && braden-dots app flow-icons
```

The Zed updater:

- executes a checksum-pinned, reviewed upstream revision;
- passes the licence through stdin, not OS arguments or environment;
- asks once before sending the licence and hostname-derived identifier to the
  upstream premium API;
- builds in a staging directory and swaps only after success;
- keeps existing icons when the optional licence is unavailable.

Run `braden-dots app flow-icons --public` to avoid reading the licence.
The public path leaves any existing VS Code or Cursor licence setting untouched.

## Vaults and sharing

An item belongs to one 1Password vault. Give machines within the same trust
boundary access to one vault rather than making copies. A work service account
should only be able to read its work vault.

Personal and work vaults are separate trust boundaries. Keep a `Flow Icons
License` item in each intended machine vault, then update each copy during a
rotation. Prefer a vault ID when similarly named vaults exist in multiple
accounts. Vault permissions remain the real security boundary.

## Adding another secret

1. Add non-secret coordinates and allowed profiles under `[runtimeSecrets]` in
   `.chezmoidata.toml`.
2. Run `mise run check`.
3. Store the value with `braden-dots secret set <alias>`.
4. Pipe `braden-dots secret read <alias>` directly to its consumer.

Do not call `onepasswordRead` from a Chezmoi template: status, diff and apply
render templates and would unnecessarily materialise the secret.
