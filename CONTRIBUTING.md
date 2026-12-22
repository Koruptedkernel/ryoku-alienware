# Adding your Alienware laptop

The keyboard lighting here was mapped on an m18 R2 by hand. `tools/alienware-lighting-probe`
runs the same tests as a guided script, so you can map your own Alienware laptop and send the
result back as a profile.

## What you need

- Linux with `alienwarectl` running, from this repo's NixOS module (it includes the
  patches for model discovery and `kbd effect`). On Arch, `omarchy-alienware-bin` gives the
  upstream `alienwarectl`: `detect` and `map` work there if your keyboard is the x15 R2's,
  but effects need the patch (`nixos/patches/kbd-effect.patch`).
- Python 3 (standard library only).
- A second keyboard, just in case: lighting commands go to the same USB interface the
  built-in keyboard types through.

No root needed: the script only talks to `alienwarectl`, whose daemon checks polkit. It
writes nothing but the profile file, and on exit, Ctrl-C included, it clears effects and paints
the keyboard plain cyan (`--restore <hex>` picks another colour).

## Run it

```sh
tools/alienware-lighting-probe detect          # read-only hardware report
tools/alienware-lighting-probe all             # detect + map + effects, writes profiles/<model>.json
tools/alienware-lighting-probe map --baseline profiles/m18-r2.json   # start from a closer model
```

What it asks:

1. **Row pattern.** Each row of the baseline map gets its own colour; indices it doesn't use are
   white. Do the rows match, and which keys are white?
2. **Landmarks.** About 20 named keys light up white. Exactly those?
3. **Labels.** Keys that differ between models (Home/End/Del, media, Page/arrow keys, Fn,
   Super...) light one at a time. Press Enter if the name fits, or type the real label.
4. **Wide keys.** Two-LED keys show red on one half, blue on the other.
5. **Extras.** Indices the baseline doesn't know, a block at a time ("did anything light?"),
   then one at a time: type what's printed on the lit key (`kp_7`, `prtsc`...). Typing a
   label you already used records that key's second LED.
6. **Effects.** Each firmware effect runs; answer works / frozen / nothing. Frozen ones are
   cleared and you're asked whether the keyboard recovered.

If rows or landmarks don't match, it falls back to probing every index one at a time.

## Send it back

Open a pull request adding `profiles/<model>.json`, or attach the file to an issue. Mention
anything odd (keys that never lit, effects that behaved strangely). If your keyboard isn't
detected at all, run `detect` and paste its output in an issue: it lists the HID devices and
their report descriptors, which is what support needs.

## Profile format (schema 1)

- `model`, `boardName`, `bios`, `date`; `hid`: the Darfon/Alienware HID nodes with their
  report descriptors.
- `keyboard.keys`: wire index → key name; `keyboard.secondLed`: index → index of the same
  key's second LED; `keyboard.holes`: indices that light nothing; `keyboard.verified`: what was
  checked and what differed from the baseline.
- `effects`: per effect, `result` (`works` / `freezes` / `no-change` / `error`), `tempo`,
  `notes`.
- `chassis`, `platform`: AW-ELC regions, platform profiles, Dell/Alienware hwmon drivers.

`profiles/x15-r2.json` comes from upstream's map (chr0nzz/omarchy-alienware, MIT);
`profiles/m18-r2.json` was mapped on real hardware with these tests.
