#!/bin/bash
# Removes Kob Audio Plugins and their updater for this user. No password needed.
FOLDER="Kob Audio Plugins"
LABEL="org.kobaudio.pluginbundle.updater"
APPSUP="$HOME/Library/Application Support/$FOLDER"
PLUG="$HOME/Library/Audio/Plug-Ins"

launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
if [ -f "$APPSUP/installed.tsv" ]; then
  while IFS=$'\t' read -r kind name _; do
    [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._+-]*$ ]] || continue
    [ "$kind" = component ] && rm -rf "$PLUG/Components/$name.component"
  done < "$APPSUP/installed.tsv"
fi
rm -rf "$PLUG/VST3/$FOLDER" "$APPSUP"
killall -9 AudioComponentRegistrar >/dev/null 2>&1
echo "$FOLDER removed. Rescan plug-ins in Live."
