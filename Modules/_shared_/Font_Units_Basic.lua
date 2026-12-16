--[[
  Fonts:
    name/health colorModes basic:
    1 = class
    2 = custom
    alternate power
    1 = custom
    2 = power
]]
local _, addonTable = ...
local addon = addonTable.addon
local Media = LibStub("LibSharedMedia-3.0")

local units = {"player", "pet", "boss1", "boss2", "boss3", "boss4", "boss5", "party1", "party2", "party3", "party4"}

for _, unit in pairs(units) do
  local module = addon:NewModule("Font_" .. unit)
  Mixin(module, addonTable.hooks, addonTable.fontModule)

  function module:OnEnable()
    local dbObj = CopyTable(addon.db.profile["Font_" .. unit])
    local hbc_unit = addon:GetUnit(unit)
    local classColor = addonTable.classColors[addonTable.playerClass].classColor
    --Name
    local success = self:ApplyFont(hbc_unit, dbObj, "name")
    if unit == "player" then
      --[[
        --TODO check from time to time if still needed.
        Hacky method to fix a problem where the _G.PlayerName would simply ignore SetFont on first game start (before reloading or logging in on another character), even on repeat calls.
      ]]
      local i = 0
      while ( not success ) and ( i < 10 ) do
        i = i + 1
        success = hbc_unit:SetNameFont(Media:Fetch("font", ""), dbObj.nameFontSize, addon:ConvertDbNumberToOutlinemode(dbObj.nameFontOutlineMode))
      end
    end
    hbc_unit:SetNameToCustomColor(dbObj.colorModeName == 1 and classColor or dbObj.customColorName)
    --Health
    self:ApplyFont(hbc_unit, dbObj, "health")
    hbc_unit:SetHealthTextToCustomColor(dbObj.colorModeHealth == 1 and classColor or dbObj.customColorHealth)
    --Power
    self:ApplyFont(hbc_unit, dbObj, "power")
    self:ApplyPowerTextColor(hbc_unit, dbObj)
    --Alternate Power
    if unit == "player" then
      self:ApplyFont(hbc_unit, dbObj, "alternatePower")
      self:ApplyAlternatePowerTextColor(hbc_unit, dbObj)
    end
  end

  function module:ApplyAlternatePowerTextColor(hbc_unit, dbObj)
    if dbObj.colorModeAlternatePower == 1 then
      hbc_unit:SetAlternatePowerTextToCustomColor(dbObj.customColorAlternatePower)
      return
    end
    local currentColor
    local function update_alternate_power_font_color()
      local color = hbc_unit:GetAlternatePowerColor()
      -- MonkStaggerBar calls UpdateArt on every frame.
      if color ~= currentColor then
        currentColor = color
        hbc_unit:SetAlternatePowerTextToCustomColor(color)
      end
    end
    self:HookFunc(hbc_unit.alternatePowerBar, "UpdateArt", update_alternate_power_font_color)
    update_alternate_power_font_color()
  end

  function module:OnDisable()
    self:DisableHooks()
    self:RestoreDefaults(addon:GetUnit(unit))
  end
end
