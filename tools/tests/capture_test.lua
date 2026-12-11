-- What goes behind the button, what stays in chat, and what the button, menu and list do with it.
-- Usage: lua capture_test.lua <addon dir>
-- luacheck: std lua54
-- luacheck: ignore 111 112 113 121 122 212
local dir = arg[1] or "."
local TOC, ADDON = "!!HideAddonMessages.toc", "!!HideAddonMessages"
local failed, ran = 0, 0
local say = print
local game, ns

-- opts: saved settings, addons (toc metadata), bare (no button file: nothing may be hidden)
local function Fresh(opts)
    opts = opts or {}
    LogAs, HideAddonMessages, HideAddonMessagesDB, HideAddonMessagesIntro = nil, nil, nil, nil
    HideAddonMessagesAsk = nil
    game = dofile(dir .. "/tools/tests/game.lua")
    game.saved = opts.saved
    game.addons = opts.addons or {}
    ns = game.Load(dir, TOC, ADDON, opts.bare and "Button.lua" or nil)
    if opts.bare then return end
    game.Fire("PLAYER_LOGIN")
    -- what the button was told, and how often it was asked to flash
    local keep, flash = ns.OnKeep, ns.Flash
    ns.flashes = 0
    ns.OnKeep = function(level, quiet, again)
        ns.kept, ns.quiet = level, quiet
        return keep(level, quiet, again)
    end
    ns.Flash = function(level)
        if ns.db.flash > 0 and level >= ns.db.flash then ns.flashes = ns.flashes + 1 end
        return flash(level)
    end
end

local function Check(ok, what)
    if not ok then error(what, 2) end
end

local function Test(name, fn)
    ran = ran + 1
    Fresh()
    local ok, err = pcall(fn)
    if not ok then
        failed = failed + 1
        say("FAIL " .. name .. ": " .. tostring(err))
    end
end

local function InChat(text) return ChatFrame1:Has(text) end
local function Newest() return ns.Line(1) end
-- the mark after a line in chat: addon, level, marked ("1" by its author)
local function Mark(text, frame)
    local line, addon, level, marked = (frame or ChatFrame1):Find(text)
    Check(line, "not in chat: " .. text)
    return addon, tonumber(level), marked
end

Test("a line with no level is filed as Info, and no switch changes that", function()
    game.FromPrint("MyAddon/Core.lua")
    print("MyAddon: auction sold")
    local text, level = Newest()
    Check(not InChat("MyAddon: auction sold") and text == "MyAddon: auction sold" and level == 1, "not filed as Info")
    -- a setting left behind by an earlier build has no say
    ns.db.unmarked = false
    game.NextFrame()
    print("MyAddon: bid placed")
    Check(not InChat("MyAddon: bid placed") and ns.Size() == 2, "a leftover setting kept a line in chat")
    SlashCmdList.HIDEADDONMESSAGES("")
    Check(not game.menu:Find("Count messages with no level as Info"), "the switch is still in the menu")
end)

Test("a line that is no addon's, and a command's reply, are the client's text to the byte", function()
    local native = {}
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) native[#native + 1] = text end }
    game.clientHandler("MyAddon:", 5, nil, true)
    DEFAULT_CHAT_FRAME = ChatFrame1
    game.stack = "[string \"print(5)\"]:1: in main chunk\n"
    print("MyAddon:", 5, nil, true)
    Check(ChatFrame1.lines[1].text == native[1], "text differs: " .. tostring(ChatFrame1.lines[1].text))
    Check(ChatFrame1.lines[1].typeID == nil, "extra argument passed")
    game.FromCommand("MyAddon/Core.lua")
    print("MyAddon:", 5, nil, true)
    Check(ChatFrame1.lines[2].text == native[1], "command reply differs: " .. tostring(ChatFrame1.lines[2].text))
end)

Test("an addon's line in chat is its text with the mark after it", function()
    game.FromPrint("MyAddon/Core.lua")
    LogAs("critical")
    print("MyAddon: settings disabled until you update")
    local text = ChatFrame1.lines[1].text
    Check(text:sub(1, 43) == "MyAddon: settings disabled until you update", "text changed: " .. text)
    local addon, level, marked = Mark("MyAddon: settings disabled until you update")
    Check(addon == "MyAddon" and level == 5 and marked == "1", "wrong mark")
    Check(text:find("|h|T[^|]+:255:48:48|t|T[^|]+Slash:14:14:%-14:0|t|h$"),
        "mark is not a link around the bubble in the level's color with the red line over it: " .. text)
    local file = io.open(dir .. "/Slash.tga", "rb")
    Check(file and #file:read(18) == 18, "the red line's texture file is missing")
    file:close()
end)

Test("the print handler adds the line from its own body", function()
    game.FromPrint("MyAddon/Core.lua")
    LogAs("error")
    print("MyAddon: auction sold")
    Check(ChatFrame1.caller == getprinthandler(), "AddMessage not called by the handler itself")
    Check(debug.getinfo(getprinthandler(), "S").source:find("PrintHandler.lua", 1, true), "handler file renamed")
end)

Test("a line marked info goes behind the button", function()
    game.FromPrint("MyAddon/Core.lua")
    LogAs("info")
    print("MyAddon: minimap button hidden")
    Check(not InChat("MyAddon: minimap button hidden"), "line still in chat")
    local text, level, addon = Newest()
    Check(text == "MyAddon: minimap button hidden" and level == 1 and addon == "MyAddon", "wrong record")
    Check(ns.counts[1] == 1 and ns.kept == 1 and not ns.quiet, "count or button not told")
end)

Test("warning, error and critical marks stay in chat by default, info and update do not", function()
    for n, level in ipairs({ "warning", "error", "critical" }) do
        game.FromPrint("MyAddon/Core.lua")
        LogAs(level)
        print("line " .. level)
        local _, kind = Mark("line " .. level)
        Check(kind == n + 2, level .. " marked as " .. tostring(kind))
    end
    Check(ns.Size() == 0, "something was kept")
    for n, level in ipairs({ "info", "update" }) do
        game.NextFrame()
        LogAs(level)
        print("line " .. level)
        local _, kept = Newest()
        Check(not InChat("line " .. level) and kept == n, level .. " kept as " .. tostring(kept))
    end
    Check(ns.counts[1] == 1 and ns.counts[2] == 1 and ns.counts[3] == 0, "wrong counts")
end)

Test("a level the player turned off in chat is hidden", function()
    ns.db.show[4] = false
    game.FromPrint("MyAddon/Core.lua")
    LogAs("error")
    print("MyAddon: could not send the waypoint")
    Check(not InChat("MyAddon: could not send the waypoint"), "still in chat")
    local _, level = Newest()
    Check(level == 4, "kept under level " .. tostring(level))
    ns.db.show[1] = true
    LogAs("info")
    print("MyAddon 2.1 loaded")
    Check(InChat("MyAddon 2.1 loaded"), "a level turned on in chat was hidden")
end)

Test("a mark covers every line of its addon until the frame ends or it marks again", function()
    game.From("MyAddon/Core.lua")
    LogAs("error")
    game.FromPrint("OtherAddon/Main.lua")
    print("OtherAddon: auction sold")
    Check(not InChat("OtherAddon: auction sold"), "another addon's line took the mark")
    -- a message printed as three lines
    game.FromPrint("MyAddon/Core.lua")
    print("MyAddon: could not load these:")
    print("  Cooking")
    print("  Fishing")
    for _, line in ipairs({ "MyAddon: could not load these:", "  Cooking", "  Fishing" }) do
        local _, level = Mark(line)
        Check(level == 4, "line of a marked message filed under " .. tostring(level) .. ": " .. line)
    end
    LogAs("info")
    print("MyAddon: done")
    Check(not InChat("MyAddon: done"), "a new mark did not replace the old one")
    game.NextFrame()
    print("MyAddon: later")
    local _, level = Newest()
    Check(not InChat("MyAddon: later") and level == 1, "the mark outlived its frame")
end)

Test("a mark pairs across folders: a module marking a line that another folder's helper prints", function()
    -- the helper's folder marks and prints: credited to the helper's addon
    game.From("Suite/Print.lua", "Suite_Module/Core.lua")
    LogAs("error")
    game.FromPrint("Suite/Print.lua", "Suite_Module/Core.lua")
    print("Suite: could not save")
    local addon, level = Mark("Suite: could not save")
    Check(addon == "Suite" and level == 4, "helper's own mark: " .. tostring(addon) .. " " .. tostring(level))
    -- the module marks, the other folder's helper prints
    game.NextFrame()
    game.From("Suite_Module/Core.lua")
    LogAs("error")
    game.FromPrint("Suite/Print.lua", "Suite_Module/Core.lua")
    print("Suite: could not load the module")
    addon, level = Mark("Suite: could not load the module")
    Check(addon == "Suite" and level == 4, "module's mark through the helper: " .. tostring(level))
    -- a library file inside the marking addon's folder is not its hand in a line
    game.NextFrame()
    game.From("Suite_Module/Core.lua")
    LogAs("error")
    game.FromPrint("OtherAddon/Main.lua", "Suite_Module/Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua")
    print("OtherAddon: auction sold")
    Check(not InChat("OtherAddon: auction sold"), "a callback through the marker's library took its mark")
end)

Test("a print helper with an optional level: calling with info each time keeps lines apart", function()
    -- the helper as the author text shows it
    local function Say(text, level)
        if LogAs then LogAs(level or "info") end
        print(text)
    end
    game.FromPrint("MyAddon/Print.lua", "MyAddon/Core.lua")
    Say("MyAddon: a newer version is out", "update")
    Say("MyAddon: thank you for using MyAddon")
    local _, plain = ns.Line(1)
    local _, update = ns.Line(2)
    Check(update == 2 and plain == 1, "levels " .. tostring(update) .. " then " .. tostring(plain))
    -- a helper that marks only when given a level lets its next line take the mark before it
    game.NextFrame()
    LogAs("error")
    print("MyAddon: could not save")
    print("MyAddon: saved the rest")
    local _, level = Mark("MyAddon: saved the rest")
    Check(level == 4, "a line with no call of its own did not take the mark before it: " .. tostring(level))
end)

Test("two marks before one line: the last one counts", function()
    game.FromPrint("MyAddon/Util.lua", "MyAddon/Core.lua")
    LogAs("info")
    LogAs("error")
    print("MyAddon: could not save")
    local _, level = Mark("MyAddon: could not save")
    Check(level == 4, "level " .. tostring(level))
end)

Test("libraries are never the source, however their folder is spelled or wherever they sit", function()
    local libraries = { "Host/Libs/AceConsole-3.0/AceConsole-3.0.lua", "Host/libs/Printer/Printer.lua",
        "Host/Libraries/Printer/Printer.lua", "Host/libraries/Nested/Support/Printer.lua",
        "Host/lib/Printer.lua", "Host/AceConsole-3.0.lua", "Host/LibPrinter-1.0.lua", "Host/LibStub.lua",
        "LibPrinter-1.0/LibPrinter-1.0.lua", "Ace3/AceConsole-3.0/AceConsole-3.0.lua" }
    for _, library in ipairs(libraries) do
        game.NextFrame()
        game.FromPrint(library, "MyAddon/Core.lua")
        print("via " .. library)
        local _, _, addon = Newest()
        Check(addon == "MyAddon", library .. " credited to " .. tostring(addon))
    end
    -- an addon whose own folder only sounds like one stays itself
    game.NextFrame()
    game.FromPrint("Liberator/Core.lua")
    print("Liberator: loaded")
    local _, _, addon = Newest()
    Check(addon == "Liberator", "an addon named like a library was skipped: " .. tostring(addon))
end)

Test("the same line again from the same addon is one row with a count", function()
    game.FromPrint("MyAddon/Core.lua")
    for _ = 1, 5 do
        game.NextFrame()
        print("MyAddon: tick")
    end
    local _, _, _, _, _, times = Newest()
    Check(ns.Size() == 1 and times == 5 and ns.counts[1] == 1, "rows " .. ns.Size() .. ", times " .. tostring(times))
    game.NextFrame()
    game.FromPrint("OtherAddon/Core.lua")
    print("MyAddon: tick")
    Check(ns.Size() == 2, "another addon's same words were folded in")
    HideAddonMessagesMinimapButton.scripts.OnClick(HideAddonMessagesMinimapButton, "LeftButton")
    Check(game.list.lines[1]:find("MyAddon: tick |cff9999995 times|r", 1, true), "the list does not show the count")
    game.NextFrame()
    print("MyAddon: tick")
    Check(#game.list.lines == 2 and game.list.lines[2]:find("2 times", 1, true), "the open list missed a repeat")
end)

Test("a second copy of the addon does nothing", function()
    local handler, add = getprinthandler(), ChatFrame1.AddMessage
    local ns2 = {}
    for line in io.lines(dir .. "/" .. TOC) do
        line = line:gsub("\r", "")
        if line ~= "" and not line:find("^#") then
            assert(loadfile(dir .. "/" .. line))("HideAddonMessages-dev", ns2)
        end
    end
    Check(getprinthandler() == handler and ChatFrame1.AddMessage == add, "the second copy hooked again")
    Check(HideAddonMessages == ns and next(ns2) == nil, "the second copy took over")
end)

Test("a mark with no line after it is gone by the next frame", function()
    game.From("MyAddon/Core.lua")
    LogAs("error")
    game.NextFrame()
    game.FromPrint("MyAddon/Core.lua")
    print("MyAddon: auction sold")
    Check(not InChat("MyAddon: auction sold"), "stale mark used")
end)

Test("any letter case and unknown words", function()
    game.FromPrint("MyAddon/Core.lua")
    LogAs("ERROR")
    print("upper")
    Check(InChat("upper"), "ERROR not taken")
    game.NextFrame()
    LogAs("verbose")
    LogAs(nil)
    LogAs(4)
    LogAs()
    LogAs("")
    LogAs(true)
    LogAs({})
    print("plain")
    local _, level = Newest()
    Check(not InChat("plain") and level == 1, "an unknown word counted as a mark")
end)

Test("a mark through the addon's own print helper and a library", function()
    game.FromPrint("Host/Libs/AceConsole-3.0/AceConsole-3.0.lua", "MyAddon/Util.lua", "MyAddon/Core.lua")
    LogAs("info")
    print("via helper")
    local _, _, addon = Newest()
    Check(not InChat("via helper") and addon == "MyAddon", "library frame named as the source: " .. tostring(addon))
end)

Test("the toc line sets an addon's default level", function()
    -- Late loads on demand: its level is read from its .toc before it is loaded
    Fresh({ addons = { { name = "Quiet", ["X-LogAs"] = "info" }, { name = "Loud", ["X-LogAs"] = "Error" },
        { name = "Late", ["X-LogAs"] = "warning", off = true } } })
    game.FromPrint("Late/Core.lua")
    print("Late: bags nearly full")
    local _, late = Mark("Late: bags nearly full")
    Check(late == 3, "a load-on-demand addon's toc level was not read: " .. tostring(late))
    game.FromPrint("Quiet/Core.lua")
    print("Quiet: auction sold")
    Check(not InChat("Quiet: auction sold"), "toc info line still in chat")
    game.FromPrint("Loud/Core.lua")
    print("Loud: waypoint not sent")
    local _, level, marked = Mark("Loud: waypoint not sent")
    Check(level == 4 and marked == "1", "toc error line marked " .. tostring(level))
    game.FromPrint("Quiet/Core.lua")
    LogAs("critical")
    print("Quiet: settings disabled until you update")
    Check(InChat("Quiet: settings disabled until you update"), "the call did not beat the toc line")
end)

Test("the reply to a typed command always shows", function()
    Fresh({ addons = { { name = "Quiet", ["X-LogAs"] = "info" } } })
    ns.db.addons.Quiet = "hide"
    game.FromCommand("Quiet/Core.lua")
    LogAs("info")
    print("Quiet 2.1 loaded. Usage: /quiet")
    Check(InChat("Quiet 2.1 loaded. Usage: /quiet"), "command reply hidden")
end)

Test("the words of a line never set its level", function()
    local lines = { "MyAddon 2.1 loaded. Type /myaddon for options.", "A newer version is available.",
        "MyAddon is 2 releases out of date and its timers may be wrong.", "Import failed. That string is not valid.",
        "Settings disabled. Please update your addon." }
    game.FromPrint("MyAddon/Core.lua")
    for _, line in ipairs(lines) do
        print(line)
        local text, level = Newest()
        Check(not InChat(line) and text == line and level == 1, line .. " filed under " .. tostring(level))
    end
    Check(ns.Size() == #lines, "kept " .. ns.Size())
end)

Test("an addon set to always show", function()
    ns.db.addons.MyAddon = "show"
    game.FromPrint("MyAddon/Core.lua")
    LogAs("info")
    print("MyAddon 2.1 loaded")
    game.NextFrame()
    print("MyAddon: auction sold")
    local _, level, marked = Mark("MyAddon 2.1 loaded")
    Check(level == 1 and marked == "1", "marked line: " .. tostring(level))
    _, level, marked = Mark("MyAddon: auction sold")
    Check(level == 0 and marked == "0" and ns.Size() == 0, "line with no level: " .. tostring(level))
end)

Test("an addon the player hid: its lines are kept and the button stays quiet", function()
    for _, rule in ipairs({ "hide", "session" }) do
        Fresh()
        ns.db.addons.Noisy = rule
        ns.db.flash = 3
        game.FromPrint("Noisy/Core.lua")
        LogAs("critical")
        print("Noisy: settings disabled")
        game.NextFrame()
        print("Noisy: auction sold")
        Check(not InChat("Noisy: settings disabled") and not InChat("Noisy: auction sold"), rule .. " lost")
        local _, plain = ns.Line(1)
        local _, marked = ns.Line(2)
        Check(plain == 1 and marked == 5, "levels kept: " .. tostring(plain) .. ", " .. tostring(marked))
        Check(ns.quiet == true and ns.counts[5] == 0 and ns.counts[1] == 0, "the count rose for a hidden addon")
        Check(ns.flashes == 0, "the button flashed for a hidden addon")
    end
end)

Test("hidden until I log out ends at the next login, not at a reload", function()
    local function Saved() return { dbVersion = 2, addons = { A = "session", B = "hide", C = "show" } } end
    Fresh({ saved = Saved() })
    game.Fire("PLAYER_ENTERING_WORLD", false, true)
    Check(ns.db.addons.A == "session", "a reload ended it")
    Fresh({ saved = Saved() })
    game.Fire("PLAYER_ENTERING_WORLD", true, false)
    Check(ns.db.addons.A == nil and ns.db.addons.B == "hide" and ns.db.addons.C == "show", "wrong choices after login")
end)

Test("a line sent straight to a chat window is taken back out", function()
    game.From("Host/Libs/AceConsole-3.0/AceConsole-3.0.lua", "MyAddon/Core.lua")
    ChatFrame1:AddMessage("earlier line", 1, 1, 1, 7)
    LogAs("info")
    ChatFrame1:AddMessage("|cff33ff99MyAddon|r: profile saved")
    Check(not InChat("|cff33ff99MyAddon|r: profile saved"), "line still in the window")
    Check(InChat("earlier line"), "another line was removed")
    local _, level, addon = Newest()
    Check(level == 1 and addon == "MyAddon", "wrong record")
    ChatFrame3:AddMessage("MyAddon 2.1 loaded")
    Check(not ChatFrame3:Has("MyAddon 2.1 loaded"), "other chat windows are not watched")
end)

Test("a line sent straight to a chat window and shown gets the mark, its color kept", function()
    game.From("MyAddon/Core.lua")
    LogAs("warning")
    ChatFrame3:AddMessage("MyAddon: bags nearly full", 0.5)
    local addon, level, marked = Mark("MyAddon: bags nearly full", ChatFrame3)
    Check(addon == "MyAddon" and level == 3 and marked == "1", "wrong mark: " .. tostring(level))
    Check(ChatFrame3.lines[1].r == 0.5 and ChatFrame3.removals == 0, "the line's color was lost or it was removed")
end)

Test("a window scrolled back keeps its place", function()
    ChatFrame1.offset = 4
    game.From("MyAddon/Core.lua")
    ChatFrame1:AddMessage("MyAddon 2.1 loaded")
    Check(ChatFrame1.offset == 4, "offset now " .. ChatFrame1.offset)
end)

Test("the game's own lines and the combat log are never touched", function()
    game.From("MyAddon/Core.lua")
    ChatFrame1:AddMessage("MyAddon 2.1 loaded", 1, 1, 0, 12)
    Check(ChatFrame1.lines[1].text == "MyAddon 2.1 loaded", "a line with a chat type was changed")
    game.FromChatEvent("ChatMod/Hook.lua")
    ChatFrame1:AddMessage("[Guild] Someone: addon loaded fine")
    Check(ChatFrame1.lines[2].text == "[Guild] Someone: addon loaded fine", "a chat line passed on was changed")
    game.From("MyAddon/Core.lua")
    ChatFrame2:AddMessage("MyAddon 2.1 loaded")
    Check(ChatFrame2.lines[1].text == "MyAddon 2.1 loaded" and ChatFrame2.removals == 0, "combat log touched")
    game.stack = "[string \"print('loaded')\"]:1: in main chunk\n"
    ChatFrame1:AddMessage("loaded")
    Check(ChatFrame1.lines[3].text == "loaded", "a line with no addon behind it was changed")
    Check(ns.Size() == 0, "something was kept")
end)

Test("secret values pass untouched", function()
    game.FromPrint("MyAddon/Core.lua")
    LogAs("info")
    print("health", game.secret)
    Check(ChatFrame1.lines[1].text == game.secret, "secret print not passed on")
    ChatFrame1:AddMessage(game.secret)
    ChatFrame1:AddMessage("MyAddon 2.1 loaded", 1, 1, 1, game.secret)
    Check(#ChatFrame1.lines == 3 and ChatFrame1.removals == 0, "a secret line was judged")
    game.stack = game.secret
    ChatFrame1:AddMessage("MyAddon 2.1 loaded")
    LogAs("info")
    Check(#ChatFrame1.lines == 4 and ChatFrame1.lines[4].text == "MyAddon 2.1 loaded", "judged under a secret stack")
end)

Test("a printed line is judged once and counted once", function()
    game.FromPrint("MyAddon/Core.lua")
    LogAs("warning")
    print("MyAddon: auction sold")
    local _, level = Mark("MyAddon: auction sold")
    Check(ChatFrame1.removals == 0 and #ChatFrame1.lines == 1 and level == 3, "the window hook judged a printed line")
    game.NextFrame()
    game.From("MyAddon/Core.lua")
    for i = 1, 3 do _G["ChatFrame" .. (i == 2 and 4 or i)]:AddMessage("MyAddon 2.1 loaded") end
    Check(ns.Size() == 1 and ns.counts[1] == 1, "one line in three windows counted " .. ns.Size() .. " times")
end)

Test("the newest 300 hidden lines are kept", function()
    game.FromPrint("MyAddon/Core.lua")
    for i = 1, 305 do
        game.NextFrame()
        LogAs("info")
        print("line " .. i)
    end
    Check(ns.Size() == 300 and ns.counts[1] == 305, "size " .. ns.Size())
    Check(ns.Line(1) == "line 305" and ns.Line(300) == "line 6" and ns.Line(301) == nil, "wrong order")
end)

Test("without the button nothing is hidden or marked", function()
    Fresh({ bare = true })
    game.FromPrint("MyAddon/Core.lua")
    LogAs("info")
    print("MyAddon 2.1 loaded")
    Check(ChatFrame1.lines[1].text == "MyAddon 2.1 loaded", "hidden or changed with no way to read it")
end)

Test("saved settings load and an off switch stays off", function()
    Fresh({ saved = { dbVersion = 2, show = { true, false, true, true, true }, count = false,
        addons = { A = "hide" } } })
    Check(ns.db == HideAddonMessagesDB and ns.db.show[1] == true and ns.db.show[2] == false, "saved values lost")
    Check(ns.db.addons.A == "hide" and ns.db.count == false, "a saved choice was lost")
    Fresh()
    Check(HideAddonMessagesDB.show[2] == false and HideAddonMessagesDB.show[3] == true, "wrong defaults")
    Check(HideAddonMessagesDB.dbVersion == 2 and HideAddonMessagesDB.unmarked == nil, "defaults not saved")
    Check(HideAddonMessagesDB.flash == 0 and HideAddonMessagesDB.color == true, "button defaults not saved")
end)

Test("settings saved by the four-level build: the levels reset and the player picks again", function()
    Fresh({ saved = { dbVersion = 1, show = { false, true, true, true }, intro = true,
        addons = { A = "hide" } } })
    local show = ns.db.show
    Check(#show == 5 and not show[1] and not show[2] and show[3] and show[4] and show[5], "old ticks kept")
    Check(ns.db.dbVersion == 2 and ns.db.intro == false and HideAddonMessagesIntro, "no new pick offered")
    Check(ns.db.addons.A == "hide", "a saved choice was lost")
end)

Test("a changed default comes with a new settings version", function()
    -- What a first login saves under dbVersion 2. A different value here means: raise dbVersion, add a step to
    -- the loader for saves of the older version, then rewrite this line.
    local LOCK = "addons={} color=true count=true dbVersion=2 flash=0 intro=false minimap=false "
        .. "show={false,false,true,true,true}"
    local keys, out = {}, {}
    for key in pairs(HideAddonMessagesDB) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local value = HideAddonMessagesDB[key]
        if type(value) == "table" then
            local items = {}
            for i, item in ipairs(value) do items[i] = tostring(item) end
            value = "{" .. table.concat(items, ",") .. "}"
        end
        out[#out + 1] = key .. "=" .. tostring(value)
    end
    Check(table.concat(out, " ") == LOCK, "defaults are now: " .. table.concat(out, " "))
end)

Test("the button flashes for a message at or above the chosen level, in chat or hidden", function()
    ns.db.flash = 5
    game.FromPrint("MyAddon/Core.lua")
    LogAs("error")
    print("MyAddon: could not send")
    LogAs("info")
    print("MyAddon 2.1 loaded")
    Check(ns.flashes == 0, "flashed below its level")
    LogAs("critical")
    print("MyAddon: settings disabled")
    Check(ns.flashes == 1, "no flash for a critical line in chat")
    ns.db.flash, ns.db.show[4] = 4, false
    LogAs("error")
    print("MyAddon: could not send again")
    Check(ns.flashes == 2, "no flash for a hidden error")
    ns.db.flash = 0
    LogAs("critical")
    print("MyAddon: still disabled")
    Check(ns.flashes == 2, "flashed while off")
end)

Test("a flash lights the edge and blinks the face, and stops once the list is opened", function()
    local button = HideAddonMessagesMinimapButton
    local targets = button.flash.targets
    Check((targets[1] == button.glow and targets[2] == button.face)
        or (targets[1] == button.face and targets[2] == button.glow),
        "the flash does not act on both the edge and the face")
    ns.db.flash = 5
    game.FromPrint("MyAddon/Core.lua")
    LogAs("critical")
    print("MyAddon: settings disabled")
    Check(button.flash:IsPlaying(), "no flash for a critical line")
    button.scripts.OnClick(button, "LeftButton")
    Check(not button.flash:IsPlaying(), "the flash went on after the list was opened")
end)

Test("another addon of ours may dress the button: told at login and at each change of place", function()
    local told = {}
    Fresh()
    ns.Skin = function(button, mini) told[#told + 1] = { button, mini } end
    SlashCmdList.HIDEADDONMESSAGES("")
    game.menu:Find("Show as a minimap icon").Click()
    Check(#told == 1 and told[1][1] == HideAddonMessagesMinimapButton and told[1][2] == true,
        "not told of the minimap look")
    game.menu:Find("Show as a minimap icon").Click()
    Check(#told == 2 and told[2][2] == false, "not told of the chat look")
end)

Test("the settings menu: levels in chat, the no-level switch, the button's choices", function()
    game.FromPrint("MyAddon/Core.lua")
    print("MyAddon 2.1 loaded")
    Check(type(SlashCmdList.HIDEADDONMESSAGES) == "function" and SLASH_HIDEADDONMESSAGES1 == "/ham", "/ham missing")
    SlashCmdList.HIDEADDONMESSAGES("")
    local menu = game.menu
    Check(menu, "/ham opened nothing")
    local info = menu:Find("Info")
    Check(info.tip == 1, "a level in the settings has no tooltip")
    Check(menu:Find("Critical").text == "|cffff3030Critical|r", "a level's name is not in its color")
    Check(info.kind == "checkbox" and info.On() == false and menu:Find("Critical").On() == true, "wrong ticks")
    info.Click()
    Check(ns.db.show[1] == true, "Info not turned on in chat")
    Check(menu:Find("Notifications") and not menu:Find("Button"), "the count, color and flash sit under no heading")
    menu:Find("Show the count").Click()
    menu:Find("Change color").Click()
    Check(ns.db.count == false and ns.db.color == false, "button switches did not turn off")
    Check(menu:Find("Off").On() == true, "flash is not off at first")
    menu:Find("Critical only").Click()
    Check(ns.db.flash == 5 and menu:Find("Off").On() == false, "flash level not taken")
end)

Test("an addon's four choices, from the menu and from the mark in chat", function()
    ns.db.addons.Saved = "hide"
    game.FromPrint("MyAddon/Core.lua")
    print("MyAddon 2.1 loaded")
    HideAddonMessagesMinimapButton.scripts.OnClick(HideAddonMessagesMinimapButton, "RightButton")
    local mine, saved = game.menu:Find("MyAddon"), game.menu:Find("Saved")
    Check(mine and saved, "an addon that printed or has a saved choice is not listed")
    Check(mine:Find("By level").On() == true and saved:Find("Hide until I turn it back on").On() == true, "wrong pick")
    mine:Find("Hide until I log out").Click()
    Check(ns.db.addons.MyAddon == "session", "not hidden for the session")
    mine:Find("Always show").Click()
    Check(ns.db.addons.MyAddon == "show", "not set to always show")
    mine:Find("By level").Click()
    Check(ns.db.addons.MyAddon == nil, "By level left a saved choice")

    -- the mark after its line in chat opens the same four
    LogAs("error")
    print("MyAddon: could not send")
    local link = ChatFrame1:Find("MyAddon: could not send").text:match("|H(.-)|h")
    game.menu = nil
    SetItemRef(link)
    Check(game.menu and game.menu.entries[1].text == "MyAddon", "the mark opened no menu for its addon")
    game.menu:Find("Hide until I turn it back on").Click()
    Check(ns.db.addons.MyAddon == "hide", "the mark's choice was not saved")
    game.menu = nil
    SetItemRef("item:6948")
    Check(game.menu == nil, "another link opened the menu")
end)

Test("ask the author: only for an addon with no levels, with a message naming it", function()
    Fresh({ addons = { { name = "Quiet", ["X-LogAs"] = "info" }, { name = "Marks" }, { name = "Plain" },
        { name = "Disabled", ["X-LogAs"] = "info", off = true } } })
    game.FromPrint("Quiet/Core.lua")
    print("Quiet 2.1 loaded")
    game.FromPrint("Marks/Core.lua")
    LogAs("update")
    print("Marks: a newer version is out")
    game.FromPrint("Plain/Core.lua")
    print("Plain: could not load its data")
    SlashCmdList.HIDEADDONMESSAGES("")
    Check(game.menu:Find("Addons with levels set: 2 of 3"), "wrong figure of addons with levels")
    local ask = "Ask the author to add levels"
    Check(not game.menu:Find("Quiet"):Find(ask), "offered for an addon with a toc level")
    Check(not game.menu:Find("Marks"):Find(ask), "offered for an addon that marks its lines")
    local entry = game.menu:Find("Plain"):Find(ask)
    Check(entry, "not offered for an addon with no levels")
    entry.Click()
    Check(HideAddonMessagesAsk:IsShown(), "the box did not open")
    local text = game.edit.text
    Check(text:find(" Plain has not set levels", 1, true), "the message does not name the addon: " .. text)
    Check(text:find("https://github.com/fallenguards/hide-addon-messages#for-addon-authors", 1, true), "no how-to link")
    -- the link's target is the README section of that name
    local readme = io.open(dir .. "/README.md"):read("*a")
    Check(readme:find("\n## For addon authors\n", 1, true), "the README has no For addon authors section")
    -- typed over or clicked in: the message comes back whole and stays selected
    game.edit.text, game.edit.selected = "typed over", nil
    game.edit.scripts.OnTextChanged(game.edit, true)
    Check(game.edit.text == text and game.edit.selected == text, "the message could be edited")
    game.edit.selected = nil
    game.edit.scripts.OnMouseUp(game.edit)
    Check(game.edit.selected == text, "a click did not select the whole message")
end)

Test("the list: newest last, the level picker, and a line arriving while it is open", function()
    game.FromPrint("MyAddon/Core.lua")
    print("first")
    LogAs("update")
    print("second")
    HideAddonMessagesMinimapButton.scripts.OnClick(HideAddonMessagesMinimapButton, "LeftButton")
    local lines = game.list.lines
    Check(#lines == 2 and lines[1]:find("first", 1, true) and lines[2]:find("second", 1, true), "wrong lines")
    HideAddonMessagesTab.scripts.OnClick(HideAddonMessagesTab)
    Check(game.menu:Find("All (2)") and game.menu:Find("Update (1)"), "picker counts are wrong")
    Check(game.menu:Find("Info (1)").tip == 1, "a level in the picker has no tooltip")
    Check(game.menu:Find("Update (1)").text:find("|cff5ac8ffUpdate|r", 1, true), "the picker's levels are not colored")
    game.menu:Find("Update (1)").Click()
    Check(#lines == 1 and lines[1]:find("second", 1, true), "the picker did not filter")
    Check(HideAddonMessagesTab.text == "Addon messages: Update", "the tab does not name the level shown")
    game.NextFrame()
    print("third")
    Check(#lines == 1, "an Info line joined the Update list")
    LogAs("update")
    print("fourth")
    Check(#lines == 2 and lines[2]:find("fourth", 1, true), "a new line did not join the open list")
    FCF_Tab_OnClick()
    Check(not HideAddonMessagesFrame:IsShown(), "picking a chat tab did not put chat back")
end)

Test("the list covers the chat box as drawn, background and all", function()
    HideAddonMessagesMinimapButton.scripts.OnClick(HideAddonMessagesMinimapButton, "LeftButton")
    local size, point = HideAddonMessagesFrame.size, HideAddonMessagesFrame.point
    Check(size[1] == 447 and size[2] == 129, "size " .. size[1] .. " by " .. size[2])
    Check(point[1] == "BOTTOMLEFT" and point[2] == UIParent and point[4] == 28 and point[5] == 94, "wrong spot")
    -- the text sits where chat's text sits: 2 in from each side, 3 down, 6 up
    local text = game.list.points
    Check(text[1][2] == 2 and text[1][3] == -3 and text[2][2] == -15 and text[2][3] == 6, "text area is off")
    -- the tab follows the last docked chat tab, on the tab row
    local tab = HideAddonMessagesTab.point
    Check(tab[1] == "BOTTOMLEFT" and tab[4] == 240 - 28 and tab[5] == 226 - 223, "tab at " .. tostring(tab[4]))
end)

Test("as a minimap icon: on the rim, the number in the bubble's place, the ring in the level's color", function()
    local x, y = ns.Rim(0, 70)
    Check(x == 75 and y == 0, "round map: " .. x .. ", " .. y)
    x, y = ns.Rim(math.rad(45), 70, true)
    Check(math.abs(x - 70) < 0.001 and math.abs(y - 70) < 0.001, "square map corner: " .. x .. ", " .. y)

    local button = HideAddonMessagesMinimapButton
    SlashCmdList.HIDEADDONMESSAGES("")
    game.menu:Find("Show as a minimap icon").Click()
    Check(ns.db.minimap == true and button.parent == Minimap and button.point[2] == Minimap, "not on the minimap")
    -- minimap button managers find an addon's map button by this word in its name
    Check(_G.HideAddonMessagesMinimapButton == button, "the button's name does not say Minimap")
    Check(button.icon.shown and not button.count.shown, "nothing hidden yet: the bubble should show")

    game.FromPrint("MyAddon/Core.lua")
    LogAs("update")
    print("MyAddon: a newer version is out")
    Check(button.count.shown and button.count.text == 1 and not button.icon.shown and not button.slash.shown,
        "the number did not take the bubble's place")
    local c = button.ring.color
    Check(button.ring.grey and math.abs(c[1] - 90 / 255) < 0.001 and c[3] == 1, "the ring is not in Update's color")
    c = button.count.textColor
    Check(math.abs(c[1] - 90 / 255) < 0.001 and c[3] == 1, "the number is not in Update's color")

    game.menu:Find("Show the count").Click()
    Check(button.icon.shown and not button.count.shown, "count off: the bubble should be back")
    game.menu:Find("Change color").Click()
    Check(not button.ring.grey and button.ring.color[1] == 1 and button.ring.color[2] == 1,
        "color off: ring still tinted")

    -- dragged: it follows the pointer around the map (pointer straight above the map's center)
    button.scripts.OnDragStart(button)
    button.scripts.OnUpdate(button)
    button.scripts.OnDragStop(button)
    Check(math.abs(ns.db.angle - 90) < 0.001 and button.scripts.OnUpdate == nil, "angle " .. tostring(ns.db.angle))
    Check(math.abs(button.point[4]) < 0.001 and button.point[5] == 75, "not above the map after the drag")

    -- another addon makes the map smaller after login: the icon stays on its rim
    Minimap.width = 100
    Minimap.hooks.OnSizeChanged(Minimap)
    Check(math.abs(button.point[4]) < 0.001 and button.point[5] == 55, "off the rim of a resized map")

    game.menu:Find("Show as a minimap icon").Click()
    Check(ns.db.minimap == false and button.parent == UIParent and button.icon.shown, "did not go back to chat")
end)

Test("the button's hover names the addon and counts per level, and shows no message", function()
    game.FromPrint("MyAddon/Core.lua")
    print("MyAddon 2.1 loaded")
    LogAs("update")
    print("MyAddon: a newer version is out")
    local lines, wrapped = {}, 0
    rawset(GameTooltip, "AddLine", function(_, text) lines[#lines + 1] = text end)
    GameTooltip_AddInstructionLine = function(_, _, wrap)
        if wrap ~= false then wrapped = wrapped + 1 end
    end
    HideAddonMessagesMinimapButton.scripts.OnEnter(HideAddonMessagesMinimapButton)
    Check(wrapped == 0, "a hint may break across two lines")
    local all = table.concat(lines, " / ")
    Check(all:find("Info 1", 1, true) and all:find("Update 1", 1, true), "no count per level: " .. all)
    Check(not all:find("MyAddon", 1, true), "a hidden message shows in the hover: " .. all)
end)

Test("the button snaps beside the social button only when dropped near it", function()
    Check(ns.Near(100, 200, 110, 190), "10 away did not snap")
    Check(not ns.Near(100, 200, 140, 200) and not ns.Near(100, 200, 100, 240), "40 away snapped")
end)

Test("the first-login box shows once", function()
    Check(HideAddonMessagesIntro and ns.db.intro == false, "no box on the first login")
    Fresh({ saved = { intro = true } })
    Check(HideAddonMessagesIntro == nil, "the box came back")
end)

say(("%d tests, %d failed"):format(ran, failed))
os.exit(failed == 0 and 0 or 1)
