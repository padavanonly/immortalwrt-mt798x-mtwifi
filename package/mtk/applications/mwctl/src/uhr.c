/* Copyright (C) 2021 Mediatek Inc. */
#define _GNU_SOURCE

#include "mtk_vendor_nl80211.h"
#include "mt76-vendor.h"
#include "mwctl.h"

#define UHR_HELP " set <param>=<value>\n"\
	" cfg_reload\n"\
	" show_devinfo\n"\
	"\n\n"


int uhr_info_dump_callback(struct nl_msg *msg, void *cb)
{
	struct nlattr *tb[NL80211_ATTR_MAX + 1];
	struct nlattr *vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_MAX + 1];
	struct genlmsghdr *gnlh = nlmsg_data(nlmsg_hdr(msg));
	int err = 0;
	u16 value_u16;
	char *data = NULL;
	u8 value_u8;

	err = nla_parse(tb, NL80211_ATTR_MAX, genlmsg_attrdata(gnlh, 0),
			  genlmsg_attrlen(gnlh, 0), NULL);
	if (err < 0)
		return err;

	if (tb[NL80211_ATTR_VENDOR_DATA]) {
		printf("=====================================\n");
		err = nla_parse_nested(vndr_tb, MTK_NL80211_VENDOR_ATTR_UHR_MAX,
			tb[NL80211_ATTR_VENDOR_DATA], NULL);
		if (err < 0)
			return err;

		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DEV_MLD_ADDR]) {
			data = nla_data(vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DEV_MLD_ADDR]);
			printf("UHR MLD Addr: %02x:%02x:%02x:%02x:%02x:%02x\n",
				data[0], data[1], data[2], data[3], data[4], data[5]);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DEV_ENABLE]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DEV_ENABLE]);
			printf("UHR Enable: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_NPCA]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_NPCA]);
			printf("UHR NPCA: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DPS]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DPS]);
			printf("UHR DPS: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DSO]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DSO]);
			printf("UHR DSO: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DBE]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DBE]);
			printf("UHR DBE: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DUO]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_DUO]);
			printf("UHR DUO: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_AOM]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_AOM]);
			printf("UHR AOM: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_ELR]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_ELR]);
			printf("UHR ELR: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_OMP_TIMEOUT]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_OMP_TIMEOUT]);
			printf("UHR OMP Timeout: %d\n", value_u8);
		}
		printf("\n");
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_ENABLE]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_ENABLE]);
			printf("UHR SMD Enable: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_IDENITIFER]) {
			data = nla_data(vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_IDENITIFER]);
			printf("UHR SMD Identifier: %02x:%02x:%02x:%02x:%02x:%02x\n",
				data[0], data[1], data[2], data[3], data[4], data[5]);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_TYPE]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_TYPE]);
			printf("UHR SMD Type: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_PTK_MODE]) {
			value_u8 = nla_get_u8(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_PTK_MODE]);
			printf("UHR SMD PTK Mode: %d\n", value_u8);
		}
		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_TIMEOUT]) {
			value_u16 = nla_get_u16(
				vndr_tb[MTK_NL80211_VENDOR_ATTR_UHR_GET_UHR_SMD_TIMEOUT]);
			printf("UHR SMD Timeout: %d\n", value_u16);
		}
		printf("=====================================\n");
	} else
		printf("no information from driver\n");

	return 0;
}


static int handle_uhr_command(struct nl_msg *msg, int argc,
	char **argv, void *ctx)
{
	printf("%s\n", UHR_HELP);
	return 0;
}
TOPLEVEL(uhr,
	"",
	MTK_NL80211_VENDOR_SUBCMD_UHR, 0, CIB_NETDEV, handle_uhr_command,
	UHR_HELP);

#define UHR_SET_CMD_OPTIONS "uhr_enable=<0/1>\n"\
		"                0: disable\n"\
		"                1: enable\n"\
		"         npca=<0/1>\n"\
		"                0: disable\n"\
		"                1: enable\n\n"\
		"         dps=<0/1>\n"\
		"                0: disable\n"\
		"                1: enable\n\n"\
		"         smd_enable=<0/1>\n"\
		"                0: disable\n"\
		"                1: enable\n\n"\
		"         smd_identifier=<xx:xx:xx:xx:xx:xx>\n"\
		"         smd_timeout=<0~65535(TU)>\n"\
		"\n\n"

int handle_uhr_set_cmd(struct nl_msg *msg, int argc,
				char **argv, void *ctx)
{
	void *data;
	size_t len = 0;
	char *cmd_str;

	if (!argc) {
		printf("         %s\n", UHR_SET_CMD_OPTIONS);
		return -EINVAL;
	}

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	if (argc > 0) {
		cmd_str = argv[0];

		len = strlen(cmd_str);
		if (len) {
			if (nla_put_string(
				msg, MTK_NL80211_VENDOR_ATTR_UHR_SET_CMD_STR, cmd_str)) {
				return -EMSGSIZE;
			}
		}
	}

	nla_nest_end(msg, data);
	return 0;
}

#define UHR_SET_HELP "uhr set commands\n"
COMMAND(uhr, set,
	"",
	MTK_NL80211_VENDOR_SUBCMD_UHR, 0, CIB_NETDEV, handle_uhr_set_cmd,
	UHR_SET_HELP);

int handle_uhr_cfg_reload_by_profile(struct nl_msg *msg, int argc,
				char **argv, void *ctx)
{
	void *data;
	unsigned char reload = 1;

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	if (nla_put_u8(msg, MTK_NL80211_VENDOR_ATTR_UHR_UPDATE_CFG_BY_PROFILE, reload))
		return -EMSGSIZE;
	else
		printf("Update uhr configuration from profile\n");
	nla_nest_end(msg, data);
	return 0;
}

#define UHR_CFG_UPDATE_BY_PROFILE_HELP "update uhr configuration\n"
COMMAND(uhr, cfg_reload,
	"",
	MTK_NL80211_VENDOR_SUBCMD_UHR, 0, CIB_NETDEV, handle_uhr_cfg_reload_by_profile,
	UHR_CFG_UPDATE_BY_PROFILE_HELP);

int handle_uhr_show_devinfo(struct nl_msg *msg, int argc,
				char **argv, void *ctx)
{
	void *data;
	unsigned char show = 1;

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	if (nla_put_u8(msg, MTK_NL80211_VENDOR_ATTR_UHR_SHOW_DEVINFO, show)) {
		return -EMSGSIZE;
	}
	nla_nest_end(msg, data);
	register_handler(uhr_info_dump_callback, NULL);
	return 0;
}

#define UHR_SHOW_HELP "show uhr information\n"
COMMAND(uhr, show_devinfo,
	"",
	MTK_NL80211_VENDOR_SUBCMD_UHR, 0, CIB_NETDEV, handle_uhr_show_devinfo,
	UHR_SHOW_HELP);

