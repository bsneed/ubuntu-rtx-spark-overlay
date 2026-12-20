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
./install.sh --check      # what applies to this laptop, and what would be removed; changes nothing
./install.sh              # install it (asks for sudo; don't run it with sudo)
./install.sh --uninstall  # remove every piece, back to Canonical's stack
```

When a piece builds its kernel module, it builds it for every installed kernel that has headers
(`/lib/modules/<kernel>/build`), so a laptop with both rc5 kernels gets it in both; a kernel it
doesn't build for gets a warning and the install goes on. DKMS builds it for kernels installed
later. A piece that is already built for the kernel it runs under doesn't look at the others: to
fill in a kernel that went without (an earlier failure, or an install from before this change),
run `KREL=<that kernel> ./install.sh`.

Safe to run again: a piece that is already in place is left alone. A retired piece that is still
installed (see below) is removed, by `./install.sh` and by `./install.sh --uninstall`.

## Pieces

| Piece | Hardware | Fixes | Retired when |
|---|---|---|---|
| [`asus-atkd`](drivers/asus-atkd) | ASUS firmware with `\_SB.ATKD` (ProArt P16; likely other ASUS RTX Spark laptops) | GNOME power modes (fan modes), battery charge limit ("Preserve battery health") | Canonical's kernel builds `asus-wmi` on arm64; skipped already when another driver provides power modes |
| [`n1x-wake-timer`](drivers/n1x-wake-timer) | DMI product name exactly `ProArt P16 H7607BA` or `83N7` (Lenovo Yoga 9 2-in-1 16N1X11) | long sleeps that never resume: wakes every 2 h asleep and suspends again | Canonical's kernel resumes from a long s2idle sleep |

### Retired

| Piece | Retired | Why |
|---|---|---|
| `hid-asus` | for the RTX Spark Concept rc5 image | rc5's in-tree `hid-asus` handles the ProArt P16's Fn keys, brightness keys and keyboard backlight |

The installer takes a retired piece off any machine that still has it (here: DKMS package
`rtx-spark-hid-asus` and `/etc/modprobe.d/rtx-spark-overlay-hid-asus.conf`), reloads the kernel's
own `hid-asus` and updates the initramfs. The patches are in git history:
`git show fb68537:drivers/hid-asus/`.

## Tested on

| Laptop | Image | Kernel |
|---|---|---|
| ASUS ProArt P16 H7607BA, 128 GB, BIOS 305 | RTX Spark Concept rc5 | 7.0.0-2027-nvidia-bos, 7.0.0-2027.28-n1x1 |

## Tests

```sh
bash tests/run.sh
```

Nothing in the tests touches the machine: each one runs in a temp directory against stand-ins for
sudo, DKMS and the rest. The C logic of `asus-atkd` is tested in userspace (needs `cc`). Both
modules are also built with warnings as errors: against each kernel tree in `OVERLAY_TEST_KDIRS`
(colon-separated; a listed tree that doesn't exist fails the test), or, when it isn't set, against
the running kernel's headers where they are installed.

The release check builds against the kernels the overlay targets, rc5's two:

```sh
OVERLAY_TEST_KDIRS=/usr/src/linux-headers-7.0.0-2027-nvidia-bos:/usr/src/linux-headers-7.0.0-2027.28-n1x1 bash tests/run.sh
```

On a host running a newer kernel such as 7.3.x, plain `bash tests/run.sh` fails the `asus-atkd`
build: `devm_battery_hook_register` was renamed (`devm_acpi_battery_hook_register`) after 7.0.

## Credits

This repository stands on [Leon Marzoll](https://github.com/LeonMarzollDev)'s work in
[proart-p16-linux](https://github.com/LeonMarzollDev/proart-p16-linux), the first thorough bring-up
of Linux on the ProArt P16. From there:

- the `hid-asus` driver this repository built until rc5: Leon's DKMS package, including his
  patches `0005` (backlight levels) and `0006` (Fn-lock in sysfs);
- the udev rule approach `asus-atkd` uses to hand the battery charge limit to UPower;
- the hardware research in his `docs/` that told us where to look;
- his `tools/key-events.py`, which found the brightness-key bug fixed in `hid-asus` patch `0007`.

Fixes made here go back to his repository as well. The `hid-asus` patches `0002`-`0004` came from
the [Omarchy](https://github.com/omacom/omarchy-pkgs) project.

`n1x-wake-timer` is [Andrew Murgola](https://github.com/amurgola)'s
[yoga-9-16n1x11-linux](https://github.com/amurgola/yoga-9-16n1x11-linux) `hw/waketimer`, with the
ProArt P16 support added by Gerd Feiner ([aibix0001](https://github.com/aibix0001)).

## License

GPL-2.0-or-later (see [LICENSE](LICENSE)), except `drivers/n1x-wake-timer`, which is
GPL-2.0-only like its upstream. The retired `drivers/hid-asus` was derived from the kernel's
`hid-asus`.
