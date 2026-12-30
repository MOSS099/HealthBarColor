local addonName, addonTable = ...
addonTable.addon = LibStub("AceAddon-3.0"):NewAddon(addonName, "AceConsole-3.0", "AceSerializer-3.0", "AceEvent-3.0")
local addon = addonTable.addon
addon:SetDefaultModuleState(false)
addon:SetDefaultModuleLibraries("AceEvent-3.0")

-- Public access for other addons, first of all the options addon (see OptionsUI.lua).
_G[addonName] = addon

function addon:OnInitialize()
  --The order is important: UpdateAddonColors needs the db values, CreateAllUnits calls Update on the hbc_unit which expects the colours to be initialised.
  self:LoadDataBase()
  self:UpdateAddonColors()
  self:CreateAllUnits()
  -- Last, because it can switch the profile right away, which reloads the config.
  LibStub("LibDualSpec-1.0"):EnhanceDatabase(self.db, addonName)
  self:RegisterChatCommand("hbc", "ToggleOptions")
end

function addon:OnEnable()
  for name, module in self:IterateModules() do
    if self.db.profile[name].enabled then
      module:Enable()
    end
  end
end

function addon:OnDisable()
  for name, module in self:IterateModules() do
    module:Disable()
  end
end

function addon:ReloadConfig()
  self:UpdateAddonColors()
  self:Disable()
  self:Enable()
  local hbc_units = self:GetAllUnits()
  for _, hbc_unit in pairs(hbc_units) do
    hbc_unit:FullUpdate()
  end
  self:SendMessage("HealthBarColor_ConfigReloaded")
end

function addon:IsModuleEnabled(name)
  return self.db.profile[name].enabled
end

function addon:SetModuleEnabled(name, enabled)
  self.db.profile[name].enabled = enabled
  if enabled then
    self:EnableModule(name)
  else
    self:DisableModule(name)
  end
end

function addon:ReloadModule(name)
  self:DisableModule(name)
  self:EnableModule(name)
end

-- Applies changed global health bar settings to all units that do not override them.
function addon:ReloadGlobalHealthBars()
  for name in self:IterateModules() do
    if name:match("^HealthBarColor_") and not self.db.profile[name].overrideGlobal then
      self:ReloadModule(name)
    end
  end
end

-- Applies changed global font settings to all units that do not override them.
function addon:ReloadGlobalFonts()
  for _, name in ipairs(addonTable.fontModules) do
    local settings = self.db.profile[name]
    if settings.enabled and not settings.overrideGlobal then
      self:ReloadModule(name)
    end
  end
end

function HealthBarColor_OnAddonCompartmentClick()
  addon:ToggleOptions()
end

-- WoW Forever: TargetFrameMixin:OnLoad (Blizzard_UnitFrame\Camelot\TargetFrame.lua) anchors the InCombat flash to
-- TargetFrame instead of the frame itself, so the focus frame's glow is shown on the target frame. The boss frames
-- anchor theirs again after it, the focus frame does not. Nothing anchors it later, a texture can be moved in combat.
if addonTable.isCamelot then
  local focusContainer = FocusFrame.TargetFrameContainer
  focusContainer.Flash:ClearAllPoints()
  focusContainer.Flash:SetPoint("CENTER", focusContainer, "CENTER", -1, 1)
end
