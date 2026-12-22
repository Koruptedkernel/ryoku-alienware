# Alienware Desk

A desktop tile (`desktopWidget`) for Alienware laptops: CPU and GPU temperature at
a glance, and in the full layout a heat bar for each plus fan speeds, CPU clock
and GPU power. It is read only; the `alienware` Quick settings card in the repo
root has the controls.

![The tile, full layout, Large](assets/preview-widget.png)

## What it runs, reads and writes

- Runs only `alienwarectl status` (listed in `dependencies.commands`), as an argv
  array, every few seconds (setting, 2-60, default 5). It changes nothing.
- Reads nothing else, writes no files, no network, no privileges.
- Needs `alienwarectl` and its daemon: on NixOS this repo's module, on Arch this
  repo's `arch/PKGBUILD` (see the main README).

## Settings

Ryoku Settings > Apps > Add-ons > Alienware Desk:

- **Size**: Small, Medium, Large (default), Extra large. Use this, not the
  tile's resize handle or Ctrl+scroll: the desktop scales a resized tile as a
  picture, while this setting lays the tile out at its real size, so it stays
  sharp.
- **Layout**: full (temperatures, bars, fans, clock, power) or compact
  (temperatures only). The desktop host always asks plugins for `compact`, so
  the tile chooses its own layout.
- **Refresh every**, **Show fan speeds**, **Show GPU power**.

The heat bars do not animate (the tile asks for no frames at rest): dim below
60 C, the theme accent to 85 C, the theme's warning colour above.

A blurry tile with a window open is Ryoku's "Blur and dim behind windows"
(Ryoku Settings > Window style), not the tile.

## Install

From a checkout of this repo:

```sh
ryoku plugin add alienware-desk --yes
ryoku-plugins-place alienware-desk host desktopWidget
ryoku-plugins-place alienware-desk desktopWidget <x> <y>
ryoku-plugins-place alienware-desk enabled true
```

Then drag it where you want it. Updating: `ryoku plugin remove alienware-desk`,
`add` again and re-place (removing drops the placement).

Tested on an Alienware x14 (Arch, Ryoku 2.0.6), where temperatures and fans
come from dell_smm. On models with alienware_wmi (the m18 R2) they come from
there; the tile is not tested on the m18 yet.
