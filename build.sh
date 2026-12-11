#!/bin/bash
# Builds ~/Desktop/Kob-Audio-Plugins.zip: a double-click installer for friends,
# and dist/: the update files that ./release.sh publishes.
#
# - Takes the latest builds from your installed plugin folders.
# - Installs for the signed-in user, so the updater can replace plug-ins later
#   without a password:
#     VST3s    -> ~/Library/Audio/Plug-Ins/VST3/Kob Audio Plugins/
#                 (Ableton shows that as one folder in its Plug-ins sidebar)
#     AU-only  -> ~/Library/Audio/Plug-Ins/Components/
#                 (macOS doesn't look in subfolders there for Audio Units)
# - Sets up one background updater for every plugin (see updater/kp-update.sh).
# - Removes copies that earlier installers put in /Library, so nothing shows twice.
# - Plugins named in exclude.local.txt (one name per line, kept out of git)
#   are never shipped. The build refuses to run without that file.
#
# Usage: ./build.sh   (edit AU_ONLY / M4L below to change what ships;
#                      OUT=/path/to.zip ./build.sh to write the zip elsewhere)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HERE/settings.sh"
VERSION="$(date +%Y.%m.%d.%H%M)"
SRC="${SRC:-$HOME/Library/Audio/Plug-Ins}"
EXCLUDE_FILE="$HERE/exclude.local.txt"         # private names never shipped (gitignored)
[[ -f "$EXCLUDE_FILE" ]] || { echo "Missing $EXCLUDE_FILE (create it, even empty) - refusing to build." >&2; exit 1; }
EXCLUDE=(); while IFS= read -r line || [[ -n "$line" ]]; do [[ -n "${line// }" && "$line" != \#* ]] && EXCLUDE+=("$line"); done < "$EXCLUDE_FILE"
AU_ONLY=("MPC1000 A01")                        # plugins that only exist as AU
M4L=("$HOME/Claude Apps/RipCord/RipCord.amxd"
     "$HOME/Claude Apps/Crate-Digger/live/Crate-Digger.amxd")
OUT="${OUT:-$HOME/Desktop/Kob-Audio-Plugins.zip}"
DIST="$HERE/dist"

W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
PAY="$W/payload"                               # -> /Library/Application Support/$FOLDER
mkdir -p "$PAY" "$W/b" "$W/scripts" "$W/res"
rm -rf "$DIST"; mkdir -p "$DIST"

is_excluded() { local n; for n in ${EXCLUDE[@]+"${EXCLUDE[@]}"}; do [[ "$1" == "$n" ]] && return 0; done; return 1; }
sha() { shasum -a 256 "$1" | awk '{print $1}'; }
# Fingerprint of a bundle's contents: changes whenever any file in it does,
# even if the plug-in's version number wasn't bumped.
tree_hash() { (cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256) | shasum -a 256 | awk '{print $1}'; }
zip_name() { printf '%s' "$1" | tr -c 'A-Za-z0-9._+-' '-'; }

add() {  # add <kind> <name> <bundle path>
  local kind="$1" name="$2" path="$3" ver file
  [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._+-]*$ ]] || { echo "Plugin name '$name' has characters the updater refuses." >&2; exit 1; }
  ver=$(plutil -extract CFBundleShortVersionString raw "$path/Contents/Info.plist" 2>/dev/null || echo "?")
  file="$(zip_name "$name").$kind.zip"
  xattr -cr "$path" 2>/dev/null || true
  COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "$path" "$DIST/$file"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$kind" "$name" "$ver" "$(tree_hash "$path")" "$file" "$(sha "$DIST/$file")" >> "$DIST/manifest.tsv"
}

VST_NAMES=(); AU_NAMES=()
for p in "$SRC/VST3/"*.vst3; do
  n="$(basename "$p" .vst3)"; is_excluded "$n" && continue
  ditto "$p" "$W/b/$n.vst3"; add vst3 "$n" "$W/b/$n.vst3"; VST_NAMES+=("$n")
done
for n in "${AU_ONLY[@]}"; do
  is_excluded "$n" && continue
  ditto "$SRC/Components/$n.component" "$W/b/$n.component"; add component "$n" "$W/b/$n.component"; AU_NAMES+=("$n")
done
cp "$HERE/updater/kp-update.sh" "$DIST/kp-update.sh"
S=$(sha "$DIST/kp-update.sh")
printf 'updater\tkp-update.sh\t%s\t%s\tkp-update.sh\t%s\n' "$VERSION" "$S" "$S" >> "$DIST/manifest.tsv"
echo "$VERSION" > "$DIST/version.txt"

# Installer payload: the updater, its settings, and the same files a release has.
install -m 755 "$HERE/updater/kp-update.sh" "$PAY/kp-update.sh"
install -m 755 "$HERE/updater/Uninstall.command" "$PAY/Uninstall.command"
echo "BASE_URL=$BASE_URL" > "$PAY/update.conf"
ditto "$DIST" "$PAY/dist"
install -m 755 "$HERE/updater/postinstall" "$W/scripts/postinstall"

xattr -cr "$PAY" 2>/dev/null || true
COPYFILE_DISABLE=1 pkgbuild --quiet --root "$PAY" --scripts "$W/scripts" \
  --install-location "/Library/Application Support/$FOLDER" \
  --identifier org.kobaudio.pluginbundle --version "$VERSION" "$W/plugins.pkg"

join() { local IFS=,; echo "$*" | sed 's/,/, /g'; }
AU_LIST=$(join ${AU_NAMES[@]+"${AU_NAMES[@]}"})
cat > "$W/res/welcome.txt" <<EOF
This installs test plugins for Ableton Live (version $VERSION).

VST3 (in a "$FOLDER" folder): $(join "${VST_NAMES[@]}")
Audio Unit: $AU_LIST

They update themselves in the background, so you only need to run this once.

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

UPDATES
  The plugins update themselves. A small background helper checks for new
  versions when you log in and every 6 hours. When it installs one, you'll
  see a notification: restart Live to use it. Your Live Sets keep working.
  (The Max for Live devices don't update this way: grab them from a new zip.)

WHERE TO FIND THEM IN LIVE
  Plug-ins > VST3 > $FOLDER: $(join "${VST_NAMES[@]}")
  Plug-ins > Audio Units:  $AU_LIST
  Max for Live (in the "Max for Live" folder here): drag the .amxd files onto a track.
    Needs Live Suite or Max for Live.

UNINSTALL
  Double-click "Uninstall $FOLDER.command" in
  your home folder > Library > Application Support > $FOLDER.

Let me know what you think, and tell me if anything doesn't load!
EOF

xattr -cr "$W/zip" 2>/dev/null || true
rm -f "$OUT"
(cd "$W/zip" && COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "$FOLDER" "$OUT")
cp "$OUT" "$DIST/Kob-Audio-Plugins.zip"
echo "Built $OUT ($(du -h "$OUT" | cut -f1)), version $VERSION"
echo "VST3: ${VST_NAMES[*]}"; echo "AU: $AU_LIST"
echo "Update files in $DIST. Publish them with ./release.sh"
