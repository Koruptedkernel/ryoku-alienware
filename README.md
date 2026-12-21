# Alienware

A Quick settings card (Quick settings > Extensions) for Alienware laptops,
driving [`alienwarectl`](https://github.com/chr0nzz/omarchy-alienware).

- **Readout:** CPU/GPU temperature, fan RPM, CPU clock.
- **Thermal mode:** every platform profile the firmware offers (cool, quiet,
  balanced, balanced-performance, performance, custom).
- **Fan boost:** Auto / Low / Mid / High / Max per fan (`alienwarectl boost`).
- **Power:** Intel turbo on/off, the current RAPL power limits (read only).
- **Lighting:** all AW-ELC regions (power button, logo, light ring) to the
  theme accent or a preset colour, brightness, off.

## What it runs, reads and writes

- Runs only `alienwarectl` (listed in `dependencies.commands`), with argv
  arrays: `status` (every few seconds, only while the card is open),
  `rgb status` (once), and on an explicit click `profile`, `boost`, `turbo`,
  `rgb set-all`, `rgb brightness`, `rgb off`.
- Actions run one at a time: the AW-ELC controller wedges if two processes open
  it at once. Don't drive the lighting from OpenRGB at the same time.
- Privileges: none in the plugin. `alienwarectl`'s own root daemon applies
  changes and checks polkit (the active local session is allowed).
- Reads nothing else, writes no files, no network.

## Needs

`alienwarectl` installed with its daemon, D-Bus, polkit and udev files (on
NixOS: a module packaging omarchy-alienware; on Arch: `omarchy-alienware-bin`).

Settings (Ryoku Settings > Apps > Add-ons): refresh interval, show power,
lighting colour list.

## Repository layout

- Plugin (repo root): `manifest.json`, `service/`, `content/`, `assets/`.
  Install or update from a checkout:
  `ryoku plugin remove alienware; ryoku plugin add <dir> --yes`, then place it
  with `ryoku-plugins-place alienware host sidebarCard`,
  `... sidebarCard Plugins 10 Alienware mode_fan`, `... enabled true`
  (removing drops the placement).
- `nixos/alienware.nix`: the NixOS module that builds `alienwarectl` v0.3.7
  from source and installs its systemd unit, D-Bus policy, polkit rules and udev
  rule, plus `services.fwupd`. Import it from this flake:

  ```nix
  inputs.ryoku-alienware.url = "github:Koruptedkernel/ryoku-alienware";
  # in your nixosSystem modules:
  inputs.ryoku-alienware.nixosModules.default
  ```

Tested on an Alienware m18 R2 (BIOS 1.25.0, AW-ELC 187c:0551) with Ryoku 2.0.2
on NixOS, Orpheus bar style.
