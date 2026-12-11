#!/bin/bash
# Publishes dist/ (made by ./build.sh) as the latest GitHub release of
# $UPDATE_REPO. Installed copies pick it up within ~6 hours (or at next login).
# Only plug-ins whose builds changed are downloaded.
#
# The release is public: anyone with the link can download every file in it.
#   ./release.sh ["What changed"]
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HERE/settings.sh"
DIST="$HERE/dist"
[ -f "$DIST/manifest.tsv" ] || { echo "No dist/manifest.tsv: run ./build.sh first." >&2; exit 1; }
VERSION=$(cat "$DIST/version.txt")
NOTES="${1:-$FOLDER $VERSION}"

echo "About to publish $FOLDER $VERSION to github.com/$UPDATE_REPO (public):"
awk -F'\t' '$1!="updater" {printf "  %-9s %-16s %s\n", $1, $2, $3}' "$DIST/manifest.tsv"
read -r -p "Type 'publish' to continue: " ok
[ "$ok" = publish ] || { echo "Cancelled."; exit 1; }

assets=(); while IFS=$'\t' read -r _ _ _ _ file _; do assets+=("$DIST/$file"); done < "$DIST/manifest.tsv"
gh release create "v$VERSION" --repo "$UPDATE_REPO" --title "$FOLDER $VERSION" --notes "$NOTES" --latest \
  "$DIST/manifest.tsv" "$DIST/version.txt" "$DIST/Kob-Audio-Plugins.zip" "${assets[@]}"
echo "Published. Friends' copies update within 6 hours."
