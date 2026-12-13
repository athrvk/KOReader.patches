-- Makes the "SSH server" toggle dependable on a Kindle (KOReader v2026.07.1).
--  * on/off is read from the real dropbear process, not from a leftover pid file
--  * turning it on also turns Wi-Fi on and keeps the Kindle awake, for up to HOLD seconds
--  * turning it off always stops the server, then normal sleep comes back
-- To remove: delete this file and restart KOReader.
local Device = require("device")
if not Device:isKindle() then return end

local HOLD = 15 * 60      -- stay awake this long after SSH is turned on
local RETRY = 300
local PID_FILE = "/tmp/dropbear_koreader.pid"
local HOLD_FILE = "/tmp/koreader_ssh_awake" -- "awake until" time; gone after a reboot
local TAG = "ssh"         -- marks the keep-awake flags as ours

local NetworkMgr = require("ui/network/manager")
local PluginShare = require("pluginshare")
local UIManager = require("ui/uimanager")
local ffiutil = require("ffi/util")
local logger = require("logger")
local userpatch = require("userpatch")

local function read(path)
    local f = io.open(path, "r")
    if not f then return end
    local s = f:read("*a")
    f:close()
    return s
end

local function serverPid()
    local pid = tonumber((read(PID_FILE) or ""):match("%d+"))
    local cmd = pid and read("/proc/" .. pid .. "/cmdline")
    if cmd and cmd:find("dropbear", 1, true) then return pid end
end

local function preventSleep(on)
    os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver " .. (on and 1 or 0))
end

local function dropRules(port)
    for _, rule in ipairs({
        "INPUT -p tcp --dport %s -m conntrack --ctstate NEW,ESTABLISHED -j ACCEPT",
        "OUTPUT -p tcp --sport %s -m conntrack --ctstate ESTABLISHED -j ACCEPT",
    }) do
        rule = rule:format(port)
        for _ = 1, 20 do -- also clears duplicates
            if os.execute("iptables -D " .. rule .. " 2>/dev/null") ~= 0 then break end
        end
    end
end

-- Keep awake ---------------------------------------------------------------
-- The flags stop KOReader's own sleep timer, the property stops the Kindle's.
-- Another plugin (desk clock) may borrow the flags and put them back later, so
-- only let go while they carry our tag.
local release
release = function()
    UIManager:unschedule(release)
    if PluginShare.keepalive and PluginShare.keepalive ~= TAG then
        UIManager:scheduleIn(RETRY, release)
        return
    end
    os.remove(HOLD_FILE)
    if PluginShare.pause_auto_suspend == TAG then PluginShare.pause_auto_suspend = nil end
    if PluginShare.keepalive == TAG then
        PluginShare.keepalive = nil
        preventSleep(false)
        logger.info("ssh-toggle: normal sleep is back")
    end
end

local function hold(seconds)
    UIManager:unschedule(release)
    if not PluginShare.keepalive then -- leave a "Keep alive" set by the user alone
        PluginShare.keepalive = TAG
        PluginShare.pause_auto_suspend = TAG
        preventSleep(true)
    end
    if PluginShare.keepalive == TAG then
        local f = io.open(HOLD_FILE, "w")
        if f then f:write(os.time() + seconds) f:close() end
        UIManager:scheduleIn(seconds, release)
        logger.info("ssh-toggle: staying awake for", seconds, "s")
    end
end

-- After a KOReader restart: carry on if SSH is still up, clean up if it isn't.
UIManager:nextTick(function()
    local till = tonumber(read(HOLD_FILE) or "")
    if not till then return end
    local left = math.min(till - os.time(), HOLD)
    if serverPid() and left > 0 then
        hold(left)
    else
        os.remove(HOLD_FILE)
        preventSleep(false)
    end
end)

-- Don't leave the Kindle unable to sleep once KOReader is gone.
local quit = UIManager.quit
UIManager.quit = function(...)
    if PluginShare.keepalive == TAG or read(HOLD_FILE) then preventSleep(false) end
    return quit(...)
end

-- The toggle ---------------------------------------------------------------
local patched
userpatch.registerPatchPluginFunc("SSH", function(SSH)
    if patched == SSH then return end
    patched = SSH

    function SSH:isRunning()
        return serverPid() ~= nil
    end

    local start = SSH.start
    function SSH:start()
        if self:isRunning() then return end
        os.remove(PID_FILE)
        dropRules(self.SSH_port)
        if not NetworkMgr:isWifiOn() then NetworkMgr:restoreWifiAsync() end
        start(self)
        for _ = 1, 20 do -- dropbear writes its pid file a moment after it starts
            if self:isRunning() then break end
            ffiutil.usleep(100000)
        end
        if self:isRunning() then hold(HOLD) end
    end

    function SSH:stopPlugin(force)
        local pid = serverPid()
        if pid then
            local kids = (force or self.force_kill_clients) and "pkill -%s -P %d; " or ""
            for _, sig in ipairs({ "TERM", "KILL" }) do
                os.execute((kids ~= "" and kids:format(sig, pid) or "") .. ("kill -%s %d"):format(sig, pid))
                for _ = 1, 10 do
                    if not serverPid() then break end
                    ffiutil.usleep(100000)
                end
                if not serverPid() then break end
            end
        end
        if serverPid() then return false, "dropbear process did not exit" end
        os.remove(PID_FILE)
        dropRules(self.SSH_port)
        release()
        return true
    end
end)
