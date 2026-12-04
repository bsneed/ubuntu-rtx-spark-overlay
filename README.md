# ubuntu-rtx-spark-overlay

Fills the gaps in Ubuntu's official support for NVIDIA RTX Spark laptops. This is an overlay on
Canonical's stack, never a replacement for it.

**Start with Canonical's guide:**
[Install Ubuntu on RTX Spark](https://ubuntu.com/docs/nvidia-workstation/how-to/rtx-spark/).
Install their image, finish their post-install steps, then run this.

## Rules

1. **Canonical owns the platform.** This repository never touches the kernel, the NVIDIA driver,
   apt sources or pins, or dpkg diversions. If something needs one of those, it gets reported to
   Canonical instead.
2. **Fill gaps only.** Each piece checks for its own hardware and does nothing on other laptops.
3. **Every piece has an exit condition.** Its README says which upstream change retires it. The
   goal is for this repository to shrink.
4. **Fixes go upstream too.** Anything that belongs in the kernel or a distro package is sent
   there; carrying it here is a stopgap.

## Install

```sh
./install.sh --check      # what applies to this laptop; changes nothing
./install.sh              # install it (asks for sudo; don't run it with sudo)
./install.sh --uninstall  # remove every piece, back to Canonical's stack
```

Safe to run again: a piece that is already in place is left alone.

## Pieces

| Piece | Hardware | Fixes | Retired when |
|---|---|---|---|
| [`hid-asus`](drivers/hid-asus) | keyboard `0B05:4B42` (ASUS ProArt P16 H7607BA, ProArt P14, Zenbook A16) | keyboard backlight levels, Fn-lock, F5/F6 display brightness | Canonical's kernel carries the patches |
| [`asus-atkd`](drivers/asus-atkd) | ASUS firmware with `\_SB.ATKD` (ProArt P16; likely other ASUS RTX Spark laptops) | GNOME power modes (fan modes), battery charge limit ("Preserve battery health") | Canonical's kernel builds `asus-wmi` on arm64; skipped already when another driver provides power modes |

## Tested on

| Laptop | Image | Kernel |
|---|---|---|
| ASUS ProArt P16 H7607BA, 128 GB, BIOS 305 | RTX Spark Concept rc4 | 7.0.0-2024-nvidia-bos |

## Tests

```sh
bash tests/run.sh
```

Nothing in the tests touches the machine: each one runs in a temp directory against stand-ins for
sudo, DKMS and the rest. The C logic of `asus-atkd` is tested in userspace (needs `cc`), and where
the running kernel's headers are installed the module is also built with warnings as errors.

## Credits

This repository stands on [Leon Marzoll](https://github.com/LeonMarzollDev)'s work in
[proart-p16-linux](https://github.com/LeonMarzollDev/proart-p16-linux), the first thorough bring-up
of Linux on the ProArt P16. From there:

- the `hid-asus` driver this repository builds: Leon's DKMS package, including his patches `0005`
  (backlight levels) and `0006` (Fn-lock in sysfs);
- the hardware research in his `docs/` that told us where to look;
- his `tools/key-events.py`, which found the brightness-key bug fixed in `0007`.

Fixes made here go back to his repository as well. Patches `0002`-`0004` come from the
[Omarchy](https://github.com/omacom/omarchy-pkgs) project.

## License

GPL-2.0-or-later (see [LICENSE](LICENSE)), the same as the kernel's `hid-asus` that
`drivers/hid-asus` is derived from.
