--[[
  ReplacementHealthBar (retail and WoW Forever)

  Shows an own StatusBar in place of a Blizzard unit frame health bar.

  Why: Blizzard's unit frame health bars inherit SecureFrameTemplate (via SecureFrameParentPropagationTemplate),
  so their size and anchors are locked for addons in combat. Blizzard itself changes them in combat, e.g. in
  PlayerFrame_ToVehicleArt / PlayerFrame_ToPlayerArt, so a resized Blizzard bar cannot be kept in shape.
  The replacement bar is insecure and never touched by Blizzard. Its layout is ours alone, and switching between
  it and the Blizzard bar only uses operations that are allowed in combat: SetAlpha on Blizzard frames,
  Show/Hide/SetPoint on own frames.

  How:
  - Blizzard's bar keeps running as is (unit, events, values, texts, clicks), it only gets alpha 0.
    Its min/max and value are mirrored into the replacement bar, secret values included.
  - While active, the replacement bar is the unit's hbc_unit.healthBar / healthBarTexture / healthBarMask, so all
    modules style the visible bar. Modules that already styled the previous bar are reloaded.
  - The health texts are moved into an own text layer above the replacement bar. The text layer covers the full
    area of the bar that is shown, so the texts keep Blizzard's offsets in both modes. Their anchors come from the layout and are
    not read back: GetPoint may return nothing or secret values.
  - Heal prediction, absorbs and heal absorbs are drawn on the replacement bar (see "Heal prediction" below).
    Blizzard's own segments and glows belong to its bar and are hidden with it.
  - The layout describes the full bar area, like Blizzard's health bar container. A temporary max health loss
    narrows the bar inside it, the lost part is shown on its right (see "Temporary max health loss" below).

  Usage, out of combat (see Modules\_retail_\BiggerHealthBar.lua):
    local replacement = addon:GetReplacementHealthBar(hbc_unit)
    replacement:AddBlizzardRegions(...) -- optional: Blizzard regions hidden together with the health bar
    replacement:SetLayout(layout)
    replacement:Activate()              -- ends with the replacement bar shown
  Also in combat:
    replacement:ShowReplacement()       -- e.g. when the frame switches to art that fits the replacement layout
    replacement:ShowBlizzard()          -- e.g. when the frame switches to art with its own bar layout (vehicle)
    replacement:SetLayout(layout)
  Out of combat:
    replacement:Deactivate()

  Layout:
    {
      anchor = { point, relativeTo, relativePoint, x, y },
      size = { width, height },
      mask = { texture = path, topLeft = { x, y }, bottomRight = { x, y } }, -- offsets from the bar's corners
      -- or mask = { texture = path, topLeft = { x, y }, size = { width, height } },
      fillAtlas = atlas, -- or fillTexture = path: used until a module sets its own texture
      -- Optional: fill of the heal prediction and absorb segments, tinted with Blizzard's colors. Default: plain.
      predictionFillAtlas = atlas, -- or predictionFillTexture = path
      -- Optional: shows a temporary max health loss. Without it the bar always keeps the full width.
      tempMaxHealthLoss = {
        fillAtlas = atlas,
        -- Optional. barHeight: height of the bar the atlases are made for, they are scaled to the layout's height.
        divider = { atlas = atlas, maskAtlas = atlas, shadowAtlas = atlas, barHeight = height },
      },
      -- Optional, defaults to the PlayerFrame's: Blizzard's anchors of the health texts relative to the health bar
      -- container (see the frame's XML). Used in the text layer and when the texts are given back.
      textAnchors = { healthTextLeft = { "LEFT", 2, 0 }, healthTextMiddle = { "CENTER", 0, 0 }, healthTextRight = { "RIGHT", -2, 0 } },
    }

  Adding another unit frame: create a module that builds the layout for that frame (and its frame art if needed),
  calls the methods above and switches between ShowReplacement / ShowBlizzard on the frame's art changes.
]]
local _, addonTable = ...
local addon = addonTable.addon

local ReplacementHealthBarMixin = {}

local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8X8"
-- Interface option of Blizzard's unit frames (TempMaxHealthLossMixin:OnMaxHealthModifiersChanged).
local TEMP_MAX_HEALTH_LOSS_CVAR = "showTempMaxHealthLoss"

-- Modules that style hbc_unit.healthBar. They are reloaded after the bar was swapped, so they move to the new one.
-- "%s" is replaced with the unit id.
local stylingModules =
{
  "HealthBarColor_%s",
  "Textures",
  "BackgroundTextures",
  "Overabsorb",
  "DebuffHighlight",
}

-- PlayerFrame.xml, relative to the HealthBarsContainer.
local defaultTextAnchors =
{
  healthTextLeft = { "LEFT", 2, 0 },
  healthTextMiddle = { "CENTER", 0, 0 },
  healthTextRight = { "RIGHT", -2, 0 },
}

-- Unit events and the method that handles them.
local unitEvents =
{
  UNIT_HEAL_PREDICTION = "UpdatePrediction",
  UNIT_ABSORB_AMOUNT_CHANGED = "UpdatePrediction",
  UNIT_HEAL_ABSORB_AMOUNT_CHANGED = "UpdatePrediction",
  -- The payload is secret, UpdateTempMaxHealthLoss reads the value itself.
  UNIT_MAX_HEALTH_MODIFIERS_CHANGED = "UpdateTempMaxHealthLoss",
}

-- Events after which the unit token stands for another unit (handled by UpdateAll). Blizzard's bar can keep its
-- values then, so the mirror hooks do not fire. Add the events of further units here (e.g. boss units).
local unitChangedEvents =
{
  target = "PLAYER_TARGET_CHANGED",
  focus = "PLAYER_FOCUS_CHANGED",
}

local replacements = {}

-- Creates the replacement on first use. Out of combat only: its frames are parented to a protected Blizzard frame.
function addon:GetReplacementHealthBar(hbc_unit)
  local replacement = replacements[hbc_unit]
  if not replacement then
    replacement = Mixin({}, addonTable.hooks, ReplacementHealthBarMixin)
    replacement:Init(hbc_unit)
    replacements[hbc_unit] = replacement
  end
  return replacement
end

function ReplacementHealthBarMixin:Init(hbc_unit)
  self.hbc_unit = hbc_unit
  self.active = false
  self.showingReplacement = false
  self.blizzardBar = hbc_unit.healthBar
  self.blizzardBarTexture = hbc_unit.healthBarTexture
  self.blizzardBarMask = hbc_unit.healthBarMask
  self.blizzardContainer = self.blizzardBar:GetParent()
  -- Hidden while the replacement bar is shown. The animated health loss bar is a sibling of the health bar
  -- that covers it (AnimatedHealthLossMixin:SetUnitHealthBar).
  self.blizzardRegions = { self.blizzardBar }
  if self.blizzardBar.AnimatedLossBar then
    table.insert(self.blizzardRegions, self.blizzardBar.AnimatedLossBar)
  end

  -- The full bar area (the layout's anchor and size). Shown while the replacement is shown.
  local area = CreateFrame("Frame", nil, self.blizzardContainer)
  area:Hide()

  local bar = CreateFrame("StatusBar", nil, area)
  bar:SetStatusBarTexture(WHITE_TEXTURE)
  local barTexture = bar:GetStatusBarTexture()
  -- Same as Blizzard's health bars (PlayerFrame_OnLoadBase).
  barTexture:SetTexelSnappingBias(0)
  barTexture:SetSnapToPixelGrid(false)
  local mask = bar:CreateMaskTexture()
  barTexture:AddMaskTexture(mask)

  -- Above the bar and the frames modules attach to it (Overabsorb).
  local textLayer = CreateFrame("Frame", nil, self.blizzardContainer)
  textLayer:SetFrameLevel(bar:GetFrameLevel() + 5)
  textLayer:SetAllPoints(self.blizzardContainer)
  textLayer:Hide()

  self.area = area
  self.bar = bar
  self.barTexture = barTexture
  self.mask = mask
  self.textLayer = textLayer
  self:CreatePrediction()
  self:CreateTempMaxHealthLoss()

  local eventFrame = CreateFrame("Frame")
  eventFrame:SetScript("OnEvent", function(_, event, ...)
    self:OnEvent(event, ...)
  end)
  self.eventFrame = eventFrame
  hbc_unit.replacementHealthBar = self
end

function ReplacementHealthBarMixin:RegisterEvents()
  local unit = self.hbc_unit.UnitId
  for event in pairs(unitEvents) do
    self.eventFrame:RegisterUnitEvent(event, unit)
  end
  if unitChangedEvents[unit] then
    self.eventFrame:RegisterEvent(unitChangedEvents[unit])
  end
  self.eventFrame:RegisterEvent("CVAR_UPDATE")
end

function ReplacementHealthBarMixin:OnEvent(event, ...)
  if unitEvents[event] then
    self[unitEvents[event]](self)
  elseif event == "CVAR_UPDATE" then
    local cvar = ...
    if cvar == TEMP_MAX_HEALTH_LOSS_CVAR then
      self:UpdateTempMaxHealthLoss()
    end
  else
    self:UpdateAll()
  end
end

function ReplacementHealthBarMixin:UpdateAll()
  self:UpdateTempMaxHealthLoss()
  self:UpdatePrediction()
end

function ReplacementHealthBarMixin:IsActive()
  return self.active
end

function ReplacementHealthBarMixin:AddBlizzardRegions(...)
  for i = 1, select("#", ...) do
    local region = select(i, ...)
    if region and not tContains(self.blizzardRegions, region) then
      table.insert(self.blizzardRegions, region)
      if self.showingReplacement then
        region:SetAlpha(0)
      end
    end
  end
end

function ReplacementHealthBarMixin:SetLayout(layout)
  self.layout = layout
  local area = self.area
  area:ClearAllPoints()
  area:SetPoint(unpack(layout.anchor, 1, 5))
  area:SetSize(unpack(layout.size))

  -- The width follows the temporary max health loss (SetBarWidth).
  local bar = self.bar
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", area, "TOPLEFT")
  bar:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT")

  -- On the area, so a narrowed bar keeps the shape of the full one, like Blizzard's mask on the container.
  local mask, maskLayout = self.mask, layout.mask
  mask:ClearAllPoints()
  -- Same wrap mode as Blizzard's health bar masks.
  mask:SetTexture(maskLayout.texture, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetPoint("TOPLEFT", area, "TOPLEFT", unpack(maskLayout.topLeft))
  if maskLayout.size then
    mask:SetSize(unpack(maskLayout.size))
  else
    mask:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", unpack(maskLayout.bottomRight))
  end

  self:SetPredictionLayout(layout)
  self:SetTempMaxHealthLossLayout(layout)
  self:UpdateTempMaxHealthLoss()
end

function ReplacementHealthBarMixin:ApplyDefaultFill()
  if self.layout.fillAtlas then
    self.barTexture:SetAtlas(self.layout.fillAtlas)
  elseif self.layout.fillTexture then
    self.bar:SetStatusBarTexture(self.layout.fillTexture)
  end
end

-- The values can be secret, they are only passed on.
function ReplacementHealthBarMixin:SyncValues()
  local blizzardBar = self.blizzardBar
  self.bar:SetMinMaxValues(blizzardBar:GetMinMaxValues())
  self.bar:SetValue(blizzardBar:GetValue())
  self:UpdatePrediction()
end

-- Parents the health texts to the text layer (Activate) or gives them back to Blizzard's container (Deactivate).
-- The text layer covers the container while the Blizzard bar is shown, so the same anchors fit both.
-- Modules that move the texts themselves (Overabsorb) are reloaded afterwards.
function ReplacementHealthBarMixin:AnchorHealthTexts(parent)
  local textAnchors = self.layout.textAnchors or defaultTextAnchors
  for key, anchor in pairs(textAnchors) do
    local text = self.hbc_unit[key]
    if text then
      local point, x, y = unpack(anchor)
      text:SetParent(parent)
      text:ClearAllPoints()
      text:SetPoint(point, parent, point, x, y)
    end
  end
end

function ReplacementHealthBarMixin:RefreshStylingModules()
  for _, name in ipairs(stylingModules) do
    local moduleName = name:format(self.hbc_unit.UnitId)
    local module = addon:GetModule(moduleName, true)
    if module and module:IsEnabled() then
      addon:ReloadModule(moduleName)
    end
  end
end

function ReplacementHealthBarMixin:Activate()
  if self.active then
    return
  end
  self.active = true
  local hbc_unit = self.hbc_unit
  hbc_unit.healthBar = self.bar
  hbc_unit.healthBarTexture = self.barTexture
  hbc_unit.healthBarMask = self.mask
  -- The replacement bar is not desaturated yet.
  hbc_unit.healthBarPreparedForColoring = false
  self:ApplyDefaultFill()
  self:AnchorHealthTexts(self.textLayer)
  self.textLayer:Show()
  local function syncValues()
    self:SyncValues()
  end
  self:HookScript(self.blizzardBar, "OnValueChanged", syncValues)
  self:HookScript(self.blizzardBar, "OnMinMaxChanged", syncValues)
  -- Disabling the Textures module puts Blizzard's fill atlas on the bar, which may not fit the layout
  -- (on Forever its transparent margins leave gaps on a bigger bar).
  local texturesModule = addon:GetModule("Textures", true)
  if texturesModule then
    self:HookFunc(texturesModule, "OnDisable", function()
      self:ApplyDefaultFill()
    end)
  end
  self:RegisterEvents()
  self:ShowReplacement()
  self:RefreshStylingModules()
end

function ReplacementHealthBarMixin:Deactivate()
  if not self.active then
    return
  end
  self.active = false
  self:DisableHooks()
  self.eventFrame:UnregisterAllEvents()
  self:ShowBlizzard()
  self:AnchorHealthTexts(self.blizzardContainer)
  self.textLayer:Hide()
  local hbc_unit = self.hbc_unit
  hbc_unit.healthBar = self.blizzardBar
  hbc_unit.healthBarTexture = self.blizzardBarTexture
  hbc_unit.healthBarMask = self.blizzardBarMask
  -- Blizzard's bar still has the colors from before Activate. Enabled modules style it again below.
  hbc_unit:RestoreHealthBarToDefault()
  self:RefreshStylingModules()
end

-- Combat safe.
function ReplacementHealthBarMixin:ShowReplacement()
  if not self.active then
    return
  end
  self.showingReplacement = true
  self:UpdateTempMaxHealthLoss()
  self:SyncValues()
  self.area:Show()
  self.textLayer:ClearAllPoints()
  self.textLayer:SetAllPoints(self.area)
  for _, region in ipairs(self.blizzardRegions) do
    region:SetAlpha(0)
  end
end

-- Combat safe.
function ReplacementHealthBarMixin:ShowBlizzard()
  self.showingReplacement = false
  self.area:Hide()
  self.textLayer:ClearAllPoints()
  self.textLayer:SetAllPoints(self.blizzardContainer)
  for _, region in ipairs(self.blizzardRegions) do
    region:SetAlpha(1)
  end
end

--[[
  Heal prediction

  Blizzard places its segments with arithmetic on the health values (UnitFrameHealPredictionBars_Update), which
  tainted code cannot do with secret values. Here every segment is a StatusBar as wide as the replacement bar, with
  the bar's range, anchored to the end of the previous fill, so the fills follow each other:
    health | my incoming heals | other incoming heals | damage absorbs
  Heal absorbs fill backwards from the end of the health fill.
  The calculator nets heal absorbs and incoming heals against each other, so at most one of them is shown, and clamps
  all amounts so the chain stays inside the bar. The glows show when the absorbs did not fit.
]]

-- Blizzard_UnitFrame\Shared\UnitFrame.xml. The colors are created from C_UIColor.GetColors when the UI loads
-- (Blizzard_SharedXMLBase\Color.lua).
local ABSORB_OVERLAY_TEXTURE = "Interface\\RaidFrame\\Shield-Overlay"
local OVER_ABSORB_GLOW_TEXTURE = "Interface\\RaidFrame\\Shield-Overshield"
local OVER_HEAL_ABSORB_GLOW_TEXTURE = "Interface\\RaidFrame\\Absorb-Overabsorb"
local GLOW_WIDTH = 16

function ReplacementHealthBarMixin:CreatePrediction()
  local bar, barTexture, mask = self.bar, self.barTexture, self.mask

  local calculator = CreateUnitHealPredictionCalculator()
  calculator:SetHealAbsorbMode(Enum.UnitHealAbsorbMode.ReducedByIncomingHeals)
  calculator:SetHealAbsorbClampMode(Enum.UnitHealAbsorbClampMode.CurrentHealth)
  calculator:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MissingHealth)
  calculator:SetIncomingHealOverflowPercent(1)
  calculator:SetDamageAbsorbClampMode(Enum.UnitDamageAbsorbClampMode.MissingHealth)
  self.calculator = calculator

  -- Children of the bar: above its fill, shown and hidden with it, no mouse (clicks reach Blizzard's bar).
  local function createSegment(previousFill, color, reverseFill)
    local segment = CreateFrame("StatusBar", nil, bar)
    segment:SetStatusBarTexture(WHITE_TEXTURE)
    segment:SetReverseFill(reverseFill)
    segment:SetMinMaxValues(0, 1)
    segment:SetValue(0)
    local fill = segment:GetStatusBarTexture()
    fill:SetTexelSnappingBias(0)
    fill:SetSnapToPixelGrid(false)
    fill:AddMaskTexture(mask)
    if reverseFill then
      segment:SetPoint("TOPRIGHT", previousFill, "TOPRIGHT")
      segment:SetPoint("BOTTOMRIGHT", previousFill, "BOTTOMRIGHT")
    else
      segment:SetPoint("TOPLEFT", previousFill, "TOPRIGHT")
      segment:SetPoint("BOTTOMLEFT", previousFill, "BOTTOMRIGHT")
    end
    segment.color = color
    return segment
  end

  local segments = {}
  segments.healAbsorbs = createSegment(barTexture, HEALTHBAR_HEAL_ABSORB_COLOR, true)
  segments.myHeals = createSegment(barTexture, HEALTHBAR_MY_HEAL_PREDICTION_COLOR, false)
  segments.otherHeals = createSegment(segments.myHeals:GetStatusBarTexture(), HEALTHBAR_OTHER_HEAL_PREDICTION_COLOR, false)
  segments.damageAbsorbs = createSegment(segments.otherHeals:GetStatusBarTexture(), HEALTHBAR_TOTAL_ABSORB_COLOR, false)
  self.segments = segments

  -- Lines on top of the absorb fill (LinedStatusBarOverlaySegmentTemplate).
  local absorbFill = segments.damageAbsorbs:GetStatusBarTexture()
  local absorbOverlay = segments.damageAbsorbs:CreateTexture()
  absorbOverlay:SetTexture(ABSORB_OVERLAY_TEXTURE, "REPEAT", "REPEAT")
  absorbOverlay:SetHorizTile(true)
  absorbOverlay:SetVertTile(true)
  local layer, sublevel = absorbFill:GetDrawLayer()
  absorbOverlay:SetDrawLayer(layer, sublevel + 1)
  absorbOverlay:SetAllPoints(absorbFill)
  absorbOverlay:AddMaskTexture(mask)

  local glowFrame = CreateFrame("Frame", nil, bar)
  glowFrame:SetAllPoints(bar)
  glowFrame:SetFrameLevel(bar:GetFrameLevel() + 2)
  local function createGlow(texture)
    local glow = glowFrame:CreateTexture(nil, "ARTWORK")
    glow:SetTexture(texture)
    glow:SetBlendMode("ADD")
    glow:SetWidth(GLOW_WIDTH)
    glow:AddMaskTexture(mask)
    glow:SetAlpha(0)
    return glow
  end
  self.overAbsorbGlow = createGlow(OVER_ABSORB_GLOW_TEXTURE)
  self.overHealAbsorbGlow = createGlow(OVER_HEAL_ABSORB_GLOW_TEXTURE)
  -- Blizzard's anchors (UnitFrame_Initialize).
  self.overHealAbsorbGlow:SetPoint("TOPRIGHT", bar, "TOPLEFT", 7, 0)
  self.overHealAbsorbGlow:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", 7, 0)
  self:ResetOverAbsorbGlow()
end

-- Blizzard's anchors (UnitFrame_Initialize). Modules may move the glow (Overabsorb) and reset it with this.
function ReplacementHealthBarMixin:ResetOverAbsorbGlow()
  local glow, bar = self.overAbsorbGlow, self.bar
  glow:ClearAllPoints()
  glow:SetPoint("TOPLEFT", bar, "TOPRIGHT", -7, 0)
  glow:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", -7, 0)
end

function ReplacementHealthBarMixin:SetPredictionLayout(layout)
  for _, segment in pairs(self.segments) do
    if layout.predictionFillAtlas then
      segment:GetStatusBarTexture():SetAtlas(layout.predictionFillAtlas)
    else
      segment:SetStatusBarTexture(layout.predictionFillTexture or WHITE_TEXTURE)
    end
    if segment.color then
      segment:GetStatusBarTexture():SetVertexColor(segment.color:GetRGBA())
    end
  end
end

-- The amounts and flags can be secret, they are only passed on.
function ReplacementHealthBarMixin:UpdatePrediction()
  if not self.showingReplacement then
    return
  end
  local calculator = self.calculator
  UnitGetDetailedHealPrediction(self.hbc_unit.UnitId, "player", calculator)
  local _, myHeals, otherHeals = calculator:GetIncomingHeals()
  local damageAbsorbs, damageAbsorbsClamped = calculator:GetDamageAbsorbs()
  local healAbsorbs, healAbsorbsClamped = calculator:GetHealAbsorbs()

  local segments = self.segments
  for _, segment in pairs(segments) do
    segment:SetMinMaxValues(self.bar:GetMinMaxValues())
  end
  segments.myHeals:SetValue(myHeals)
  segments.otherHeals:SetValue(otherHeals)
  segments.damageAbsorbs:SetValue(damageAbsorbs)
  segments.healAbsorbs:SetValue(healAbsorbs)
  self.overAbsorbGlow:SetAlphaFromBoolean(damageAbsorbsClamped, 1, 0)
  self.overHealAbsorbGlow:SetAlphaFromBoolean(healAbsorbsClamped, 1, 0)
end

--[[
  Temporary max health loss

  Like TempMaxHealthLossMixin: the bar is narrowed by the lost share of the max health, and a reverse filled bar over
  the full area shows the lost part on its right, with a divider at the border. The share is read with
  GetUnitTotalModifiedMaxHealthPercent, which is not secret (unlike the event payload), so it can be computed with.
]]

-- TempMaxHealthLossMixin:Update_MaxHealthLoss
local MIN_LOSS_SHOW_DIVIDER = 0.015

-- Atlas size, with the height scaled and extended.
local function setAtlasScaled(texture, atlas, heightScale, extraHeight, wrapMode)
  texture:SetAtlas(atlas, true, nil, nil, wrapMode, wrapMode)
  local info = C_Texture.GetAtlasInfo(atlas)
  if info then
    texture:SetHeight(info.height * heightScale + extraHeight)
  end
end

function ReplacementHealthBarMixin:CreateTempMaxHealthLoss()
  local area, mask = self.area, self.mask

  local lossBar = CreateFrame("StatusBar", nil, area)
  lossBar:SetAllPoints(area)
  lossBar:SetStatusBarTexture(WHITE_TEXTURE)
  lossBar:SetReverseFill(true)
  lossBar:SetMinMaxValues(0, 1)
  lossBar:SetValue(0)
  local lossTexture = lossBar:GetStatusBarTexture()
  lossTexture:SetTexelSnappingBias(0)
  lossTexture:SetSnapToPixelGrid(false)
  lossTexture:AddMaskTexture(mask)

  -- PlayerFrame.xml: the divider mask cuts a slice out of the divider atlas at the border.
  local divider = CreateFrame("Frame", nil, area)
  divider:SetFrameLevel(self.bar:GetFrameLevel() + 3)
  divider:SetPoint("TOPLEFT", area, "TOPLEFT", 0, 2)
  divider:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 0, -2)
  divider:Hide()
  local dividerTexture = divider:CreateTexture(nil, "OVERLAY")
  dividerTexture:SetAllPoints(divider)
  local dividerShadow = divider:CreateTexture(nil, "OVERLAY")
  local dividerMask = divider:CreateMaskTexture(nil, "OVERLAY")
  dividerTexture:AddMaskTexture(dividerMask)

  self.tempMaxHealthLossBar = lossBar
  self.divider = divider
  self.dividerTexture = dividerTexture
  self.dividerShadow = dividerShadow
  self.dividerMask = dividerMask
end

function ReplacementHealthBarMixin:SetTempMaxHealthLossLayout(layout)
  local lossLayout = layout.tempMaxHealthLoss
  local dividerLayout = lossLayout and lossLayout.divider
  self.tempMaxHealthLossBar:SetShown(lossLayout ~= nil)
  self.hasDivider = dividerLayout ~= nil
  if lossLayout then
    self.tempMaxHealthLossBar:GetStatusBarTexture():SetAtlas(lossLayout.fillAtlas)
  end
  if dividerLayout then
    -- The divider texture is stretched over the divider frame, the mask cuts the visible line out of it. Shadow and
    -- mask keep their atlas widths, their heights are scaled from Blizzard's bar to this one: the shadow is as high
    -- as the bar, the mask's opaque line is 40 of its 64 rows (UIUnitFramePlayerTempHPLossDividerMask2x.blp).
    local scale = layout.size[2] / dividerLayout.barHeight
    self.dividerTexture:SetAtlas(dividerLayout.atlas)
    setAtlasScaled(self.dividerShadow, dividerLayout.shadowAtlas, scale, 0)
    -- 1 px more against a gap at the bottom of the divider (TempMaxHealthLossMixin:InitializeMaxHealthLossBar).
    setAtlasScaled(self.dividerMask, dividerLayout.maskAtlas, scale, 1, "CLAMPTOBLACKADDITIVE")
  end
end

-- Combat safe.
function ReplacementHealthBarMixin:UpdateTempMaxHealthLoss()
  local layout = self.layout
  if not layout then
    return
  end
  local loss = 0
  if layout.tempMaxHealthLoss and C_CVar.GetCVarBool(TEMP_MAX_HEALTH_LOSS_CVAR) then
    local percent = GetUnitTotalModifiedMaxHealthPercent(self.hbc_unit.UnitId)
    -- Should it ever be secret, the bar keeps its full width. Checked first: even a nil test needs access.
    if not issecretvalue(percent) then
      -- Blizzard only shows losses, not gains.
      loss = math.min(math.max(percent or 0, 0), 1)
    end
  end

  local width = layout.size[1] * (1 - loss)
  self:SetBarWidth(width)
  self.tempMaxHealthLossBar:SetValue(loss)
  local showDivider = self.hasDivider and loss > MIN_LOSS_SHOW_DIVIDER
  self.divider:SetShown(showDivider)
  if showDivider then
    self.dividerShadow:SetPoint("CENTER", self.divider, "LEFT", width, 0)
    self.dividerMask:SetPoint("CENTER", self.divider, "LEFT", width, 0)
  end
end

-- The segments are as wide as the bar, so their fills scale like the health fill.
function ReplacementHealthBarMixin:SetBarWidth(width)
  self.bar:SetWidth(width)
  for _, segment in pairs(self.segments) do
    segment:SetWidth(width)
  end
end
