-- netifd numbers enabled interfaces 01, 02, ... in UCI order.
local ifname, run, mac = ...
local data = require("cjson").decode(io.read("*a"))
local dev = data.config
local low = dev.band == "2g"
local six = dev.band == "6g"
assert(ifname == ({["2g"]="ra0", ["5g"]="rai0", ["6g"]="rax0"})[dev.band])
local ids = {}
local station
for id, entry in pairs(data.interfaces) do
    local vif = entry.config
    if vif.mode == "sta" then
        assert(not station, "only one uplink per band")
        assert(not entry.bridge and not entry["bridge-ifname"], "use a routed uplink")
        station = vif
    else
        assert(vif.mode == "ap", "expected AP or STA")
        ids[#ids+1] = id
    end
end
table.sort(ids)
assert(#ids >= 1 and #ids <= 16, "expected 1-16 APs")
local function text(value, min, max)
    assert(type(value) == "string" and #value >= min and #value <= max
        and not value:find("%c"), "invalid wireless string")
    return value
end
local function flag(v)
    return (v == true or v == 1 or v == "1") and 1 or 0
end
local country = assert(dev.country:match("^%u%u$"), "invalid country")
local channel = assert(tonumber(dev.channel))
-- Driver PHY mode numbers from mt_wifi/include/oid.h.
local modes = six and {HE=18, EHT=24} or low and {NOHT=0, HT=9, HE=16, EHT=22}
    or {NOHT=2, HT=8, VHT=14, HE=17, EHT=23}
local phy, digits = dev.htmode:match("^(%u+)(%d+)$")
if dev.htmode == "NOHT" then phy, digits = "NOHT", "20" end
local mode = assert(modes[phy], "unsupported mode for band")
local be = phy == "EHT"
local ax = be or phy == "HE"
local ac = not low and (ax or phy == "VHT")
local width = assert(tonumber(digits))
assert(dev.htmode == "NOHT" or (phy ~= "NOHT" and (ac or width <= 40)))
local bw = assert(({[20]=0, [40]=1, [80]=2, [160]=3, [320]=4})[width])
assert(width < 320 or (six and be))
local ext, center = 0, channel
if low then
    assert(channel >= 1 and channel <= 13 and channel == math.floor(channel) and width <= 40)
    ext = channel <= 7 and 1 or 0
else
    local base = six and 1 or channel >= 149 and 149 or channel >= 100 and 100 or 36
    local last = six and 233 or ({[36]=64, [100]=144, [149]=165})[base]
    local start = base + math.floor((channel - base) / (width / 5)) * (width / 5)
    assert(channel >= base and (channel - base) % 4 == 0 and start + width / 5 - 4 <= last)
    ext = (channel - base) % 8 == 0 and 1 or 0
    center = start + width / 10 - 2
end
local power = tonumber(dev.txpower or 100)
assert(power and power >= 1 and power <= 100 and power == math.floor(power))
local vht = math.min(2, math.max(0, bw - 1))
local dat = {
    BssidNum=#ids, Channel=channel, AutoChannelSelect=0, TxPower=power,
    CountryCode=country, HT_BW=math.min(bw,1), HT_EXTCHA=ext,
    VHT_BW=vht, EHT_ApBw=be and bw or 0
}
local conf = {
    interface=ifname, driver="nl80211", country_code=country, channel=channel,
    hw_mode=low and "g" or "a", ieee80211d=1, ieee80211n=flag(phy ~= "NOHT"),
    ieee80211ac=flag(ac), ieee80211ax=flag(ax), ieee80211be=flag(be)
}
if not six and width > 20 then conf.ht_capab = ext == 1 and "[HT40+]" or "[HT40-]" end
if six then
    conf.op_class = ({131, 132, 133, 134, 137})[bw + 1]
    conf.ieee80211n, conf.ieee80211ac = 0, 0
    conf.he_oper_centr_freq_seg0_idx = width == 320 and (center + (channel < center and -16 or 16)) or center
    if be then conf.eht_oper_centr_freq_seg0_idx = center end
elseif not low then
    conf.ieee80211h = 1
    if width > 20 then conf.noscan = 1 end
    if width > 40 then
        for _, prefix in ipairs(be and {"vht","he","eht"} or ax and {"vht","he"} or {"vht"}) do
            conf[prefix.."_oper_chwidth"] = vht
            conf[prefix.."_oper_centr_freq_seg0_idx"] = center
        end
    end
end

local security = {
    psk2 = {"WPA2PSK", "WPA-PSK", 0},
    sae = {"WPA3PSK", "SAE", 2},
    ["sae-mixed"] = {"WPA2PSKWPA3PSK", "WPA-PSK SAE", 1}
}
local function credentials(vif)
    local ssid = text(vif.ssid, 1, 32)
    local key = text(vif.key, 8, 64)
    local enc = vif.encryption == "psk2+ccmp" and "psk2" or vif.encryption
    assert(not six or enc == "sae", "6 GHz requires SAE")
    local auth = assert(security[enc], "unsupported authentication")
    local pmf = auth[3]
    if vif.ieee80211w ~= nil then pmf = tonumber(vif.ieee80211w) end
    assert(pmf and pmf >= auth[3] and pmf <= 2 and pmf == math.floor(pmf), "invalid PMF")
    assert(#key < 64 or (enc == "psk2" and key:match("^%x+$")), "expected WPA2 hexadecimal PSK")
    return ssid, key, enc, auth, pmf
end

local function hex(value)
    return (value:gsub(".", function(c) return ("%02x"):format(c:byte()) end))
end

-- Use the same primary channel as the local AP. The driver owns apcli0 and apclii0.
local function supplicant(vif)
    local ssid, key, enc, auth, pmf = credentials(vif)
    local lines = {
        "network={", "ssid="..hex(ssid), "scan_ssid=1",
        "scan_freq="..((low and 2407 or six and 5950 or 5000) + channel*5),
        "proto=RSN", "key_mgmt="..auth[2], "pairwise=CCMP",
        "ieee80211w="..pmf,
        "psk="..(#key == 64 and key or '"'..key..'"')
    }
    if vif.bssid and vif.bssid ~= "" then
        assert(vif.bssid:match("^%x%x:%x%x:%x%x:%x%x:%x%x:%x%x$"), "invalid uplink BSSID")
        lines[#lines+1] = "bssid="..vif.bssid
    end
    lines[#lines+1] = "}"
    return table.concat(lines, "\n").."\n"
end
local uplink = station and supplicant(station)

local sections = {}
local function append(name, value)
    dat[name] = dat[name] and (dat[name]..";"..value) or tostring(value)
end
for i, id in ipairs(ids) do
    local vif = data.interfaces[id].config
    local ssid, key, enc, auth, pmf = credentials(vif)
    local extkey = be and enc ~= "psk2"
    local bss = {
        ctrl_interface="/var/run/hostapd", wmm_enabled=1,
        ssid2=hex(ssid),
        ignore_broadcast_ssid=flag(vif.hidden), ap_isolate=flag(vif.isolate),
        wpa=2, wpa_key_mgmt=auth[2]..(extkey and " SAE-EXT-KEY" or ""),
        ieee80211w=pmf, rsn_pairwise=extkey and "CCMP GCMP-256" or "CCMP"
    }
    if #key == 64 then
        bss.wpa_psk = key
    else
        bss.wpa_passphrase = key
    end
    if enc ~= "psk2" then bss.sae_pwe = six and 1 or 2 end
    -- Slot 0 is the main AP, slot 1 is reserved for the station uplink.
    -- Keep the band-specific suffix and use local unicast addresses.
    if i > 1 then
        local first, rest = mac:match("^(%x%x)(:.+)$")
        local octet = tonumber(first, 16)
        bss.bssid = ("%02x%s"):format((octet - octet%4 + 2 + 4*i)%256, rest)
    end
    sections[i] = bss
    dat["SSID"..i], dat["WPAPSK"..i] = ssid, key
    append("WirelessMode", mode)
    append("MldGroup", 0)
    append("HideSSID", bss.ignore_broadcast_ssid)
    append("AuthMode", auth[1]..(extkey and ",WPA3PSK_EXT" or ""))
    append("EncrypType", extkey and "CCMP128,GCMP256" or "AES")
    append("PMFMFPC", math.min(pmf,1))
    append("PMFMFPR", flag(pmf == 2))
end

local function save(path, values, template)
    local f = assert(io.open(path..".new", "w"))
    if template then
        for line in io.lines(template) do
            local k = line:match("^([%w_]+)=")
            if k and values[k] ~= nil then
                line = k.."="..values[k]
                values[k] = nil
            end
            assert(f:write(line, "\n"))
        end
    end
    for k, v in pairs(values) do assert(f:write(k, "=", v, "\n")) end
    if not template then
        for i, bss in ipairs(sections) do
            if i > 1 then assert(f:write("bss=", ifname:sub(1,-2), i-1, "\n")) end
            for k, v in pairs(bss) do assert(f:write(k, "=", v, "\n")) end
        end
    end
    assert(f:close())
    assert(os.rename(path..".new", path))
end
local hardware = assert(io.open("/etc/wireless/mediatek/hardware"))
local chip = assert(hardware:read("*l"):match("^(mt799[023]) "))
hardware:close()
assert(not six or chip == "mt7990")
local file = chip..(low and ".b0.dat" or six and ".b2.dat" or ".b1.dat")
save("/tmp/mtwifi7/"..file, dat, "/etc/wireless/mediatek/"..file)
save(run..".conf", conf)
if uplink then
    local path = run..".sta.conf"
    local f = assert(io.open(path..".new", "w"))
    assert(f:write(uplink))
    assert(f:close())
    assert(os.rename(path..".new", path))
else
    os.remove(run..".sta.conf")
end
