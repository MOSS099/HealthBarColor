local addonName, addonTable = ...
local addon = addonTable.addon
local L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local Media = LibStub("LibSharedMedia-3.0")
local fonts = Media:List("font")

local dropdDownWidth = 1.76
local options = 
{
  name = " ",
  handler = addon,
  type = "group",
  childGroups = "select",
  args = 
  {
    UniversalFontSettings = 
    {
      order = 0,
      name = "",
      type = "group",
      inline = true,
      args =
      {
        --Font selection dropdowns
      },
    },
    newline = 
    {
      order = 0.1,
      type = "description",
      name = "",
    },
    --Font module entrys here
  },
}

--Font modules
local fontModules = addonTable.fontModules

local fontTypes = 
{
  "nameFont",
  "healthFont",
  "powerFont",
}
--create font and outline selection dropdowns
for k, fontType in pairs(fontTypes) do
  options.args.UniversalFontSettings.args[fontType] = 
  {
    order = k,
    type = "select",
    name = L[fontType],
    values = fonts,
    get = function()
      for i, v in next, fonts do
        if v == addon.db.profile.Font_player[fontType] then 
          return i 
        end
      end
    end,
    set = function(_, value)
      for _, module in pairs(fontModules) do
        addon.db.profile[module][fontType] = fonts[value]
        addon:ReloadModule(module)
      end
    end,
    itemControl = "DDI-Font",
    width = dropdDownWidth,
  }
  local fontTypeOutlineMode = fontType .. "OutlineMode"
  options.args.UniversalFontSettings.args[fontTypeOutlineMode] = 
  {
    order = k + #fontTypes,
    name = L["outlineMode"],
    type = "select",
    values = {"None", "Outline", "Thick Outline", "Monochrome", "Monochrome Outline", "Monochrome Thick Outline"},
    sorting = {1,2,3,4,5,6},
    get = function()
      return addon.db.profile.Font_player[fontTypeOutlineMode]
    end,
    set = function(_, value)
      for _, module in pairs(fontModules) do
        addon.db.profile[module][fontTypeOutlineMode] = value
        addon:ReloadModule(module)
      end
    end,
    width = dropdDownWidth,
  }
end

--create units individual font settings
local function createNewline(order)
  return
  {
    order = order,
    type = "description",
    name = "",
  }
end

local function createFontSizeOption(name, order)
  return
  {
    name = name,
    order = order,
    type = "range",
    get = "GetStatus",
    set = "SetStatus",
    min = 1,
    max = 40,
    step = 1,
  }
end

-- Adds the color mode selection of a text (db key colorMode<textName>) and its color picker (customColor<textName>).
-- customModes: color modes that use the custom color, the color picker is hidden for all others.
local function addColorOptions(args, module, textName, name, order, colorModes, customModes)
  local colorModeKey = "colorMode" .. textName
  args[colorModeKey] =
  {
    name = name,
    order = order,
    type = "select",
    values = colorModes,
    get = "GetStatus",
    set = "SetStatus",
  }
  args["customColor" .. textName] =
  {
    hidden = function()
      return not customModes[addon.db.profile[module][colorModeKey]]
    end,
    name = L["colorPicker_name"],
    order = order + 0.1,
    type = "color",
    get = "GetColor",
    set = "SetColor",
  }
end

local basicColorModes = {L["optionClass"], L["optionCustom"]}
local basicCustomModes = {[2] = true}
local extendedColorModes = {L["optionClassReaction"], L["optionReaction"], L["optionClassCustom"], L["optionCustom"]}
local extendedCustomModes = {[3] = true, [4] = true}
local powerColorModes = {L["optionCustom"], L["optionPower"]}
local powerCustomModes = {[1] = true}

for k, module in pairs(fontModules) do
  local isExtended = module:match("target") or module:match("focus")
  local colorModes = isExtended and extendedColorModes or basicColorModes
  local customModes = isExtended and extendedCustomModes or basicCustomModes
  local args =
  {
    nameFontSize = createFontSizeOption(L["nameFontSize"], 1),
    healthFontSize = createFontSizeOption(L["healthFontSize"], 2),
    powerFontSize = createFontSizeOption(L["powerFontSize"], 3),
    newline1 = createNewline(3.2),
    newline2 = createNewline(5),
    newline3 = createNewline(7),
    newline4 = createNewline(9),
  }
  addColorOptions(args, module, "Name", "color name", 4, colorModes, customModes)
  addColorOptions(args, module, "Health", "color health", 6, colorModes, customModes)
  addColorOptions(args, module, "Power", "color power", 8, powerColorModes, powerCustomModes)
  if module == "Font_player" then
    args.alternatePowerFontSize = createFontSizeOption(L["alternatePowerFontSize"], 3.1)
    addColorOptions(args, module, "AlternatePower", L["alterNatePowerFontColor"], 10, powerColorModes, powerCustomModes)
  end
  options.args[module] =
  {
    order = k,
    name = L[string.gsub(module, "Font_", "")],
    type = "group",
    args = args,
  }
end

function addon:GetFontsTabOptions()
  return options
end
