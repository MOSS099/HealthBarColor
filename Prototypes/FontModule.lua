--[[
  FontModule: the parts that the font modules of all units have in common, mixed into the modules in
  Modules\_shared_\Font_Units_Basic.lua and Font_Units_Extended.lua.

  ApplyFont sets the font of one of the unit's texts and remembers Blizzard's font and color of it, so it has to be
  called before the text is colored. RestoreDefaults resets all texts that were changed this way.
]]
local _, addonTable = ...
local addon = addonTable.addon
local Media = LibStub("LibSharedMedia-3.0")

-- text: the defaults are read from this text. The left, middle and right text of a bar share the same font.
-- setFont / setColor: HBC_Unit methods.
-- font / size / outlineMode: keys of the module's db table.
local textTypes =
{
  name =
  {
    text = "nameText",
    setFont = "SetNameFont",
    setColor = "SetNameToCustomColor",
    font = "nameFont",
    size = "nameFontSize",
    outlineMode = "nameFontOutlineMode",
  },
  health =
  {
    text = "healthTextLeft",
    setFont = "SetHealthTextFont",
    setColor = "SetHealthTextToCustomColor",
    font = "healthFont",
    size = "healthFontSize",
    outlineMode = "healthFontOutlineMode",
  },
  power =
  {
    text = "powerBarTextLeft",
    setFont = "SetPowerTextFont",
    setColor = "SetPowerTextToCustomColor",
    font = "powerFont",
    size = "powerFontSize",
    outlineMode = "powerFontOutlineMode",
  },
  alternatePower =
  {
    text = "alternatePowerBarTextLeft",
    setFont = "SetAlternatePowerTextFont",
    setColor = "SetAlternatePowerTextToCustomColor",
    font = "powerFont", -- TODO implement a dropdown in gui to make this independent
    size = "alternatePowerFontSize",
    outlineMode = "powerFontOutlineMode",
  },
}

local fontModule = {}
addonTable.fontModule = fontModule

-- Returns the result of the setFont method.
function fontModule:ApplyFont(hbc_unit, dbObj, textTypeName)
  local textType = textTypes[textTypeName]
  local text = hbc_unit[textType.text]
  local font, size, outlineMode = text:GetFont()
  local r, g, b, a = text:GetVertexColor()
  self.defaultFonts = self.defaultFonts or {}
  self.defaultFonts[textTypeName] =
  {
    font = font,
    size = size,
    outlineMode = outlineMode,
    color = { r = r, g = g, b = b, a = a },
  }
  return hbc_unit[textType.setFont](
    hbc_unit,
    Media:Fetch("font", dbObj[textType.font]),
    dbObj[textType.size],
    addon:ConvertDbNumberToOutlinemode(dbObj[textType.outlineMode])
  )
end

--[[
  power colorModes:
  1 = custom
  2 = power
]]
function fontModule:ApplyPowerTextColor(hbc_unit, dbObj)
  if dbObj.colorModePower == 1 then
    hbc_unit:SetPowerTextToCustomColor(dbObj.customColorPower)
    return
  end
  hbc_unit.updatePowerCallbacks["update_power_font_color"] = function()
    hbc_unit:SetPowerTextToPowerColor()
  end
  hbc_unit:SetPowerTextToPowerColor()
end

function fontModule:RestoreDefaults(hbc_unit)
  hbc_unit.updatePowerCallbacks["update_power_font_color"] = nil
  for textTypeName, default in pairs(self.defaultFonts or {}) do
    local textType = textTypes[textTypeName]
    hbc_unit[textType.setFont](hbc_unit, default.font, default.size, default.outlineMode)
    hbc_unit[textType.setColor](hbc_unit, default.color)
  end
  self.defaultFonts = nil
end
