# ryoku-mac

Ryoku OS on an Apple Silicon Mac, on top of [Aurora Silicon](https://aurorasilicon.org)'s Arch Linux ARM.

Ryoku publishes Intel/AMD packages only. This repo holds an installer, a few small patches, and (under Releases) Ryoku's packages rebuilt for ARM. It is unofficial: please report problems here, not to Ryoku or Aurora.

**Status:** runs on one M2 Pro MacBook. Each build is also test-installed on GitHub, in a container with Aurora's own packages, before it is published.

You need about 25 GB free on Linux. The install downloads roughly 2.5 GB.

## Install

1. In macOS, run the Aurora installer and choose **Arch Linux ARM, Minimal**. Keep macOS on the disk.
2. Start Aurora, finish its first-boot setup, and connect to the internet (`nmtui`).
3. Run, as your normal user:

   ```sh
   sudo pacman -Syu --needed git
   git clone https://github.com/khamsakamal48/ryoku-mac.git
   cd ryoku-mac
   ./install.sh
   ```

4. Turn on the speakers with `sudo aurora-speaker-upgrade`, then reboot into Ryoku.
5. For Caelestia, run this inside the Ryoku desktop:

   ```sh
   git clone https://github.com/khamsakamal48/caelestia-ryoku.git
   cd caelestia-ryoku
   ./install.sh
   ```

`./install.sh --dry-run` still downloads the packages and adds the package source, but only prints the steps of Ryoku's installer.

## Things to know

- **Do not run `ryoku track`.** It switches to Ryoku's Intel-only package source.
- **Updates:** use *Update Ryoku* in Ryoku Settings > Updates. It installs the latest release of this repo, which follows Ryoku's stable releases, usually within a day. If a build or its test fails, nothing new is offered.
- Installed before these signed builds existed? Run `git pull`, then `./install.sh` once, to switch to them.
- Aurora owns the boot loader and kernel. The installer does not touch them.
- **Three Hyprland plugins do not work on ARM:** `hyprdrive`, `hyprglass` and `dynamic-cursors`. They need function hooks, which Hyprland only supports on x86_64. Leave them off in Ryoku Settings. The others do not use hooks.
- **Leave the `imgborders` plugin off too.** Hyprland crashed inside it on an M2 Pro when a window opened, which ends the session. The cause is not known yet.
- **The notch:** `aurora-control notch off` keeps the whole desktop below it, and lasts across restarts. Then pick the panel's native size in Ryoku Settings > Displays (3456x2160 on a 16-inch M2 Pro) and log out once. Larger sizes in that list are shrunk to fit, so everything looks smaller.
- **Screen recording** asks which screen, window or region to record each time, and encodes on the CPU.
- Hyprland's plugins only fit the exact Hyprland they were built for. If a system update is refused because of `hyprland=...`, wait a day for this repo's rebuild, run *Update Ryoku*, then try again.
- `Hyprland --verify-config` crashes with Ryoku's config. That is a Hyprland 0.57.2 bug with timers, on every processor.
- Left out: `mangohud` and `edk2-ovmf` (no ARM package) and `broadcom-bt-firmware` (for hardware Macs do not have).

## Undo

`/etc/pacman.conf.before-ryoku` is the original package configuration. Ryoku's installer keeps its own backup of your configs; see its `--uninstall` option.

## Go back to an earlier build

Every release stays online. In `/etc/pacman.conf`, change the `[ryoku]` server from `releases/latest/download` to `releases/download/<release>`, then run:

```sh
sudo pacman -Syy
sudo pacman -S $(comm -12 <(pacman -Qq | sort) <(pacman -Slq ryoku | sort) | sed 's#^#ryoku/#')
```

Change the server back to get updates again.

## How the packages are made

`.github/workflows/build.yml` checks every three hours for a new stable Ryoku release, Hyprland build or companion app. It then builds everything on GitHub's ARM machines (`scripts/ci-build.sh`), with the changes in `patches/` and `packages/`, signs the packages (`scripts/ci-release.sh`), installs them in a clean container with Aurora's packages (`scripts/test-install.sh`), and publishes. A failure opens an issue instead. `.github/workflows/early-warning.yml` tries those changes on Ryoku's unreleased code daily, and opens an issue if they stop fitting. The install test cannot cover graphics, login, sound, sleep or Wi-Fi.

The packages are signed with the key in `ryoku-mac.gpg`; its private half exists only as this repo's `SIGNING_KEY` secret.

`mise` is not built here: it is the project's own ARM release, repackaged by `packages/mise/PKGBUILD`.

Sources: [Ryoku](https://github.com/Ryoku-dev/ryoku) (GPL-3.0-or-later), [ryomanager](https://github.com/Ryoku-dev/ryomanager) (GPL-3.0), [ryotunes](https://github.com/Ryoku-dev/ryotunes) (GPL-3.0), [ryoport](https://github.com/Ryoku-dev/ryoport) (GPL-3.0), [skwd-paper](https://github.com/liixini/skwd-wall) (GPL-3.0-or-later). Each package keeps its own license.
