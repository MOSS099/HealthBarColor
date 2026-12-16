--[[
  Fonts:
    name/health colorModes extended:
    1 = class/reaction
    2 = reaction
    3 = class/custom
    4 = custom
]]
local _, addonTable = ...
local addon = addonTable.addon

local units = {"target", "targettarget", "focus", "focustarget"}

-- HBC_Unit methods
local nameColorSetters =
{
  class = "SetNameToClassColor",
  reaction = "SetNameToReactionColor",
  custom = "SetNameToCustomColor",
}
local healthColorSetters =
{
  class = "SetHealthTextToClassColor",
  reaction = "SetHealthTextToReactionColor",
  custom = "SetHealthTextToCustomColor",
}

local function get_color_type(hbc_unit, colorMode)
  if colorMode == 2 then
    return "reaction"
  elseif colorMode == 4 then
    return "custom"
  elseif hbc_unit.isPlayer then
    return "class"
  end
  return colorMode == 1 and "reaction" or "custom"
end

local function apply_color(hbc_unit, setters, colorMode, customColor)
  local setter = setters[get_color_type(hbc_unit, colorMode)]
  hbc_unit[setter](hbc_unit, customColor) -- only the custom setter uses the color
end

for _, unit in pairs(units) do
  local module = addon:NewModule("Font_" .. unit)
  Mixin(module, addonTable.fontModule)

  function module:OnEnable()
    local dbObj = CopyTable(addon.db.profile["Font_" .. unit])
    local hbc_unit = addon:GetUnit(unit)
    --Name
    self:ApplyFont(hbc_unit, dbObj, "name")
    hbc_unit.updateFullCallbacks["update_name_font_color"] = function()
      apply_color(hbc_unit, nameColorSetters, dbObj.colorModeName, dbObj.customColorName)
    end
    hbc_unit.updateFullCallbacks["update_name_font_color"]()
    if unit == "target" or unit == "focus" then
      --Health
      self:ApplyFont(hbc_unit, dbObj, "health")
      hbc_unit.updateFullCallbacks["update_health_font_color"] = function()
        apply_color(hbc_unit, healthColorSetters, dbObj.colorModeHealth, dbObj.customColorHealth)
      end
      hbc_unit.updateFullCallbacks["update_health_font_color"]()
      --Power
      self:ApplyFont(hbc_unit, dbObj, "power")
      self:ApplyPowerTextColor(hbc_unit, dbObj)
    end
  end

  function module:OnDisable()
    local hbc_unit = addon:GetUnit(unit)
    hbc_unit.updateFullCallbacks["update_name_font_color"] = nil
    hbc_unit.updateFullCallbacks["update_health_font_color"] = nil
    self:RestoreDefaults(hbc_unit)
  end
end
