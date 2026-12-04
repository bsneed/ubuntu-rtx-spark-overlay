// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Userspace tests for drivers/asus-atkd/atkd_logic.h. Built and run by
 * tests/atkd_source_checks.sh. Prints "FAIL ..." per failed check, then
 * "ok: N checks"; exits 1 on any failure.
 */
#include <stdio.h>

/* The kernel's enum, as in include/linux/platform_profile.h. */
enum platform_profile_option {
	PLATFORM_PROFILE_LOW_POWER,
	PLATFORM_PROFILE_COOL,
	PLATFORM_PROFILE_QUIET,
	PLATFORM_PROFILE_BALANCED,
	PLATFORM_PROFILE_BALANCED_PERFORMANCE,
	PLATFORM_PROFILE_PERFORMANCE,
	PLATFORM_PROFILE_MAX_POWER,
	PLATFORM_PROFILE_CUSTOM,
	PLATFORM_PROFILE_LAST,
};

#include "atkd_logic.h"

static int checks, failures;

#define CHECK(cond) do {						\
	checks++;							\
	if (!(cond)) {							\
		failures++;						\
		printf("FAIL %s:%d: %s\n", __func__, __LINE__, #cond);	\
	}								\
} while (0)

static void test_pack(void)
{
	u8 buf[ATKD_ARGS_LEN];
	int i;

	for (i = 0; i < ATKD_ARGS_LEN; i++)
		buf[i] = 0xaa;
	atkd_pack(buf, ATKD_DEV_FAN_MODE, 2);
	/* the bytes the firmware got in the probe: 75 00 12 00 02 00 00 00 */
	CHECK(buf[0] == 0x75 && buf[1] == 0x00 && buf[2] == 0x12 && buf[3] == 0x00);
	CHECK(buf[4] == 0x02 && buf[5] == 0 && buf[6] == 0 && buf[7] == 0);
	for (i = 8; i < ATKD_ARGS_LEN; i++)
		CHECK(buf[i] == 0);

	atkd_pack(buf, 0x11223344, 0xa1b2c3d4);
	CHECK(buf[0] == 0x44 && buf[1] == 0x33 && buf[2] == 0x22 && buf[3] == 0x11);
	CHECK(buf[4] == 0xd4 && buf[5] == 0xc3 && buf[6] == 0xb2 && buf[7] == 0xa1);
}

static void test_args_len(void)
{
	/* WMNB creates dword fields up to offset 0x10 */
	CHECK(ATKD_ARGS_LEN >= 0x10 + 4);
}

static void test_present(void)
{
	CHECK(atkd_present(0x00010003));	/* fan mode, as the firmware answers */
	CHECK(atkd_present(0x01890000));	/* battery care's first dword */
	CHECK(!atkd_present(ATKD_UNSUPPORTED));	/* has bit 16 set, still means no */
	CHECK(!atkd_present(0));
	CHECK(!atkd_present(0x00000003));
}

static void test_devs_ok(void)
{
	CHECK(atkd_devs_ok(1));
	CHECK(!atkd_devs_ok(0));
	CHECK(!atkd_devs_ok(ATKD_UNSUPPORTED));
	CHECK(!atkd_devs_ok(2));
}

static void test_profile_to_fan(void)
{
	CHECK(atkd_profile_to_fan(PLATFORM_PROFILE_QUIET) == ATKD_FAN_SILENT);
	CHECK(atkd_profile_to_fan(PLATFORM_PROFILE_BALANCED) == ATKD_FAN_STANDARD);
	CHECK(atkd_profile_to_fan(PLATFORM_PROFILE_PERFORMANCE) == ATKD_FAN_PERFORMANCE);
	CHECK(atkd_profile_to_fan(PLATFORM_PROFILE_LOW_POWER) == -EOPNOTSUPP);
	CHECK(atkd_profile_to_fan(PLATFORM_PROFILE_COOL) == -EOPNOTSUPP);
	CHECK(atkd_profile_to_fan(PLATFORM_PROFILE_BALANCED_PERFORMANCE) == -EOPNOTSUPP);
	CHECK(atkd_profile_to_fan(PLATFORM_PROFILE_MAX_POWER) == -EOPNOTSUPP);
	CHECK(atkd_profile_to_fan(PLATFORM_PROFILE_CUSTOM) == -EOPNOTSUPP);
}

/* the asus-wmi values the firmware's DEVS maps onto its own modes */
static void test_fan_values(void)
{
	CHECK(ATKD_FAN_STANDARD == 0 && ATKD_FAN_PERFORMANCE == 1 && ATKD_FAN_SILENT == 2);
	CHECK(ATKD_THPL_STANDARD == 1 && ATKD_THPL_PERFORMANCE == 4 && ATKD_THPL_SILENT == 2);
}

static void test_round_trips(void)
{
	enum platform_profile_option all[] = {
		PLATFORM_PROFILE_QUIET, PLATFORM_PROFILE_BALANCED, PLATFORM_PROFILE_PERFORMANCE,
	};
	enum platform_profile_option back;
	unsigned int i;

	for (i = 0; i < sizeof(all) / sizeof(all[0]); i++) {
		back = PLATFORM_PROFILE_LAST;
		CHECK(atkd_fan_to_profile(atkd_profile_to_fan(all[i]), &back) == 0);
		CHECK(back == all[i]);
	}
	CHECK(atkd_fan_to_profile(-1, &back) == -EINVAL);	/* nothing set yet */
	CHECK(atkd_fan_to_profile(3, &back) == -EINVAL);
}

static void test_thpl(void)
{
	enum platform_profile_option p = PLATFORM_PROFILE_LAST;

	CHECK(atkd_thpl_to_profile(1, &p) == 0 && p == PLATFORM_PROFILE_BALANCED);
	CHECK(atkd_thpl_to_profile(2, &p) == 0 && p == PLATFORM_PROFILE_QUIET);
	CHECK(atkd_thpl_to_profile(4, &p) == 0 && p == PLATFORM_PROFILE_PERFORMANCE);
	p = PLATFORM_PROFILE_LAST;
	CHECK(atkd_thpl_to_profile(0, &p) == -EIO && p == PLATFORM_PROFILE_LAST);
	CHECK(atkd_thpl_to_profile(3, &p) == -EIO);
	CHECK(atkd_thpl_to_profile(0xff, &p) == -EIO);
}

/* THPL reads 0 at boot until the first set; only then is balanced set. */
/* atkd_probe_fan's answer; *fan starts as a sentinel no mode uses. */
#define PROBE_SENTINEL	(-12345)

static bool probe(bool thpl_read, u64 thpl, int *fan)
{
	*fan = PROBE_SENTINEL;
	return atkd_probe_fan(thpl_read, thpl, fan);
}

static void test_probe_fan(void)
{
	u64 valid[] = { ATKD_THPL_STANDARD, ATKD_THPL_SILENT, ATKD_THPL_PERFORMANCE };
	u64 invalid[] = {
		0, 3, 5, 6, 7, 8, 0xff, 0x100,
		0x100000000ULL, 0x100000001ULL, 0x100000002ULL, 0x100000004ULL,
		0xffffffffffffffffULL,
	};
	unsigned int i;
	int fan;

	/* the boot the bug was seen on */
	CHECK(probe(true, 0, &fan));
	CHECK(fan == ATKD_FAN_STANDARD);
	for (i = 0; i < sizeof(invalid) / sizeof(invalid[0]); i++) {
		CHECK(probe(true, invalid[i], &fan));
		CHECK(fan == ATKD_FAN_STANDARD);
		CHECK(!probe(false, invalid[i], &fan));
		CHECK(fan == PROBE_SENTINEL);
	}
	/* a mode the firmware holds, or might, is never overwritten */
	for (i = 0; i < sizeof(valid) / sizeof(valid[0]); i++) {
		CHECK(!probe(true, valid[i], &fan));
		CHECK(fan == PROBE_SENTINEL);
		CHECK(!probe(false, valid[i], &fan));
		CHECK(fan == PROBE_SENTINEL);
	}
	/* the firmware's values themselves, not just the macros */
	CHECK(!probe(true, 1, &fan));
	CHECK(!probe(true, 2, &fan));
	CHECK(!probe(true, 4, &fan));
	CHECK(fan == PROBE_SENTINEL);
	/* balanced, as DEVS takes it, not THPL's 1 or another mode */
	CHECK(ATKD_FAN_STANDARD == 0);
}

static void test_charge_limit_check(void)
{
	CHECK(atkd_charge_limit_check(1) == 1);
	CHECK(atkd_charge_limit_check(80) == 80);
	CHECK(atkd_charge_limit_check(100) == 100);
	CHECK(atkd_charge_limit_check(0) == -EINVAL);
	CHECK(atkd_charge_limit_check(101) == -EINVAL);
	CHECK(atkd_charge_limit_check(-5) == -EINVAL);
	/* the firmware's special values must never get through as a percent */
	CHECK(atkd_charge_limit_check(0x80) == -EINVAL);
	CHECK(atkd_charge_limit_check(0x100) == -EINVAL);
}

static void test_charge_limit_mailbox(void)
{
	CHECK(atkd_charge_limit_from_mailbox(0xe4) == 100);	/* never applied */
	CHECK(atkd_charge_limit_from_mailbox(0x64) == 100);
	CHECK(atkd_charge_limit_from_mailbox(0x50) == 80);
	CHECK(atkd_charge_limit_from_mailbox(0x01) == 1);
	CHECK(atkd_charge_limit_from_mailbox(0x00) == -EIO);
	CHECK(atkd_charge_limit_from_mailbox(0x80) == -EIO);
	CHECK(atkd_charge_limit_from_mailbox(0x65) == -EIO);	/* 101 */
	CHECK(atkd_charge_limit_from_mailbox(0xff) == -EIO);	/* 127 */
}

int main(void)
{
	test_pack();
	test_args_len();
	test_present();
	test_devs_ok();
	test_profile_to_fan();
	test_fan_values();
	test_round_trips();
	test_thpl();
	test_probe_fan();
	test_charge_limit_check();
	test_charge_limit_mailbox();
	printf("ok: %d checks, %d failed\n", checks, failures);
	return failures ? 1 : 0;
}
