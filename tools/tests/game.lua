-- A small stand-in for the game: the print handler, chat windows with a message buffer, post-hooks, addon
-- metadata, a scripted call stack, loose frames and a menu that records its entries.
-- Usage: local game = dofile(".../game.lua"); game.Load(dir, toc, addon)
-- luacheck: std lua54
-- luacheck: ignore 111 112 113 121 122 212
local game = { now = 100, stack = "", secret = {}, addons = {}, frames = {}, saved = nil, menu = nil }

local PRINT = "[C]: in function 'pcall'\n"
    .. "[Interface/AddOns/Blizzard_PrintHandler/Blizzard_PrintHandler.lua]:86: in function "
    .. "<Interface/AddOns/Blizzard_PrintHandler/Blizzard_PrintHandler.lua:84>\n"
    .. "[C]: ?\n[C]: in function 'securecall'\n"
    .. "[Interface/AddOns/Blizzard_PrintHandler/Blizzard_PrintHandler.lua]:93: in function 'print'\n"
local SLASH = "[Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua]:271: in function 'ParseText'\n"
    .. "[Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua]:231: in function 'SendText'\n"
local CHAT_EVENT = "[Interface/AddOns/Blizzard_ChatFrameBase/Mainline/ChatFrameOverrides.lua]:700: in function "
    .. "'MessageEventHandler'\n"
local FLAG = " |Haddon:HideAddonMessages:"

local function Lines(files)
    local out = {}
    for _, file in ipairs(files) do
        out[#out + 1] = ("[Interface/AddOns/%s]:12: in function <Interface/AddOns/%s:10>\n"):format(file, file)
    end
    return table.concat(out)
end

-- The stack as the game words it, for a call made from these addon files (innermost first)
function game.From(...) game.stack = Lines({ ... }) end
function game.FromPrint(...) game.stack = PRINT .. Lines({ ... }) end
function game.FromCommand(...) game.stack = PRINT .. Lines({ ... }) .. SLASH end
function game.FromChatEvent(...) game.stack = Lines({ ... }) .. CHAT_EVENT end
function game.NextFrame() game.now = game.now + 0.016 end

function debugstack() return game.stack end
function GetTime() return game.now end
function time() return 1700000000 end
function issecretvalue(value) return value == game.secret end
-- anything joined with a secret is secret
strjoin = function(sep, ...)
    for i = 1, select("#", ...) do
        if select(i, ...) == game.secret then return game.secret end
    end
    return table.concat({ ... }, sep)
end
function tostringall(...)
    local out = {}
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        out[i] = value == game.secret and value or tostring(value)
    end
    return (table.unpack or unpack)(out, 1, select("#", ...))
end

local handler = function(...)
    local text = strjoin(" ", tostringall(...))
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(text) end
end
game.clientHandler = handler
function setprinthandler(fn) handler = fn end
function getprinthandler() return handler end
function print(...) handler(...) end

function hooksecurefunc(object, name, hook)
    if type(object) == "string" then object, name, hook = _G, object, name end
    local original = object[name]
    object[name] = function(...)
        original(...)
        hook(...)
    end
end

-- Anything not given answers a function that returns another loose thing
local Loose
local looseMeta = {}
looseMeta.__index = function(t, k)
    local child = Loose()
    rawset(t, k, child)
    return child
end
looseMeta.__call = function() return Loose() end
for _, op in ipairs({ "__add", "__sub", "__mul", "__div", "__unm" }) do looseMeta[op] = function() return 0 end end
looseMeta.__concat = function() return "" end
function Loose() return setmetatable({}, looseMeta) end

local function ChatFrame(id)
    local frame = { id = id, lines = {}, offset = 0, removals = 0, hooks = {} }
    function frame:AddMessage(text, r, g, b, typeID)
        -- who called: the print handler must call from its own body
        local caller = debug.getinfo(3, "f")
        self.caller = caller and caller.func
        self.lines[#self.lines + 1] = { text = text, r = r, typeID = typeID }
        if self.offset ~= 0 then self.offset = self.offset + 1 end
    end
    function frame:RemoveMessagesByPredicate(predicate)
        self.removals = self.removals + 1
        local kept = {}
        for _, line in ipairs(self.lines) do
            if not predicate(line.text, line.r, nil, nil, line.typeID) then kept[#kept + 1] = line end
        end
        self.lines = kept
    end
    function frame:TransformMessages(predicate, transform)
        for _, line in ipairs(self.lines) do
            if predicate(line.text, line.r, nil, nil, line.typeID) then
                line.text, line.r, line.g, line.b, line.typeID = transform(line.text, line.r, nil, nil, line.typeID)
            end
        end
    end
    function frame:GetScrollOffset() return self.offset end
    function frame:ScrollDown() self.offset = self.offset - 1 end
    function frame:HookScript(name, fn) frame.hooks[name] = fn end
    function frame:GetFont() return "font", 14, "" end
    function frame:GetWidth() return 430 end
    function frame:GetHeight() return 120 end
    -- the box as drawn: wider and taller than the frame
    frame.Background = {
        GetLeft = function() return 28 end,
        GetBottom = function() return 94 end,
        GetRight = function() return 475 end,
        GetTop = function() return 223 end,
        GetWidth = function() return 447 end,
        GetHeight = function() return 129 end,
        GetEffectiveScale = function() return 1 end,
        GetVertexColor = function() return 0, 0, 0 end,
        IsShown = function() return true end,
    }
    function frame:GetLeft() return 30 end
    function frame:GetBottom() return 100 end
    function frame:GetRight() return 460 end
    function frame:GetTop() return 220 end
    -- the line with this text, with or without the mark after it; then the mark's addon, level, marked
    function frame:Find(text)
        for _, line in ipairs(self.lines) do
            if line.text == text then return line end
            if type(line.text) == "string" and line.text:sub(1, #text + #FLAG) == text .. FLAG then
                return line, line.text:match("^([^:]+):(%d):(%d)|h", #text + #FLAG + 1)
            end
        end
    end
    function frame:Has(text) return frame:Find(text) ~= nil end
    return frame
end

function CreateFrame(kind, name)
    local frame = Loose()
    local scripts, events = {}, {}
    rawset(frame, "scripts", scripts)
    rawset(frame, "events", events)
    rawset(frame, "RegisterEvent", function(_, event) events[event] = true end)
    rawset(frame, "UnregisterEvent", function(_, event) events[event] = nil end)
    rawset(frame, "SetScript", function(_, which, fn) scripts[which] = fn end)
    rawset(frame, "SetShown", function(self, shown)
        if shown then self:Show() else self:Hide() end
    end)
    rawset(frame, "Show", function(self)
        if not rawget(self, "shown") and scripts.OnShow then
            rawset(self, "shown", true)
            scripts.OnShow(self)
        end
        rawset(self, "shown", true)
    end)
    rawset(frame, "Hide", function(self) rawset(self, "shown", false) end)
    rawset(frame, "IsShown", function(self) return rawget(self, "shown") == true end)
    rawset(frame, "GetEffectiveScale", function() return 1 end)
    rawset(frame, "SetSize", function(self, w, h) rawset(self, "size", { w, h }) end)
    rawset(frame, "SetWidth", function(self, w) rawset(self, "width", w) end)
    rawset(frame, "GetWidth", function(self) return rawget(self, "width") or 0 end)
    rawset(frame, "ClearAllPoints", function(self) rawset(self, "points", {}) end)
    rawset(frame, "SetPoint", function(self, ...)
        local points = rawget(self, "points") or {}
        rawset(self, "points", points)
        points[#points + 1] = { ... }
        rawset(self, "point", { ... })
    end)
    rawset(frame, "SetText", function(self, text) rawset(self, "text", text) end)
    rawset(frame, "SetParent", function(self, parent) rawset(self, "parent", parent) end)
    -- textures and texts remember what shows, its color and its words
    local function Region()
        local region = Loose()
        rawset(region, "shown", true)
        rawset(region, "SetShown", function(self, on) rawset(self, "shown", on and true or false) end)
        rawset(region, "Show", function(self) rawset(self, "shown", true) end)
        rawset(region, "Hide", function(self) rawset(self, "shown", false) end)
        rawset(region, "SetVertexColor", function(self, r, g, b) rawset(self, "color", { r, g, b }) end)
        rawset(region, "SetDesaturated", function(self, on) rawset(self, "grey", on and true or false) end)
        rawset(region, "SetText", function(self, text) rawset(self, "text", text) end)
        rawset(region, "SetTextColor", function(self, r, g, b) rawset(self, "textColor", { r, g, b }) end)
        return region
    end
    rawset(frame, "CreateTexture", Region)
    rawset(frame, "CreateFontString", Region)
    -- an animation group remembers what its animations act on and whether it plays
    rawset(frame, "CreateAnimationGroup", function()
        local group = Loose()
        rawset(group, "targets", {})
        rawset(group, "CreateAnimation", function(self)
            local animation = Loose()
            rawset(animation, "SetTarget", function(_, target) self.targets[#self.targets + 1] = target end)
            return animation
        end)
        rawset(group, "Play", function(self) rawset(self, "playing", true) end)
        rawset(group, "Stop", function(self) rawset(self, "playing", false) end)
        rawset(group, "IsPlaying", function(self) return rawget(self, "playing") == true end)
        return group
    end)
    rawset(frame, "SetChecked", function(self, on) rawset(self, "checked", on) end)
    rawset(frame, "GetChecked", function(self) return rawget(self, "checked") end)
    if kind == "ScrollingMessageFrame" then
        -- the list: game.list.lines
        local lines = {}
        rawset(frame, "lines", lines)
        rawset(frame, "AddMessage", function(_, text) lines[#lines + 1] = text end)
        rawset(frame, "Clear", function() for i = #lines, 1, -1 do lines[i] = nil end end)
        rawset(frame, "GetNumMessages", function() return #lines end)
        game.list = frame
    elseif kind == "ScrollFrame" then
        -- the ask box's text: game.edit.text
        local edit = Loose()
        rawset(edit, "scripts", {})
        rawset(edit, "SetScript", function(self, which, fn) self.scripts[which] = fn end)
        rawset(edit, "SetText", function(self, text) rawset(self, "text", text) end)
        rawset(edit, "HighlightText", function(self) rawset(self, "selected", rawget(self, "text")) end)
        rawset(frame, "EditBox", edit)
        rawset(frame, "CharCount", Loose())
        game.edit = edit
    elseif kind == "DropdownButton" then
        -- the list's level picker: game.picker after the window shows
        local generator
        rawset(frame, "SetupMenu", function(_, fn) generator = fn end)
        rawset(frame, "GenerateMenu", function(self)
            game.picker = game.Menu()
            generator(self, game.picker)
        end)
    end
    game.frames[#game.frames + 1] = frame
    if type(name) == "string" then _G[name] = frame end
    return frame
end

function game.Fire(event, ...)
    for _, frame in ipairs(game.frames) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end

-- A menu that keeps what was put in it: game.menu after it opens
local function Menu(title)
    local menu = { title = title, entries = {} }
    local function Entry(kind)
        return function(_, text, isSelected, setSelected, data)
            local entry = { kind = kind, text = text, data = data }
            function entry.On() return isSelected(data) end
            function entry.Click() setSelected(data) end
            function entry:SetTooltip(fn)
                -- run it: a broken tooltip must fail the test
                fn(Loose())
                entry.tip = (entry.tip or 0) + 1
            end
            menu.entries[#menu.entries + 1] = entry
            return entry
        end
    end
    menu.CreateCheckbox, menu.CreateRadio = Entry("checkbox"), Entry("radio")
    function menu:CreateTitle(text) menu.entries[#menu.entries + 1] = { kind = "title", text = text } end
    function menu:CreateDivider() end
    function menu:SetScrollMode() end
    function menu:CreateButton(text, callback)
        local sub = Menu(text)
        sub.kind, sub.text, sub.Click = "menu", text, callback
        menu.entries[#menu.entries + 1] = sub
        return sub
    end
    -- the entry with this text, at any depth
    function menu:Find(text)
        for _, entry in ipairs(menu.entries) do
            -- by the words shown, colors aside
            local shown = type(entry.text) == "string" and entry.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if shown == text then return entry end
            local found = entry.Find and entry:Find(text)
            if found then return found end
        end
    end
    return menu
end

game.Menu = Menu
MenuUtil = { CreateContextMenu = function(owner, generator)
    game.menu = Menu()
    generator(owner, game.menu)
end }

C_AddOns = {
    GetNumAddOns = function() return #game.addons end,
    GetAddOnInfo = function(i) return game.addons[i].name end,
    GetAddOnMetadata = function(i, field) return game.addons[i][field] end,
    IsAddOnLoaded = function(i) return not game.addons[i].off end,
}

-- Loads every file the toc lists but `without`, then the addon's ADDON_LOADED
function game.Load(dir, toc, addon, without)
    NUM_CHAT_WINDOWS = 10
    for i = 1, 10 do _G["ChatFrame" .. i] = ChatFrame(i) end
    DEFAULT_CHAT_FRAME = ChatFrame1
    -- two docked tabs, the second ending 240 from the screen's left, 3 above the box
    ChatFrame1.isDocked, ChatFrame3.isDocked = true, true
    ChatFrame1Tab = { IsShown = function() return true end, GetRight = function() return 100 end,
        GetBottom = function() return 226 end }
    ChatFrame3Tab = { IsShown = function() return true end, GetRight = function() return 240 end,
        GetBottom = function() return 226 end }
    function FCF_Tab_OnClick() end
    DEFAULT_TAB_SELECTED_COLOR_TABLE = { r = 1, g = 0.5, b = 0.25 }
    CLOSE = "Close"
    HideAddonMessagesDB = game.saved
    UIParent, GameTooltip, ScrollUtil, ChatFontNormal = Loose(), Loose(), Loose(), Loose()
    SlashCmdList, QuickJoinToastButton = {}, nil
    Minimap = { width = 140, hooks = {}, GetEffectiveScale = function() return 1 end,
        GetCenter = function() return 900, 700 end }
    function Minimap:GetWidth() return self.width end
    function Minimap:HookScript(which, fn) self.hooks[which] = fn end
    GetMinimapShape = nil
    function GetCursorPosition() return 900, 800 end
    ALL, OKAY = "All", "Okay"
    function SetItemRef() end
    function GameTooltip_Hide() end
    function GameTooltip_SetTitle() end
    function GameTooltip_AddNormalLine() end
    function GameTooltip_AddInstructionLine() end
    function IsAltKeyDown() return false end
    function IsShiftKeyDown() return false end
    function InCombatLockdown() return false end
    date = os.date
    local ns = {}
    for line in io.lines(dir .. "/" .. toc) do
        line = line:gsub("\r", "")
        if line ~= "" and not line:find("^#") and line ~= without then
            local chunk = assert(loadfile(dir .. "/" .. line:gsub("\\", "/")))
            chunk(addon, ns)
        end
    end
    game.Fire("ADDON_LOADED", addon)
    return ns
end

return game
