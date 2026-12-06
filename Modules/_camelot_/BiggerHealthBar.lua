-- BiggerHealthBar for WoW Forever (game type "camelot").
-- Forever overrides PlayerFrame_UpdateHealthBarVisuals / PlayerFrame_UpdateFlashTextureVisuals
-- (Blizzard_UnitFrame/Camelot/PlayerFrame.lua) with its own layout and frame art,
-- so this module uses its own textures and geometry instead of the retail one.
-- Uses the same module name as retail so DB defaults and options are shared.
local _, addonTable = ...
local addon = addonTable.addon

local module = addon:NewModule("BiggerHealthBar")
Mixin(module, addonTable.hooks)

local paths = addonTable.texturePaths

-- Frame: Forever's UI-HUD-UnitFrame-Player-PortraitOn (uiunitframe2xc60.blp, FileID 8036209, not part of the
-- interface art export) with the health/mana divider removed
-- (BlizzardInterfaceArt\_exports\BiggerHealthBar_Camelot\build_c60.py). 512x256, art in the top left corner.
-- The ClassResource frame is anchored 1.5px lower and is 3px taller, so both regions share their top edge.
-- The alternate power bar is hidden, so it shows the same art: 148 rows, the last 6 are transparent padding.
-- Flash: Forever's InCombat glow has no divider, so the Blizzard atlas is used as is. ClassResource-InCombat
-- points to the old retail glow (file 4642466) on Forever, so the normal Forever glow is used for both.
local flashAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-InCombat"
local textures =
{
  frameTexture =
  {
    path = paths.biggerHealthBarFrameTexture,
    coords = {0, 396/512, 0, 142/256}, -- left, right, top, bottom
  },
  alternateFrameTexture =
  {
    path = paths.biggerHealthBarFrameTexture,
    coords = {0, 396/512, 0, 148/256},
  },
  healthBarMask =
  {
    path = paths.biggerHealthBarMask,
  },
  -- The default fill atlas has transparent margins (opaque only in 240x26 of 248x40) that leave gaps on the
  -- bigger bar, so a borderless crop of it is used while the Textures module is off (build_c60_healthbar.py).
  healthBarFill =
  {
    path = paths.biggerHealthBarFill,
    defaultAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health",
  },
}

-- Forever layout (see PlayerFrame_UpdateHealthBarVisuals / _UpdateManaBarVisuals in Camelot/PlayerFrame.lua):
-- HealthBarsContainer: 124x15 at TOPLEFT 87,-46; HealthBar: height 20 at container TOPLEFT 0,3 (top = -43).
-- ManaBar: height 10 at TOPLEFT 87,-61 (bottom = -71).
-- The health bar (and its mask) stay anchored inside Blizzard's own anchor chain: anchored directly to
-- FrameTexture the bar disappeared in a test (cause not investigated). So the frame art geometry is
-- converted to container offsets (verified in game with GetRect):
--   PlayerFrame is 232x100, FrameTexture (198x71) is centered -> its TOPLEFT is at 17,-14.5.
--   ClassResource (198x74, centered 1.5px lower) has the same TOPLEFT.
--   HealthBarsContainer TOPLEFT is at 87,-46 (PlayerFrame_UpdateHealthBarVisuals).
--   Merged health/mana field of the art up to the bright bronze: x 143-384, y 62-112 (2x art pixels)
--   -> frame offsets 71.5..192.5, -31..-56.5 -> container offsets 1.5..122.5, 0.5..-25.
local layout =
{
  defaultHealthBarSize = {124, 20}, -- template size
  -- Relative to HealthBarsContainer TOPLEFT, 0.5 overlap on every side that the mask cuts away.
  healthBarTopLeft = {1, 1},
  healthBarSize = {122, 26.5},
  -- The mask is cut from the frame art (build_c60_mask.py) and uses the frame texture's 512x256 layout:
  -- full texture size in UI units, its TOPLEFT on the frame's TOPLEFT (17 - 87 - 1, -14.5 + 46 - 1 from the bar).
  maskSize = {256, 128},
  maskTopLeft = {-71, 30.5},
}

-- Only bars that exist on Forever: the retail class bars (Insanity, Stagger, Soul Fragments, Ebon Might) don't.
local resourceBars = {}
for _, bar in pairs({
  addonTable.globalUnitVariables.player.powerBar,
  _G.AlternatePowerBar,
}) do
  resourceBars[#resourceBars + 1] = bar
end

local vehicleEvents =
{
  "UNIT_ENTERED_VEHICLE",
  "UNIT_EXITING_VEHICLE",
  "UNIT_EXITED_VEHICLE",
}

-- Falls back to the Blizzard atlas if the custom texture could not be set.
local function applyTexture(region, texture, fallbackAtlas)
  if texture.path and region:SetTexture(texture.path) then
    region:SetTexCoord(unpack(texture.coords))
  else
    region:SetAtlas(fallbackAtlas)
    region:SetTexCoord(0, 1, 0, 1)
  end
end

-- The Textures module sets its own (borderless) fill and wins while it is enabled.
local function isTexturesModuleEnabled()
  local texturesModule = addon:GetModule("Textures", true)
  return texturesModule and texturesModule:IsEnabled()
end

local function applyHealthBarFill()
  if not isTexturesModuleEnabled() then
    addonTable.globalUnitVariables.player.healthBar:SetStatusBarTexture(textures.healthBarFill.path)
  end
end

-- Blizzard anchors the health texts to the HealthBarsContainer (124x15, PlayerFrame_UpdateHealthBarVisuals).
-- They must stay on the container: on temporary max health loss TempMaxHealthLossMixin:Update_MaxHealthLoss
-- shrinks the health bar's width, texts anchored to the bar would slide with it (#30).
-- So the bigger bar's geometry is converted into container offsets instead.
local containerSize = {124, 15}
local function anchorHealthTexts(leftX, centerY, rightX)
  local player = addonTable.globalUnitVariables.player
  local container = PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.HealthBarsContainer
  player.healthTextLeft:SetPoint("LEFT", container, "LEFT", 2 + leftX, centerY)
  player.healthTextMiddle:SetPoint("CENTER", container, "CENTER", (leftX + rightX) / 2, centerY)
  player.healthTextRight:SetPoint("RIGHT", container, "RIGHT", -2 + rightX, centerY)
end

-- Offsets of the bigger bar's left edge, vertical center and right edge from the container's
-- LEFT / CENTER / RIGHT points.
local function anchorHealthTextsToBiggerHealthBar()
  local barX, barY = unpack(layout.healthBarTopLeft)
  local barWidth, barHeight = unpack(layout.healthBarSize)
  local containerWidth, containerHeight = unpack(containerSize)
  anchorHealthTexts(barX, barY - barHeight / 2 + containerHeight / 2, barX + barWidth - containerWidth)
end

local function onToPlayerArt()
  if InCombatLockdown() then
    -- Player's health bar is protected.
    addon:DelayUntilAfterCombat(onToPlayerArt)
    return
  end
  local container = PlayerFrame.PlayerFrameContainer
  local isAlternatePowerFrame = PlayerFrame.activeAlternatePowerBar
  if isAlternatePowerFrame then
    applyTexture(container.AlternatePowerFrameTexture, textures.alternateFrameTexture, "UI-HUD-UnitFrame-Player-PortraitOn-ClassResource")
  else
    applyTexture(container.FrameTexture, textures.frameTexture, "UI-HUD-UnitFrame-Player-PortraitOn")
  end
  container.FrameFlash:SetAtlas(flashAtlas, TextureKitConstants.UseAtlasSize)
  container.FrameFlash:SetTexCoord(0, 1, 0, 1)

  local healthBar = addonTable.globalUnitVariables.player.healthBar
  local mask = addonTable.globalUnitVariables.player.healthBarMask
  if textures.healthBarMask.path then
    mask:SetTexture(textures.healthBarMask.path)
    -- PlayerFrame_UpdateHealthBarVisuals sets the Blizzard mask atlas right before this hook,
    -- make sure no atlas tex coords are left over.
    mask:SetTexCoord(0, 1, 0, 1)
  end
  local healthBarsContainer = PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.HealthBarsContainer
  healthBar:ClearAllPoints()
  healthBar:SetPoint("TOPLEFT", healthBarsContainer, "TOPLEFT", unpack(layout.healthBarTopLeft))
  healthBar:SetSize(unpack(layout.healthBarSize))
  mask:ClearAllPoints()
  mask:SetPoint("TOPLEFT", healthBar, "TOPLEFT", unpack(layout.maskTopLeft))
  mask:SetSize(unpack(layout.maskSize))
  mask:Show()
  anchorHealthTextsToBiggerHealthBar()
  applyHealthBarFill()
end

local function onToVehicleArt()
  PlayerFrame.PlayerFrameContainer.FrameFlash:SetTexCoord(0, 1, 0, 1)
  addonTable.globalUnitVariables.player.healthBarMask:Hide()
end

function module:OnEnable()
  self:HookFunc("PlayerFrame_ToPlayerArt", onToPlayerArt)
  self:HookFunc("PlayerFrame_ToVehicleArt", onToVehicleArt)
  -- Disabling the Textures module restores the default fill atlas, which leaves gaps on the bigger bar.
  local texturesModule = addon:GetModule("Textures", true)
  if texturesModule then
    self:HookFunc(texturesModule, "OnDisable", function()
      addonTable.globalUnitVariables.player.healthBar:SetStatusBarTexture(textures.healthBarFill.path)
    end)
  end

  -- Same trade off as on retail: no vehicle art, but no distorted frame either.
  for _, event in pairs(vehicleEvents) do
    PlayerFrame:UnregisterEvent(event)
  end
  -- Avoid changing the bar art on druid shape shift.
  if AlternatePowerBar then
    AlternatePowerBar:UnregisterEvent("UNIT_DISPLAYPOWER")
  end

  for _, statusBar in pairs(resourceBars) do
    statusBar:SetAlpha(0) -- hiding it can cause taint
    self:HookScript(statusBar, "OnShow", function()
      statusBar:SetAlpha(0)
    end)
  end
  onToPlayerArt()
end

function module:OnDisable()
  self:DisableHooks()
  local container = PlayerFrame.PlayerFrameContainer
  local frameFlash = container.FrameFlash
  local useAtlasSize = TextureKitConstants.UseAtlasSize
  if PlayerFrame.activeAlternatePowerBar then
    container.AlternatePowerFrameTexture:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-ClassResource")
    container.AlternatePowerFrameTexture:SetTexCoord(0, 1, 0, 1)
    frameFlash:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-ClassResource-InCombat", useAtlasSize)
  else
    container.FrameTexture:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn")
    container.FrameTexture:SetTexCoord(0, 1, 0, 1)
    frameFlash:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-InCombat", useAtlasSize)
  end
  frameFlash:SetTexCoord(0, 1, 0, 1)

  for _, event in pairs(vehicleEvents) do
    PlayerFrame:RegisterEvent(event)
  end
  if AlternatePowerBar then
    AlternatePowerBar:RegisterEvent("UNIT_DISPLAYPOWER")
  end

  -- Restore the Forever defaults from PlayerFrame_UpdateHealthBarVisuals.
  local healthBar = addonTable.globalUnitVariables.player.healthBar
  local mask = addonTable.globalUnitVariables.player.healthBarMask
  mask:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health-Mask", useAtlasSize)
  mask:ClearAllPoints()
  mask:SetPoint("TOPLEFT", healthBar, "TOPLEFT", -2, 6)
  mask:SetHeight(32)
  local healthBarsContainer = PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.HealthBarsContainer
  healthBar:ClearAllPoints()
  healthBar:SetPoint("TOPLEFT", healthBarsContainer, "TOPLEFT", 0, 3)
  healthBar:SetSize(unpack(layout.defaultHealthBarSize))
  anchorHealthTexts(0, 0, 0)
  if not isTexturesModuleEnabled() then
    healthBar:GetStatusBarTexture():SetAtlas(textures.healthBarFill.defaultAtlas)
  end

  for _, statusBar in pairs(resourceBars) do
    statusBar:SetAlpha(1)
  end
end
