# My Shell Scripts

![logo](./media/icon.svg)

This is the collection of my shell scripts.

The code here is far from "state of the art" form,
but at least it's supposed to work.

The operation logic of the scripts might not be obvious to anyone but me,
but feel free to take some notes.

## Apps

- **`my-shell-scripts-ctl`** — Install, uninstall, and update this script suite.
- **`my-colortest`** — Preview ANSI text styles, 16-color combinations, and 256-color palettes.
- **`my-git-clone`** — Clone a Git repository (and its companion `.wiki` repo if present) into a `host_-_user_-_repo` directory.
- **`my-helloworld`** — Simple "Hello World" example and template for other scripts.
- **`my-luks-tpm`** — Manage TPM2 keyslots and TPM-sealed passphrases for unlocking LUKS volumes at boot.
- **`my-music-collection-to-phone`** — Copy a music collection for a phone, converting FLAC files to Ogg Vorbis and updating `.m3u8` playlists.
- **`my-music-fix-flac`** — Repair FLAC files in place by stripping ID3/ReplayGain/`LENGTH` tags, normalizing `YYYY-01-01` dates, and lowercasing extensions.
- **`my-prepare-audio-file-to-share`** — Convert an audio file to a sharing preset (`OPUS`, `VORBIS`, `MP3`, or `KEEP`) and embed cover art without modifying the source.
- **`my-time-control`** — Shift the local clock forward or backward by one hour using `Etc/GMT*` timezones, or convert the current timezone to `Etc/GMT*`.
- **`my-vd`** — Download video or audio with `yt-dlp` using simple quality presets (default `1080p`).
- **`my-windows-filenames`** — Check and fix filenames that are invalid on Windows.

## Management

### Install

Make sure that `~/.local/bin` is in the `$PATH` environment variable.

Clone this repository and open it:
```bash
git clone "https://github.com/reasir/my-shell-scripts"
cd my-shell-scripts
```

Run installation script:
```bash
chmod ug+x ./src/my-shell-scripts-ctl.bash
./src/my-shell-scripts-ctl.bash install
```

This will copy the contents of `src/` into `~/.local/bin/my-shell-scripts`,
and create symlinks to the scripts in `~/.local/bin`.
The installed suite control command is `my-shell-scripts-ctl`.

Next, remove the project if no longer needed:
```bash
cd ..
rm -rf ./my-shell-scripts
```


### Uninstall

Just run:
```bash
my-shell-scripts-ctl uninstall
```

This will call installed script that deletes:
* Symlinks in `~/.local/bin`;
* Installation directory `~/.local/bin/my-shell-scripts`
  (including `~/.local/bin/my-shell-scripts/my-shell-scripts-ctl.bash`)

Or, just delete files above manually.


### Update

Clone the repository and cd into it again:
```bash
git clone "https://github.com/reasir/my-shell-scripts"
cd my-shell-scripts
```

Run:
```bash
./src/my-shell-scripts-ctl.bash update
```

The `update` command must be run from a development checkout.
It refuses to run from the installed `my-shell-scripts-ctl` command.
