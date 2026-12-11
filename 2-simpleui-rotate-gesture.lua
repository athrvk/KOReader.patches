-- 2-simpleui-rotate-gesture.lua  (KOReader user patch, goes in koreader/patches/)
--
-- Why: KOReader's rotation gestures (Toggle orientation / Rotate 90° / Invert)
-- tell only the file browser about the new rotation. The Rotation *menu*
-- instead announces it to every open window. SimpleUI 3.1.1 / 3.2.0 only
-- re-lays out its home screen (and custom screens) when it hears that
-- announcement, so after a gesture its home screen keeps the old layout
-- while the file browser's bars turn.
--
-- What: when the file browser is the active UI, make the three gestures
-- announce the rotation to every open window, like the Rotation menu does.
-- Inside a book nothing changes (the original KOReader code runs).
--
-- Order matters: SimpleUI's Dispatcher.execute patch moves its home screen
-- to the *bottom* of the window stack while a gesture action runs, so a
-- plain broadcastEvent would reach the file browser first, which rotates the
-- screen; the home screen would then see "no change" and skip its rebuild.
-- So every other window hears the event first (top to bottom), and the file
-- browser last, which is the order the menu path gets with the home screen
-- on top.
--
-- Undo: delete this file and restart KOReader.

local Event          = require("ui/event")
local UIManager      = require("ui/uimanager")
local DeviceListener = require("device/devicelistener")
local Screen         = require("device").screen
local bit            = require("bit")

local function inFileManager(ui)
    local FM = package.loaded["apps/filemanager/filemanager"]
    return ui ~= nil and FM ~= nil and ui == FM.instance
end

local function onStack(widget)
    for _, entry in ipairs(UIManager._window_stack) do
        if entry.widget == widget then return true end
    end
    return false
end

-- Other windows first (snapshot, top to bottom; skip any closed meanwhile),
-- then the file browser itself.
local function sendRotation(fm, mode)
    local ev = Event:new("SetRotationMode", mode)
    local others = {}
    local stack = UIManager._window_stack
    for i = #stack, 1, -1 do
        local w = stack[i].widget
        if w ~= fm then others[#others + 1] = w end
    end
    for _, w in ipairs(others) do
        if onStack(w) then w:handleEvent(ev) end
    end
    fm:handleEvent(ev)
end

local function wrap(name, newMode)
    local orig = DeviceListener[name]
    if type(orig) ~= "function" then return end
    DeviceListener[name] = function(self, ...)
        if not inFileManager(self.ui) then
            return orig(self, ...)
        end
        sendRotation(self.ui, newMode(...))
        return true
    end
end

-- Same maths as frontend/device/devicelistener.lua (v2026.07.1).
wrap("onIterateRotation", function(ccw)
    return bit.band(Screen:getRotationMode() + (ccw and -1 or 1), 3)
end)
wrap("onInvertRotation", function()
    return bit.band(Screen:getRotationMode() + 2, 3)
end)
wrap("onSwapRotation", function()
    local rota = Screen:getRotationMode()
    if bit.band(rota, 1) == 0 then
        return bit.band(rota + 1, 3)
    end
    return bit.band(rota - 1, 3)
end)
