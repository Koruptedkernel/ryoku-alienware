# Alienware

A Quick settings card (Quick settings > Extensions) for Alienware laptops,
driving [`alienwarectl`](https://github.com/chr0nzz/omarchy-alienware).

- **Readout:** CPU/GPU temperature, fan RPM, CPU clock.
- **Thermal mode:** every platform profile the firmware offers (cool, quiet,
  balanced, balanced-performance, performance, custom).
- **Fan boost:** Auto / Low / Mid / High / Max per fan (`alienwarectl boost`).
- **Power:** Intel turbo on/off, the current RAPL power limits (read only).
- **Lighting:** the chassis (AW-ELC: power button, logo, light ring) and the
  per-key keyboard, together or separately (All / Chassis / Keys): theme
  accent, preset colours, off; chassis brightness. Keyboard highlights: WASD
  and (m18 R2) the numpad in a highlight colour over the base colour
  (`kbd set-map`); default highlight is the theme accent.
- **Keyboard effects** (firmware, `kbd effect`, needs this repo's module):
  Breathe, Wave, Pulse, Mix pulse (two colours), Rider; Slow / Medium / Fast.
  They use the keyboard colour; highlights return with Static. On the m18 R2
  dual-wave and laser freeze the animation, so the card leaves them out.
- **Rainbow** (software): the firmware's spectrum doesn't work on the m18 R2, so
  `bin/alienware-kbd-rainbow` paints ~10 frames a second through `kbd set-map`, run as
  the user unit `alienware-kbd-rainbow@<speed>.service` (about 12% of one core
  while it runs). Any other keyboard choice stops it.
- **Keyboards:** upstream supports the x15 R2 (Darfon 0d62:babc). The NixOS
  module here finds any Darfon AlienFX APIv5 keyboard by its HID descriptor
  (m18 R2: 0d62:aab1); key maps are in `profiles/` and `docs/KEYMAP-m18r2.txt`.

## What it runs, reads and writes

- Runs only `alienwarectl` (listed in `dependencies.commands`), with argv
  arrays: `status` (every few seconds, only while the card is open),
  `rgb status` and `kbd status` (once), and on an explicit click `profile`,
  `boost`, `turbo`, `rgb set-all`, `rgb brightness`, `rgb off`,
  `kbd set-all`, `kbd set-map`, `kbd off`, `kbd effect`. Keyboard writes go through alienwarectl's root
  daemon (polkit `set-keyboard`); the plugin never opens the keyboard itself.
- Actions run one at a time: the AW-ELC controller wedges if two processes open
  it at once. Don't drive the lighting from OpenRGB at the same time.
- Privileges: none in the plugin. `alienwarectl`'s own root daemon applies
  changes and checks polkit (the active local session is allowed).
- Reads nothing else, writes no files, no network.

## Needs

`alienwarectl` installed with its daemon, D-Bus, polkit and udev files (on
NixOS: this repo's module; on Arch: this repo's `arch/PKGBUILD`, which adds the
same patches; `omarchy-alienware-bin` also works but lacks keyboard discovery
for models other than the x15 R2 and `kbd effect`).

Settings (Ryoku Settings > Apps > Add-ons): refresh interval, show power,
lighting colour list.

## Repository layout

- Plugin (repo root): `manifest.json`, `service/`, `content/`, `assets/`.
  Install or update from a checkout:
  `ryoku plugin remove alienware; ryoku plugin add <dir> --yes`, then place it
  with `ryoku-plugins-place alienware host sidebarCard`,
  `... sidebarCard Plugins 10 Alienware mode_fan`, `... enabled true`
  (removing drops the placement).
- `alienware-desk/`: a second plugin, **Alienware Desk**, a read-only desktop
  tile (CPU/GPU temperature, heat bars, fans, clock, GPU power) that sits on
  the wallpaper beside the card. Its own README covers settings and install
  (`ryoku plugin add alienware-desk --yes` from a checkout).
- `nixos/alienware.nix`: the NixOS module that builds `alienwarectl` v0.3.7
  from source and installs its systemd unit, D-Bus policy, polkit rules and udev
  rule, plus `services.fwupd`. Import it from this flake:

  ```nix
  inputs.ryoku-alienware.url = "github:Koruptedkernel/ryoku-alienware";
  # in your nixosSystem modules:
  inputs.ryoku-alienware.nixosModules.default
  ```

- `arch/PKGBUILD`: the same for Arch: `alienwarectl-ryoku` builds upstream
  v0.3.7 with the patches from `nixos/patches/` and installs the daemon files
  plus the `alienware-lighting-restore` user service. Build it from a checkout
  (it reads the patches and `bin/alienware-lighting-restore` from the repo):

  ```sh
  cd arch && makepkg -si
  sudo systemctl enable --now alienwarectl.service
  systemctl --user enable --now alienware-lighting-restore.service
  ```

Tested on an Alienware m18 R2 (BIOS 1.25.0, AW-ELC 187c:0551) with Ryoku 2.0.2
on NixOS, Orpheus bar style. The Arch package is tested on an Alienware x14
(BIOS 1.30.0, AW-ELC 187c:0550) with Ryoku 2.0.6 on Arch. That model offers no thermal profiles or fan
boost (the card hides those rows), and its keyboard is not per-key: the
backlight is one AW-ELC zone (2) beside the power button (0) and lid logo (1),
which `elc-model-regions.patch` gives alienwarectl as the `keyboard` region.
Its Darfon device (0d62:3740) is only the keyboard's input side.

## Lighting after reboot and resume

The keyboard and chassis controllers forget their colours on power-off and
sometimes on resume. The card saves the last lighting commands it ran
(settings `restoreKbd`, `restoreRgb`, `restoreRgbBrightness`), and the NixOS
module's user service `alienware-lighting-restore` replays them at login and
after every resume (it watches logind's PrepareForSleep). Turn it off per
user with the card setting "Restore lighting after boot and resume", or
system-wide with `services.alienware-lighting-restore.enable = false;`.
Run `alienware-lighting-restore` by hand to replay once.

## More Alienware models

`tools/alienware-lighting-probe` discovers and maps an Alienware laptop's keyboard lighting
and tests its firmware effects, then writes a profile under `profiles/`. Known profiles:
x15 R2 (upstream), m18 R2, x14 (zoned keyboard on the AW-ELC). See [CONTRIBUTING.md](CONTRIBUTING.md) to add yours.
