# hid-asus

`hid-asus` for the `0B05:4B42` keyboard (ASUS ProArt P16 H7607BA; the same keyboard is in the ProArt
P14 H7407BA and the Zenbook A16), built with DKMS as `rtx-spark-hid-asus`.

Base: `hid-asus` from NVIDIA's `NV-Kernels` tree (branch `26.04_linux-nvidia`, which already has the
upstream `0B05:4B42` support), as carried by
[LeonMarzollDev/proart-p16-linux](https://github.com/LeonMarzollDev/proart-p16-linux)
`drivers/hid-asus-proart` 1.2. Patches on top (`patches/`):

| Patch | From | What it fixes |
|---|---|---|
| `0002` | Omarchy | registers the keyboard backlight without asus-wmi (x86-only), and sends the OOBE-disable sequence so the backlight stops fading in and out |
| `0003` | Omarchy | host-controlled Fn-lock (`Fn+Esc`), module parameter `fnlock_default` |
| `0004` | Omarchy | OOBE-disable on the ProArt P14 too |
| `0005` | proart-p16-linux | F4 steps the backlight off/1/2/3 and GNOME shows the level |
| `0006` | proart-p16-linux | Fn-lock state as `/sys/bus/hid/devices/*0B05:4B42*/fn_lock` (1 = F1-F12 first, 0 = media keys first) |
| `0007` | this repository | F5/F6 display brightness: the keyboard sends Consumer usages `0x70`/`0x6f`, which `QUIRK_NO_CONSUMER_USAGES` dropped |

`hid-asus.c` and `hid-ids.h` are the patched files; the patches are kept for reference and for
sending upstream.

**Exit condition:** retire this piece once Canonical's RTX Spark kernel carries all of the above
(they need to land in mainline `hid-asus` via linux-input first). The patches leave no fingerprint
in a built module that the installer could test for, so this is checked by hand against the kernel
changelog, not detected.

License: GPL-2.0-or-later, as upstream `hid-asus`.
