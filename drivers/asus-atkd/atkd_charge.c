// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * asus-atkd battery care: charge_control_end_threshold on the system battery,
 * set through WMNB (device 0x00120057) and read back from EC mailbox 0x05.
 */

#include <linux/slab.h>
#include <linux/string.h>

#include "atkd.h"

static int atkd_read_charge_limit(struct atkd *a)
{
	union acpi_object params[2];
	struct acpi_object_list in = { .count = 2, .pointer = params };
	struct acpi_buffer out = { ACPI_ALLOCATE_BUFFER, NULL };
	union acpi_object *obj;
	int ret = -EIO;

	params[0].type = ACPI_TYPE_INTEGER;
	params[0].integer.value = ATKD_MAILBOX_CHARGE;
	params[1].type = ACPI_TYPE_INTEGER;
	params[1].integer.value = 3;
	if (ACPI_FAILURE(acpi_evaluate_object(NULL, ATKD_MAILBOX_PATH, &in, &out)))
		return -EIO;
	obj = out.pointer;
	if (obj && obj->type == ACPI_TYPE_BUFFER && obj->buffer.length >= 1)
		ret = atkd_charge_limit_from_mailbox(obj->buffer.pointer[0]);
	kfree(obj);
	return ret;
}

static const enum power_supply_property atkd_charge_props[] = {
	POWER_SUPPLY_PROP_CHARGE_CONTROL_END_THRESHOLD,
};

static int atkd_charge_get(struct power_supply *psy, const struct power_supply_ext *ext,
			   void *data, enum power_supply_property psp,
			   union power_supply_propval *val)
{
	struct atkd *a = data;
	int limit;

	if (psp != POWER_SUPPLY_PROP_CHARGE_CONTROL_END_THRESHOLD)
		return -EINVAL;
	mutex_lock(&a->lock);
	if (!a->charge_limit) {
		limit = atkd_read_charge_limit(a);
		if (limit > 0)
			a->charge_limit = limit;
	}
	limit = a->charge_limit;
	mutex_unlock(&a->lock);
	if (!limit)
		return -ENODATA;
	val->intval = limit;
	return 0;
}

/* The firmware sleeps a second after every change. */
static int atkd_charge_set(struct power_supply *psy, const struct power_supply_ext *ext,
			   void *data, enum power_supply_property psp,
			   const union power_supply_propval *val)
{
	struct atkd *a = data;
	int limit, err;

	if (psp != POWER_SUPPLY_PROP_CHARGE_CONTROL_END_THRESHOLD)
		return -EINVAL;
	limit = atkd_charge_limit_check(val->intval);
	if (limit < 0)
		return limit;
	mutex_lock(&a->lock);
	err = atkd_devs(a, ATKD_DEV_CHARGE_LIMIT, limit);
	if (!err)
		a->charge_limit = limit;
	mutex_unlock(&a->lock);
	return err;
}

static int atkd_charge_writeable(struct power_supply *psy, const struct power_supply_ext *ext,
				 void *data, enum power_supply_property psp)
{
	return psp == POWER_SUPPLY_PROP_CHARGE_CONTROL_END_THRESHOLD;
}

static const struct power_supply_ext atkd_charge_ext = {
	.name = ATKD_NAME,
	.properties = atkd_charge_props,
	.num_properties = ARRAY_SIZE(atkd_charge_props),
	.get_property = atkd_charge_get,
	.set_property = atkd_charge_set,
	.property_is_writeable = atkd_charge_writeable,
};

/* Only the system battery: the EC's limit means nothing for a stylus. */
static bool atkd_is_system_battery(struct power_supply *battery)
{
	return !strncmp(battery->desc->name, "BAT", 3);
}

int atkd_add_battery(struct power_supply *battery, struct acpi_battery_hook *hook)
{
	struct atkd *a = container_of(hook, struct atkd, hook);

	if (!atkd_is_system_battery(battery))
		return 0;
	return power_supply_register_extension(battery, &atkd_charge_ext, a->dev, a);
}

int atkd_remove_battery(struct power_supply *battery, struct acpi_battery_hook *hook)
{
	if (atkd_is_system_battery(battery))
		power_supply_unregister_extension(battery, &atkd_charge_ext);
	return 0;
}
