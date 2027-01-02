# MTWiFi 编译说明 / Build instructions

### 1. 选择设备 / Select device

在源码根目录运行以下命令，选择 `mediatek/filogic` 和目标设备，保存退出。

Run from the source root, select `mediatek/filogic` and your device, then save and exit.

```sh
./scripts/feeds update -a
./scripts/feeds install -a
make menuconfig
```

### 2. 导入配置 / Import profile

按设备选择一个参数，替换示例中的 `be6800`。

Replace `be6800` with one profile for your device.

| Wi-Fi | 参数 / Profile |
|---|---|
| Wi-Fi 6 | `7981`, `7986`, `7986ipa` |
| Wi-Fi 7 | `be3600`, `be5040`, `be6800`, `be7200`, `be14000` |

```sh
sh mtwifi_config/import-mtwifi-config.sh be6800
```

### Wi-Fi 7 预编译模块 / Prebuilt modules

MT7987 和 MT7988 使用本地 `package/mtk/drivers/wifi7-prebuilt/` 中的预编译对象。BE6800 使用 BE7200 包，BE14000 仅适用于 MT7988。保留七个压缩包和配套清单，主机需要支持 zstd 的 GNU tar、zstd 和 Python 3。无需另外下载驱动源码。

请保留导入的无线功能配置。若出现 `incompatible configuration`，按提示核对配置并重新导入对应型号。内核、mac80211 或编译器升级后需要匹配的预编译包。检查只覆盖已记录的依赖，不能保证任意内核修改都兼容。

The build links the local objects in `package/mtk/drivers/wifi7-prebuilt/` using Kbuild. Install Python 3, zstd and GNU tar with zstd support. Keep the imported driver settings. BE6800 shares the BE7200 archive. BE14000 requires MT7988. Kernel or backport updates may require new objects.

### 3. 编译固件 / Build firmware

```sh
make download -j8
make -j"$(nproc)"
```

输出目录 / Output directory — `bin/targets/mediatek/filogic/`

## BPI-R4 + NIC-BE14 (MT7988)

选择 BPI-R4 后运行 `sh mtwifi_config/import-mtwifi-config.sh be14000`。
MT7990 固定加载 SDK 的 `MT7990_EEPROM_iFEM233.bin`（7680 字节），不读取卡上校准数据或设备树 EEPROM。请确认网卡为 iFEM 2+3+3 版本。三个接口 ra0、rai0、rax0 的 MAC 从 eth0 派生。6 GHz 默认关闭，请确认所在地区允许使用并正确设置国家代码后再启用，使用 WPA3-SAE。

Select BPI-R4 and import `be14000` for the iFEM 2+3+3 card. The driver uses the fixed SDK EEPROM image and derives three interface addresses from eth0. The 6 GHz radio defaults to disabled. Set the correct country and use WPA3-SAE where 6 GHz operation is permitted.
