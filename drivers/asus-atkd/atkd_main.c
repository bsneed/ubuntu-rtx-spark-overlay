// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * asus-atkd: fan modes and battery care on ASUS RTX Spark laptops.
 *
 * On x86, asus-wmi drives these through the ATKD WMI device. The kernel has
 * no ACPI-WMI bus on arm64, so asus-wmi can't load there, but the firmware
 * method behind it, \_SB.ATKD.WMNB, works when called directly. This driver
 * calls it with asus-wmi's device IDs and values for:
 *
 *  - fan mode (0x00120075), as a platform profile: quiet, balanced, performance
 *  - battery care (0x00120057), as charge_control_end_threshold on the battery
 *
 * Copyright (C) 2026 Brandon Sneed
 */

#include <linux/module.h>
#include <linux/platform_device.h>
#include <linux/platform_profile.h>
#include <linux/slab.h>
#include <linux/unaligned.h>

#include "atkd.h"

/* atkd_wmnb: call WMNB; its result, or the first dword of a buffer result. */
static int atkd_wmnb(struct atkd *a, u32 method, u32 dev_id, u32 ctrl, u64 *ret)
{
	u8 args[ATKD_ARGS_LEN];
	union acpi_object params[3];
	struct acpi_object_list in = { .count = 3, .pointer = params };
	struct acpi_buffer out = { ACPI_ALLOCATE_BUFFER, NULL };
	union acpi_object *obj;
	acpi_status status;
	int err = 0;

	lockdep_assert_held(&a->lock);
	atkd_pack(args, dev_id, ctrl);
	params[0].type = ACPI_TYPE_INTEGER;
	params[0].integer.value = 0;
	params[1].type = ACPI_TYPE_INTEGER;
	params[1].integer.value = method;
	params[2].type = ACPI_TYPE_BUFFER;
	params[2].buffer.length = sizeof(args);
	params[2].buffer.pointer = args;

	status = acpi_evaluate_object(a->handle, ATKD_METHOD, &in, &out);
	if (ACPI_FAILURE(status))
		return -EIO;

	obj = out.pointer;
	if (obj && obj->type == ACPI_TYPE_INTEGER)
		*ret = obj->integer.value;
	else if (obj && obj->type == ACPI_TYPE_BUFFER && obj->buffer.length >= 4)
		*ret = get_unaligned_le32(obj->buffer.pointer);
	else
		err = -EIO;
	kfree(obj);
	return err;
}

static bool atkd_has(struct atkd *a, u32 dev_id)
{
	u64 ret;

	return !atkd_wmnb(a, ATKD_DSTS, dev_id, 0, &ret) && atkd_present(ret);
}

int atkd_devs(struct atkd *a, u32 dev_id, u32 ctrl)
{
	u64 ret;
	int err;

	err = atkd_wmnb(a, ATKD_DEVS, dev_id, ctrl, &ret);
	if (err)
		return err;
	return atkd_devs_ok(ret) ? 0 : -EIO;
}

/* Fan mode */

static int atkd_profile_probe(void *drvdata, unsigned long *choices)
{
	set_bit(PLATFORM_PROFILE_QUIET, choices);
	set_bit(PLATFORM_PROFILE_BALANCED, choices);
	set_bit(PLATFORM_PROFILE_PERFORMANCE, choices);
	return 0;
}

/* The firmware records the mode in THPL; DSTS can't report it. */
static int atkd_profile_get(struct device *dev, enum platform_profile_option *profile)
{
	struct atkd *a = dev_get_drvdata(dev);
	unsigned long long thpl;
	int err;

	if (ACPI_SUCCESS(acpi_evaluate_integer(NULL, ATKD_THPL_PATH, NULL, &thpl)) &&
	    !atkd_thpl_to_profile(thpl, profile))
		return 0;

	mutex_lock(&a->lock);
	err = atkd_fan_to_profile(a->fan, profile);
	mutex_unlock(&a->lock);
	return err ? -EIO : 0;
}

static int atkd_profile_set(struct device *dev, enum platform_profile_option profile)
{
	struct atkd *a = dev_get_drvdata(dev);
	int fan = atkd_profile_to_fan(profile);
	int err;

	if (fan < 0)
		return fan;
	mutex_lock(&a->lock);
	err = atkd_devs(a, ATKD_DEV_FAN_MODE, fan);
	if (!err)
		a->fan = fan;
	mutex_unlock(&a->lock);
	return err;
}

static const struct platform_profile_ops atkd_profile_ops = {
	.probe = atkd_profile_probe,
	.profile_get = atkd_profile_get,
	.profile_set = atkd_profile_set,
};

/* Probe, resume */

/* Until a mode is set, THPL reads 0 and the profile can't be read; start in balanced. */
static void atkd_fan_init(struct atkd *a)
{
	unsigned long long thpl = 0;
	bool read;
	int fan;

	mutex_lock(&a->lock);
	read = ACPI_SUCCESS(acpi_evaluate_integer(NULL, ATKD_THPL_PATH, NULL, &thpl));
	fan = atkd_probe_fan(read, thpl);
	if (fan >= 0) {
		if (atkd_devs(a, ATKD_DEV_FAN_MODE, fan)) {
			dev_warn(a->dev, "fan mode not set by firmware (THPL %llu), setting balanced failed\n",
				 thpl);
		} else {
			a->fan = fan;
			dev_info(a->dev, "fan mode not set by firmware (THPL %llu), set to balanced\n",
				 thpl);
		}
	}
	mutex_unlock(&a->lock);
}

static int atkd_probe(struct platform_device *pdev)
{
	struct device *dev = &pdev->dev;
	acpi_handle handle = ACPI_HANDLE(dev);
	struct device *ppdev;
	struct atkd *a;
	int err;

	/* Where the WMI bus exists, these belong to asus-wmi. */
	if (IS_ENABLED(CONFIG_ACPI_WMI))
		return -ENODEV;
	/* Both PNP0C14 devices match; only ATKD has WMNB. */
	if (!handle || !acpi_has_method(handle, ATKD_METHOD))
		return -ENODEV;

	a = devm_kzalloc(dev, sizeof(*a), GFP_KERNEL);
	if (!a)
		return -ENOMEM;
	err = devm_mutex_init(dev, &a->lock);
	if (err)
		return err;
	a->dev = dev;
	a->handle = handle;
	a->fan = -1;
	platform_set_drvdata(pdev, a);

	mutex_lock(&a->lock);
	a->has_fan = atkd_has(a, ATKD_DEV_FAN_MODE);
	a->has_charge = atkd_has(a, ATKD_DEV_CHARGE_LIMIT);
	mutex_unlock(&a->lock);
	if (!a->has_fan && !a->has_charge)
		return -ENODEV;

	if (a->has_fan) {
		atkd_fan_init(a);
		ppdev = devm_platform_profile_register(dev, ATKD_NAME, a, &atkd_profile_ops);
		if (IS_ERR(ppdev))
			return dev_err_probe(dev, PTR_ERR(ppdev), "platform profile\n");
	}
	if (a->has_charge) {
		a->hook.name = ATKD_NAME;
		a->hook.add_battery = atkd_add_battery;
		a->hook.remove_battery = atkd_remove_battery;
		err = devm_battery_hook_register(dev, &a->hook);
		if (err)
			return dev_err_probe(dev, err, "battery hook\n");
	}

	dev_info(dev, "fan modes %s, battery care %s\n",
		 a->has_fan ? "on" : "absent", a->has_charge ? "on" : "absent");
	return 0;
}

/* Put the fan mode back in case the EC lost it while asleep. */
static int atkd_resume(struct device *dev)
{
	struct atkd *a = dev_get_drvdata(dev);

	mutex_lock(&a->lock);
	if (a->has_fan && a->fan >= 0 && atkd_devs(a, ATKD_DEV_FAN_MODE, a->fan))
		dev_warn(dev, "fan mode not restored after resume\n");
	mutex_unlock(&a->lock);
	return 0;
}

static DEFINE_SIMPLE_DEV_PM_OPS(atkd_pm_ops, NULL, atkd_resume);

static const struct acpi_device_id atkd_ids[] = {
	{ "PNP0C14", 0 },
	{ }
};
MODULE_DEVICE_TABLE(acpi, atkd_ids);

static struct platform_driver atkd_driver = {
	.driver = {
		.name = ATKD_NAME,
		.acpi_match_table = atkd_ids,
		.pm = pm_sleep_ptr(&atkd_pm_ops),
	},
	.probe = atkd_probe,
};
module_platform_driver(atkd_driver);

MODULE_AUTHOR("Brandon Sneed <brandon@redf.net>");
MODULE_DESCRIPTION("Fan modes and battery care on ASUS RTX Spark laptops via ATKD.WMNB");
MODULE_LICENSE("GPL");
