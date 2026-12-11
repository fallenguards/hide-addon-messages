-- Loads every file the toc lists against the stand-in game, fires the load and login events, sends one line
-- down each path and opens the list and the menu. Usage: lua smoke_test.lua <addon dir>
-- luacheck: std lua54
-- luacheck: ignore 111 112 113 121 122 212
local dir = arg[1] or "."
local say = print
local game = dofile(dir .. "/tools/tests/game.lua")
game.addons = { { name = "MyAddon", ["X-LogAs"] = "info" }, { name = "Other" } }
local ns = game.Load(dir, "!!HideAddonMessages.toc", "!!HideAddonMessages")
game.Fire("PLAYER_LOGIN")
game.Fire("PLAYER_ENTERING_WORLD", true, false)

assert(type(LogAs) == "function", "LogAs is not defined")
assert(type(HideAddonMessagesDB) == "table" and ns.db == HideAddonMessagesDB, "settings did not load")
assert(SLASH_HIDEADDONMESSAGES1 == "/ham", "the issue forms name /ham: it must exist")
game.FromPrint("Other/Core.lua")
LogAs("error")
print("Other: waypoint not sent")
game.From("Other/Core.lua")
LogAs("warning")
ChatFrame1:AddMessage("Other: auction sold")
game.FromPrint("MyAddon/Core.lua")
print("MyAddon 2.1 loaded")
assert(ChatFrame1:Has("Other: waypoint not sent") and ChatFrame1:Has("Other: auction sold"), "a shown line is missing")
assert(ns.Size() == 1, "the hidden line was not kept")
HideAddonMessagesMinimapButton.scripts.OnEnter(HideAddonMessagesMinimapButton)
HideAddonMessagesMinimapButton.scripts.OnClick(HideAddonMessagesMinimapButton, "LeftButton")
assert(#game.list.lines == 1, "the list did not fill")
HideAddonMessagesMinimapButton.scripts.OnClick(HideAddonMessagesMinimapButton, "RightButton")
assert(game.menu:Find("Other"), "the menu did not list an addon that printed")
HideAddonMessages_OnAddonCompartmentClick()
say("smoke: ok")
