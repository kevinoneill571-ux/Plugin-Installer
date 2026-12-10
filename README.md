# Plugin Installer

Packages my audio plugins into one zip I can email to a friend. It contains a double-click macOS installer, my Max for Live devices and a plain-English readme. Installing needs no Terminal commands.

## What it does

`build.sh` takes the latest builds from `~/Library/Audio/Plug-Ins` and makes `~/Desktop/Kob-Audio-Plugins.zip` containing:

- **Install Kob Audio Plugins.pkg**: puts the plugins in place:
  - VST3s → `/Library/Audio/Plug-Ins/VST3/Kob Audio Plugins/`, so Ableton Live shows them as one folder in its Plug-ins sidebar.
  - AU-only plugins → `/Library/Audio/Plug-Ins/Components/`. macOS doesn't look for Audio Units in subfolders.
  - Removes older loose copies of the same plugins, clears the download quarantine flag and refreshes the Audio Unit cache.
- **Max for Live/**: the `.amxd` devices.
- **READ ME FIRST.txt**: install steps for the person receiving it.

The installer isn't signed with an Apple Developer ID. The first time it's opened, macOS blocks it. The recipient approves it once in **System Settings → Privacy & Security → Open Anyway**. Plugins put in place by Installer aren't quarantined, so they load in Live straight away.

## Usage

```bash
./build.sh
```

Settings at the top of `build.sh`:

| Setting | Meaning |
| --- | --- |
| `FOLDER` | Name of the installed VST3 folder and the installer |
| `AU_ONLY` | Plugins that only exist as Audio Units |
| `M4L` | Max for Live devices to include |

Plugins that must never be shipped go in `exclude.local.txt`, one name per line. That file isn't committed (it's in `.gitignore`). The build refuses to run without it; an empty file is fine.

Requires macOS with Xcode command line tools (`pkgbuild`, `productbuild`). The plugins themselves currently need Apple Silicon.
