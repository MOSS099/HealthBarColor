local addonName, addonTable = ...
local addon = addonTable.addon
local L = LibStub("AceLocale-3.0"):GetLocale(addonName)

local options =
{
  name = " ",
  handler = addon,
  type = "group",
  childGroups = "tab",
  args =
  {

  },
}

local basic_options =
{
  L["optionClass"],
  L["optionBlizzard"],
  L["optionCustom"],
  L["optionHealthValue"],
}

local extended_options =
{
  L["optionClassReaction"],
  L["optionReaction"] ,
  L["optionClassCustom"],
  L["optionCustom"],
  L["optionClassBlizzard"],
  L["optionBlizzard"] ,
  L["optionHealthValue"],
}

local units = {"player", "target", "targettarget", "focus", "focustarget", "pet", "boss1", "boss2", "boss3", "boss4", "boss5"}
local extended_units =
{
  target = true,
  targettarget = true,
  focus = true,
  focustarget = true,
}

for order, unit in ipairs(units) do
  local moduleName = "HealthBarColor_" .. unit
  local isExtended = extended_units[unit]
  local function hideCustomColor()
    local colorMode = addon.db.profile[moduleName].colorMode
    if isExtended then
      return colorMode ~= 3 and colorMode ~= 4 -- class/custom, custom
    end
    return colorMode ~= 3 -- custom
  end
  options.args[moduleName] =
  {
    order = order,
    name = L[unit],
    type = "group",
    inline = true,
    args =
    {
      colorMode =
      {
        order = 1,
        name = L["colorMode"],
        desc = "",
        type = "select",
        values = isExtended and extended_options or basic_options,
        get = "GetStatus",
        set = "SetStatus",
      },
      customColorStart =
      {
        order = 2,
        name = L["gradientStart_name"],
        desc = L["gradientStart_desc"],
        type = "color",
        get = "GetColor",
        set = "SetColor",
        hidden = hideCustomColor,
      },
      customColorEnd =
      {
        order = 3,
        name = L["gradientEnd_name"],
        desc = L["gradientEnd_desc"],
        type = "color",
        get = "GetColor",
        set = "SetColor",
        hidden = hideCustomColor,
      },
    },
  }
end

--unit specific settings
--Pet
options.args.HealthBarColor_pet.args["BiggerPetHealthBar"] =
{
  order = 4,
  name = L["BiggerPetHealthBar_name"],
  desc = L["BiggerPetHealthBar_desc"],
  type = "toggle",
  get = "GetModuleStatus",
  set = "SetModuleStatus",
}
--Player
options.args.HealthBarColor_player.args["BiggerHealthBar"] =
{
  order = 4,
  name = L["BiggerHealthBar_name"],
  desc = L["BiggerHealthBar_desc"],
  type = "toggle",
  get = "GetModuleStatus",
  set = "SetModuleStatus",
}
options.args.HealthBarColor_player.args["HideClassPowerBar"] =
{
  order = 5,
  name = L["HideClassPowerBar_name"],
  desc = L["HideClassPowerBar_desc"],
  type = "toggle",
  get = "GetModuleStatus",
  set = "SetModuleStatus",
}
options.args.HealthBarColor_player.args["HideTotemFrame"] =
{
  order = 6,
  name = L["HideTotemFrame_name"],
  desc = L["HideTotemFrame_desc"],
  type = "toggle",
  get = "GetModuleStatus",
  set = "SetModuleStatus",
}


function addon:GetHealthBarsTabOptions()
  return options
end
