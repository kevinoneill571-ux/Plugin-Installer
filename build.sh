#!/bin/bash
# Builds ~/Desktop/Kob-Audio-Plugins.zip: a double-click installer for friends.
#
# - Takes the latest builds from your installed plugin folders.
# - VST3s install into /Library/Audio/Plug-Ins/VST3/Kob Audio Plugins/
#   (Ableton shows that as one folder in its Plug-ins sidebar).
# - AU-only plugins go straight into /Library/Audio/Plug-Ins/Components/,
#   because macOS doesn't look in subfolders there for Audio Units.
# - Removes any older top-level copies, so plugins don't appear twice.
# - Plugins named in exclude.local.txt (one name per line, kept out of git)
#   are never shipped. The build refuses to run without that file.
#
# Usage: ./build.sh   (edit AU_ONLY / M4L below to change what ships)
set -euo pipefail

FOLDER="Kob Audio Plugins"
VERSION="$(date +%Y.%m.%d)"
SRC="$HOME/Library/Audio/Plug-Ins"
HERE="$(cd "$(dirname "$0")" && pwd)"
EXCLUDE_FILE="$HERE/exclude.local.txt"         # private names never shipped (gitignored)
[[ -f "$EXCLUDE_FILE" ]] || { echo "Missing $EXCLUDE_FILE (create it, even empty) - refusing to build." >&2; exit 1; }
EXCLUDE=(); while IFS= read -r line || [[ -n "$line" ]]; do [[ -n "${line// }" && "$line" != \#* ]] && EXCLUDE+=("$line"); done < "$EXCLUDE_FILE"
AU_ONLY=("MPC1000 A01")                        # plugins that only exist as AU
M4L=("$HOME/Claude Apps/RipCord/RipCord.amxd"
     "$HOME/Claude Apps/Crate-Digger/live/Crate-Digger.amxd")
OUT="$HOME/Desktop/Kob-Audio-Plugins.zip"

W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
mkdir -p "$W/root/VST3/$FOLDER" "$W/root/Components" "$W/scripts" "$W/res"

is_excluded() { local n; for n in ${EXCLUDE[@]+"${EXCLUDE[@]}"}; do [[ "$1" == "$n" ]] && return 0; done; return 1; }

VST_NAMES=(); AU_NAMES=()
for p in "$SRC/VST3/"*.vst3; do
  n="$(basename "$p" .vst3)"; is_excluded "$n" && continue
  ditto "$p" "$W/root/VST3/$FOLDER/$n.vst3"; VST_NAMES+=("$n")
done
for n in "${AU_ONLY[@]}"; do
  is_excluded "$n" && continue
  ditto "$SRC/Components/$n.component" "$W/root/Components/$n.component"; AU_NAMES+=("$n")
done

# postinstall: drop old top-level VST3 copies from earlier installers, clear quarantine, refresh AUs
{
  echo '#!/bin/sh'
  echo 'P=/Library/Audio/Plug-Ins'
  for n in "${VST_NAMES[@]}"; do printf 'rm -rf "$P/VST3/%s.vst3"\n' "$n"; done
  printf 'xattr -dr com.apple.quarantine "$P/VST3/%s" 2>/dev/null\n' "$FOLDER"
  for n in "${AU_NAMES[@]}"; do printf 'xattr -dr com.apple.quarantine "$P/Components/%s.component" 2>/dev/null\n' "$n"; done
  echo 'killall -9 AudioComponentRegistrar 2>/dev/null'
  echo 'exit 0'
} > "$W/scripts/postinstall"
chmod +x "$W/scripts/postinstall"

xattr -cr "$W/root" 2>/dev/null || true
pkgbuild --analyze --root "$W/root" "$W/comp.plist" >/dev/null
count=$(/usr/libexec/PlistBuddy -c Print "$W/comp.plist" | grep -c RootRelativeBundlePath)
for ((i=0; i<count; i++)); do
  /usr/libexec/PlistBuddy -c "Add :$i:BundleIsRelocatable bool false" "$W/comp.plist" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Set :$i:BundleIsRelocatable false" "$W/comp.plist"
done
COPYFILE_DISABLE=1 pkgbuild --quiet --root "$W/root" --component-plist "$W/comp.plist" \
  --scripts "$W/scripts" --install-location /Library/Audio/Plug-Ins \
  --identifier org.kobaudio.pluginbundle --version "$VERSION" "$W/plugins.pkg"

join() { local IFS=,; echo "$*" | sed 's/,/, /g'; }
cat > "$W/res/welcome.txt" <<EOF
This installs test plugins for Ableton Live (version $VERSION).

VST3 (in a "$FOLDER" folder): $(join "${VST_NAMES[@]}")
Audio Unit: $(join "${AU_NAMES[@]}")

Requires an Apple Silicon Mac (M1 or newer).

When it's done, open Ableton Live, go to Settings > Plug-Ins, make sure "Use VST3 Plug-in System Folders" and "Use Audio Units v2" are on, and click Rescan.
EOF
cat > "$W/dist.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>$FOLDER</title>
  <welcome file="welcome.txt" mime-type="text/plain"/>
  <options customize="never" require-scripts="false" hostArchitectures="arm64"/>
  <domains enable_localSystem="true"/>
  <choices-outline><line choice="default"/></choices-outline>
  <choice id="default" title="$FOLDER"><pkg-ref id="org.kobaudio.pluginbundle"/></choice>
  <pkg-ref id="org.kobaudio.pluginbundle" version="$VERSION" onConclusion="none">plugins.pkg</pkg-ref>
</installer-gui-script>
EOF
D="$W/zip/$FOLDER"; mkdir -p "$D/Max for Live"
productbuild --quiet --distribution "$W/dist.xml" --resources "$W/res" --package-path "$W" "$D/Install $FOLDER.pkg"
for m in "${M4L[@]}"; do cp "$m" "$D/Max for Live/"; done

cat > "$D/READ ME FIRST.txt" <<EOF
$FOLDER for Ableton Live (Mac, Apple Silicon M1 or newer), version $VERSION
=====================================================================

INSTALL (about a minute, no Terminal needed)

1. Double-click "Install $FOLDER.pkg".
2. Your Mac will say it can't open it, because I'm not a registered Apple developer.
   Click "Done" (or "OK").
3. Open System Settings > Privacy & Security. Scroll down to the message about
   "Install $FOLDER.pkg" and click "Open Anyway". Enter your Mac password.
4. The installer opens. Click Continue > Install, and enter your password when asked.
5. In Ableton Live: Settings > Plug-Ins. Turn on "Use VST3 Plug-in System Folders"
   and "Use Audio Units v2", then click Rescan.

Updating from an earlier version? Just run the new installer. It replaces the old copies.

WHERE TO FIND THEM IN LIVE
  Plug-ins > VST3 > $FOLDER: $(join "${VST_NAMES[@]}")
  Plug-ins > Audio Units:  $(join "${AU_NAMES[@]}")
  Max for Live (in the "Max for Live" folder here): drag the .amxd files onto a track.
    Needs Live Suite or Max for Live.

Let me know what you think, and tell me if anything doesn't load!
EOF

xattr -cr "$W/zip" 2>/dev/null || true
rm -f "$OUT"
(cd "$W/zip" && COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "$FOLDER" "$OUT")
echo "Built $OUT ($(du -h "$OUT" | cut -f1)), version $VERSION"
echo "VST3: ${VST_NAMES[*]}"; echo "AU: ${AU_NAMES[*]}"
