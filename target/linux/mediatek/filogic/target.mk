ARCH:=aarch64
SUBTARGET:=filogic
BOARDNAME:=Filogic 8x0 (MT798x)
CPU_TYPE:=cortex-a53
DEFAULT_PACKAGES += fitblk kmod-crypto-hw-safexcel wpad-openssl uboot-envtools \
	kmod-br-netfilter kmod-nf-flow-netlink kmod-ipt-offload kmod-ipt-core kmod-nf-ipt \
	kmod-inet-diag kmod-nft-socket kmod-nft-tproxy kmod-tun kmod-dummy \
	luci-app-ppe-eqos smp_util
KERNELNAME:=Image dtbs
DEFAULT_PROFILE:=openwrt_one

define Target/Description
	Build firmware images for MediaTek Filogic ARM based boards.
endef
