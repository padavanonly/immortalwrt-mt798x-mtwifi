-- Invoked after setup.lua has validated and generated the new configuration.
-- Exit nonzero for a full restart. Plan every change before touching the radio.
local json = require("cjson")
local radio = ...
assert(radio == "ra0" or radio == "rai0" or radio == "rax0")
local run = "/var/run/mtwifi7-"..radio
local cli = "/usr/libexec/mtwifi7/hostapd_cli -i "

local function read(path)
    local f = assert(io.open(path))
    local data = f:read("*a")
    f:close()
    return json.decode(data)
end

local function equal(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function plan(old, new)
    local power
    if old.config.txpower ~= new.config.txpower then
        power = tonumber(new.config.txpower or 100)
        if not power or power < 1 or power > 100 or power % 1 ~= 0 then return end
        old.config.txpower = new.config.txpower
    end

    local ids, jobs = {}, {}
    for id, entry in pairs(new.interfaces) do
        if entry.config.mode == "ap" then ids[#ids+1] = id end
    end
    table.sort(ids)
    for i, id in ipairs(ids) do
        local prev = old.interfaces[id]
        if not prev or prev.config.mode ~= "ap" then return end
        local a, b = prev.config, new.interfaces[id].config
        local commands = {}
        if a.ssid ~= b.ssid then
            local hex = b.ssid:gsub(".", function(c) return ("%02x"):format(c:byte()) end)
            commands[#commands+1] = "set ssid2 "..hex
            a.ssid = b.ssid
        end
        if a.key ~= b.key then
            -- The interactive CLI tokenizes whitespace. Raw PSKs and complex
            -- quoting go through the normal config file parser instead.
            if #a.key == 64 or #b.key == 64 or not b.key:match("^[%w_.@!+%-]+$") then return end
            commands[#commands+1] = "set wpa_passphrase "..b.key
            a.key = b.key
        end
        local reload = #commands > 0
        if a.hidden ~= b.hidden then
            local hidden = b.hidden == true or b.hidden == 1 or b.hidden == "1"
            commands[#commands+1] = "set ignore_broadcast_ssid "..(hidden and "1" or "0")
            a.hidden = b.hidden
        end
        if #commands > 0 then
            if reload then
                commands[#commands+1] = "pmksa_flush"
                commands[#commands+1] = "reload"
            else
                commands[#commands+1] = "update_beacon"
            end
        end
        jobs[i] = { name=radio:sub(1,-2)..(i-1), commands=commands }
    end
    -- All remaining differences (including STA, network, BSS order, PMF,
    -- encryption, isolation and channel settings) require normal setup.
    if equal(old, new) then return jobs, power end
end

local function enabled(name)
    local f = assert(io.popen(cli..name.." status"))
    local status = f:read("*a")
    f:close()
    return status:match("^state=ENABLED\n") ~= nil
end

local function apply(job)
    -- umask 077 is inherited from netifd's setup hook. Keep passphrases
    -- out of argv, command strings, history and logs.
    local path = run..".commands"
    local f = assert(io.open(path, "w"))
    assert(f:write(table.concat(job.commands, "\n"), "\nquit\n"))
    assert(f:close())
    -- The CLI event loop needs a pipe, not a regular file on stdin.
    local reply = assert(io.popen("cat "..path.." | HOME=/dev/null "..cli..job.name))
    local count = 0
    for line in reply:lines() do
        if line == "> OK" then count = count + 1 end
    end
    reply:close()
    os.remove(path)
    return count == #job.commands and enabled(job.name)
end

local function quick()
    local jobs, power = plan(read(run..".previous"), read(run..".pending"))
    if not jobs then return false end
    for _, job in ipairs(jobs) do
        if not enabled(job.name) then return false end
    end
    for _, job in ipairs(jobs) do
        if #job.commands > 0 and not apply(job) then return false end
    end
    if power then
        local prefix = "mwctl "..radio.." set pwr "
        if os.execute(prefix.."PercentageCtrl=1") ~= 0 or
           os.execute(prefix.."PowerDropCtrl="..power) ~= 0 then return false end
        if power == 100 and os.execute(prefix.."PercentageCtrl=0") ~= 0 then return false end
    end
    return true
end

local ok, applied = pcall(quick)
os.remove(run..".commands")
os.exit(ok and applied and 0 or 1)
