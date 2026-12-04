/* SPDX-License-Identifier: GPL-2.0-or-later */
/*
 * The pure parts of asus-atkd: packing the arguments of \_SB.ATKD.WMNB and
 * mapping between Linux and ASUS values. Nothing here calls into the kernel,
 * so tests/c builds it in userspace. Outside the kernel the includer defines
 * enum platform_profile_option first.
 */
#ifndef ATKD_LOGIC_H
#define ATKD_LOGIC_H

#ifdef __KERNEL__
#include <linux/errno.h>
#include <linux/platform_profile.h>
#include <linux/types.h>
#else
#include <errno.h>
#include <stdbool.h>
#include <stdint.h>
typedef uint8_t u8;
typedef uint32_t u32;
typedef uint64_t u64;
#endif

#define ATKD_METHOD		"WMNB"
#define ATKD_DSTS		0x53545344	/* "DSTS": read a device's state */
#define ATKD_DEVS		0x53564544	/* "DEVS": set a device */

/* asus-wmi's device IDs, which the firmware answers to here as well */
#define ATKD_DEV_FAN_MODE	0x00120075
#define ATKD_DEV_CHARGE_LIMIT	0x00120057

#define ATKD_PRESENT		0x00010000	/* DSTS bit: the device exists */
#define ATKD_UNSUPPORTED	0xfffffffe	/* DSTS for an ID it doesn't know */

/* WMNB reads five dwords from its buffer argument (IIA0-IIA4) */
#define ATKD_ARGS_LEN		20

/* Fan modes as DEVS takes them (asus-wmi's throttle_thermal_policy) */
#define ATKD_FAN_STANDARD	0
#define ATKD_FAN_PERFORMANCE	1
#define ATKD_FAN_SILENT		2

/* The same modes as the firmware records them in \_SB.THPL */
#define ATKD_THPL_STANDARD	1
#define ATKD_THPL_SILENT	2
#define ATKD_THPL_PERFORMANCE	4

/* atkd_pack: the WMNB buffer for DEV_ID with CTRL, little-endian, rest 0. */
static inline void atkd_pack(u8 *buf, u32 dev_id, u32 ctrl)
{
	int i;

	for (i = 0; i < ATKD_ARGS_LEN; i++)
		buf[i] = 0;
	for (i = 0; i < 4; i++) {
		buf[i] = (dev_id >> (8 * i)) & 0xff;
		buf[4 + i] = (ctrl >> (8 * i)) & 0xff;
	}
}

/* atkd_present: a DSTS result says the device exists. */
static inline bool atkd_present(u64 dsts)
{
	return dsts != ATKD_UNSUPPORTED && (dsts & ATKD_PRESENT);
}

/* atkd_devs_ok: a DEVS result reports success. */
static inline bool atkd_devs_ok(u64 ret)
{
	return ret == 1;
}

static inline int atkd_profile_to_fan(enum platform_profile_option profile)
{
	switch (profile) {
	case PLATFORM_PROFILE_QUIET:
		return ATKD_FAN_SILENT;
	case PLATFORM_PROFILE_BALANCED:
		return ATKD_FAN_STANDARD;
	case PLATFORM_PROFILE_PERFORMANCE:
		return ATKD_FAN_PERFORMANCE;
	default:
		return -EOPNOTSUPP;
	}
}

static inline int atkd_fan_to_profile(int fan, enum platform_profile_option *profile)
{
	switch (fan) {
	case ATKD_FAN_SILENT:
		*profile = PLATFORM_PROFILE_QUIET;
		return 0;
	case ATKD_FAN_STANDARD:
		*profile = PLATFORM_PROFILE_BALANCED;
		return 0;
	case ATKD_FAN_PERFORMANCE:
		*profile = PLATFORM_PROFILE_PERFORMANCE;
		return 0;
	default:
		return -EINVAL;
	}
}

static inline int atkd_thpl_to_profile(u64 thpl, enum platform_profile_option *profile)
{
	switch (thpl) {
	case ATKD_THPL_SILENT:
		*profile = PLATFORM_PROFILE_QUIET;
		return 0;
	case ATKD_THPL_STANDARD:
		*profile = PLATFORM_PROFILE_BALANCED;
		return 0;
	case ATKD_THPL_PERFORMANCE:
		*profile = PLATFORM_PROFILE_PERFORMANCE;
		return 0;
	default:
		return -EIO;
	}
}

/*
 * atkd_probe_fan: whether probe must set a fan mode; if so, *FAN is the
 * mode to set, otherwise *FAN is left alone. THPL holds 0 until the first
 * fan-mode set after boot. A mode it does hold, or one it couldn't be read
 * for (THPL_READ false), is kept.
 */
static inline bool atkd_probe_fan(bool thpl_read, u64 thpl, int *fan)
{
	enum platform_profile_option profile;

	if (!thpl_read || !atkd_thpl_to_profile(thpl, &profile))
		return false;
	*fan = ATKD_FAN_STANDARD;
	return true;
}

/* atkd_charge_limit_check: a limit userspace may set, 1-100 percent. */
static inline int atkd_charge_limit_check(int percent)
{
	if (percent < 1 || percent > 100)
		return -EINVAL;
	return percent;
}

/*
 * atkd_charge_limit_from_mailbox: the limit in byte 0 of EC mailbox 0x05.
 * Bit 7 is set until a limit is first applied (0xe4 reads as 100 %).
 */
static inline int atkd_charge_limit_from_mailbox(u8 byte0)
{
	int percent = byte0 & 0x7f;

	if (percent < 1 || percent > 100)
		return -EIO;
	return percent;
}

#endif /* ATKD_LOGIC_H */
