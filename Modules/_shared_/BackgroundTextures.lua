local _, addonTable = ...
local addon = addonTable.addon

local module = addon:NewModule("BackgroundTextures")
local Media = LibStub("LibSharedMedia-3.0")

function module:OnEnable()
  local dbObj = CopyTable(addon.db.profile.BackgroundTextures)
  local pathToTexture = Media:Fetch("statusbar", dbObj.texture)
  local color = dbObj.color
  local hbc_units = addon:GetAllUnits()
  for _, hbc_unit in pairs(hbc_units) do
    local healthBar = hbc_unit.healthBar
    if not hbc_unit.backgroundFrame then
      hbc_unit.backgroundFrame = CreateFrame("Frame", nil, healthBar)
    end
    -- healthBar is swapped while a ReplacementHealthBar (retail) is active, the background moves to the current one.
    local backgroundFrame = hbc_unit.backgroundFrame
    backgroundFrame:SetParent(healthBar)
    --Setting the frame strata like this is important so that the background texture is not placed behind the semi-transparent background of the unit frame.
    backgroundFrame:SetFrameStrata(healthBar:GetFrameStrata())
    backgroundFrame:SetFrameLevel(healthBar:GetFrameLevel()-1)
    backgroundFrame:ClearAllPoints()
    backgroundFrame:SetAllPoints(healthBar)
    if not hbc_unit.backgroundTexture then
      hbc_unit.backgroundTexture = backgroundFrame:CreateTexture()
      hbc_unit.backgroundTexture:SetAllPoints(backgroundFrame)
    end
    local mask = hbc_unit.healthBarMask
    if hbc_unit.backgroundTextureMask ~= mask then
      if hbc_unit.backgroundTextureMask then
        hbc_unit.backgroundTexture:RemoveMaskTexture(hbc_unit.backgroundTextureMask)
      end
      if mask then
        hbc_unit.backgroundTexture:AddMaskTexture(mask)
      end
      hbc_unit.backgroundTextureMask = mask
    end
    hbc_unit.backgroundTexture:SetTexture(pathToTexture)
    hbc_unit.backgroundTexture:SetVertexColor(color.r, color.g, color.b, color.a)
    hbc_unit.backgroundFrame:Show()
  end
  --TODO hook into player frame to art/vehicle to update the size of the background texture
end

function module:OnDisable()
  local hbc_units = addon:GetAllUnits()
  for _, hbc_unit in pairs(hbc_units) do
    if hbc_unit.backgroundFrame then
      hbc_unit.backgroundFrame:Hide()
    end
  end
end
