--[[
  HealthBarModule: colors the health bars of all units that share the module's settings, used by the modules in
  Modules\_shared_\HealthBarColor_Units_Basic.lua and HealthBarColor_Units_Extended.lua.
]]
local _, addonTable = ...
local addon = addonTable.addon

local healthBarModule = {}

-- getColorUpdate(hbc_unit, settings): for the unit's own settings, returns the same as
-- hbc_unit:GetExtendedHealthBarColorUpdate, which is always used for the global settings and if it is nil.
function addonTable.newHealthBarModule(settingsName, getColorUpdate)
  local module = addon:NewModule("HealthBarColor_" .. settingsName)
  Mixin(module, healthBarModule)
  module.settingsName = settingsName
  module.getColorUpdate = getColorUpdate
end

function healthBarModule:OnEnable()
  local settings, isGlobal = addon:GetHealthBarSettings(self.settingsName)
  local dbObj = CopyTable(settings)
  for _, hbc_unit in ipairs(addon:GetUnitsBySettingsName(self.settingsName)) do
    local update, needsHealthUpdates
    if isGlobal or not self.getColorUpdate then
      update, needsHealthUpdates = hbc_unit:GetExtendedHealthBarColorUpdate(dbObj)
    else
      update, needsHealthUpdates = self.getColorUpdate(hbc_unit, dbObj)
    end
    hbc_unit.updateFullCallbacks["update_health_bar_color"] = update
    hbc_unit:SetHealthCallback("update_health_bar_color", needsHealthUpdates and update or nil)
    -- The Textures module calls it again when it is enabled later.
    update()
  end
end

function healthBarModule:OnDisable()
  for _, hbc_unit in ipairs(addon:GetUnitsBySettingsName(self.settingsName)) do
    hbc_unit.updateFullCallbacks["update_health_bar_color"] = function () end
    hbc_unit:SetHealthCallback("update_health_bar_color", nil)
    hbc_unit:RestoreHealthBarToDefault()
  end
end
