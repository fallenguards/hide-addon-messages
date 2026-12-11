local ADDON, ns = ...
-- A second copy of the addon (a dev folder beside a release) does nothing
if HideAddonMessages then return end
HideAddonMessages = ns

local debugstack, GetTime, time, type = debugstack, GetTime, time, type
local strjoin, tostringall = strjoin, tostringall
local find, lower, gmatch = string.find, string.lower, string.gmatch
local issecret = issecretvalue or function() return false end

local LEVELS = { info = 1, update = 2, warning = 3, error = 4, critical = 5 }
local RING = 300
-- Level colors, 0 to 255; index 0 is a line with no level
local COLOR = { [0] = { 255, 255, 255 }, { 255, 255, 255 }, { 90, 200, 255 }, { 255, 209, 0 }, { 255, 128, 32 },
    { 255, 48, 48 } }
ns.COLOR = COLOR

-- Defaults until the saved settings load
local db = {
    dbVersion = 2,
    show = { false, false, true, true, true },
    -- addon -> "show", "hide" or "session" (hidden until the next login)
    addons = {},
    count = true,
    color = true,
    flash = 0,
    minimap = false,
    intro = false,
}
ns.db = db

-- leveled: addons whose author set a level, by the .toc line or a call
local tocLevel, seen, leveled = {}, {}, {}
local ringText, ringLevel, ringAddon, ringTime, ringMarked, ringTimes = {}, {}, {}, {}, {}, {}
local head, size = 0, 0
local counts = { 0, 0, 0, 0, 0 }
ns.counts, ns.seen, ns.leveled = counts, seen, leveled

local markLevel, markAddon, markAt
local lastText, lastAt
local fromPrint, gone, flagged

-- The clickable mark after a line that reaches chat: addon, level, marked by its author.
-- A chat bubble in the level's color with the red line drawn back over it.
local HEAD = " |Haddon:HideAddonMessages:"
local SLASH = "Interface\\AddOns\\" .. ADDON .. "\\Slash"
ns.SLASH = SLASH
local TAIL = {}
for level = 0, 5 do
    local c = COLOR[level]
    for marked = 0, 1 do
        TAIL[level * 2 + marked] = (":%d:%d|h|TInterface\\ChatFrame\\UI-ChatWhisperIcon:14:14:0:0:16:16:0:16:0:16:"
            .. "%d:%d:%d|t|T%s:14:14:-14:0|t|h"):format(level, marked, c[1], c[2], c[3], SLASH)
    end
end

-- An addon's own code in the stack: no client file, not us, and no library, whether in a Libs, lib or
-- Libraries folder, flat in the addon's root (LibName-1.0.lua, AceName-3.0.lua) or an addon of its own
local FRAME = "[Aa]dd[Oo]ns[/\\]([^/\\\n]+)[/\\]([^\n:]*)"
local function Own(name, path)
    if find(name, "^Blizzard_") or name == ADDON or name == "Ace3" then return false end
    name, path = lower(name), lower(path)
    return not (find(path, "lib%a*[/\\]") or find(path, "ace%a+%-%d") or find(path, "lib%a+%-%d")
        or find(path, "libstub") or find(name, "^lib%a+%-%d"))
end

-- The addon a line is credited to: the nearest own code to the print
local function Source(stack)
    for name, path in gmatch(stack, FRAME) do
        if Own(name, path) then return name end
    end
end

-- A mark is for the lines that the marking addon's own code has a hand in, whoever's helper prints them
local function Marked(stack, addon)
    for name, path in gmatch(stack, FRAME) do
        if name == addon and Own(name, path) then return true end
    end
end

-- A line that stays in chat may flash the button
local function Shown(addon, level, marked)
    if level > 0 then ns.Flash(level) end
    return addon, TAIL[level * 2 + marked]
end

-- The mark for an addon's line, as chat and the list show it
function ns.Mark(addon, level, marked)
    return HEAD .. addon .. TAIL[level * 2 + marked]
end

-- An addon's line: its addon, the mark's tail, and when hidden its level, whether the button stays quiet and
-- whether its author set the level. Nothing for any other line. The words of a line are never read.
local function Judge(stack)
    -- Without the button's file nothing is hidden
    if not ns.OnKeep or issecret(stack) then return end
    -- A typed command's reply and the game's own chat lines stay
    if find(stack, "Blizzard_ChatFrame", 1, true) then return end
    local addon = Source(stack)
    if not addon then return end
    seen[addon] = true

    local level
    -- A mark holds for the rest of the frame: a message is often several lines
    if markAt == GetTime() and (markAddon == addon or Marked(stack, markAddon)) then
        level = markLevel
        leveled[addon] = true
    end
    level = level or tocLevel[addon]
    local marked = level and 1 or 0
    local rule = db.addons[addon]
    if rule == "show" then return Shown(addon, level or 0, marked) end
    if rule then return addon, nil, level or 1, true, marked end
    -- A line with no level is Info
    level = level or 1
    if db.show[level] then return Shown(addon, level, marked) end
    return addon, nil, level, false, marked
end

local function Keep(text, level, addon, quiet, marked)
    local now = GetTime()
    -- One line sent to several chat windows
    if text == lastText and now == lastAt then return end
    lastText, lastAt = text, now
    -- The same line again from the same addon: one row, counted
    if text == ringText[head] and addon == ringAddon[head] and level == ringLevel[head] then
        ringTimes[head], ringTime[head] = ringTimes[head] + 1, time()
        return ns.OnKeep(level, true, true)
    end
    head = head % RING + 1
    ringText[head], ringLevel[head], ringAddon[head], ringTime[head] = text, level, addon, time()
    ringMarked[head], ringTimes[head] = marked, 1
    if size < RING then size = size + 1 end
    if not quiet then counts[level] = counts[level] + 1 end
    ns.OnKeep(level, quiet)
end

-- The nth newest hidden line
function ns.Line(n)
    if n > size then return end
    local i = (head - n) % RING + 1
    return ringText[i], ringLevel[i], ringAddon[i], ringTime[i], ringMarked[i], ringTimes[i]
end

function ns.Size() return size end

-- Sits at the client handler's stack depth: chat addons read the caller from it
local function OnPrint(...)
    local text = strjoin(" ", tostringall(...))
    if not issecret(text) then
        local addon, tail, level, quiet, marked = Judge(debugstack(2, 10, 4))
        if level then return Keep(text, level, addon, quiet, marked) end
        if tail then text = text .. HEAD .. addon .. tail end
    end
    if DEFAULT_CHAT_FRAME then
        fromPrint = true
        DEFAULT_CHAT_FRAME:AddMessage(text)
        fromPrint = false
    end
end

local function IsGone(text)
    return not issecret(text) and text == gone
end

local function Flagged(_, ...)
    return flagged, ...
end

-- Lines sent straight to a chat window; the game's own carry a type id
local function OnAddMessage(frame, text, _, _, _, id)
    if fromPrint or issecret(id) or id ~= nil or issecret(text) or type(text) ~= "string" then return end
    local addon, tail, level, quiet, marked = Judge(debugstack(2, 10, 4))
    if not addon then return end
    gone = text
    if tail then
        flagged = text .. HEAD .. addon .. tail
        return frame:TransformMessages(IsGone, Flagged)
    end
    Keep(text, level, addon, quiet, marked)
    frame:RemoveMessagesByPredicate(IsGone)
    -- AddMessage moved a scrolled-back window up one line
    if frame:GetScrollOffset() ~= 0 then frame:ScrollDown() end
end

-- Marks the calling addon's lines until the frame ends or it calls again
function LogAs(level)
    level = type(level) == "string" and LEVELS[lower(level)]
    if not level then return end
    local stack = debugstack(2, 3, 0)
    if issecret(stack) then return end
    markAddon = Source(stack)
    markLevel, markAt = level, markAddon and GetTime()
end

setprinthandler(OnPrint)
for i = 1, NUM_CHAT_WINDOWS or 10 do
    local frame = _G["ChatFrame" .. i]
    -- 2 is the combat log
    if frame and i ~= 2 and frame.RemoveMessagesByPredicate then
        hooksecurefunc(frame, "AddMessage", OnAddMessage)
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_ENTERING_WORLD")
loader:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent(event)
        -- name is the first login flag here: "until I log out" choices end
        if name then
            for addon, rule in pairs(db.addons) do
                if rule == "session" then db.addons[addon] = nil end
            end
        end
        return
    end
    if name ~= ADDON then return end
    self:UnregisterEvent(event)

    local saved = HideAddonMessagesDB
    if type(saved) ~= "table" then
        saved = {}
        HideAddonMessagesDB = saved
    end
    -- 2: five levels. Older ticks sit on the wrong rows: the player picks again
    if (saved.dbVersion or 2) < 2 then
        saved.show, saved.intro, saved.dbVersion = nil, nil, 2
    end
    for key, value in pairs(db) do
        if saved[key] == nil then saved[key] = value end
    end
    db = saved
    ns.db = saved

    -- Each addon's default level from its .toc
    local meta = C_AddOns.GetAddOnMetadata
    for i = 1, C_AddOns.GetNumAddOns() do
        local level = meta(i, "X-LogAs")
        level = level and LEVELS[lower(level)]
        if level then
            local addon = C_AddOns.GetAddOnInfo(i)
            tocLevel[addon], leveled[addon] = level, true
        end
    end
end)
