# n1x-wake-timer

Lets an NVIDIA N1x laptop come back from a long sleep, built with DKMS as
`rtx-spark-n1x-wake-timer`.

## Why it's needed

On the N1x laptops, a long s2idle sleep never resumes: the laptop has to be forced off. There is
no wake alarm to work around it with either: `rtc-efi` can't wake these machines.

The SoC has eight always-on memory-mapped generic-timer frames (GTDT, `CNTCTLBase` at
`0x1C430000`); Linux uses frame 0 as its broadcast timer. `n1x_wake_timer` takes frame 1 (at
`0x1C450000`, physical timer interrupt GSI 731) and registers it as a wake source. With
`period=7200` it arms the timer at every suspend, so the laptop wakes after two hours of sleep.
The sleep hook sees that the timer woke it and suspends it again six seconds later, so no single
sleep is long enough not to resume. A wake by the user is left alone.

The hook logs every sleep and wake, with the battery level and lid state, to
`/var/log/n1x-sleep.log`, a file that survives a forced power-off.

## What the installer sets up

| File | Content |
|---|---|
| DKMS `rtx-spark-n1x-wake-timer` 1.0 | `n1x_wake_timer.ko`, rebuilt for each new kernel |
| `/etc/modprobe.d/rtx-spark-overlay-n1x-wake-timer.conf` | `options n1x_wake_timer period=7200` |
| `/etc/modules-load.d/rtx-spark-overlay-n1x-wake-timer.conf` | `n1x_wake_timer` (it has no device to autoload on) |
| `/usr/lib/systemd/system-sleep/rtx-spark-overlay-n1x-wake-timer` | `n1x-wake-timer.sleep`, mode 755 |

It only installs where the DMI product name is exactly `ProArt P16 H7607BA` or `83N7` (Lenovo
Yoga 9 2-in-1 16N1X11), the two names the module itself binds on. It stops, and says how to
remove it, when upstream's own install is there (DKMS package `n1x-83n7`, or its
`n1x-wake-timer` files in `/etc/modules-load.d`, `/etc/modprobe.d` or
`/usr/lib/systemd/system-sleep`): two sleep hooks would each suspend the laptop again.

No initramfs and no kernel command line changes. It coexists with
`gpiolib_acpi.ignore_wake=NVDA9221:00@20`, which filters a GPIO wake and has nothing to do with
GSI 731; the installer never touches GRUB or the command line.

The module's parameters, under `/sys/module/n1x_wake_timer/parameters/`: `period` (arm this many
seconds at every suspend, 0 = never), `seconds` (write N to fire once in N seconds, 0 cancels),
`fires` (timer wakes so far) and `frame` (read-only, 1).

## Upstream

From [amurgola/yoga-9-16n1x11-linux](https://github.com/amurgola/yoga-9-16n1x11-linux),
`hw/waketimer/` at commit `e423b2db`: written by Andrew Murgola, with the ProArt P16 H7607BA match
added by Gerd Feiner ([aibix0001](https://github.com/aibix0001), commit `13613f9`).

`n1x_wake_timer.c`, `n1x-wake-timer.sleep` and `Makefile` are upstream's files, unmodified; the
tests check the first two byte for byte. `dkms.conf` and the two `.conf` files are this
repository's, in place of upstream's `install.sh`.

Changes from upstream: none. The module builds unmodified, with warnings as errors, against
`7.0.0-2027-nvidia-bos` and `7.0.0-2027.28-n1x1`.

**Exit condition:** retire this piece when Canonical's kernel resumes from a long s2idle sleep on
its own.

License: GPL-2.0-only (the SPDX `GPL-2.0` of `n1x_wake_timer.c`), for this piece.
