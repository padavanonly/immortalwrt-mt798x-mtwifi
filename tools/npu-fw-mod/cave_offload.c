#define NPU_MOD_ROLE		1u
#define NPU_MOD_CAVE_VA		0x4e10c000u
#define NPU_MOD_STATE_PA	0x09814000u
#define NPU_MOD_ORIG_HANDLER	0x4e108254u
#define NPU_MOD_HAS_RING5_CMDS	1u

#include "cave_common.h"

#define EIP202_CDR5_BASE	0x15685000u
#define EIP202_RDR5_BASE	0x15685800u

#define R5_BASE_LO		0x00u
#define R5_BASE_HI		0x04u
#define R5_RING_SIZE		0x18u
#define R5_DESC_SIZE		0x1cu
#define R5_CFG			0x20u
#define R5_DMA_CFG		0x24u
#define R5_THRESH		0x28u
#define R5_COUNT		0x2cu
#define R5_PROC_COUNT		0x30u
#define R5_PNTR			0x34u
#define R5_PROC_PNTR		0x38u
#define R5_STAT			0x3cu
#define R5_VERSION		0x7fcu

static inline void npu_mmio_w32(uint32_t addr, uint32_t val)
{
	*(volatile uint32_t *)(uintptr_t)addr = val;
}

static inline uint32_t npu_mmio_r32(uint32_t addr)
{
	return *(volatile uint32_t *)(uintptr_t)addr;
}

__attribute__((noinline, section(".text.mod_r5_mul")))
static uint32_t npu_mul_u32(uint32_t a, uint32_t b)
{
	uint32_t res = 0u;

	while (b) {
		if (b & 1u)
			res += a;
		a <<= 1u;
		b >>= 1u;
	}
	return res;
}

__attribute__((noinline, section(".text.mod_r5_rst")))
static void npu_ring5_hw_reset(void)
{
	__asm__ volatile("memw" ::: "memory");
	npu_mmio_w32(EIP202_CDR5_BASE + R5_COUNT, (1u << 31));
	npu_mmio_w32(EIP202_CDR5_BASE + R5_PROC_COUNT, (1u << 31));
	npu_mmio_w32(EIP202_CDR5_BASE + R5_PNTR, 0u);
	npu_mmio_w32(EIP202_CDR5_BASE + R5_RING_SIZE, 0u);
	npu_mmio_w32(EIP202_CDR5_BASE + R5_BASE_LO, 0u);
	npu_mmio_w32(EIP202_CDR5_BASE + R5_BASE_HI, 0u);
	npu_mmio_w32(EIP202_CDR5_BASE + R5_DESC_SIZE, 0u);
	npu_mmio_w32(EIP202_CDR5_BASE + R5_CFG, 0u);
	npu_mmio_w32(EIP202_CDR5_BASE + R5_DMA_CFG, 0x01000000u);
	npu_mmio_w32(EIP202_CDR5_BASE + R5_THRESH, 0u);
	npu_mmio_w32(EIP202_CDR5_BASE + R5_STAT, 0xffu);

	npu_mmio_w32(EIP202_RDR5_BASE + R5_COUNT, (1u << 31));
	npu_mmio_w32(EIP202_RDR5_BASE + R5_PROC_COUNT, (1u << 31));
	npu_mmio_w32(EIP202_RDR5_BASE + R5_PNTR, 0u);
	npu_mmio_w32(EIP202_RDR5_BASE + R5_PROC_PNTR, 0u);
	npu_mmio_w32(EIP202_RDR5_BASE + R5_RING_SIZE, 0u);
	npu_mmio_w32(EIP202_RDR5_BASE + R5_BASE_LO, 0u);
	npu_mmio_w32(EIP202_RDR5_BASE + R5_BASE_HI, 0u);
	npu_mmio_w32(EIP202_RDR5_BASE + R5_DESC_SIZE, 0u);
	npu_mmio_w32(EIP202_RDR5_BASE + R5_CFG, 0u);
	npu_mmio_w32(EIP202_RDR5_BASE + R5_DMA_CFG, 0x01800000u);
	npu_mmio_w32(EIP202_RDR5_BASE + R5_THRESH, 0u);
	npu_mmio_w32(EIP202_RDR5_BASE + R5_STAT, 0xffu);
	__asm__ volatile("memw" ::: "memory");
}

__attribute__((noinline, section(".text.mod_r5_init")))
static uint32_t npu_mod_ring5_init_cmd(volatile struct npu_mod_state *st,
				       struct npu_mbox_msg *msg)
{
	uint32_t sub = msg->msg2;
	uint32_t val = msg->msg3;

	if (sub == 0u) {
		st->ring5_cdr_pa = val;
	} else if (sub == 1u) {
		st->ring5_rdr_pa = val;
	} else if (sub == 2u) {
		st->ring5_cdr_desc_size = val;
	} else if (sub == 3u) {
		st->ring5_rdr_desc_size = val;
	} else if (sub == 4u) {
		st->ring5_cdr_dma_cfg = val;
	} else if (sub == 5u) {
		st->ring5_rdr_dma_cfg = val;
	} else if (sub == 6u) {
		uint32_t entries = val & 0xffu;
		uint32_t own_en = (val >> 8) & 1u;
		uint32_t stride = (st->ring5_cdr_desc_size >> 16) & 0xffu;
		uint32_t rd_stride = (st->ring5_rdr_desc_size >> 16) & 0xffu;
		uint32_t ver = npu_mmio_r32(EIP202_CDR5_BASE + R5_VERSION);
		uint32_t ring_words;

		if ((ver & 0xffffu) != 0x35cau ||
		    st->ring5_cdr_pa == 0u || st->ring5_rdr_pa == 0u ||
		    entries == 0u || entries > 64u ||
		    stride == 0u || stride != rd_stride) {
			st->last_err = 0x86000001u;
			msg->msg1 = 0xdead0086u;
			msg->msg2 = ver;
			msg->msg3 = stride;
			msg->msg4 = rd_stride;
			return 4u;
		}

		ring_words = npu_mul_u32(entries, stride);
		st->ring5_size = entries;
		st->ring5_rdr_own_en = own_en;
		st->ring5_cdr_idx = 0u;
		st->ring5_rdr_idx = 0u;

		npu_ring5_hw_reset();

		npu_mmio_w32(EIP202_CDR5_BASE + R5_BASE_LO, st->ring5_cdr_pa);
		npu_mmio_w32(EIP202_CDR5_BASE + R5_BASE_HI, 0u);
		npu_mmio_w32(EIP202_CDR5_BASE + R5_RING_SIZE,
			     (ring_words & 0x3fffffu) << 2);
		npu_mmio_w32(EIP202_CDR5_BASE + R5_DESC_SIZE,
			     st->ring5_cdr_desc_size);
		npu_mmio_w32(EIP202_CDR5_BASE + R5_CFG,
			     ((stride & 0x3ffu) << 16) | (stride & 0xffffu));
		npu_mmio_w32(EIP202_CDR5_BASE + R5_DMA_CFG,
			     st->ring5_cdr_dma_cfg);
		npu_mmio_w32(EIP202_CDR5_BASE + R5_THRESH, 0u);

		npu_mmio_w32(EIP202_RDR5_BASE + R5_BASE_LO, st->ring5_rdr_pa);
		npu_mmio_w32(EIP202_RDR5_BASE + R5_BASE_HI, 0u);
		npu_mmio_w32(EIP202_RDR5_BASE + R5_RING_SIZE,
			     (ring_words & 0x3fffffu) << 2);
		npu_mmio_w32(EIP202_RDR5_BASE + R5_DESC_SIZE,
			     st->ring5_rdr_desc_size);
		npu_mmio_w32(EIP202_RDR5_BASE + R5_CFG,
			     (own_en ? (1u << 31) : 0u) |
			     ((stride & 0xfffu) << 16) | (stride & 0xffffu));
		npu_mmio_w32(EIP202_RDR5_BASE + R5_THRESH,
			     ring_words & 0x3fffffu);
		npu_mmio_w32(EIP202_RDR5_BASE + R5_DMA_CFG,
			     st->ring5_rdr_dma_cfg);

		st->feature_flags |= NPU_MOD_FLAG_RING5_ACTIVE;
		__asm__ volatile("memw" ::: "memory");

		msg->msg1 = NPU_MOD_MAGIC;
		msg->msg2 = ver;
		msg->msg3 = ring_words;
		msg->msg4 = st->feature_flags;
		return 4u;
	} else {
		msg->msg1 = 0xdead0086u;
		msg->msg2 = sub;
		msg->msg3 = val;
		msg->msg4 = 0u;
		return 4u;
	}

	__asm__ volatile("memw" ::: "memory");
	msg->msg1 = NPU_MOD_MAGIC;
	msg->msg2 = sub;
	msg->msg3 = val;
	msg->msg4 = st->feature_flags;
	return 4u;
}

__attribute__((noinline, section(".text.mod_r5_run")))
static uint32_t npu_mod_ring5_run_cmd(volatile struct npu_mod_state *st,
				      struct npu_mbox_msg *msg)
{
	uint32_t prep_words = msg->msg2 ? msg->msg2 : 32u;
	uint32_t max_polls = msg->msg3;
	uint32_t polls, proc_raw = 0u, cdr_stat, rdr_stat;
	uint32_t t0 = 0u, t1 = 0u, cycles, done = 0u;

	if (!(st->feature_flags & NPU_MOD_FLAG_RING5_ACTIVE) ||
	    prep_words == 0u || prep_words > 0x3fffu) {
		st->ring5_err++;
		st->last_err = 0x87000001u;
		msg->msg1 = 0xdead0087u;
		msg->msg2 = st->feature_flags;
		msg->msg3 = prep_words;
		msg->msg4 = 0u;
		return 4u;
	}

	if (max_polls < 1000u)
		max_polls = 100000u;
	if (max_polls > 500000u)
		max_polls = 500000u;

	__asm__ volatile("rsr %0, ccount" : "=r"(t0));
	__asm__ volatile("memw" ::: "memory");
	npu_mmio_w32(EIP202_RDR5_BASE + R5_COUNT, (prep_words & 0x3fffu) << 2);
	__asm__ volatile("memw" ::: "memory");
	npu_mmio_w32(EIP202_CDR5_BASE + R5_COUNT, (prep_words & 0x3fffu) << 2);
	__asm__ volatile("memw" ::: "memory");

	for (polls = 0u; polls < max_polls; polls++) {
		proc_raw = npu_mmio_r32(EIP202_RDR5_BASE + R5_PROC_COUNT);
		if (((proc_raw >> 2) & 0x3fffffu) >= prep_words ||
		    ((proc_raw >> 24) & 0x7fu) >= 1u) {
			done = 1u;
			break;
		}
	}
	__asm__ volatile("rsr %0, ccount" : "=r"(t1));
	cycles = t1 - t0;

	cdr_stat = npu_mmio_r32(EIP202_CDR5_BASE + R5_STAT);
	rdr_stat = npu_mmio_r32(EIP202_RDR5_BASE + R5_STAT);
	st->ring5_last_stat = ((cdr_stat & 0xffffu) << 16) | (rdr_stat & 0xffffu);
	st->ring5_last_cycles = cycles;

	if (!done) {
		st->ring5_err++;
		st->last_err = 0x87000002u;
		msg->msg1 = 0xdead0087u;
		msg->msg2 = st->ring5_last_stat;
		msg->msg3 = cycles;
		msg->msg4 = proc_raw;
		return 4u;
	}

	npu_mmio_w32(EIP202_RDR5_BASE + R5_PROC_COUNT,
		     (1u << 24) | ((prep_words & 0x3fffu) << 2));
	npu_mmio_w32(EIP202_RDR5_BASE + R5_STAT, 0xffu);
	npu_mmio_w32(EIP202_CDR5_BASE + R5_STAT, 0xffu);
	st->ring5_ok++;
	__asm__ volatile("memw" ::: "memory");

	msg->msg1 = NPU_MOD_MAGIC;
	msg->msg2 = st->ring5_last_stat;
	msg->msg3 = cycles;
	msg->msg4 = proc_raw;
	return 4u;
}

__attribute__((noinline, section(".text.mod_r5_disp")))
static uint32_t npu_mod_ring5_dispatch(volatile struct npu_mod_state *st,
				       uint32_t cmd, struct npu_mbox_msg *msg)
{
	npu_mod_ensure_state_init(st);
	if (st->magic != NPU_MOD_STATE_MAGIC) {
		msg->msg1 = 0xdead0086u;
		msg->msg2 = cmd;
		msg->msg3 = 0u;
		msg->msg4 = 0u;
		return 4u;
	}

	if (cmd == NPU_MOD_CMD_RING5_INIT)
		return npu_mod_ring5_init_cmd(st, msg);
	if (cmd == NPU_MOD_CMD_RING5_RUN)
		return npu_mod_ring5_run_cmd(st, msg);
	if (cmd == NPU_MOD_CMD_RING5_RESET) {
		st->feature_flags &= ~NPU_MOD_FLAG_RING5_ACTIVE;
		st->ring5_cdr_pa = 0u;
		st->ring5_rdr_pa = 0u;
		st->ring5_size = 0u;
		npu_ring5_hw_reset();
		__asm__ volatile("memw" ::: "memory");
		msg->msg1 = NPU_MOD_MAGIC;
		msg->msg2 = 0u;
		msg->msg3 = 0u;
		msg->msg4 = st->feature_flags;
		return 4u;
	}

	msg->msg1 = 0xdead0088u;
	msg->msg2 = cmd;
	msg->msg3 = 0u;
	msg->msg4 = 0u;
	return 4u;
}

#define NPU_STOCK_NET_RECV	0x4e106a54u
#define NPU_STOCK_TDMA_SEND	0x4e1057a8u
#define NPU_STOCK_SET_QID	0x4e1058f0u
#define NPU_STOCK_FWD_CPU	0x4e105934u
#define NPU_STOCK_FWD_PPE	0x4e105968u
#define NPU_STOCK_DHI		0x4e100cb0u
#define NPU_STOCK_DHWBI		0x4e100cf0u

typedef uint32_t (*npu_net_recv_fn)(void *pkt);
typedef int (*npu_tdma_send_fn)(void *pkt);
typedef void (*npu_tdma_set_qid_fn)(void *pkt, uint8_t qid);
typedef void (*npu_tdma_fwd_cpu_fn)(void *pkt);
typedef void (*npu_tdma_fwd_ppe_fn)(void *pkt);
typedef void (*npu_dhi_fn)(uint32_t addr, uint32_t size);
typedef void (*npu_dhwbi_fn)(uint32_t addr, uint32_t size);

static inline void npu_memw(void)
{
	__asm__ volatile("memw" ::: "memory");
}

static inline uint32_t npu_mod_active_flags(volatile struct npu_mod_state *st)
{
	return (st->magic == NPU_MOD_STATE_MAGIC) ? st->feature_flags : 0u;
}

static inline uint16_t npu_rd_be16(const uint8_t *p)
{
	return ((uint16_t)p[0] << 8) | (uint16_t)p[1];
}

__attribute__((noinline, section(".text.mod_rtl84_base")))
static uint32_t npu_pkt_buf_end(uint32_t addr)
{
	if (addr >= 0x09700000u && addr <= 0x097fffffu)
		return 0x09800000u;
	if (addr >= 0x4e000000u && addr <= 0x4e0fffffu)
		return 0x4e100000u;
	if (addr >= 0x4e140000u && addr <= 0x4e3fffffu)
		return 0x4e400000u;
	return 0u;
}

static inline int npu_pkt_range_ok(uint32_t data_base, uint32_t headroom,
				   uint32_t len)
{
	uint32_t win_end = npu_pkt_buf_end(data_base);

	if (!win_end)
		return 0;
	if (headroom > win_end - data_base)
		return 0;
	if (len > win_end - (data_base + headroom))
		return 0;
	return 1;
}

__attribute__((noinline, section(".text.mod_rx_ack")))
static int npu_pkt_is_pure_tcp_ack(void *pkt)
{
	uint32_t buf_ptr = *(const volatile uint32_t *)((uintptr_t)pkt + 40u);
	int32_t headroom = (int32_t)*(const volatile int16_t *)((uintptr_t)pkt + 52u);
	uint32_t pkt_len = (uint32_t)*(const volatile uint16_t *)((uintptr_t)pkt + 62u);
	uint32_t data_base, frame_addr, off, vcnt, tcp_off, l4_len;
	const uint8_t *p;
	uint16_t etype;

	if (buf_ptr == 0u || (buf_ptr & 3u) != 0u || headroom < 0 ||
	    headroom >= 1024 || pkt_len < 54u || pkt_len > 128u)
		return 0;

	data_base = *(const volatile uint32_t *)((uintptr_t)buf_ptr + 4u);
	if (!npu_pkt_range_ok(data_base, (uint32_t)headroom, pkt_len))
		return 0;

	frame_addr = data_base + (uint32_t)headroom;
	if ((frame_addr & 0xf0000000u) == 0x40000000u) {
		((npu_dhi_fn)(uintptr_t)NPU_STOCK_DHI)(frame_addr, pkt_len);
		npu_memw();
	}

	p = (const uint8_t *)(uintptr_t)frame_addr;
	off = 12u;
	if (off + 2u > pkt_len)
		return 0;
	etype = npu_rd_be16(p + off);
	off += 2u;

	for (vcnt = 0u; vcnt < 2u; vcnt++) {
		if (etype != 0x8100u && etype != 0x88a8u)
			break;
		if (off + 4u > pkt_len)
			return 0;
		etype = npu_rd_be16(p + off + 2u);
		off += 4u;
	}

	if (etype == 0x8864u) {
		uint16_t sid, pppoe_len, ppp;

		if (off + 8u > pkt_len)
			return 0;
		if (p[off] != 0x11u || p[off + 1u] != 0x00u)
			return 0;
		sid = npu_rd_be16(p + off + 2u);
		pppoe_len = npu_rd_be16(p + off + 4u);
		ppp = npu_rd_be16(p + off + 6u);
		if (sid == 0u)
			return 0;
		if (ppp == 0x0021u) {
			if (pppoe_len < 22u ||
			    off + 6u + (uint32_t)pppoe_len > pkt_len)
				return 0;
			etype = 0x0800u;
		} else if (ppp == 0x0057u) {
			if (pppoe_len < 42u ||
			    off + 6u + (uint32_t)pppoe_len > pkt_len)
				return 0;
			etype = 0x86ddu;
		} else {
			return 0;
		}
		off += 8u;
	}

	if (etype == 0x0800u) {
		uint32_t ihl, tot_len;

		if (off + 20u > pkt_len || (p[off] >> 4) != 4u)
			return 0;
		ihl = (uint32_t)(p[off] & 0x0fu) << 2;
		if (ihl < 20u || p[off + 9u] != 6u)
			return 0;
		if ((npu_rd_be16(p + off + 6u) & 0x3fffu) != 0u)
			return 0;
		tot_len = (uint32_t)npu_rd_be16(p + off + 2u);
		if (tot_len < ihl + 20u || off + tot_len > pkt_len)
			return 0;
		tcp_off = off + ihl;
		l4_len = tot_len - ihl;
	} else if (etype == 0x86ddu) {
		uint32_t plen;

		if (off + 40u > pkt_len || (p[off] >> 4) != 6u)
			return 0;
		if (p[off + 6u] != 6u)
			return 0;
		plen = (uint32_t)npu_rd_be16(p + off + 4u);
		if (plen < 20u || off + 40u + plen > pkt_len)
			return 0;
		tcp_off = off + 40u;
		l4_len = plen;
	} else {
		return 0;
	}

	{
		uint32_t doff = (uint32_t)(p[tcp_off + 12u] >> 4) << 2;
		uint8_t flags = p[tcp_off + 13u];

		return (doff >= 20u && l4_len == doff && (flags & 0x3fu) == 0x10u) ? 1 : 0;
	}
}

__attribute__((noinline, section(".text.mod_rtl84_probe")))
static void npu_rtl84_maybe_probe(volatile struct npu_mod_state *st,
				  uint32_t buf_ptr, int32_t headroom,
				  uint32_t pkt_len, uint32_t w68)
{
	uint32_t buf0 = 0u, buf4 = 0u, base = 0u, frame_addr;
	const uint8_t *p;

	if (npu_mod_core_slot() != 0u)
		return;
	if (!(npu_mod_active_flags(st) & NPU_MOD_FLAG_RTL84_PROBE) ||
	    st->rtl84_probe_valid)
		return;

	if (buf_ptr != 0u && (buf_ptr & 3u) == 0u) {
		buf0 = *(const volatile uint32_t *)(uintptr_t)buf_ptr;
		buf4 = *(const volatile uint32_t *)((uintptr_t)buf_ptr + 4u);
	}
	if (npu_pkt_buf_end(buf0))
		base = buf0;

	st->rtl84_probe_buf0 = buf0;
	st->rtl84_probe_buf4 = buf4;
	st->rtl84_probe_meta = (((uint32_t)(uint16_t)headroom) << 16) |
			       (pkt_len & 0xffffu);
	st->rtl84_probe_w68 = w68;
	if (base && headroom >= 0 && headroom < 1024 && pkt_len >= 20u &&
	    npu_pkt_range_ok(base, (uint32_t)headroom, pkt_len)) {
		frame_addr = base + (uint32_t)headroom;
		if ((frame_addr & 0xf0000000u) == 0x40000000u) {
			((npu_dhi_fn)(uintptr_t)NPU_STOCK_DHI)(frame_addr + 12u, 8u);
			npu_memw();
		}
		p = (const uint8_t *)(uintptr_t)frame_addr;
		st->rtl84_probe_hdr0 = ((uint32_t)p[12] << 24) |
				       ((uint32_t)p[13] << 16) |
				       ((uint32_t)p[14] << 8) |
				       (uint32_t)p[15];
		st->rtl84_probe_hdr1 = ((uint32_t)p[16] << 24) |
				       ((uint32_t)p[17] << 16) |
				       ((uint32_t)p[18] << 8) |
				       (uint32_t)p[19];
	}
	npu_memw();
	st->rtl84_probe_valid = 1u;
}

__attribute__((noinline, section(".text.mod_rtl84_tx")))
static uint32_t npu_rtl84_tx_push(volatile struct npu_mod_state *st,
				  volatile struct npu_mod_core_counters *cc,
				  void *pkt, uint8_t tops_entry, uint32_t w68)
{
	uint32_t buf_ptr = *(const volatile uint32_t *)((uintptr_t)pkt + 40u);
	int32_t headroom = (int32_t)*(const volatile int16_t *)((uintptr_t)pkt + 52u);
	uint32_t pkt_len = (uint32_t)*(const volatile uint16_t *)((uintptr_t)pkt + 62u);
	uint32_t data_base = 0u, frame_addr, pmask, i;
	uint8_t *dst;
	const uint8_t *src;

	npu_rtl84_maybe_probe(st, buf_ptr, headroom, pkt_len, w68);

	if (!(npu_mod_active_flags(st) & NPU_MOD_FLAG_RTL84_TX)) {
		cc->rtl84_err_disabled++;
		goto tx_drop;
	}

	if (buf_ptr != 0u && (buf_ptr & 3u) == 0u) {
		uint32_t raw_base = *(const volatile uint32_t *)(uintptr_t)buf_ptr;

		if (npu_pkt_buf_end(raw_base))
			data_base = raw_base;
	}
	if (!data_base) {
		cc->rtl84_err_bad_buf++;
		goto tx_drop;
	}
	if (headroom < 8 || headroom >= 1024) {
		cc->rtl84_err_headroom++;
		goto tx_drop;
	}
	if (pkt_len < 14u || pkt_len > 2000u) {
		cc->rtl84_err_length++;
		goto tx_drop;
	}
	if (!npu_pkt_range_ok(data_base, (uint32_t)headroom, pkt_len)) {
		cc->rtl84_err_bad_buf++;
		goto tx_drop;
	}

	frame_addr = data_base + (uint32_t)headroom;
	if ((frame_addr & 0xf0000000u) == 0x40000000u) {
		((npu_dhi_fn)(uintptr_t)NPU_STOCK_DHI)(frame_addr - 8u, 20u);
		npu_memw();
	}

	dst = (uint8_t *)(uintptr_t)(frame_addr - 8u);
	src = (const uint8_t *)(uintptr_t)frame_addr;
	/* Forward copy because dst < src (shifting MAC DA/SA left by 8 bytes). */
	for (i = 0u; i < 12u; i++)
		dst[i] = src[i];

	pmask = 1u << (uint32_t)(tops_entry - 16u);
	dst[12] = 0x88u;
	dst[13] = 0x99u;
	dst[14] = 0x04u;
	dst[15] = 0x00u;
	dst[16] = 0x00u;
	dst[17] = 0x20u;
	dst[18] = (uint8_t)(pmask >> 8);
	dst[19] = (uint8_t)(pmask & 0xffu);

	*(volatile int16_t *)((uintptr_t)pkt + 52u) = (int16_t)(headroom - 8);
	*(volatile uint16_t *)((uintptr_t)pkt + 62u) = (uint16_t)(pkt_len + 8u);

	if ((frame_addr & 0xf0000000u) == 0x40000000u) {
		((npu_dhwbi_fn)(uintptr_t)NPU_STOCK_DHWBI)(frame_addr - 8u, 20u);
		npu_memw();
	}

	*(volatile uint32_t *)((uintptr_t)pkt + 68u) =
		(*(const volatile uint32_t *)((uintptr_t)pkt + 68u) & 0xff0fffffu) |
		(15u << 20);
	cc->rtl84_tx_ok++;
	return (uint32_t)((npu_tdma_send_fn)(uintptr_t)NPU_STOCK_TDMA_SEND)(pkt);

tx_drop:
	cc->rtl84_err++;
	((npu_tdma_fwd_cpu_fn)(uintptr_t)NPU_STOCK_FWD_CPU)(pkt);
	*(volatile uint8_t *)((uintptr_t)pkt + 69u) = 0x83u;
	return (uint32_t)((npu_tdma_send_fn)(uintptr_t)NPU_STOCK_TDMA_SEND)(pkt);
}

__attribute__((noinline, section(".text.mod_rtl84_rx")))
static uint32_t npu_rtl84_rx_handle(volatile struct npu_mod_state *st,
				    volatile struct npu_mod_core_counters *cc,
				    void *pkt, uint32_t w68)
{
	uint32_t buf_ptr = *(const volatile uint32_t *)((uintptr_t)pkt + 40u);
	int32_t headroom = (int32_t)*(const volatile int16_t *)((uintptr_t)pkt + 52u);
	uint32_t pkt_len = (uint32_t)*(const volatile uint16_t *)((uintptr_t)pkt + 62u);
	uint32_t data_base = 0u, frame_addr, off, vcnt, i;
	uint8_t *p;
	uint8_t reason, src_port;
	uint16_t etype;

	npu_rtl84_maybe_probe(st, buf_ptr, headroom, pkt_len, w68);

	if (!(npu_mod_active_flags(st) & NPU_MOD_FLAG_RTL84_RX))
		goto pass_cpu;

	if (buf_ptr != 0u && (buf_ptr & 3u) == 0u) {
		uint32_t raw_base = *(const volatile uint32_t *)(uintptr_t)buf_ptr;

		if (npu_pkt_buf_end(raw_base))
			data_base = raw_base;
	}
	if (!data_base || headroom < 0 || headroom >= 1024 ||
	    pkt_len < 22u || pkt_len > 2048u ||
	    !npu_pkt_range_ok(data_base, (uint32_t)headroom, pkt_len))
		goto pass_cpu;

	frame_addr = data_base + (uint32_t)headroom;
	if ((frame_addr & 0xf0000000u) == 0x40000000u) {
		((npu_dhi_fn)(uintptr_t)NPU_STOCK_DHI)(frame_addr,
							pkt_len < 78u ? pkt_len : 78u);
		npu_memw();
	}

	p = (uint8_t *)(uintptr_t)frame_addr;
	if (p[12] != 0x88u || p[13] != 0x99u || p[14] != 0x04u)
		goto pass_cpu;

	reason = p[15];
	src_port = p[19] & 0x0fu;
	if (reason != 0u || src_port > 8u)
		goto pass_cpu;

	off = 20u;
	if (off + 2u > pkt_len)
		goto pass_cpu;
	etype = npu_rd_be16(p + off);
	off += 2u;

	for (vcnt = 0u; vcnt < 2u; vcnt++) {
		if (etype != 0x8100u && etype != 0x88a8u)
			break;
		if (off + 4u > pkt_len)
			goto pass_cpu;
		etype = npu_rd_be16(p + off + 2u);
		off += 4u;
	}

	if (etype == 0x8864u) {
		uint16_t sid, pppoe_len, ppp;

		if (off + 8u > pkt_len)
			goto pass_cpu;
		if (p[off] != 0x11u || p[off + 1u] != 0x00u)
			goto pass_cpu;
		sid = npu_rd_be16(p + off + 2u);
		pppoe_len = npu_rd_be16(p + off + 4u);
		ppp = npu_rd_be16(p + off + 6u);
		if (sid == 0u)
			goto pass_cpu;
		if (ppp == 0x0021u) {
			if (pppoe_len < 22u ||
			    off + 6u + (uint32_t)pppoe_len > pkt_len)
				goto pass_cpu;
			etype = 0x0800u;
		} else if (ppp == 0x0057u) {
			if (pppoe_len < 42u ||
			    off + 6u + (uint32_t)pppoe_len > pkt_len)
				goto pass_cpu;
			etype = 0x86ddu;
		} else {
			goto pass_cpu;
		}
		off += 8u;
	}

	if (etype == 0x0800u) {
		uint32_t ihl, tot_len;

		if (off + 20u > pkt_len || (p[off] >> 4) != 4u)
			goto pass_cpu;
		ihl = (uint32_t)(p[off] & 0x0fu) << 2;
		tot_len = (uint32_t)npu_rd_be16(p + off + 2u);
		if (ihl < 20u || off + ihl > pkt_len ||
		    tot_len < ihl || off + tot_len > pkt_len)
			goto pass_cpu;
	} else if (etype == 0x86ddu) {
		uint32_t plen;

		if (off + 40u > pkt_len || (p[off] >> 4) != 6u)
			goto pass_cpu;
		plen = (uint32_t)npu_rd_be16(p + off + 4u);
		if (off + 40u + plen > pkt_len)
			goto pass_cpu;
	} else {
		goto pass_cpu;
	}

	/* Reverse copy because dst > src (shifting MAC DA/SA right by 8 bytes). */
	for (i = 11u; ; i--) {
		p[8u + i] = p[i];
		if (i == 0u)
			break;
	}

	*(volatile int16_t *)((uintptr_t)pkt + 52u) = (int16_t)(headroom + 8);
	*(volatile uint16_t *)((uintptr_t)pkt + 62u) = (uint16_t)(pkt_len - 8u);

	if ((frame_addr & 0xf0000000u) == 0x40000000u) {
		((npu_dhwbi_fn)(uintptr_t)NPU_STOCK_DHWBI)(frame_addr + 8u, 12u);
		npu_memw();
	}

	((npu_tdma_fwd_ppe_fn)(uintptr_t)NPU_STOCK_FWD_PPE)(pkt);
	*(volatile uint8_t *)((uintptr_t)pkt + 69u) = (uint8_t)(0x90u | src_port);
	cc->rtl84_rx_strip++;
	return (uint32_t)((npu_tdma_send_fn)(uintptr_t)NPU_STOCK_TDMA_SEND)(pkt);

pass_cpu:
	((npu_tdma_fwd_cpu_fn)(uintptr_t)NPU_STOCK_FWD_CPU)(pkt);
	cc->rtl84_rx_pass++;
	return (uint32_t)((npu_tdma_send_fn)(uintptr_t)NPU_STOCK_TDMA_SEND)(pkt);
}

__attribute__((section(".text.rx_hook"), used))
uint32_t mod_rx_dispatch(void *pkt)
{
	uint32_t w68 = *(const volatile uint32_t *)((uintptr_t)pkt + 68u);
	uint8_t tops_entry = (uint8_t)(w68 & 0x3fu);
	uint8_t sport = (uint8_t)((w68 >> 24) & 0x0fu);
	volatile struct npu_mod_state *st = MOD_STATE_PTR();
	volatile struct npu_mod_core_counters *cc = &st->per_core[npu_mod_core_slot()];

	if (tops_entry >= 16u && tops_entry <= 24u) {
		npu_mod_ensure_state_init(st);
		return npu_rtl84_tx_push(st, cc, pkt, tops_entry, w68);
	}

	if (tops_entry == 0u && sport == 15u &&
	    (npu_mod_active_flags(st) & (NPU_MOD_FLAG_RTL84_RX | NPU_MOD_FLAG_RTL84_PROBE))) {
		npu_mod_ensure_state_init(st);
		return npu_rtl84_rx_handle(st, cc, pkt, w68);
	}

	if (tops_entry != 26u && tops_entry != 27u) {
		cc->rx_hook_pass++;
		return ((npu_net_recv_fn)(uintptr_t)NPU_STOCK_NET_RECV)(pkt);
	}

	npu_mod_ensure_state_init(st);

	if (tops_entry == 26u) {
		if ((npu_mod_active_flags(st) & NPU_MOD_FLAG_ACK_PRIO) &&
		    npu_pkt_is_pure_tcp_ack(pkt)) {
			uint32_t qid = (st->magic == NPU_MOD_STATE_MAGIC) ?
				       st->ack_prio_qid : NPU_MOD_DEFAULT_ACK_QID;

			if (!NPU_MOD_QID_IS_VALID(qid))
				qid = NPU_MOD_DEFAULT_ACK_QID;
			((npu_tdma_set_qid_fn)(uintptr_t)NPU_STOCK_SET_QID)(pkt, (uint8_t)qid);
			cc->ack_hit++;
		} else {
			cc->ack_pass++;
		}
		return (uint32_t)((npu_tdma_send_fn)(uintptr_t)NPU_STOCK_TDMA_SEND)(pkt);
	}

	/* tops_entry == 27u: MUST reset pkt+69 via tdma_fwd_cpu BEFORE stamping verdict */
	((npu_tdma_fwd_cpu_fn)(uintptr_t)NPU_STOCK_FWD_CPU)(pkt);

	if (npu_mod_active_flags(st) & NPU_MOD_FLAG_ANTIFLOOD) {
		uint32_t now = 0u, lim, per_core;

		__asm__ volatile("rsr %0, ccount" : "=r"(now));
		if (cc->flood_win_start == 0u ||
		    (uint32_t)(now - cc->flood_win_start) >= 800000000u) {
			cc->flood_win_start = now;
			cc->flood_win_cnt = 0u;
		}
		lim = (st->magic == NPU_MOD_STATE_MAGIC) ?
		      st->antiflood_pps_limit : NPU_MOD_DEFAULT_FLOOD_PPS;
		per_core = (lim == 0u) ? 0u : (((lim - 1u) >> 2) + 1u);
		if (cc->flood_win_cnt >= per_core) {
			*(volatile uint8_t *)((uintptr_t)pkt + 69u) = 0x82u;
			cc->flood_drop++;
		} else {
			cc->flood_win_cnt++;
			*(volatile uint8_t *)((uintptr_t)pkt + 69u) = 0x81u;
			cc->flood_pass++;
		}
	} else {
		*(volatile uint8_t *)((uintptr_t)pkt + 69u) = 0x81u;
		cc->flood_pass++;
	}

	return (uint32_t)((npu_tdma_send_fn)(uintptr_t)NPU_STOCK_TDMA_SEND)(pkt);
}
