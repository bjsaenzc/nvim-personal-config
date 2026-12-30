#!/bin/sh
# Erase visible Kitty graphics placements (a=d,d=a,q=2) on every attached
# Ghostty client TTY when tmux switches windows, sessions, pane zoom, or kills
# a pane. Using lowercase `d=a` removes visible placements immediately while
# keeping transmitted texture IDs cached so FocusGained re-places without disk I/O.

command -v tmux >/dev/null 2>&1 || exit 0

for tty in $(tmux list-clients -F '#{client_tty}' 2>/dev/null); do
  if [ -n "$tty" ] && [ -w "$tty" ]; then
    printf '\033_Ga=d,d=a,q=2\033\\' > "$tty" 2>/dev/null || true
  fi
done
