--[[
  DebuffHighlight (retail and WoW Forever)

  Shows an overlay in the debuff color on the player's health bar while the player has a debuff that the
  player can dispel.

  Addons can no longer find these debuffs themselves: aura data and the UNIT_AURA payload are secret in restricted
  content. Blizzard's AuraContainer (Blizzard_AuraContainer) does the matching instead. The container gets one aura
  slot per dispel type. The client shows the slot's button while a matching debuff is active and hides it otherwise,
  so a texture in the button is all that is needed and the addon never learns whether it is visible.

  Restrictions of the aura buttons:
  - While auras are secret addon code may not touch a button or its children, except in the initializeFrame callback.
    Changed settings are applied as soon as the restriction is lifted (ADDON_RESTRICTION_STATE_CHANGED).
  - Buttons cannot be reparented or deleted. The health bar is swapped while a ReplacementHealthBar is active, so
    every bar gets its own highlight, which is kept and hidden while the bar or the module is not in use.

  Testing: the client decides when a button is shown, so the test in the options draws its own overlay in a plain
  frame, with the same look. Edit Mode also shows Blizzard's sample auras in the container, one of them is a
  dispellable bleed.
]]
local _, addonTable = ...
local addon = addonTable.addon

local module = addon:NewModule("DebuffHighlight")
Mixin(module, addonTable.hooks)

--[[
  overlayModes:
    1 = fill, covers the visible part of the health bar
    2 = gradient, from the debuff color at the bottom to transparent at the top, over the full health bar
]]
local OVERLAY_MODE_FILL = 1

-- Debuffs the player can dispel. Not RaidPlayerDispellable, which includes everything that anyone in the group can
-- dispel (AuraUtil.AuraFilters).
local DISPELLABLE_BY_PLAYER = AuraUtil.CreateFilterString(AuraUtil.AuraFilters.Harmful, AuraUtil.AuraFilters.Raid)

-- The dispel types known to the client (AuraUtil.DispellableDebuffTypes). If several are active, the later one in
-- this list is drawn on top.
local dispelTypes = { "Bleed", "Poison", "Disease", "Curse", "Magic" }

-- The overlays are drawn at the frame level of the health bar, so they stay below the health texts. Blizzard's
-- prediction and absorb segments use the two sublevels above the fill (StatusBarOverlaySegmentMixin:Initialize).
local FIRST_OVERLAY_SUBLEVEL = 3
-- Every overlay has two textures, the color and the glow above it. The sublevels of the fill's layer are not enough
-- for all dispel types, so the stack continues in the next layer.
local TEXTURES_PER_OVERLAY = 2
local NEXT_LAYER = { BACKGROUND = "BORDER", BORDER = "ARTWORK", ARTWORK = "OVERLAY" }

-- The glow lights up from the bottom in a bright version of the debuff color. It is not an additive texture, that
-- would be invisible on light health bars (e.g. priests).
local GLOW_STRENGTH = 0.4
local GLOW_TOP_ALPHA = 0.6 -- fill mode only, in gradient mode the glow fades out like the gradient
local PULSE_MIN_ALPHA = 0.25
local PULSE_DURATION = 0.7 -- one direction

-- [healthBar] =
-- {
--   container = AuraContainer,
--   overlays = { { dispelType, position, texture, glow, pulse, fillMask }, ... },
--   testFrame = Frame, testOverlay = overlay, -- created by the first test
-- }
local highlights = {}
local updateQueued = false
local testType = "Magic"
local testActive = false
local optionsFrameHooked = false
local eventFrame = CreateFrame("Frame")

-- position: 0 is the lowest texture of the stack
local function getDrawLayer(fillLayer, position)
  local sublevel = FIRST_OVERLAY_SUBLEVEL + position
  if sublevel <= 7 then
    return fillLayer, sublevel
  end
  -- Sublevels go from -8 to 7.
  return NEXT_LAYER[fillLayer], sublevel - 16
end

-- Same art as the health bar, so the overlay looks like a recolored bar.
local function styleTexture(texture, healthBarTexture, position)
  local atlas = healthBarTexture:GetAtlas()
  if atlas then
    texture:SetAtlas(atlas)
  else
    texture:SetTexture(healthBarTexture:GetTexture())
    texture:SetTexCoord(0, 1, 0, 1)
  end
  texture:SetDesaturated(true)
  local fillLayer = healthBarTexture:GetDrawLayer()
  texture:SetDrawLayer(getDrawLayer(fillLayer, position))
end

-- Adds light of the same hue to the debuff color.
local function getGlowColor(color)
  local peak = math.max(color.r, color.g, color.b, 0.01)
  local function addLight(value)
    return math.min(value + GLOW_STRENGTH * (0.25 + 0.75 * value / peak), 1)
  end
  return CreateColor(addLight(color.r), addLight(color.g), addLight(color.b), 1)
end

local function styleOverlay(overlay, hbc_unit)
  local healthBar, healthBarTexture = hbc_unit.healthBar, hbc_unit.healthBarTexture
  local dbObj = addon.db.profile.DebuffHighlight
  local isFill = dbObj.overlayMode == OVERLAY_MODE_FILL
  local color = addonTable.debuffColors[overlay.dispelType].debuffColor

  styleTexture(overlay.texture, healthBarTexture, overlay.position)
  local bottomColor = CreateColor(color.r, color.g, color.b, 1)
  local topColor = CreateColor(color.r, color.g, color.b, isFill and 1 or 0)
  overlay.texture:SetGradient("VERTICAL", bottomColor, topColor)

  styleTexture(overlay.glow, healthBarTexture, overlay.position + 1)
  local glowTopColor = CreateColor(color.r, color.g, color.b, isFill and GLOW_TOP_ALPHA or 0)
  overlay.glow:SetGradient("VERTICAL", getGlowColor(color), glowTopColor)
  overlay.glow:SetShown(dbObj.pulsingGlow)

  -- The textures always cover the full bar, the mask reveals the part that is shown.
  overlay.fillMask:ClearAllPoints()
  overlay.fillMask:SetAllPoints(isFill and healthBarTexture or healthBar)
end

local function createTexture(frame, hbc_unit, fillMask)
  local texture = frame:CreateTexture()
  texture:SetAllPoints(hbc_unit.healthBar)
  texture:SetTexelSnappingBias(0)
  texture:SetSnapToPixelGrid(false)
  texture:AddMaskTexture(hbc_unit.healthBarMask)
  texture:AddMaskTexture(fillMask)
  return texture
end

-- frame: the aura button or the test frame that shows the overlay. It has to play overlay.pulse while it is shown.
local function createOverlay(frame, hbc_unit, dispelType, position)
  frame:SetUsingParentLevel(true)

  -- Like the FillMask of Blizzard's StatusBarOverlaySegmentTemplate. The width of the fill is secret, a mask can
  -- follow it.
  local fillMask = frame:CreateMaskTexture()
  fillMask:SetAtlas("SquareMask", false, nil, nil, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  fillMask:SetTexelSnappingBias(0)
  fillMask:SetSnapToPixelGrid(false)

  -- The glow has its own frame: the pulse animates the alpha of the frame, the gradient of the texture is not touched.
  local glowFrame = CreateFrame("Frame", nil, frame)
  glowFrame:SetUsingParentLevel(true)
  glowFrame:SetAllPoints(hbc_unit.healthBar)
  local pulse = glowFrame:CreateAnimationGroup()
  pulse:SetLooping("BOUNCE")
  local alpha = pulse:CreateAnimation("Alpha")
  alpha:SetFromAlpha(PULSE_MIN_ALPHA)
  alpha:SetToAlpha(1)
  alpha:SetDuration(PULSE_DURATION)
  alpha:SetSmoothing("IN_OUT")

  local overlay =
  {
    dispelType = dispelType,
    position = position,
    texture = createTexture(frame, hbc_unit, fillMask),
    glow = createTexture(glowFrame, hbc_unit, fillMask),
    pulse = pulse,
    fillMask = fillMask,
  }
  styleOverlay(overlay, hbc_unit)
  return overlay
end

local function createHighlight(hbc_unit)
  local healthBar = hbc_unit.healthBar
  local container = CreateFrame("AuraContainer", nil, healthBar, "CustomAuraContainerTemplate")
  container:SetUsingParentLevel(true)
  container:SetPoint("CENTER")
  container:SetSize(1, 1)

  local overlays = {}
  for index, dispelType in ipairs(dispelTypes) do
    container:AddAuraSlot(dispelType, DISPELLABLE_BY_PLAYER, {
      candidateFilters = { includeDispelTypes = { [dispelType] = true } },
      initializeFrame = function(button)
        button:SetPoint("CENTER", healthBar)
        button:SetSize(1, 1)
        -- No tooltip, and clicks have to reach the player frame.
        button:EnableMouse(false)
        local overlay = createOverlay(button, hbc_unit, dispelType, (index - 1) * TEXTURES_PER_OVERLAY)
        -- Scripts do not run on aura buttons, the client plays the animation.
        button:AddAuraShownAnimation(overlay.pulse)
        overlays[index] = overlay
      end,
    })
  end
  container:SetUnit("player")
  return { container = container, overlays = overlays }
end

-- The test frame belongs to the addon, so it can always be changed.
local function updateTest(highlight, hbc_unit)
  if testActive then
    if not highlight.testFrame then
      local testFrame = CreateFrame("Frame", nil, hbc_unit.healthBar)
      testFrame:Hide()
      testFrame:SetAllPoints(hbc_unit.healthBar)
      local overlay = createOverlay(testFrame, hbc_unit, testType, 0)
      testFrame:SetScript("OnShow", function()
        overlay.pulse:Play()
      end)
      testFrame:SetScript("OnHide", function()
        overlay.pulse:Stop()
      end)
      highlight.testFrame = testFrame
      highlight.testOverlay = overlay
    end
    highlight.testOverlay.dispelType = testType
    styleOverlay(highlight.testOverlay, hbc_unit)
  end
  if highlight.testFrame then
    highlight.testFrame:SetShown(testActive)
  end
end

local function update()
  updateQueued = false
  if not module:IsEnabled() then
    return
  end
  local hbc_unit = addon:GetUnit("player")
  local healthBar = hbc_unit.healthBar
  local highlight = highlights[healthBar]
  if not highlight then
    -- Styled in initializeFrame, so this also works while auras are secret.
    highlight = createHighlight(hbc_unit)
    highlights[healthBar] = highlight
  elseif C_Secrets.ShouldAurasBeSecret() then
    eventFrame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
  else
    eventFrame:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    for _, overlay in ipairs(highlight.overlays) do
      styleOverlay(overlay, hbc_unit)
    end
  end
  updateTest(highlight, hbc_unit)
  -- Real debuffs would cover the tested one.
  highlight.container:SetShown(not testActive)
end

-- Delayed to the next frame: several modules can change the health bar at once (login, profile change), and the
-- overlay must copy its final state.
local function queueUpdate()
  if not updateQueued then
    updateQueued = true
    C_Timer.After(0, update)
  end
end

eventFrame:SetScript("OnEvent", queueUpdate)

function module:GetTestType()
  return testType
end

function module:SetTestType(dispelType)
  testType = dispelType
  queueUpdate()
end

function module:IsTestActive()
  return testActive
end

function module:SetTestActive(active)
  testActive = active
  -- The options frame also closes when combat starts, so a test is never mistaken for a real debuff.
  if active and not optionsFrameHooked then
    optionsFrameHooked = true
    addon:GetOptionsFrame():HookScript("OnHide", function()
      self:SetTestActive(false)
    end)
  end
  queueUpdate()
end

function module:OnEnable()
  local texturesModule = addon:GetModule("Textures")
  self:HookFunc(texturesModule, "OnEnable", queueUpdate)
  self:HookFunc(texturesModule, "OnDisable", queueUpdate)
  queueUpdate()
end

function module:OnDisable()
  self:DisableHooks()
  eventFrame:UnregisterAllEvents()
  for _, highlight in pairs(highlights) do
    highlight.container:Hide()
    if highlight.testFrame then
      highlight.testFrame:Hide()
    end
  end
end
