local _, addonTable = ...
local addon = addonTable.addon

local module = addon:NewModule("Overabsorb")
local applicableUnits =
{
  "player",
  "target",
}
local healPredictionCalculator = CreateUnitHealPredictionCalculator()
healPredictionCalculator:SetDamageAbsorbClampMode(Enum.UnitDamageAbsorbClampMode.MaximumHealth)
local overAbsorbBarTexture = "Interface\\RaidFrame\\Shield-Overlay"
local overAbsorbBarColor =
{
  r = 1,
  g = 1,
  b = 1,
  a = 1,
}

function module:OnEnable()
  for _, unit in pairs(applicableUnits) do
    local hbc_unit = addon:GetUnit(unit)
    self:SetupOverabsorbBar(hbc_unit)
    hbc_unit.eventFrame:RegisterUnitEvent("UNIT_HEALTH", unit)
    hbc_unit.eventFrame:RegisterUnitEvent("UNIT_ABSORB_AMOUNT_CHANGED", unit)

    local function callback()

      -- Arithmetic on secret values is forbidden, so the overabsorb (absorb - missingHealth)
      -- cannot be computed. Instead the range [missingHealth, maxHealth] yields the fill
      -- fraction (absorb - missing) / currentHealth, and the bar itself is only as wide as
      -- the health fill (see SetupOverabsorbBar), i.e. barWidth * currentHealth / maxHealth.
      -- Fill width = barWidth * (absorb - missing) / maxHealth, which is exact.
      hbc_unit.overabsorbBar:SetMinMaxValues(hbc_unit.missingHealth, hbc_unit.maxHealth)
      UnitGetDetailedHealPrediction(hbc_unit.UnitId, nil, healPredictionCalculator)
      local amount, _ = healPredictionCalculator:GetDamageAbsorbs()
      hbc_unit.overabsorbBar:SetValue(amount)
    end
    hbc_unit.updateHealthCallbacks["Overabsorb"] = callback
    hbc_unit.updateFullCallbacks["Overabsorb"] = callback
    callback()
  end
end

-- At the end of the overabsorb fill.
local function anchorGlow(glow, texture)
  glow:ClearAllPoints()
  glow:SetPoint("TOPLEFT", texture, "TOPRIGHT", -3, 0)
  glow:SetPoint("BOTTOMLEFT", texture, "BOTTOMRIGHT", -3, 0)
end

function module:SetupOverabsorbBar(hbc_unit)
  if not hbc_unit.overabsorbBar then
    hbc_unit.overabsorbBar = CreateFrame("StatusBar", nil, hbc_unit.healthBar)
  end

  local bar = hbc_unit.overabsorbBar
  -- healthBar is swapped while a ReplacementHealthBar is active, the bar moves to the current one.
  bar:SetParent(hbc_unit.healthBar)
  bar:SetFrameLevel(hbc_unit.healthBar:GetFrameLevel() + 1)
  -- Span only the health fill, so the bar's width scales with currentHealth / maxHealth.
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", hbc_unit.healthBar, "TOPLEFT")
  bar:SetPoint("BOTTOMRIGHT", hbc_unit.healthBar:GetStatusBarTexture(), "BOTTOMRIGHT")
  bar:SetStatusBarTexture(overAbsorbBarTexture)
  bar:Show()

  local texture = bar:GetStatusBarTexture()
  texture:SetTexture(overAbsorbBarTexture, "REPEAT", "REPEAT")
  texture:SetHorizTile(true)
  texture:SetVertTile(true)
  bar:SetStatusBarColor(overAbsorbBarColor.r, overAbsorbBarColor.g, overAbsorbBarColor.b, overAbsorbBarColor.a)

  local replacement = hbc_unit.replacementHealthBar
  if replacement and replacement:IsActive() then
    -- The replacement has its own glow, Blizzard's stays on Blizzard's hidden bar.
    -- The health texts are in the replacement's text layer.
    anchorGlow(replacement.overAbsorbGlow, texture)
    return
  end

  anchorGlow(hbc_unit.overAbsorbGlow, texture)

  if not hbc_unit.textOverlay then
    hbc_unit.textOverlay = CreateFrame("Frame", nil, hbc_unit.healthBar)
  end
  local overlay = hbc_unit.textOverlay
  overlay:SetParent(hbc_unit.healthBar)
  overlay:SetAllPoints(hbc_unit.healthBar)
  overlay:SetFrameLevel(bar:GetFrameLevel() + 1)
  for _, fontString in ipairs({hbc_unit.healthTextLeft, hbc_unit.healthTextMiddle, hbc_unit.healthTextRight}) do
    if fontString then
      fontString:SetParent(hbc_unit.textOverlay)
    end
  end
end

function module:OnDisable()
  for _, unit in pairs(applicableUnits) do
    local hbc_unit = addon:GetUnit(unit)

    if hbc_unit.overabsorbBar then
      hbc_unit.overabsorbBar:Hide()
    end

    local glow = hbc_unit.overAbsorbGlow
    local blizzardBar = hbc_unit:GetBlizzardHealthBar()
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", blizzardBar, "TOPRIGHT", -7, 0)
    glow:SetPoint("BOTTOMLEFT", blizzardBar, "BOTTOMRIGHT", -7, 0)

    if hbc_unit.replacementHealthBar then
      hbc_unit.replacementHealthBar:ResetOverAbsorbGlow()
    end
  end
end
