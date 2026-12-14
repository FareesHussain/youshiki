#!/usr/bin/env bash
# Wait, then send a prompt to the pane of a herdr tab.
# usage: herdr-prompt-at.sh <delay> <tab-name> <text>
#   delay: 90s, 5m, 2h, 4h30m
#   tab-name: tab label, else a pane title match
set -euo pipefail

if [ $# -ne 3 ]; then
  echo "usage: $0 <delay> <tab-name> <text>" >&2
  exit 2
fi
delay=$1 name=$2 text=$3

if [[ ! $delay =~ ^(([0-9]+)h)?(([0-9]+)m)?(([0-9]+)s)?$ || -z $delay ]]; then
  echo "bad delay: $delay" >&2
  exit 2
fi
secs=$(( 10#${BASH_REMATCH[2]:-0} * 3600 + 10#${BASH_REMATCH[4]:-0} * 60 + 10#${BASH_REMATCH[6]:-0} ))

log() { printf '%s %s\n' "$(date '+%F %T')" "$*"; }

log "wait ${secs}s, then send to '$name'"
sleep "$secs"

# Resolve at fire time: the tab may move or gain panes while we wait.
tab_id=$(herdr tab list | jq -r --arg n "$name" 'first(.result.tabs[] | select(.label == $n) | .tab_id) // empty')
if [ -n "$tab_id" ]; then
  pane=$(herdr pane list | jq -r --arg t "$tab_id" 'first(.result.panes[] | select(.tab_id == $t) | .pane_id) // empty')
else
  pane=$(herdr pane list | jq -r --arg n "$name" \
    'first(.result.panes[] | select(((.terminal_title_stripped // "") | ascii_downcase) | contains($n | ascii_downcase)) | .pane_id) // empty')
fi
if [ -z "$pane" ]; then
  log "no herdr tab or pane named '$name'"
  exit 1
fi

herdr pane run "$pane" "$text"
log "sent '$text' to $pane"
