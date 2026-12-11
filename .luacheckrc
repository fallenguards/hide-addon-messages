std = "lua51"
max_line_length = 120
exclude_files = { "dev/" }

globals = {
    "HideAddonMessages",
    "HideAddonMessagesDB",
    "HideAddonMessages_OnAddonCompartmentClick",
    "LogAs",
    "SLASH_HIDEADDONMESSAGES1",
    "SlashCmdList",
}

read_globals = {
    "debugstack", "GetTime", "time", "date", "strjoin", "tostringall", "issecretvalue", "setprinthandler",
    "hooksecurefunc", "CreateFrame", "C_AddOns", "DEFAULT_CHAT_FRAME", "NUM_CHAT_WINDOWS", "ChatFrame1",
    "UIParent", "GameTooltip", "GameTooltip_Hide", "GameTooltip_SetTitle", "GameTooltip_AddNormalLine",
    "GameTooltip_AddInstructionLine", "QuickJoinToastButton", "IsAltKeyDown", "IsShiftKeyDown",
    "InCombatLockdown", "SetItemRef", "ChatFontNormal", "GameFontNormalSmall", "GameFontHighlight", "CLOSE",
    "DEFAULT_TAB_SELECTED_COLOR_TABLE", "Minimap", "GetMinimapShape", "GetCursorPosition", "ScrollUtil", "MenuUtil", "ALL", "OKAY",
}
