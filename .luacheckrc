-- luacheck config for ConjureClock (WoW client Lua 5.1)
std = "lua51"
max_line_length = false
exclude_files = { "Libs", ".addon-ci", ".lua", ".luarocks" }

-- Globals the addon defines: saved variables, slash commands, named frames.
globals = {
  "ConjureClock", -- the addon table, exposed for /dump
  "ConjureClockDB",
  "ConjureClockIndicator",
  "SlashCmdList",
  "SLASH_CONJURECLOCK1",
  "SLASH_CONJURECLOCK2",
}

-- WoW API the addon reads. Add new API calls here; an unknown global fails CI,
-- which is how typos like UnitIsDeadOrGost get caught.
read_globals = {
  -- C_ namespaces
  "C_ClassColor", "C_Container", "C_Item", "C_Timer", "C_TooltipInfo",
  -- frames and UI
  "BackdropTemplateMixin", "ChatTypeInfo", "CreateFrame", "DEFAULT_CHAT_FRAME",
  "GameTooltip", "RaidNotice_AddMessage", "RaidWarningFrame", "UIErrorsFrame", "UIParent",
  -- options panel
  "Settings", "CreateSettingsButtonInitializer", "CreateSettingsListSectionHeaderInitializer",
  "MinimalSliderWithSteppersMixin",
  -- units and player
  "GetNormalizedRealmName", "GetRealmName", "GetUnitName", "InCombatLockdown",
  "UnitClass", "UnitFullName", "UnitGUID", "UnitLevel", "UnitName", "UnitNameUnmodified",
  -- sound
  "PlaySound", "PlaySoundFile", "SOUNDKIT",
  -- constants and globals
  "ITEM_CONJURED", "NUM_BAG_SLOTS", "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "RAID_CLASS_COLORS",
  "issecretvalue", "time",
}

-- The smoke test setup fakes client constants.
files["tests/smoke_setup.lua"] = {
  globals = { "NUM_BAG_SLOTS" },
  read_globals = { "AddonCI" },
}
