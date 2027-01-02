/* Copyright (C) 2021 Mediatek Inc. */
#define _GNU_SOURCE

#include "mtk_vendor_nl80211.h"
#include "mt76-vendor.h"
#include "mwctl.h"

DECLARE_SECTION(set);

#define MAX_LCI_PARAM_LEN 128

struct lci_option {
	char option_name[MAX_LCI_PARAM_LEN];
	int (* attr_put)(struct nl_msg *msg, char *value);
};

int enable_lci_attr_put(struct nl_msg *msg, char *value)
{
	unsigned char enable;

	if (!value)
		return -EINVAL;

	enable = strtoul(value, NULL, 10);

	if (enable > 1)
		return -EINVAL;

	if (nla_put_u8(msg, MTK_NL80211_VENDOR_ATTR_LCI_ENABLE, enable))
		return -EMSGSIZE;

	return 0;
}

int latitude_attr_put(struct nl_msg *msg, char *value)
{
	unsigned long long lat;

	if (!value)
		return -EINVAL;

	lat = strtoul(value, NULL, 10);

	if (lat > (1ULL << 34) - 1)
		return -EINVAL;

	if (nla_put_u64(msg, MTK_NL80211_VENDOR_ATTR_LCI_LAT, lat))
		return -EMSGSIZE;

	return 0;
}

int latitude_uncertainty_attr_put(struct nl_msg *msg, char *value)
{
	unsigned char lat_unc;

	if (!value)
		return -EINVAL;

	lat_unc = strtoul(value, NULL, 10);

	if (lat_unc > (1 << 6) - 1)
		return -EINVAL;

	if (nla_put_u8(msg, MTK_NL80211_VENDOR_ATTR_LCI_LAT_UNC, lat_unc))
		return -EMSGSIZE;

	return 0;
}

int longitude_attr_put(struct nl_msg *msg, char *value)
{
	unsigned long long lng;

	if (!value)
		return -EINVAL;

	lng = strtoul(value, NULL, 10);

	if (lng > (1ULL << 34) - 1)
		return -EINVAL;

	if (nla_put_u64(msg, MTK_NL80211_VENDOR_ATTR_LCI_LNG, lng))
		return -EMSGSIZE;

	return 0;
}

int longitude_uncertainty_attr_put(struct nl_msg *msg, char *value)
{
	unsigned char lng_unc;

	if (!value)
		return -EINVAL;

	lng_unc = strtoul(value, NULL, 10);

	if (lng_unc > (1 << 6) - 1)
		return -EINVAL;

	if (nla_put_u8(msg, MTK_NL80211_VENDOR_ATTR_LCI_LNG_UNC, lng_unc))
		return -EMSGSIZE;

	return 0;
}

int altitude_attr_put(struct nl_msg *msg, char *value)
{
	unsigned int alt;

	if (!value)
		return -EINVAL;

	alt = strtoul(value, NULL, 10);

	if (alt > (1 << 30) - 1)
		return -EINVAL;

	if (nla_put_u32(msg, MTK_NL80211_VENDOR_ATTR_LCI_ALT, alt))
		return -EMSGSIZE;

	return 0;
}

int altitude_uncertainty_attr_put(struct nl_msg *msg, char *value)
{
	unsigned char alt_unc;

	if (!value)
		return -EINVAL;

	alt_unc = strtoul(value, NULL, 10);

	if (alt_unc > (1 << 6) - 1)
		return -EINVAL;

	if (nla_put_u8(msg, MTK_NL80211_VENDOR_ATTR_LCI_ALT_UNC, alt_unc))
		return -EMSGSIZE;

	return 0;
}

int floor_attr_put(struct nl_msg *msg, char *value)
{
	signed short floor;

	if (!value)
		return -EINVAL;

	floor = strtoul(value, NULL, 10);

	if ((floor > (1 << 13) - 1) || (floor < -1 * (1 << 13)))
		return -EINVAL;

	if (nla_put_u16(msg, MTK_NL80211_VENDOR_ATTR_LCI_FLOOR, floor))
		return -EMSGSIZE;

	return 0;
}

int height_above_floor_attr_put(struct nl_msg *msg, char *value)
{
	int height;

	if (!value)
		return -EINVAL;

	height = strtoul(value, NULL, 10);

	if ((height > (1 << 23) - 1) || (height < -1 * (1 << 23)))
		return -EINVAL;

	if (nla_put_u32(msg, MTK_NL80211_VENDOR_ATTR_LCI_H_ABV_FLOOR, height))
		return -EMSGSIZE;

	return 0;
}

int height_uncertainty_attr_put(struct nl_msg *msg, char *value)
{
	unsigned char h_unc;

	if (!value)
		return -EINVAL;

	h_unc = strtoul(value, NULL, 10);

	if (h_unc > 25)
		return -EINVAL;

	if (nla_put_u8(msg, MTK_NL80211_VENDOR_ATTR_LCI_H_UNC, h_unc))
		return -EMSGSIZE;

	return 0;
}

int floor_label_attr_put(struct nl_msg *msg, char *value)
{
	unsigned char f_label;

	if (!value)
		return -EINVAL;

	f_label = strtoul(value, NULL, 10);

	if (f_label > 2)
		return -EINVAL;

	if (nla_put_u8(msg, MTK_NL80211_VENDOR_ATTR_LCI_F_LABEL, f_label))
		return -EMSGSIZE;

	return 0;
}

struct lci_option lci_opt[] = {
    {"enable", enable_lci_attr_put},
    {"lat", latitude_attr_put},
    {"lat_unc", latitude_uncertainty_attr_put},
    {"lng", longitude_attr_put},
    {"lng_unc", longitude_uncertainty_attr_put},
    {"alt", altitude_attr_put},
    {"alt_unc", altitude_uncertainty_attr_put},
    {"floor", floor_attr_put},
    {"h_abv_floor", height_above_floor_attr_put},
    {"h_unc", height_uncertainty_attr_put},
	{"f_label", floor_label_attr_put}
};

int handle_lci_set(struct nl_msg *msg, int argc,
	char **argv, void *ctx)
{
	void *data;
	char *ptr, *param_str, *val_str, valid = 0;
    int i, j;

	if (!argc)
		return -EINVAL;

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	for (i = 0; i < argc; i++) {
		ptr = argv[i];
		param_str = ptr;
		val_str = strchr(ptr, '=');

		if (!val_str)
			continue;

		*val_str++ = 0;

		for (j = 0; j < (sizeof(lci_opt) / sizeof(lci_opt[0])); j++) {
			if (strlen(lci_opt[j].option_name) == strlen(param_str) &&
				!strncmp(lci_opt[j].option_name, param_str, strlen(param_str)))
				break;
		}

		if (j != (sizeof(lci_opt) / sizeof(lci_opt[0]))) {
			if (lci_opt[j].attr_put(msg, val_str) < 0)
				printf("Invalid argument %s=%s, ignore it\n", param_str, val_str);
			else
				valid = 1;
		}

	}

	if (nla_put_u8(msg, MTK_NL80211_VENDOR_ATTR_LCI_DUMP_PARAMS, 1)) {
		printf("MTK_NL80211_VENDOR_ATTR_LCI_DUMP_PARAMS return error\n");
		return -EMSGSIZE;
	}

	nla_nest_end(msg, data);

	if (!valid)
		return -EINVAL;

	return 0;
}

COMMAND(set, lci,
	"[enable=<val:0-disable, 1-enable>]\n"
	"[lat=<latitude, 34bit>][lat_unc=<latitude uncertainty, 6bit>]\n"
	"[lng=<longitude, 34bit>][lng_unc=<longitude uncertainty, 6bit>]\n"
	"[alt=<altitude, 30bit>][alt_unc=<altitude uncertainty, 6bit>]\n"
	"[floor=<14bit>][h_abv_floor=<height above floor, 24bit>]"
	"[h_unc=<height_uncertainty, 0~24>][f_label=<floor label>]",
	MTK_NL80211_VENDOR_SUBCMD_SET_LCI, 0, CIB_NETDEV, handle_lci_set,
	"This command is used to set lci parameters");
