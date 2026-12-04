# asus-atkd

Power modes and the battery charge limit on ASUS RTX Spark laptops, built with DKMS as
`rtx-spark-asus-atkd`.

| Feature | Firmware (`\_SB.ATKD.WMNB`) | Linux |
|---|---|---|
| Fan mode | device `0x00120075`: 0 standard, 1 performance, 2 silent | platform profile `balanced` / `performance` / `quiet`, so power-profiles-daemon and GNOME's power modes use it |
| Battery care | device `0x00120057`: the limit in percent | `charge_control_end_threshold` on `BAT0`, so GNOME's "Preserve battery health" works |

## Why it's needed

On x86, `asus-wmi` drives both through the ATKD WMI device. On arm64 the kernel has no ACPI-WMI
bus: `ACPI_WMI` depends on `X86`, and `asus-wmi` sits under the x86-only platform drivers. So
`asus-wmi` can't load, and power-profiles-daemon reports `PlatformDriver: placeholder`. The
firmware method behind the WMI device still works when it's called directly, and that's all
this driver does. It uses `asus-wmi`'s device IDs and values, and the firmware handles the EC
mailbox itself.

That needs BIOS 305 or newer on the ProArt P16, which Canonical's guide requires anyway. BIOS 300
read its own requests back instead of the EC's answers, which is why
[proart-p16-linux](https://github.com/LeonMarzollDev/proart-p16-linux)'s `proart_battery` talks to
the EC over FF-A directly instead.

## Details

- `WMNB` reads five dwords from its buffer argument, so the buffer is 20 bytes. With 8 bytes the
  firmware aborts with `AE_AML_BUFFER_LIMIT`.
- The firmware answers a fan-mode status query with a constant (`0x00010003`), so the current
  mode is read from `\_SB.THPL`, where the firmware records it (1 standard, 4 performance,
  2 silent). The driver reapplies its last mode on resume.
- Nothing sets `THPL` at boot, so it reads 0 until the first fan-mode set and the profile can't
  be read. When probe finds 0 (or anything but 1, 2 or 4) it sets balanced once. A mode `THPL`
  already holds is left alone, and so is one it couldn't read.
- The charge limit is read from EC mailbox `0x05` (`\_SB.EC0.REBC`): byte 0, bit 7 masked (it
  stays set until a limit is first applied, so `0xe4` reads as 100 %). Setting it takes about a
  second because the firmware sleeps afterwards.
- `61-rtx-spark-overlay-battery.rules` lets UPower import its charge-limit settings for a
  battery that only has an end threshold. The approach comes from proart-p16-linux.
- It binds to the `PNP0C14` device that has `WMNB` and steps aside where the kernel has ACPI-WMI,
  because there `asus-wmi` owns these features.

**Exit condition:** retire this piece when Canonical's kernel lets `ACPI_WMI` and `ASUS_WMI`
build on arm64. The installer already skips it when another driver provides the platform profile.

License: GPL-2.0-or-later.
