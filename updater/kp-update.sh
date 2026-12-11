#!/bin/bash
# Kob Audio Plugins updater: one updater for every plugin in the bundle.
#
# Runs as the user (LaunchAgent: at login and every 6 hours). Reads manifest.tsv
# from the latest GitHub release, and for each plugin whose build differs from
# the installed one, downloads its zip, checks its SHA-256 and swaps the bundle
# in place. A DAW that has the old one loaded keeps it until it restarts.
#
#   kp-update.sh               check online
#   kp-update.sh --from DIR    install from a local folder holding manifest.tsv
#                              and the zips (the installer uses this)
#
# manifest.tsv, one line per item, tab-separated:
#   kind  name  version  build-hash  file  file-sha256
# kind is vst3, component or updater (this script itself).
set -euo pipefail

FOLDER="Kob Audio Plugins"
APPSUP="${KP_APPSUP:-$HOME/Library/Application Support/$FOLDER}"
PLUGINS="${KP_PLUGIN_DIR:-$HOME/Library/Audio/Plug-Ins}"
STATE="$APPSUP/installed.tsv"
FROM=""
[ "${1:-}" = "--from" ] && FROM="${2:?--from needs a folder}"

BASE="${KP_BASE_URL:-}"
if [ -z "$BASE" ] && [ -f "$APPSUP/update.conf" ]; then
  BASE=$(sed -n 's/^BASE_URL=//p' "$APPSUP/update.conf" | head -1)
fi

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

mkdir -p "$APPSUP"
LOCK="$APPSUP/.lock"
# A lock left by a crash more than an hour ago is stale.
if [ -d "$LOCK" ] && [ -n "$(find "$LOCK" -maxdepth 0 -mmin +60 2>/dev/null)" ]; then rmdir "$LOCK" 2>/dev/null || true; fi
mkdir "$LOCK" 2>/dev/null || { log "another update is running"; exit 0; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; rmdir "$LOCK" 2>/dev/null || true' EXIT

fetch() {  # fetch <file> <dest> <max seconds>
  if [ -n "$FROM" ]; then cp "$FROM/$1" "$2"
  else /usr/bin/curl -fsSL --max-time "$3" -o "$2" "$BASE/$1"; fi
}

if [ -z "$FROM" ] && [ -z "$BASE" ]; then log "no update address configured"; exit 0; fi
if ! fetch manifest.tsv "$tmp/manifest.tsv" 30 2>/dev/null; then
  log "could not read the manifest (offline?)"; exit 0
fi

touch "$STATE"
installed_hash() { awk -F'\t' -v k="$1" -v n="$2" '$1==k && $2==n {print $3}' "$STATE"; }
set_state() {  # set_state kind name hash version
  { awk -F'\t' -v k="$1" -v n="$2" '!($1==k && $2==n)' "$STATE"; printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4"; } > "$STATE.new"
  mv "$STATE.new" "$STATE"
}
sha() { /usr/bin/shasum -a 256 "$1" | awk '{print $1}'; }

swap() {  # copy next to the old bundle, then rename over it
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  rm -rf "$dst.updating" "$dst.old"
  /usr/bin/ditto "$src" "$dst.updating"
  /usr/bin/xattr -cr "$dst.updating" 2>/dev/null || true
  [ -e "$dst" ] && mv "$dst" "$dst.old"
  mv "$dst.updating" "$dst"
  rm -rf "$dst.old"
}

updated=(); failed=0; au_changed=0
while IFS=$'\t' read -r kind name version hash file filesha <&3; do
  [ -z "${kind:-}" ] && continue
  case "$kind" in \#*) continue ;; esac
  # Reject anything that could escape the plug-in folders.
  if ! [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._+-]*$ && "$file" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ \
          && "$hash" =~ ^[0-9a-f]{64}$ && "$filesha" =~ ^[0-9a-f]{64}$ ]]; then
    log "skipping malformed manifest line: $kind $name"; failed=1; continue
  fi
  [ "$(installed_hash "$kind" "$name")" = "$hash" ] && continue

  case "$kind" in
    vst3)      dst="$PLUGINS/VST3/$FOLDER/$name.vst3" ;;
    component) dst="$PLUGINS/Components/$name.component" ;;
    updater)   dst="$APPSUP/kp-update.sh" ;;
    *) log "unknown kind '$kind' for $name"; failed=1; continue ;;
  esac

  if ! fetch "$file" "$tmp/$file" 300 2>/dev/null; then log "$name: download failed"; failed=1; continue; fi
  if [ "$(sha "$tmp/$file")" != "$filesha" ]; then log "$name: checksum mismatch, skipped"; failed=1; continue; fi

  if [ "$kind" = updater ]; then
    # Takes effect next run. Refuse a script that doesn't even parse.
    if ! /bin/bash -n "$tmp/$file"; then log "updater: new script doesn't parse, skipped"; failed=1; continue; fi
    install -m 755 "$tmp/$file" "$dst.new" && mv "$dst.new" "$dst"
    set_state "$kind" "$name" "$hash" "$version"; log "updater: installed $version"; continue
  fi

  rm -rf "$tmp/x"; mkdir "$tmp/x"
  /usr/bin/ditto -x -k "$tmp/$file" "$tmp/x"
  src="$tmp/x/$(basename "$dst")"
  if [ ! -f "$src/Contents/Info.plist" ]; then log "$name: download has no $(basename "$dst")"; failed=1; continue; fi
  swap "$src" "$dst"
  set_state "$kind" "$name" "$hash" "$version"
  [ "$kind" = component ] && au_changed=1
  updated+=("$name $version"); log "$name ($kind): installed $version"
done 3< "$tmp/manifest.tsv"

[ "$au_changed" = 1 ] && { killall -9 AudioComponentRegistrar >/dev/null 2>&1 || true; }

if [ ${#updated[@]} -eq 0 ]; then
  [ "$failed" = 0 ] && log "up to date" || log "nothing new installed"
elif [ -z "$FROM" ] && [ -z "${KP_NO_NOTIFY:-}" ]; then
  list=$(printf '%s, ' "${updated[@]}"); list="${list%, }"
  /usr/bin/osascript -e "display notification \"$list. Restart Live to use the new versions.\" with title \"$FOLDER updated\"" >/dev/null 2>&1 || true
fi
exit "$failed"
