# =============================================================================
# Aliases
# =============================================================================

if (( $+commands[eza] )); then
  alias la='eza -lah --icons --group-directories-first'
  alias ll='eza -lh --icons --group-directories-first'
  alias lt='eza -T --icons --level=2'
else
  alias la='ls -la'
  alias ll='ls -lh'
fi
