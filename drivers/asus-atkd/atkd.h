/* SPDX-License-Identifier: GPL-2.0-or-later */
/* asus-atkd: shared between atkd_main.c and atkd_charge.c. */
#ifndef ATKD_H
#define ATKD_H

#include <linux/acpi.h>
#include <linux/device.h>
#include <linux/mutex.h>
#include <linux/power_supply.h>
#include <acpi/battery.h>

#include "atkd_logic.h"

#define ATKD_NAME		"asus-atkd"
#define ATKD_THPL_PATH		"\\_SB.THPL"
#define ATKD_MAILBOX_PATH	"\\_SB.EC0.REBC"
#define ATKD_MAILBOX_CHARGE	0x05

struct atkd {
	struct device *dev;
	acpi_handle handle;
	struct mutex lock;	/* one firmware call at a time, and the fields below */
	bool has_fan;
	bool has_charge;
	int fan;		/* last fan mode set, -1 before the first */
	int charge_limit;	/* last limit set or read, 0 while unknown */
	struct acpi_battery_hook hook;
};

int atkd_devs(struct atkd *a, u32 dev_id, u32 ctrl);
int atkd_add_battery(struct power_supply *battery, struct acpi_battery_hook *hook);
int atkd_remove_battery(struct power_supply *battery, struct acpi_battery_hook *hook);

#endif /* ATKD_H */
