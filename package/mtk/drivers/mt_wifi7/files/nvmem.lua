-- MT7992/MT7993 fixed-layout NVMEM consumers. DT integers are big-endian.
local dir = "/tmp/mtwifi7/"
local function read(path)
    local f = assert(io.open(path, "rb"))
    local value = assert(f:read("*a"))
    f:close()
    return value
end

local function u32(data, start)
    local a, b, c, d = data:byte(start, start + 3)
    assert(d, "truncated device tree property")
    return ((a * 256 + b) * 256 + c) * 256 + d
end

local wifi, chip, board, low, high = ...
local image_size = assert(({mt7992 = 0x15c800, mt7993 = 0x14a800})[chip], "unknown Wi-Fi chip")
local cells, ranges = {}, {}
for _, path in ipairs({select(6, ...)}) do
    local provider = path:match("^(.-)/of_node/nvmem%-layout/[^/]+/reg$")
    if provider and not path:find("*", 1, true) then
        local c = { provider = provider, node = path:match("^(.+)/reg$") }
        ranges[#ranges + 1] = c
        local f = io.open(c.node.."/phandle", "rb")
        if f then
            cells[assert(f:read("*a"))] = c
            f:close()
        end
    end
end

local function cell(consumer, name)
    assert(read(consumer.."/nvmem-cell-names") == name.."\0", "expected "..name.." cell")
    local ref = read(consumer.."/nvmem-cells")
    local target = assert(cells[ref:sub(1, 4)], "unresolved NVMEM cell for "..consumer)
    local reg = read(target.node.."/reg")
    assert(#reg == 8, "expected a 32-bit cell offset and size")
    return target.provider.."/nvmem", u32(reg, 1), u32(reg, 5), ref, target.node
end

local function format_mac(raw, index)
    assert(#raw == 6 and raw ~= string.rep("\0", 6) and raw:byte() % 2 == 0, "invalid base MAC")
    -- Match the kernel's eth_addr_add() across all six octets.
    local bytes = {}
    for i = 6, 1, -1 do
        local value = raw:byte(i) + index
        bytes[i] = ("%02x"):format(value % 256)
        index = math.floor(value / 256)
    end
    assert(index == 0 and tonumber(bytes[1], 16) % 2 == 0, "invalid band MAC")
    return table.concat(bytes, ":")
end

local function mac(band)
    local path, offset, size, ref, node = cell(band, "mac-address")
    assert(size == 6 and (#ref == 4 or #ref == 8), "expected a binary MAC cell")
    local index = 0
    if #ref == 8 then
        assert(read(node.."/compatible") == "mac-base\0", "expected mac-base")
        index = u32(ref, 5)
    end
    local f = assert(io.open(path, "rb"))
    assert(f:seek("set", offset))
    local raw = assert(f:read(6))
    f:close()
    return format_mac(raw, index)
end

local function has_cell(node)
    local file = io.open(node.."/nvmem-cells", "rb")
    if not file then return false end
    file:close()
    return true
end

local function save(name, data)
    local path = dir..name
    local f = assert(io.open(path..".new", "wb"))
    assert(f:write(data))
    assert(f:close())
    assert(os.rename(path..".new", path))
end

local path, offset, size, ref, eeprom = cell(wifi, "eeprom")
assert(#ref == 4 and size >= 0x1e00, "invalid Wi-Fi EEPROM range")
-- The native cell describes the base EEPROM. Only extend it when the
-- provider has space for the SDK image and no other named cell overlaps.
local src = assert(io.open(path, "rb"))
local capacity = assert(src:seek("end"))
assert(offset + size <= capacity, "EEPROM exceeds provider")
if size == 0x1e00 and offset + image_size <= capacity then
    local available = true
    for _, c in ipairs(ranges) do
        if c.node ~= eeprom and c.provider.."/nvmem" == path then
            local reg = read(c.node.."/reg")
            if #reg ~= 8 or (u32(reg, 1) < offset + image_size and
                u32(reg, 1) + u32(reg, 5) > offset + size) then
                available = false
            end
        end
    end
    if available then size = image_size end
end
assert(src:seek("set", offset))
if board == "hiveton,h5000m" then
    -- H5000M derives both MACs from eMMC. Factory is usually blank.
    assert(chip == "mt7992" and #low == 17 and #high == 17, "invalid H5000M configuration")
    local data = assert(src:read(0x1e00))
    assert(#data == 0x1e00, "short Factory read")
    if data == string.rep("\0", #data) or data == string.rep("\255", #data) then
        src:close()
        src = assert(io.open("/etc/wireless/mediatek/h5000m-eeprom.bin", "rb"))
        offset, size = 0, assert(src:seek("end"))
        assert(size == 0x1e00 and src:seek("set", 0), "invalid BE5040 EEPROM length")
        data = assert(src:read(2))
        io.stderr:write("mtwifi7: blank H5000M Factory, using BE5040 iPAiLNA EEPROM\n")
    end
    assert(data:sub(1, 2) == string.char(0x92, 0x79), "unexpected H5000M EEPROM ID")
    assert(src:seek("set", offset))
elseif low ~= "" then
    assert(chip == "mt7992" and #low == 17 and #high == 17, "invalid Ruijie configuration")
    assert(src:read(2) == string.char(0x92, 0x79), "unexpected Ruijie Factory EEPROM ID")
    assert(src:seek("set", offset))
elseif has_cell(wifi.."/band@0") or has_cell(wifi.."/band@1") then
    low, high = mac(wifi.."/band@0"), mac(wifi.."/band@1")
else
    -- Wi-Fi EEPROM base address, same layout as mt76.
    assert(src:seek("set", offset + 4))
    local base = assert(src:read(6))
    low, high = format_mac(base, 0), format_mac(base, 1)
    assert(src:seek("set", offset))
end
assert(low ~= high, "duplicate band MAC addresses")
local out = assert(io.open(dir.."e2p.new", "wb"))
local left = size
while left > 0 do
    local chunk = assert(src:read(math.min(left, 65536)), "short EEPROM read")
    assert(out:write(chunk))
    left = left - #chunk
end
src:close()
assert(out:close())
local template = read("/etc/wireless/mediatek/l1profile.template")
local profile, count = template:gsub("@EEPROM_SIZE@", ("0x%x"):format(size))
assert(count == 1, "invalid L1 profile template")
save("ra0.mac", low.."\n")
save("rai0.mac", high.."\n")
save("l1profile.dat", profile)
assert(os.rename(dir.."e2p.new", dir.."e2p"))
