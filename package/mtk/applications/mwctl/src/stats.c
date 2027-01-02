/* Copyright (C) 2021 Mediatek Inc. */
#define _GNU_SOURCE

#include "mtk_vendor_nl80211.h"
#include "mt76-vendor.h"
#include "mwctl.h"

struct radio_stats {
	unsigned long BytesSent;
	unsigned long BytesReceived;
	unsigned long PacketsSent;
	unsigned long PacketsReceived;
	unsigned long ErrorsSent;
	unsigned long ErrorsReceived;
	unsigned long DiscardPacketsSent;
	unsigned long DiscardPacketsReceived;
	unsigned int PLCPErrorCount;
	unsigned int FCSErrorCount;
	unsigned int InvalidMACCount;
	unsigned int PacketsOtherReceived;
	unsigned long CtsReceived;
	unsigned long NoCtsReceived;
	unsigned long FrameHeaderError;
	unsigned long GoodPLCPReceived;
	unsigned long DPacketOtherMACReceived;
	unsigned long MPacketOtherMACReceived;
	unsigned long CPacketOtherMACReceived;
	unsigned long CtsOtherMACReceived;
	unsigned long RtsOtherMACReceived;
	unsigned int TotalChannelChangeCount;
	unsigned int ManualChannelChangeCount;
	unsigned int AutoStartupChannelChangeCount;
	unsigned int AutoUserChannelChangeCount;
	unsigned int AutoRefreshChannelChangeCount;
	unsigned int AutoDynamicChannelChangeCount;
	unsigned int AutoDFSChannelChangeCount;
	unsigned long UnicastPacketsSent;
	unsigned long UnicastPacketsReceived;
	unsigned long MulticastPacketsSent;
	unsigned long MulticastPacketsReceived;
	unsigned long BroadcastPacketsSent;
	unsigned long BroadcastPacketsReceived;
};

struct bss_stats {
	unsigned long BytesSent;
	unsigned long BytesReceived;
	unsigned long PacketsSent;
	unsigned long PacketsReceived;
	unsigned int ErrorsSent;
	unsigned int RetransCount;
	unsigned int FailedRetransCount;
	unsigned int RetryCount;
	unsigned int MultipleRetryCount;
	unsigned int ACKFailureCount;
	unsigned int AggregatedPacketCount;
	unsigned int ErrorsReceived;
	unsigned long UnicastPacketsSent;
	unsigned long UnicastPacketsReceived;
	unsigned int DiscardPacketsSent;
	unsigned int DiscardPacketsReceived;
	unsigned long MulticastPacketsSent;
	unsigned long MulticastPacketsReceived;
	unsigned long BroadcastPacketsSent;
	unsigned long BroadcastPacketsReceived;
	unsigned int UnknownProtoPacketsReceived;
	unsigned long DiscardPacketsSentBufOverflow;
	unsigned long DiscardPacketsSentNoAssoc;
	unsigned long FragSent;
	unsigned long SentNoAck;
	unsigned long DupReceived;
	unsigned long TooLongReceived;
	unsigned long TooShortReceived;
	unsigned long AckUcastReceived;
	unsigned long BytesSent_AC[4];
	unsigned long BytesReceived_AC[4];
};

struct sta_txrx_stats {
	unsigned long BytesSent;
	unsigned long BytesReceived;
	unsigned long PacketsSent;
	unsigned long PacketsReceived;
	unsigned int ErrorsSent;
	unsigned int ErrorsReceived;
	unsigned int RetransCount;
	unsigned int FailedRetransCount;
	unsigned int RetryCount;
	unsigned int MultipleRetryCount;
	unsigned long BytesSent_AC[4];
	unsigned long BytesReceived_AC[4];
};

struct sta_txrx_rates {
	unsigned int TxRate;
	unsigned int RxRate;
	unsigned int RxRate_rt;
	unsigned int TxRate_rt;
	unsigned int avg_tx_rate;
	unsigned int avg_rx_rate;
};

struct station {
	unsigned char MacAddr[ETH_ALEN];
	unsigned char VMacAddr[ETH_ALEN];
	unsigned short PhyMode;
	bool AuthenticationState;
	unsigned int LastConnectTime;
	signed short SignalStrength;
	signed short Noise;
	unsigned char Retransmissions;
	unsigned int UtilizationReceive;
	unsigned int UtilizationTransmit;
	struct sta_txrx_stats stats;
	struct sta_txrx_rates rates;
	bool repeater;
	bool valid;
};

struct wifi_sta_info {
        unsigned char MacAddr[MAC_ADDR_LEN];
        unsigned short PhyMode;
        bool AuthenticationState;
        unsigned int LastConnectTime;
        signed short SignalStrength;
        signed short Noise;
        unsigned long TxBytes;
        unsigned long RxBytes;
        unsigned long AvgTxBytes;
        unsigned long AvgRxBytes;
        unsigned long OneSecTxBytes;
        unsigned long OneSecRxBytes;
        unsigned char XtraRange;
        unsigned char BW;
        unsigned char Nss;
        unsigned char McsRate;
        unsigned int tx_latency_max;
        unsigned int tx_latency_min;
        unsigned int tx_latency_max_t2;
        unsigned int tx_latency_min_t2;
        unsigned int air_latency_max;
        unsigned int air_latency_min;
        unsigned int air_latency_max_t2;
        unsigned int air_latency_min_t2;
        bool valid;
};

DECLARE_SECTION(dump);

int radio_stat_callback(struct nl_msg *msg, void *cb)
{
	struct nlattr *tb[NL80211_ATTR_MAX + 1];
	struct nlattr *vndr_tb[MTK_NL80211_VENDOR_ATTR_RADIO_STATS_ATTR_MAX + 1];
	struct genlmsghdr *gnlh = nlmsg_data(nlmsg_hdr(msg));
	struct radio_stats *stat;
	int err = 0;

	err = nla_parse(tb, NL80211_ATTR_MAX, genlmsg_attrdata(gnlh, 0),
			  genlmsg_attrlen(gnlh, 0), NULL);
	if (err < 0)
		return err;

	if (tb[NL80211_ATTR_VENDOR_DATA]) {
		err = nla_parse_nested(vndr_tb, MTK_NL80211_VENDOR_ATTR_RADIO_STATS_ATTR_MAX,
			tb[NL80211_ATTR_VENDOR_DATA], NULL);
		if (err < 0)
			return err;

		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_RADIO_STATS]) {
			stat = (struct radio_stats*)nla_data(vndr_tb[MTK_NL80211_VENDOR_ATTR_RADIO_STATS]);
			printf("pktSent %lu pktReceived %lu ByteSent %lu ByteReceived %lu\n",
				stat->PacketsSent,stat->PacketsReceived,
				stat->BytesSent,stat->BytesReceived);
			printf("ErrorsSent %lu ErrorsReceived %lu UcSent %lu UcReceived %lu\n",
				stat->ErrorsSent,stat->ErrorsReceived,
				stat->UnicastPacketsSent,stat->UnicastPacketsReceived);
			printf("McSent %lu McReceived %lu BcSent %lu BcReceived %lu\n",
				stat->MulticastPacketsSent,stat->MulticastPacketsReceived,
				stat->BroadcastPacketsSent,stat->BroadcastPacketsReceived);
		}
	} else
		printf("No Stats from driver\n");

	return 0;
}

int radio_stats_handle(struct nl_msg *msg, int argc,
	char **argv, void *ctx)
{
	void *data;
	u8 stats[4];
	int ret_offset = 0;

	if (argc > 1)
		return -EINVAL;

	memset(stats, 0, 4);
	register_handler(radio_stat_callback, NULL);

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	ret_offset = add_msg_band_link_id(msg, get_band_link_id(),
		MTK_NL80211_VENDOR_ATTR_RADIO_STATS_BAND_LINK_ID);
	if (ret_offset < 0)
		return ret_offset;

	if (nla_put(msg, MTK_NL80211_VENDOR_ATTR_RADIO_STATS, 0, stats))
		return -EMSGSIZE;

	nla_nest_end(msg, data);
	return 0;
}

COMMAND(dump, radio_stats, "",
	MTK_NL80211_VENDOR_SUBCMD_GET_RADIO_STATS, 0, CIB_NETDEV, radio_stats_handle,
	"This command is used to get radio stats");

int bss_stat_callback(struct nl_msg *msg, void *cb)
{
	struct nlattr *tb[NL80211_ATTR_MAX + 1];
	struct nlattr *vndr_tb[MTK_NL80211_VENDOR_ATTR_BSS_STATS_ATTR_MAX + 1];
	struct genlmsghdr *gnlh = nlmsg_data(nlmsg_hdr(msg));
	struct bss_stats *stat;
	int err = 0;

	err = nla_parse(tb, NL80211_ATTR_MAX, genlmsg_attrdata(gnlh, 0),
			  genlmsg_attrlen(gnlh, 0), NULL);
	if (err < 0)
		return err;

	if (tb[NL80211_ATTR_VENDOR_DATA]) {
		err = nla_parse_nested(vndr_tb, MTK_NL80211_VENDOR_ATTR_BSS_STATS_ATTR_MAX,
			tb[NL80211_ATTR_VENDOR_DATA], NULL);
		if (err < 0)
			return err;

		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_BSS_STATS]) {
			stat = (struct bss_stats*)nla_data(vndr_tb[MTK_NL80211_VENDOR_ATTR_BSS_STATS]);
			printf("pktSent %lu pktReceived %lu\n",
				stat->PacketsSent, stat->PacketsReceived);
			printf("ByteSent %lu ByteReceived %lu\n",
				stat->BytesSent, stat->BytesReceived);
			printf("ErrorsSent %u ErrorsReceived %u\n",
				stat->ErrorsSent, stat->ErrorsReceived);
			printf("DiscardPacketsSent %u DiscardPacketsReceived %u\n",
				stat->DiscardPacketsSent, stat->DiscardPacketsReceived);
			printf("UcSent %lu UcReceived %lu\n",
				stat->UnicastPacketsSent, stat->UnicastPacketsReceived);
			printf("McSent %lu McReceived %lu\n",
				stat->MulticastPacketsSent, stat->MulticastPacketsReceived);
			printf("BcSent %lu BcReceived %lu\n",
				stat->BroadcastPacketsSent, stat->BroadcastPacketsReceived);
			printf("RetransCount %u FailedRetransCount %u\n",
				stat->RetransCount, stat->FailedRetransCount);
			printf("RetryCount %u MultipleRetryCount %u\n",
				stat->RetryCount, stat->MultipleRetryCount);
			printf("AggregatedPacketCount %u SentNoAck %lu ACKFailureCount %u\n",
				stat->AggregatedPacketCount, stat->SentNoAck, stat->ACKFailureCount);
			printf("BytesSent_AC[0] %lu AC[1] %lu AC[2] %lu AC[3] %lu\n",
				stat->BytesSent_AC[0], stat->BytesSent_AC[1],
				stat->BytesSent_AC[2],stat->BytesSent_AC[3]);
			printf("BytesReceived_AC[0] %lu AC[1] %lu AC[2] %lu AC[3] %lu\n",
				stat->BytesReceived_AC[0], stat->BytesReceived_AC[1],
				stat->BytesReceived_AC[2],stat->BytesReceived_AC[3]);
		}
	} else
		printf("No Stats from driver\n");

	return 0;
}

int bss_stats_handle(struct nl_msg *msg, int argc,
	char **argv, void *ctx)
{
	void *data;
	u8 stats[4];
	int ret_offset = 0;

	if (argc > 2)
		return -EINVAL;

	memset(stats, 0, 4);
	register_handler(bss_stat_callback, NULL);

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	ret_offset = add_msg_band_link_id(msg, get_band_link_id(),
		MTK_NL80211_VENDOR_ATTR_BSS_STATS_BAND_LINK_ID);
	if (ret_offset < 0)
		return ret_offset;

	if (nla_put(msg, MTK_NL80211_VENDOR_ATTR_BSS_STATS, 0, stats))
		return -EMSGSIZE;

	nla_nest_end(msg, data);
	return 0;
}

COMMAND(dump, bss_stats, "",
	MTK_NL80211_VENDOR_SUBCMD_GET_BSS_STATS, 0, CIB_NETDEV, bss_stats_handle,
	"This command is used to get BSS stats");

int sta_stat_callback(struct nl_msg *msg, void *cb)
{
	struct nlattr *tb[NL80211_ATTR_MAX + 1];
	struct nlattr *vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_ATTR_MAX + 1];
	struct genlmsghdr *gnlh = nlmsg_data(nlmsg_hdr(msg));
	struct station *stat;
	int err = 0;

	err = nla_parse(tb, NL80211_ATTR_MAX, genlmsg_attrdata(gnlh, 0),
			  genlmsg_attrlen(gnlh, 0), NULL);
	if (err < 0)
		return err;

	if (tb[NL80211_ATTR_VENDOR_DATA]) {
		err = nla_parse_nested(vndr_tb, MTK_NL80211_VENDOR_ATTR_STA_ATTR_MAX,
			tb[NL80211_ATTR_VENDOR_DATA], NULL);
		if (err < 0)
			return err;

		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_STA]) {
			stat = (struct station*)nla_data(vndr_tb[MTK_NL80211_VENDOR_ATTR_STA]);
			printf("pktSent %lu pktReceived %lu ByteSent %lu ByteReceived %lu\n",
				stat->stats.PacketsSent,stat->stats.PacketsReceived,
				stat->stats.BytesSent,stat->stats.BytesReceived);
			printf("ErrorsSent %u ErrorsReceived %u RetransCount %u RetryCount %u\n",
				stat->stats.ErrorsSent,stat->stats.ErrorsReceived,
				stat->stats.RetransCount,stat->stats.RetryCount);
			printf("FailedRetransCount %u MultipleRetryCount %u\n",
				stat->stats.FailedRetransCount,stat->stats.MultipleRetryCount);
			printf("SignalStrength %d\n", stat->SignalStrength);
			printf("BytesSent_AC[0] %lu AC[1] %lu AC[2] %lu AC[3] %lu\n",
				stat->stats.BytesSent_AC[0], stat->stats.BytesSent_AC[1],
				stat->stats.BytesSent_AC[2],stat->stats.BytesSent_AC[3]);
			printf("BytesReceived_AC[0] %lu AC[1] %lu AC[2] %lu AC[3] %lu\n",
				stat->stats.BytesReceived_AC[0], stat->stats.BytesReceived_AC[1],
				stat->stats.BytesReceived_AC[2],stat->stats.BytesReceived_AC[3]);
			printf("MacAddr %02x:%02x:%02x:%02x:%02x:%02x:\n",
				   stat->MacAddr[0],
				   stat->MacAddr[1],
				   stat->MacAddr[2],
				   stat->MacAddr[3],
				   stat->MacAddr[4],
				   stat->MacAddr[5] );
			printf("VMacAddr %02x:%02x:%02x:%02x:%02x:%02x:\n",
				   stat->VMacAddr[0],
				   stat->VMacAddr[1],
				   stat->VMacAddr[2],
				   stat->VMacAddr[3],
				   stat->VMacAddr[4],
				   stat->VMacAddr[5] );
			printf("AuthenticationState %u\n", stat->AuthenticationState);
			printf("LastConnectTime %u\n", stat->LastConnectTime);
			printf("Noise %d\n", stat->Noise);
			printf("Retransmissions %u\n", stat->Retransmissions);
			printf("UtilizationReceive %u\n", stat->UtilizationReceive);
			printf("UtilizationTransmit %u\n", stat->UtilizationTransmit);
			printf(" stats.BytesSent %lu\n", stat->stats.BytesSent);
			printf(" stats.BytesReceived %lu\n", stat->stats.BytesReceived);
			printf(" stats.PacketsSent %lu\n", stat->stats.PacketsSent);
			printf(" stats.PacketsReceived %lu\n", stat->stats.PacketsReceived);
			printf(" stats.ErrorsSent %u\n", stat->stats.ErrorsSent);
			printf(" stats.ErrorsReceived %u\n", stat->stats.ErrorsReceived);
			printf(" stats.RetransCount %u\n", stat->stats.RetransCount);
			printf(" stats.FailedRetransCount %u\n", stat->stats.FailedRetransCount);
			printf(" stats.RetryCount %u\n", stat->stats.RetryCount);
			printf(" stats.MultipleRetryCount %u\n", stat->stats.MultipleRetryCount);

			printf(" rates.TxRate %u\n", stat->rates.TxRate);
			printf(" rates.RxRate %u\n", stat->rates.RxRate);
			printf(" rates.RxRate_rt %u\n", stat->rates.RxRate_rt);
			printf(" rates.TxRate_rt %u\n", stat->rates.TxRate_rt);
			printf(" rates.avg_tx_rate %u\n", stat->rates.avg_tx_rate);
			printf(" rates.avg_rx_rate %u\n", stat->rates.avg_rx_rate);

			printf("repeater %u\n", stat->repeater);
			printf("valid %u\n", stat->valid);

		}
	} else
		printf("No Stats from driver\n");

	return 0;
}

int sta_stats_handle(struct nl_msg *msg, int argc,
	char **argv, void *ctx)
{
	void *data;
	u8 Addr[ETH_ALEN];
	int matches;
	char *token;
	int ret_offset = 0;

	if (!argc || argc != 1)
		return -EINVAL;

	register_handler(sta_stat_callback, NULL);

	for (matches = 0, token = strtok(argv[0], ":"); token != NULL && (matches < ETH_ALEN); token = strtok(NULL, ":")) {
		Addr[matches++] = strtol(token, NULL, 16);
	}

	if (matches != ETH_ALEN)
		return -EINVAL;

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	ret_offset = add_msg_band_link_id(msg, get_band_link_id(),
		MTK_NL80211_VENDOR_ATTR_STA_BAND_LINK_ID);
	if (ret_offset < 0)
		return ret_offset;

	if (nla_put(msg, MTK_NL80211_VENDOR_ATTR_STA, ETH_ALEN, Addr))
		return -EMSGSIZE;

	nla_nest_end(msg, data);
	return 0;
}

COMMAND(dump, sta_stats, "<mac_addr>(xx:xx:xx:xx:xx:xx)",
	MTK_NL80211_VENDOR_SUBCMD_GET_STA, 0, CIB_NETDEV, sta_stats_handle,
	"This command is used to get station stats");

int sta_info_callback(struct nl_msg *msg, void *cb)
{
	struct nlattr *tb[NL80211_ATTR_MAX + 1];
	struct nlattr *vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_ATTR_MAX + 1];
	struct genlmsghdr *gnlh = nlmsg_data(nlmsg_hdr(msg));
	struct station_information *stat;
	int err = 0;
	unsigned char i;

	err = nla_parse(tb, NL80211_ATTR_MAX, genlmsg_attrdata(gnlh, 0),
			  genlmsg_attrlen(gnlh, 0), NULL);
	if (err < 0)
		return err;

	if (tb[NL80211_ATTR_VENDOR_DATA]) {
		err = nla_parse_nested(vndr_tb, MTK_NL80211_VENDOR_ATTR_STA_ATTR_MAX,
			tb[NL80211_ATTR_VENDOR_DATA], NULL);
		if (err < 0)
			return err;

		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_MAC]) {
			stat = (struct station_information *)nla_data(vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_MAC]);

			printf("mac %02x:%02x:%02x:%02x:%02x:%02x\n",
				   stat->mac[0],
				   stat->mac[1],
				   stat->mac[2],
				   stat->mac[3],
				   stat->mac[4],
				   stat->mac[5] );
			printf("tx_phymode %u\n", stat->tx_phymode);
			printf("rx_phymode %u\n", stat->rx_phymode);
			printf("tx_bw %u\n", stat->tx_bw);
			printf("rx_bw %u\n", stat->rx_bw);
			printf("tx_nss %u\n", stat->tx_nss);
			printf("tx_mcs %u\n", stat->tx_mcs);
			printf("rx_nss %u\n", stat->rx_nss);
			printf("rx_mcs %u\n", stat->rx_mcs);
			printf("rx_bytes %llu\n", stat->rx_bytes);
			printf("tx_bytes %llu\n", stat->tx_bytes);
			printf("rx_packets %lu\n", stat->rx_packets);
			printf("tx_packets %lu\n", stat->tx_packets);
			printf("rssi %hhd %hhd %hhd %hhd\n",
				   stat->rssi[0],
				   stat->rssi[1],
				   stat->rssi[2],
				   stat->rssi[3]);
			printf("snr %u %u %u %u\n",
				   stat->snr[0],
				   stat->snr[1],
				   stat->snr[2],
				   stat->snr[3]);
			printf("tx_rate %lu\n", stat->tx_rate);
			printf("rx_rate %lu\n", stat->rx_rate);
			printf("cap_phymode %u\n", stat->cap_phymode);
			printf("mlo_enable %u\n", stat->mlo_enable);
			printf("mld_mac %02x:%02x:%02x:%02x:%02x:%02x\n",
				   stat->mld_mac[0],
				   stat->mld_mac[1],
				   stat->mld_mac[2],
				   stat->mld_mac[3],
				   stat->mld_mac[4],
				   stat->mld_mac[5] );

			for( i=0; i<3; i++ )
			{
				printf("mlo_link[%u].valid %u\n", i, stat->mlo_link[i].valid);
				if( stat->mlo_link[i].valid ) {
					printf("  mlo_link[%u].link_address %02x:%02x:%02x:%02x:%02x:%02x\n", i,
						   stat->mlo_link[i].link_address[0],
						   stat->mlo_link[i].link_address[1],
						   stat->mlo_link[i].link_address[2],
						   stat->mlo_link[i].link_address[3],
						   stat->mlo_link[i].link_address[4],
						   stat->mlo_link[i].link_address[5] );
					printf("  mlo_link[%u].rx_bytes %llu\n", i, stat->mlo_link[i].rx_bytes);
					printf("  mlo_link[%u].tx_bytes %llu\n", i, stat->mlo_link[i].tx_bytes);
					printf("  mlo_link[%u].rx_packets %lu\n", i, stat->mlo_link[i].rx_packets);
					printf("  mlo_link[%u].tx_packets %lu\n", i, stat->mlo_link[i].tx_packets);
					printf("  mlo_link[%u].rssi %hhd %hhd %hhd %hhd\n", i,
						   stat->mlo_link[i].rssi[0],
						   stat->mlo_link[i].rssi[1],
						   stat->mlo_link[i].rssi[2],
						   stat->mlo_link[i].rssi[3] );
					printf("  mlo_link[%u].snr %u %u %u %u\n", i,
						   stat->mlo_link[i].snr[0],
						   stat->mlo_link[i].snr[1],
						   stat->mlo_link[i].snr[2],
						   stat->mlo_link[i].snr[3] );
					printf("  mlo_link[%u].tx_rate %lu\n", i, stat->mlo_link[i].tx_rate);
					printf("  mlo_link[%u].rx_rate %lu\n", i, stat->mlo_link[i].rx_rate);
				}
				printf("\n");
			}
		}
	} else
		printf("No Stats from driver\n");

	return 0;
}

int sta_info_handle(struct nl_msg *msg, int argc,
	char **argv, void *ctx)
{
	void *data;
	u8 Addr[ETH_ALEN];
	int matches;
	char *token;

	if (!argc || argc != 1)
		return -EINVAL;

	register_handler(sta_info_callback, NULL);

	for (matches = 0, token = strtok(argv[0], ":"); token != NULL; token = strtok(NULL, ":")) {
		Addr[matches++] = strtol(token, NULL, 16);
	}
	//matches++;

	if (matches != ETH_ALEN)
		return -EINVAL;

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	if (nla_put(msg, MTK_NL80211_VENDOR_ATTR_STA_MAC, ETH_ALEN, Addr))
		return -EMSGSIZE;

	nla_nest_end(msg, data);

	return 0;
}

COMMAND(dump, sta_info, "<mac_addr>(xx:xx:xx:xx:xx:xx)",
	MTK_NL80211_VENDOR_SUBCMD_GET_STA, 0, CIB_NETDEV, sta_info_handle,
	"This command is used to get station stats");


/*

struct station_caps {
unsigned char mac[6];
unsigned char wpa_psk;
}

*/
int sta_caps_callback(struct nl_msg *msg, void *cb)
{
	struct nlattr *tb[NL80211_ATTR_MAX + 1];
	struct nlattr *vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_ATTR_MAX + 1];
	struct genlmsghdr *gnlh = nlmsg_data(nlmsg_hdr(msg));
	struct station_caps *caps;
	int err = 0;

	err = nla_parse(tb, NL80211_ATTR_MAX, genlmsg_attrdata(gnlh, 0),
					genlmsg_attrlen(gnlh, 0), NULL);

	if (err < 0)
		return err;

	if (tb[NL80211_ATTR_VENDOR_DATA]) {
		err = nla_parse_nested(vndr_tb, MTK_NL80211_VENDOR_ATTR_STA_ATTR_MAX,
							   tb[NL80211_ATTR_VENDOR_DATA], NULL);
		if (err < 0)
			return err;

		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_CAPS]) {
			caps = (struct station_caps *)nla_data(vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_CAPS]);

			printf("mac %02x:%02x:%02x:%02x:%02x:%02x\n",
				   caps->mac[0],
				   caps->mac[1],
				   caps->mac[2],
				   caps->mac[3],
				   caps->mac[4],
				   caps->mac[5] );
			printf("wpa_psk %u\n", caps->wpa_psk);
			printf("wpa_ent %u\n", caps->wpa_ent);
			printf("wpa2_psk %u\n", caps->wpa2_psk);
			printf("wpa2_ent %u\n", caps->wpa2_ent);
			printf("wpa3_psk %u\n", caps->wpa3_psk);

			printf("owe %u\n", caps->owe);
			printf("wme %u\n", caps->wme);
			printf("qca %u\n", caps->qca);
			printf("privacy %u\n", caps->privacy);
			printf("stbc %u\n", caps->stbc);
			printf("ldpc %u\n", caps->ldpc);
			printf("wme_ps %u\n", caps->wme_ps);
			printf("txbf %u\n", caps->txbf);

			printf("amsdu %u\n", caps->amsdu);
			printf("ampdu %u\n", caps->ampdu);
			printf("uapsd %u\n", caps->uapsd);
			printf("mumimo %u\n", caps->mumimo);
			printf("_2ghz %u\n", caps->_2ghz);
			printf("_5ghz %u\n", caps->_5ghz);
			printf("_6ghz %u\n", caps->_6ghz);
			printf("rrm %u\n", caps->rrm);
			printf("fbt %u\n", caps->fbt);
			printf("btm %u\n", caps->btm);
			printf("_11n_2g_256qam %u\n", caps->_11n_2g_256qam);
			printf("_11nac_1024qam %u\n", caps->_11nac_1024qam);
			printf("mlo %u\n", caps->mlo);
		}
	} else
		printf("No Stats from driver\n");

	return 0;
}

int sta_caps_handle(struct nl_msg *msg, int argc,
					char **argv, void *ctx)
{
	void *data;
	u8 Addr[ETH_ALEN];
	int matches;
	char *token;

	if (!argc || argc != 1)
		return -EINVAL;

	register_handler(sta_caps_callback, NULL);

	for (matches = 0, token = strtok(argv[0], ":"); token != NULL; token = strtok(NULL, ":")) {
		Addr[matches++] = strtol(token, NULL, 16);
	}
	//matches++;

	if (matches != ETH_ALEN)
		return -EINVAL;

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	if (nla_put(msg, MTK_NL80211_VENDOR_ATTR_STA_CAPS, ETH_ALEN, Addr))
		return -EMSGSIZE;

	nla_nest_end(msg, data);
	printf("%s:%d\n", __FUNCTION__, __LINE__);
	if (fflush(NULL) == EOF)
		return -EIO;

	return 0;
}

COMMAND(dump, sta_caps, "<mac_addr>(xx:xx:xx:xx:xx:xx)",
		MTK_NL80211_VENDOR_SUBCMD_GET_STA, 0, CIB_NETDEV, sta_caps_handle,
		"This command is used to get station capabilties");

static double bytes_to_mbps(unsigned long bytes) {
	unsigned long bits = bytes * 8;

	/* 1024*1024 = 1048576*/
	double mbps = (double)bits / (1048576);
	return mbps;
}

#define BW_ARRAY_MAX 6
static char *bw_to_string(unsigned char bandwidth){
	char *bw_str[BW_ARRAY_MAX] = {"20M", "40M", "80M", "160M", "320M", "N/A"};

	if (bandwidth < BW_ARRAY_MAX)
		return bw_str[bandwidth];

	return bw_str[BW_ARRAY_MAX-1];
}

int gtb_sta_stat_callback(struct nl_msg *msg, void *cb)
{
	struct nlattr *tb[NL80211_ATTR_MAX + 1];
	struct nlattr *vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_ATTR_MAX + 1];
	struct genlmsghdr *gnlh = nlmsg_data(nlmsg_hdr(msg));
	struct wifi_sta_info *stat;
	int err = 0;

	err = nla_parse(tb, NL80211_ATTR_MAX, genlmsg_attrdata(gnlh, 0),
			  genlmsg_attrlen(gnlh, 0), NULL);
	if (err < 0)
		return err;

	if (tb[NL80211_ATTR_VENDOR_DATA]) {
		err = nla_parse_nested(vndr_tb, MTK_NL80211_VENDOR_ATTR_STA_ATTR_MAX,
			tb[NL80211_ATTR_VENDOR_DATA], NULL);
		if (err < 0)
			return err;

		if (vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_INFO_GTBAPP_FORMAT]) {
			stat = (struct wifi_sta_info*)nla_data(vndr_tb[MTK_NL80211_VENDOR_ATTR_STA_INFO_GTBAPP_FORMAT]);
			printf("[%d][%d] RSSI %d, LAT1 %5u(ms) LAT2 %5u(ms), AIR_LAT1 %5u(ms) AIR_LAT2 %5u(ms), TX %7.2f Mbps, RX %7.2f Mbps, BW %s, %dS-M%d\n",
				stat->valid, stat->XtraRange, stat->SignalStrength,
				stat->tx_latency_max, stat->tx_latency_max_t2,
				stat->air_latency_max, stat->air_latency_max_t2,
				bytes_to_mbps(stat->OneSecTxBytes), bytes_to_mbps(stat->OneSecRxBytes),
				bw_to_string(stat->BW), stat->Nss, stat->McsRate);
		}
	} else
		printf("No Stats from driver\n");

	return 0;
}

int gtb_sta_stats_handle(struct nl_msg *msg, int argc,
	char **argv, void *ctx)
{
	void *data;
	u8 Addr[ETH_ALEN];
	int matches;
	char *token;

	if (!argc || argc != 1)
		return -EINVAL;

	register_handler(gtb_sta_stat_callback, NULL);

	for (matches = 0, token = strtok(argv[0], ":"); token != NULL && (matches < ETH_ALEN); token = strtok(NULL, ":")) {
		Addr[matches++] = strtol(token, NULL, 16);
	}

	if (matches != ETH_ALEN)
		return -EINVAL;

	data = nla_nest_start(msg, NL80211_ATTR_VENDOR_DATA);
	if (!data)
		return -ENOMEM;

	if (nla_put(msg, MTK_NL80211_VENDOR_ATTR_STA_INFO_GTBAPP_FORMAT, ETH_ALEN, Addr))
		return -EMSGSIZE;

	nla_nest_end(msg, data);
	return 0;
}

COMMAND(dump, gtb_sta_stats, "<mac_addr>(xx:xx:xx:xx:xx:xx)",
	MTK_NL80211_VENDOR_SUBCMD_GET_STA, 0, CIB_NETDEV, gtb_sta_stats_handle,
	"This command is used to get station stats");

