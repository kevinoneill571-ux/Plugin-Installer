# Plugin Installer

Packages my audio plugins into one zip I can email to a friend, and keeps them up to date afterwards. The zip contains a double-click macOS installer, my Max for Live devices and a plain-English readme. Installing needs no Terminal commands.

## What it does

`build.sh` takes the latest builds from `~/Library/Audio/Plug-Ins` and makes `~/Desktop/Kob-Audio-Plugins.zip` containing:

- **Install Kob Audio Plugins.pkg**: puts the plugins in the signed-in user's folders:
  - VST3s → `~/Library/Audio/Plug-Ins/VST3/Kob Audio Plugins/`, so Ableton Live shows them as one folder in its Plug-ins sidebar.
  - AU-only plugins → `~/Library/Audio/Plug-Ins/Components/`. macOS doesn't look for Audio Units in subfolders.
  - Sets up the **updater** (below).
  - Removes copies that earlier versions of this installer put in `/Library`, so nothing appears twice in Live, and refreshes the Audio Unit cache.
- **Max for Live/**: the `.amxd` devices.
- **READ ME FIRST.txt**: install steps for the person receiving it.

It also fills `dist/` (not committed) with the files a release needs: one zip per plugin, `manifest.tsv`, the updater script and the friend zip.

The installer isn't signed with an Apple Developer ID. The first time it's opened, macOS blocks it. The recipient approves it once in **System Settings → Privacy & Security → Open Anyway**.

## Updates: one updater for every plugin

The same mechanism Lumen EQ uses, generalised to the whole bundle.

- `updater/kp-update.sh` runs as the user from a LaunchAgent (`org.kobaudio.pluginbundle.updater`) at login and every 6 hours.
- It reads `manifest.tsv` from the latest release of `UPDATE_REPO` on GitHub. Each line is `kind  name  version  build-hash  file  sha256`.
- A plugin is downloaded only when its **build hash** (a fingerprint of every file in the bundle) differs from the installed one, so a rebuild ships even if its version number wasn't bumped.
- Each zip's SHA-256 is checked, then the bundle is swapped in place. A DAW with the old one loaded keeps it until restart. A notification says what changed.
- The updater updates itself too: it's listed in the manifest as kind `updater`.
- Offline, it does nothing. A bad download or a malformed manifest line skips just that plugin.
- Log: `~/Library/Logs/KobAudioPlugins-updater.log`. State: `~/Library/Application Support/Kob Audio Plugins/installed.tsv`.
- **Uninstall Kob Audio Plugins.command** in that support folder removes the plugins and the updater.

Max for Live devices aren't auto-updated; they're dragged in by hand.

## Usage

```bash
./build.sh                       # build the zip and dist/
./release.sh "What changed"      # publish dist/ as the latest GitHub release
```

`release.sh` lists what it will publish and asks you to type `publish`. **Releases are public**: anyone with the link can download every plugin in them.

Settings in `settings.sh` (`FOLDER`, `UPDATE_REPO`) and at the top of `build.sh`:

| Setting | Meaning |
| --- | --- |
| `FOLDER` | Name of the installed VST3 folder, the installer and the support folder |
| `UPDATE_REPO` | GitHub repo whose latest release the updater reads |
| `AU_ONLY` | Plugins that only exist as Audio Units |
| `M4L` | Max for Live devices to include |

Plugins that must never be shipped go in `exclude.local.txt`, one name per line. That file isn't committed (it's in `.gitignore`). The build refuses to run without it; an empty file is fine. Excluded plugins never reach `dist/`, so they're never released either.

Don't run the installer on the Mac you build on: it would add a second copy of every plugin next to your development builds.

Requires macOS with Xcode command line tools (`pkgbuild`, `productbuild`) and, for releases, a signed-in `gh`. The plugins themselves currently need Apple Silicon.
