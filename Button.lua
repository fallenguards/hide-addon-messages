local _, ns = ...
-- A second copy of the addon does nothing
if not ns.COLOR then return end
local COLOR, counts = ns.COLOR, ns.counts
local abs, max, date = math.abs, math.max, date
local cos, sin, rad, deg, atan2 = math.cos, math.sin, math.rad, math.deg, math.atan2 or math.atan

local L = {
    TITLE = "Hide Addon Messages",
    LIST = "Addon messages",
    LIST_OF = "Addon messages: %s",
    LEVEL = { "Info", "Update", "Warning", "Error", "Critical" },
    MEANS = { "Routine lines, and every message from an addon with no levels set", "A newer version is out",
        "Something may need your attention", "Something failed, the addon still works",
        "The addon is broken until you act" },
    COUNT = "%s (%d)",
    TIMES = "%d times",
    NONE = "No addon messages hidden this session.",
    EMPTY = "Nothing here yet.",
    HINT_CLICK = "Click to read them. Right-click for settings.",
    HINT_MOVE = "Shift-drag to move it. Alt-drag places it freely.",
    HINT_RIM = "Drag to move it around the minimap.",
    MINIMAP = "Show as a minimap icon",
    SHOW_IN_CHAT = "Show in chat",
    ADDONS = "Addons",
    RULE = { "By level", "Always show", "Hide until I log out", "Hide until I turn it back on" },
    NOTIFY = "Notifications",
    SHOW_COUNT = "Show the count",
    CHANGE_COLOR = "Change color",
    FLASH = "Flash",
    FLASH_AT = { [0] = "Off", [5] = "Critical only", [4] = "Error and up", [3] = "Warning and up" },
    INTRO_1 = "Each addon message has a level set by that addon's author. Most addons have not set levels yet, so for"
        .. " now most messages, including their errors, are filed as Info.",
    INTRO_2 = "Tick the levels you still want in chat. The rest wait behind the Hide Addon Messages button.",
    INTRO_3 = "You can change this any time with /ham.",
    WHY_MARKED = "%s marked this message %s.",
    WHY_UNMARKED = "%s set no level for this message.",
    WHY_ALWAYS = "You chose Always show for %s.",
    WHY_CLICK = "Click for this addon's choices.",
    LEVELED = "Addons with levels set: %d of %d",
    ASK = "Ask the author to add levels",
    ASK_COPY = "Press Ctrl+C to copy this, then send it to the addon's author.",
    ASK_TEXT = "Hi! I use Hide Addon Messages, which keeps addon chat lines out of the way unless they matter."
        .. " %s has not set levels for its messages, so all of them are hidden for me, including the important ones."
        .. " Adding levels takes one line and changes nothing for players who do not use it. The how-to is at %s",
}
ns.L = L

local RULES = { false, "show", "session", "hide" }
local HOWTO = "https://github.com/fallenguards/hide-addon-messages#for-addon-authors"
local LINK = "addon:HideAddonMessages:"
local SNAP, GAP = 24, 2
-- Time stamps in the list take the level's color (Info is grey); NAME is a level's word in its color
local STAMP, NAME = {}, {}
for level = 1, 5 do
    local c = COLOR[level]
    local code = ("|cff%02x%02x%02x"):format(c[1], c[2], c[3])
    STAMP[level] = level == 1 and "|cff999999" or code
    NAME[level] = code .. L.LEVEL[level] .. "|r"
end

local total, worst = 0, 0
local countShown, shade
local window, messages, empty, tab
local filter = 0

-- The button, in the chat buttons' own art. Its name says Minimap for its other place: minimap button
-- managers know an addon's map button by that word in its name.
local button = CreateFrame("Button", "HideAddonMessagesMinimapButton", UIParent)
button:SetFrameStrata("MEDIUM")
button:SetSize(32, 31)
button:SetNormalAtlas("chatframe-button-up")
button:SetPushedAtlas("chatframe-button-down")
button:SetHighlightAtlas("chatframe-button-highlight", "ADD")
button:SetMovable(true)
button:SetClampedToScreen(true)
button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:RegisterForDrag("LeftButton")

-- The face: bubble, red line and count, which blink together when the button flashes
local face = CreateFrame("Frame", nil, button)
face:SetAllPoints()
local icon = face:CreateTexture(nil, "ARTWORK")
icon:SetTexture("Interface\\ChatFrame\\UI-ChatWhisperIcon")
icon:SetSize(15, 15)
icon:SetPoint("CENTER")

-- The red line through the bubble: messages are hidden here
local slash = face:CreateTexture(nil, "ARTWORK", nil, 1)
slash:SetTexture(ns.SLASH)
slash:SetAllPoints(icon)

local count = face:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
count:SetPoint("BOTTOM", 0, 4)
count:Hide()

local glow = button:CreateTexture(nil, "OVERLAY")
glow:SetBlendMode("ADD")
glow:SetAllPoints()
glow:SetAlpha(0)
button.face, button.icon, button.slash, button.count, button.glow = face, icon, slash, count, glow

-- A flash needs no color to be seen: the edge lights up and the face blinks
local flash = button:CreateAnimationGroup()
flash:SetLooping("BOUNCE")
local shine = flash:CreateAnimation("Alpha")
shine:SetTarget(glow)
shine:SetFromAlpha(0)
shine:SetToAlpha(1)
shine:SetDuration(0.5)
local blink = flash:CreateAnimation("Alpha")
blink:SetTarget(face)
blink:SetFromAlpha(1)
blink:SetToAlpha(0.2)
blink:SetDuration(0.5)
button.flash = flash

-- As a minimap icon the number takes the bubble's place and the ring takes the level's color
local ring, back
local function Refresh()
    local db = ns.db
    local mini = db.minimap
    local show = db.count and total > 0
    if show then count:SetText(total) end
    if show ~= countShown then
        countShown = show
        count:SetShown(show)
        icon:SetPoint("CENTER", 0, (show and not mini) and 5 or 0)
        icon:SetShown(not (show and mini))
        slash:SetShown(not (show and mini))
    end
    local level = db.color and worst or 0
    if level ~= shade then
        shade = level
        local c = COLOR[level]
        icon:SetVertexColor(c[1] / 255, c[2] / 255, c[3] / 255)
        -- The number stands in for the bubble on the minimap: it takes the color too
        if mini then
            count:SetTextColor(c[1] / 255, c[2] / 255, c[3] / 255)
        else
            count:SetTextColor(1, 1, 1)
        end
        if ring then
            -- Grey first, or the gold ring muddies the color
            local tint = mini and level > 1
            ring:SetDesaturated(tint)
            if tint then
                ring:SetVertexColor(c[1] / 255, c[2] / 255, c[3] / 255)
            else
                ring:SetVertexColor(1, 1, 1)
            end
        end
    end
end

-- The player looked: the button goes back to plain
function ns.Seen()
    worst = 0
    flash:Stop()
    Refresh()
end

-- A message at or above the player's flash level arrived, in chat or hidden
function ns.Flash(level)
    local at = ns.db.flash
    if at > 0 and level >= at and not flash:IsPlaying() then flash:Play() end
end

-- The social button of the chat column, where the button snaps; nothing while it has no place
local function Social()
    local social = QuickJoinToastButton
    if social and social:GetLeft() then return social end
end

-- Where an angle lands on the minimap's rim: a circle, or the edge of a square map
function ns.Rim(angle, half, square)
    local x, y = cos(angle), sin(angle)
    if square then
        local longest = max(abs(x), abs(y))
        return x / longest * half, y / longest * half
    end
    return x * (half + 5), y * (half + 5)
end

local function Place()
    local pos, social = ns.db.pos, Social()
    button:ClearAllPoints()
    if ns.db.minimap then
        local square = GetMinimapShape and GetMinimapShape() == "SQUARE"
        button:SetPoint("CENTER", Minimap, "CENTER", ns.Rim(rad(ns.db.angle or 225), Minimap:GetWidth() / 2, square))
    elseif pos then
        button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
    elseif social then
        local width = social:GetWidth()
        button:SetSize(width, width * 26 / 27)
        button:SetPoint("BOTTOM", social, "TOP", 0, GAP)
    else
        button:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", -34, 26)
    end
end

-- The chat button's look or the minimap icon's, by the player's choice
local function Dress()
    local mini = ns.db.minimap
    if mini and not ring then
        ring = button:CreateTexture(nil, "OVERLAY")
        ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        ring:SetSize(50, 50)
        ring:SetPoint("TOPLEFT")
        back = button:CreateTexture(nil, "BACKGROUND")
        back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
        back:SetSize(24, 24)
        back:SetPoint("CENTER")
        button.ring = ring
        -- Another addon may resize the map after login: stay on its rim
        Minimap:HookScript("OnSizeChanged", function()
            if ns.db.minimap then Place() end
        end)
    end
    if ring then
        ring:SetShown(mini)
        back:SetShown(mini)
    end
    count:ClearAllPoints()
    if mini then
        button:SetParent(Minimap)
        button:SetFrameLevel(8)
        button:SetSize(31, 31)
        button:ClearNormalTexture()
        button:ClearPushedTexture()
        button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
        glow:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        icon:SetSize(18, 18)
        count:SetPoint("CENTER")
    else
        button:SetParent(UIParent)
        button:SetSize(32, 31)
        button:SetNormalAtlas("chatframe-button-up")
        button:SetPushedAtlas("chatframe-button-down")
        button:SetHighlightAtlas("chatframe-button-highlight", "ADD")
        glow:SetAtlas("chatframe-button-highlight")
        icon:SetSize(15, 15)
        count:SetPoint("BOTTOM", 0, 4)
    end
    button:SetFrameStrata("MEDIUM")
    -- A minimap button manager may have taken the drag while it held the icon
    button:RegisterForDrag("LeftButton")
    countShown, shade = nil, nil
    Place()
    Refresh()
    -- Another addon of ours may dress the frame; the face, its colors and the flash stay as they are
    if ns.Skin then ns.Skin(button, mini) end
end

-- Dropped close enough to the snap spot: the button's center and bottom against the spot's
function ns.Near(x, bottom, spotX, spotBottom)
    return abs(x - spotX) < SNAP and abs(bottom - spotBottom) < SNAP
end

-- Shift-drag snaps beside the social button, Alt-drag never does
local moving, free
-- Around the minimap the icon follows the pointer while it is dragged
local function Around()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local centerX, centerY = Minimap:GetCenter()
    ns.db.angle = deg(atan2(y / scale - centerY, x / scale - centerX))
    Place()
end

button:SetScript("OnDragStart", function(self)
    if ns.db.minimap then
        GameTooltip:Hide()
        self:SetScript("OnUpdate", Around)
        return
    end
    local alt = IsAltKeyDown()
    if not (alt or IsShiftKeyDown()) then return end
    free, moving = alt, true
    GameTooltip:Hide()
    self:StartMoving()
end)

button:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    if not moving then return end
    moving = nil
    -- Read before the stop: it can leave the frame without points
    local left, bottom = self:GetLeft(), self:GetBottom()
    self:StopMovingOrSizing()
    local social, snap = Social(), false
    if social and not free then
        local scale = social:GetEffectiveScale() / self:GetEffectiveScale()
        snap = ns.Near(left + self:GetWidth() / 2, bottom, social:GetCenter() * scale, social:GetTop() * scale + GAP)
    end
    if snap then
        ns.db.pos = nil
    else
        ns.db.pos = { left, bottom }
    end
    Place()
end)

button:SetScript("OnEnter", function(self)
    if moving then return end
    GameTooltip:SetOwner(self, ns.db.minimap and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip, L.TITLE)
    if total == 0 then
        GameTooltip:AddLine(L.NONE, 1, 1, 1)
    else
        local line = ""
        for level = 1, 5 do
            if counts[level] > 0 then
                line = line .. STAMP[level] .. L.LEVEL[level] .. " " .. counts[level] .. "|r  "
            end
        end
        GameTooltip:AddLine(line)
    end
    -- Unwrapped: the tooltip grows to the hint, or a short line above breaks it in two
    GameTooltip_AddInstructionLine(GameTooltip, L.HINT_CLICK, false)
    GameTooltip_AddInstructionLine(GameTooltip, ns.db.minimap and L.HINT_RIM or L.HINT_MOVE, false)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", GameTooltip_Hide)

-- What a level means, on hover
local function LevelTip(element, level)
    element:SetTooltip(function(tooltip)
        GameTooltip_SetTitle(tooltip, L.LEVEL[level])
        GameTooltip_AddNormalLine(tooltip, L.MEANS[level], true)
    end)
end

-- The list: a page in the chat's own look, over the chat box
local function AddLine(n)
    local text, level, addon, at, marked, times = ns.Line(n)
    if times > 1 then text = text .. " |cff999999" .. L.TIMES:format(times) .. "|r" end
    messages:AddMessage(STAMP[level] .. date("%H:%M", at) .. "|r " .. text .. ns.Mark(addon, level, marked))
end

local function Fill()
    messages:Clear()
    for n = ns.Size(), 1, -1 do
        local _, level = ns.Line(n)
        if filter == 0 or filter == level then AddLine(n) end
    end
    empty:SetShown(messages:GetNumMessages() == 0)
    tab:SetText(filter == 0 and L.LIST or L.LIST_OF:format(L.LEVEL[filter]))
    tab:SetWidth(tab:GetFontString():GetStringWidth() + 40)
end

local function InList(level) return filter == level end
local function PickList(level)
    filter = level
    Fill()
end

local function ListMenu(_, root)
    local all = 0
    for level = 1, 5 do all = all + counts[level] end
    root:CreateRadio(L.COUNT:format(ALL, all), InList, PickList, 0)
    for level = 1, 5 do
        LevelTip(root:CreateRadio(L.COUNT:format(NAME[level], counts[level]), InList, PickList, level), level)
    end
    root:CreateDivider()
    root:CreateButton(CLOSE, function() window:Hide() end)
end

-- Covers the chat box as drawn (its background reaches past the chat frame, further under a skin), the text
-- where chat's text sits, the tab after the last docked chat tab. Placed by screen spot, never hung on chat.
local function OverChat()
    local chat = ChatFrame1
    local box = chat.Background or chat
    window:ClearAllPoints()
    messages:ClearAllPoints()
    tab:ClearAllPoints()
    if not box:GetLeft() then
        window:SetSize(440, 200)
        window:SetPoint("CENTER")
        messages:SetAllPoints()
        tab:SetPoint("BOTTOMLEFT", window, "TOPLEFT")
        return
    end
    local scale = box:GetEffectiveScale() / window:GetEffectiveScale()
    local left, top, width = box:GetLeft() * scale, box:GetTop() * scale, box:GetWidth() * scale
    window:SetSize(width, box:GetHeight() * scale)
    window:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, box:GetBottom() * scale)
    local r, g, b = box:GetVertexColor()
    window.back:SetVertexColor(r or 0, g or 0, b or 0)
    messages:SetPoint("TOPLEFT", chat:GetLeft() * scale - left, chat:GetTop() * scale - top)
    messages:SetPoint("BOTTOMRIGHT", (chat:GetRight() - box:GetRight()) * scale,
        (chat:GetBottom() - box:GetBottom()) * scale)

    local x, y = 0, 0
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local frame, other = _G["ChatFrame" .. i], _G["ChatFrame" .. i .. "Tab"]
        if frame and frame.isDocked and other and other:IsShown() and other:GetRight() then
            local right = other:GetRight() * scale - left
            if right > x then x, y = right, other:GetBottom() * scale - top end
        end
    end
    local limit = width - tab:GetWidth()
    if x > limit then x = limit end
    tab:SetPoint("BOTTOMLEFT", window, "TOPLEFT", x, y)
end

local function BuildWindow()
    window = CreateFrame("Frame", "HideAddonMessagesFrame", UIParent)
    window:Hide()
    window:SetFrameStrata("MEDIUM")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    -- Solid, in the chat background's art and color, so chat's own text does not show through
    window.back = window:CreateTexture(nil, "BACKGROUND")
    window.back:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
    window.back:SetAllPoints()

    -- A selected chat tab in the game's tab art; click for the levels, drag to move the page
    tab = CreateFrame("Button", "HideAddonMessagesTab", window, "ChatTabArtTemplate")
    tab:SetAlpha(1)
    tab:SetNormalFontObject(GameFontNormalSmall)
    tab:SetText(L.LIST)
    tab:GetFontString():SetPoint("CENTER", 0, -5)
    local color = DEFAULT_TAB_SELECTED_COLOR_TABLE
    for _, key in ipairs({ "ActiveLeft", "ActiveMiddle", "ActiveRight" }) do
        tab[key]:Show()
        tab[key]:SetVertexColor(color.r, color.g, color.b)
    end
    tab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    tab:SetScript("OnClick", function(self) MenuUtil.CreateContextMenu(self, ListMenu) end)
    tab:RegisterForDrag("LeftButton")
    tab:SetScript("OnDragStart", function() window:StartMoving() end)
    tab:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)

    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() window:Hide() end)

    messages = CreateFrame("ScrollingMessageFrame", nil, window)
    messages:SetFontObject(ChatFontNormal)
    messages:SetJustifyH("LEFT")
    messages:SetFading(false)
    messages:SetMaxLines(300)
    messages:SetIndentedWordWrap(true)
    messages:SetHyperlinksEnabled(true)
    messages:SetScript("OnHyperlinkClick", function(self, link, text, mouse) SetItemRef(link, text, mouse, self) end)
    messages:SetScript("OnHyperlinkEnter", ns.MarkEnter)
    messages:SetScript("OnHyperlinkLeave", ns.MarkLeave)
    -- The wheel scrolls as in chat: Shift jumps to an end
    messages:EnableMouseWheel(true)
    messages:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then
            if IsShiftKeyDown() then self:ScrollToTop() else self:ScrollUp() end
        elseif IsShiftKeyDown() then
            self:ScrollToBottom()
        else
            self:ScrollDown()
        end
    end)

    empty = window:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    empty:SetPoint("LEFT", 8, 0)
    empty:SetPoint("RIGHT", -8, 0)
    empty:SetText(L.EMPTY)

    -- Escape closes it; the key is ours only out of a fight
    window:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then self:Hide() end
        if not InCombatLockdown() then self:SetPropagateKeyboardInput(key ~= "ESCAPE") end
    end)
    window:SetScript("OnShow", function(self)
        messages:SetFont(ChatFrame1:GetFont())
        if not InCombatLockdown() then
            self:SetPropagateKeyboardInput(true)
            self:EnableKeyboard(true)
        end
        ns.Seen()
        Fill()
        OverChat()
    end)
    -- Picking a real chat tab puts chat back
    hooksecurefunc("FCF_Tab_OnClick", function() window:Hide() end)
end

local function Toggle()
    if not window then BuildWindow() end
    window:SetShown(not window:IsShown())
end

-- A ready message for an addon's author: fitted to its text, always selected, never editable
local ask
local function Ask(addon)
    if not ask then
        local WIDTH, PAD = 440, 18
        ask = CreateFrame("Frame", "HideAddonMessagesAsk", UIParent, "DefaultPanelFlatTemplate")
        ask:Hide()
        ask:SetFrameStrata("DIALOG")
        ask:SetToplevel(true)
        ask:SetWidth(WIDTH)
        ask:SetPoint("CENTER", 0, 80)
        ask:EnableMouse(true)
        ask:SetMovable(true)
        ask:SetClampedToScreen(true)
        ask:RegisterForDrag("LeftButton")
        ask:SetScript("OnDragStart", ask.StartMoving)
        ask:SetScript("OnDragStop", ask.StopMovingOrSizing)
        ask:SetTitle(L.ASK)
        local close = CreateFrame("Button", nil, ask, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", ask, "TOPRIGHT", 1, 0)
        close:SetScript("OnClick", function() ask:Hide() end)

        local scroll = CreateFrame("ScrollFrame", nil, ask, "InputScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", PAD, -34)
        scroll:SetPoint("TOPRIGHT", -PAD, -34)
        scroll.CharCount:Hide()
        local edit = scroll.EditBox
        edit:SetFontObject(GameFontHighlight)
        edit:SetWidth(WIDTH - 2 * PAD - 12)
        -- Same font and width: its height is the text's
        local measure = ask:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        measure:SetWidth(WIDTH - 2 * PAD - 12)
        measure:Hide()
        local hint = ask:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        hint:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -12)
        hint:SetWidth(WIDTH - 2 * PAD)
        hint:SetJustifyH("LEFT")
        hint:SetText(L.ASK_COPY)

        local selecting
        local function Select()
            if selecting then return end
            selecting = true
            edit:SetFocus()
            edit:HighlightText()
            selecting = false
        end
        edit:SetScript("OnTextChanged", function(self, typed)
            if not typed then return end
            self:SetText(ask.text)
            Select()
        end)
        edit:SetScript("OnCursorChanged", Select)
        edit:SetScript("OnMouseUp", Select)
        edit:SetScript("OnEditFocusGained", Select)
        edit:SetScript("OnEscapePressed", function() ask:Hide() end)
        scroll:SetScript("OnMouseDown", Select)
        ask:SetScript("OnMouseUp", Select)

        function ask.Fit(text)
            ask.text = text
            measure:SetText(text)
            local height = measure:GetStringHeight()
            scroll:SetHeight(height + 10)
            ask:SetHeight(34 + height + 10 + 12 + hint:GetStringHeight() + 16)
            edit:SetText(text)
            ask:Show()
            Select()
        end
    end
    ask.Fit(L.ASK_TEXT:format(addon, HOWTO))
end

-- An addon's four choices, and the ask for one whose author set no level
local function IsRule(data) return (ns.db.addons[data[1]] or false) == data[2] end
local function SetRule(data) ns.db.addons[data[1]] = data[2] or nil end

local function AddonChoices(menu, addon)
    for i = 1, 4 do
        menu:CreateRadio(L.RULE[i], IsRule, SetRule, { addon, RULES[i] })
    end
    if not ns.leveled[addon] then
        menu:CreateDivider()
        menu:CreateButton(L.ASK, function() Ask(addon) end)
    end
end

local function InChat(level) return ns.db.show[level] end
local function SetInChat(level) ns.db.show[level] = not ns.db.show[level] end
local function IsOn(key) return ns.db[key] end
local function Flip(key)
    ns.db[key] = not ns.db[key]
    Refresh()
end
local function SetMinimap()
    ns.db.minimap = not ns.db.minimap
    Dress()
end
local function IsFlash(level) return ns.db.flash == level end
local function SetFlash(level)
    ns.db.flash = level
    if level == 0 then flash:Stop() end
end

local function Settings(_, root)
    root:CreateTitle(L.TITLE)
    root:CreateTitle(L.SHOW_IN_CHAT)
    for level = 1, 5 do
        LevelTip(root:CreateCheckbox(NAME[level], InChat, SetInChat, level), level)
    end

    -- Addons that printed this session or carry a saved choice
    local names = {}
    for addon in pairs(ns.seen) do names[#names + 1] = addon end
    for addon in pairs(ns.db.addons) do
        if not ns.seen[addon] then names[#names + 1] = addon end
    end
    if #names > 0 then
        table.sort(names)
        local addons = root:CreateButton(L.ADDONS)
        addons:SetScrollMode(400)
        for i = 1, #names do
            AddonChoices(addons:CreateButton(names[i]), names[i])
        end
    end

    root:CreateDivider()
    root:CreateTitle(L.NOTIFY)
    root:CreateCheckbox(L.SHOW_COUNT, IsOn, Flip, "count")
    root:CreateCheckbox(L.CHANGE_COLOR, IsOn, Flip, "color")
    local flashAt = root:CreateButton(L.FLASH)
    for _, level in ipairs({ 0, 5, 4, 3 }) do
        flashAt:CreateRadio(L.FLASH_AT[level], IsFlash, SetFlash, level)
    end
    root:CreateCheckbox(L.MINIMAP, IsOn, SetMinimap, "minimap")

    -- Of the addons loaded now
    local loaded, leveled = 0, 0
    for i = 1, C_AddOns.GetNumAddOns() do
        if C_AddOns.IsAddOnLoaded(i) then
            loaded = loaded + 1
            if ns.leveled[C_AddOns.GetAddOnInfo(i)] then leveled = leveled + 1 end
        end
    end
    root:CreateDivider()
    root:CreateTitle(L.LEVELED:format(leveled, loaded))
end

local function OpenSettings()
    MenuUtil.CreateContextMenu(button, Settings)
end

button:SetScript("OnClick", function(_, mouse)
    GameTooltip:Hide()
    if mouse == "RightButton" then OpenSettings() else Toggle() end
end)

-- A hidden line arrived
-- again: the newest row was repeated, its count went up
ns.OnKeep = function(level, quiet, again)
    if not quiet then
        total = total + 1
        if level > worst then worst = level end
        Refresh()
        ns.Flash(level)
    end
    if window and window:IsShown() and (filter == 0 or filter == level) then
        if again then
            Fill()
        else
            AddLine(1)
            empty:Hide()
        end
    end
end

-- The mark after an addon's line in chat: click for its choices, hover for why it is there
local function Mark(link)
    if type(link) ~= "string" or (issecretvalue and issecretvalue(link)) or link:sub(1, #LINK) ~= LINK then return end
    local addon, level, marked = link:match("^([^:]+):(%d):(%d)", #LINK + 1)
    return addon, tonumber(level), marked == "1"
end

hooksecurefunc("SetItemRef", function(link)
    local addon = Mark(link)
    if not addon then return end
    MenuUtil.CreateContextMenu(button, function(_, root)
        root:CreateTitle(addon)
        AddonChoices(root, addon)
    end)
end)

local marking
local function MarkEnter(self, link)
    local addon, level, marked = Mark(link)
    if not addon then return end
    marking = true
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    if ns.db.addons[addon] == "show" then
        GameTooltip:SetText(L.WHY_ALWAYS:format(addon), 1, 1, 1, 1, true)
    elseif marked then
        GameTooltip:SetText(L.WHY_MARKED:format(addon, L.LEVEL[level]), 1, 1, 1, 1, true)
    else
        GameTooltip:SetText(L.WHY_UNMARKED:format(addon), 1, 1, 1, 1, true)
    end
    GameTooltip_AddInstructionLine(GameTooltip, L.WHY_CLICK, false)
    GameTooltip:Show()
end

local function MarkLeave()
    if not marking then return end
    marking = nil
    GameTooltip:Hide()
end
ns.MarkEnter, ns.MarkLeave = MarkEnter, MarkLeave

for i = 1, NUM_CHAT_WINDOWS or 10 do
    local frame = _G["ChatFrame" .. i]
    if frame and i ~= 2 then
        frame:HookScript("OnHyperlinkEnter", MarkEnter)
        frame:HookScript("OnHyperlinkLeave", MarkLeave)
    end
end

-- First login: the player picks what stays in chat
local function Intro()
    local box = CreateFrame("Frame", "HideAddonMessagesIntro", UIParent, "DefaultPanelFlatTemplate")
    box:SetFrameStrata("DIALOG")
    box:SetToplevel(true)
    box:SetWidth(440)
    box:SetPoint("CENTER", 0, 80)
    box:EnableMouse(true)
    box:SetMovable(true)
    box:SetClampedToScreen(true)
    box:RegisterForDrag("LeftButton")
    box:SetScript("OnDragStart", box.StartMoving)
    box:SetScript("OnDragStop", box.StopMovingOrSizing)
    box:SetTitle(L.TITLE)
    local function Done()
        ns.db.intro = true
        box:Hide()
    end
    local close = CreateFrame("Button", nil, box, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", box, "TOPRIGHT", 1, 0)
    close:SetScript("OnClick", Done)

    -- Wrapped text takes the box's width
    local y = -34
    local function Text(text, font, left, gap, justify)
        local line = box:CreateFontString(nil, "ARTWORK", font)
        line:SetPoint("TOPLEFT", left, y)
        -- Its width now: a text measured before its width exists is cut to one line
        line:SetWidth(box:GetWidth() - left - 18)
        line:SetJustifyH(justify or "LEFT")
        line:SetText(text)
        y = y - line:GetStringHeight() - gap
    end
    Text(L.INTRO_1, "GameFontHighlight", 18, 10)
    Text(L.INTRO_2, "GameFontHighlight", 18, 12)
    for level = 1, 5 do
        local check = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
        check:SetSize(26, 26)
        check:SetPoint("TOPLEFT", 16, y + 6)
        check:SetChecked(ns.db.show[level])
        check:SetScript("OnClick", function(self) ns.db.show[level] = self:GetChecked() and true or false end)
        Text(NAME[level] .. "  |cff999999" .. L.MEANS[level] .. "|r", "GameFontHighlight", 46, 14)
    end
    Text(L.INTRO_3, "GameFontDisable", 18, 10, "CENTER")
    local okay = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    okay:SetText(OKAY)
    okay:SetSize(max(90, okay:GetFontString():GetStringWidth() + 30), 22)
    okay:SetPoint("BOTTOM", 0, 14)
    okay:SetScript("OnClick", Done)
    box:SetHeight(-y + 44)
end

button:RegisterEvent("PLAYER_LOGIN")
button:SetScript("OnEvent", function(self, event)
    self:UnregisterEvent(event)
    Dress()
    if not ns.db.intro then Intro() end
end)

SLASH_HIDEADDONMESSAGES1 = "/ham"
SlashCmdList.HIDEADDONMESSAGES = OpenSettings

function HideAddonMessages_OnAddonCompartmentClick()
    Toggle()
end
