--[[
  BiggerHealthBar (retail): the player's health bar covers the health and mana area of the player frame.

  An own bar (Prototypes\ReplacementHealthBar.lua) is shown instead of Blizzard's protected health bar, which
  Blizzard resizes in combat on art changes (vehicle, alternate power bar on druid shape shift). The art changes
  are followed with combat safe operations only, so the vehicle UI and the alternate power bar keep working.
]]
local _, addonTable = ...
local addon = addonTable.addon

local module = addon:NewModule("BiggerHealthBar")
Mixin(module, addonTable.hooks)

local textures =
{
  frameTexture =
  {
    path = addonTable.texturePaths.biggerHealthBarTexture,
    coords =
    {
      0.00048828125, --left
      0.19384765625, --right
      0.1669921875, --top
      0.3056640625 -- bottom
    },
  },
  frameFlash =
  {
    path = addonTable.texturePaths.biggerHealthBarTexture,
    coords =
    {
      0.57568359375, --left
      0.76318359375, --right
      0.1669921875, --top
      0.3056640625, -- bottom
    },
  },
  alternateFrameTexture =
  {
    path = addonTable.texturePaths.biggerHealthBarTexture,
    coords =
    {
      0.78466796875, --left
      0.97802734375, --right
      0.0009765625, --top
      0.1455078125, -- bottom
    },
  },
  alternateFrameFlash =
  {
    path = addonTable.texturePaths.biggerHealthBarTexture,
    coords =
    {
      0.38720703125, --left
      0.57470703125, --right
      0.1669921875, --top
      0.3056640625, -- bottom
    },
  },
}

local resourceBars =
{
  addonTable.globalUnitVariables.player.powerBar,
  InsanityBarFrame,
  AlternatePowerBar,
  MonkStaggerBar,
  DemonHunterSoulFragmentsBar,
  EvokerEbonMightBar,
}

local function getHealthBarsContainer()
  return PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.HealthBarsContainer
end

-- Player art (PlayerFrame_UpdateHealthBarVisuals): HealthBarsContainer 124x19 at TOPLEFT 85,-41, Blizzard's
-- health bar at its TOPLEFT. The bigger bar starts there and covers the mana bar below it.
local function getLayout()
  return
  {
    anchor = { "TOPLEFT", getHealthBarsContainer(), "TOPLEFT", 0, 0 },
    size = { 124, 30.5 },
    mask =
    {
      texture = addonTable.texturePaths.biggerHealthBarMask,
      topLeft = { -3, 7 },
      bottomRight = { 2, -12 },
    },
    fillAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health",
    -- PlayerFrameBarSegmentTemplate
    predictionFillAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health-Status",
    -- PlayerFrame.xml
    tempMaxHealthLoss =
    {
      fillAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-TempHPLoss",
      divider =
      {
        atlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-TempHPLoss-Divider",
        maskAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-TempHPLoss-Divider-Mask",
        shadowAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-TempHPLoss-Divider-Shadow",
        -- Blizzard's health bar (PlayerFrame_UpdateHealthBarVisuals).
        barHeight = 19,
      },
    },
  }
end

local replacement

-- PlayerFrame.state is set by PlayerFrame_ToVehicleArt / PlayerFrame_ToPlayerArt.
local function isVehicleArt()
  return PlayerFrame.state == "vehicle"
end

local function applyFrameArt()
  local container = PlayerFrame.PlayerFrameContainer
  local frameTexture, frameFlash = textures.frameTexture, textures.frameFlash
  local region = container.FrameTexture
  if PlayerFrame.activeAlternatePowerBar then
    frameTexture, frameFlash = textures.alternateFrameTexture, textures.alternateFrameFlash
    region = container.AlternatePowerFrameTexture
  end
  region:SetTexture(frameTexture.path)
  region:SetTexCoord(unpack(frameTexture.coords))
  container.FrameFlash:SetTexture(frameFlash.path)
  container.FrameFlash:SetTexCoord(unpack(frameFlash.coords))
end

-- Combat safe, also called for druid shape shifts (PlayerFrame_OnAlternatePowerBarEnabled / Disabled).
local function onToPlayerArt()
  applyFrameArt()
  for _, statusBar in pairs(resourceBars) do
    statusBar:SetAlpha(0) -- hiding it can cause taint
  end
  replacement:ShowReplacement()
end

-- Combat safe. The vehicle art has its own health and mana bar layout, so Blizzard's bars are shown.
local function onToVehicleArt()
  -- Tex coords survive SetAtlas, the vehicle flash atlas would keep the ones of the bigger flash texture.
  PlayerFrame.PlayerFrameContainer.FrameFlash:SetTexCoord(0, 1, 0, 1)
  -- Shows the vehicle's power.
  addonTable.globalUnitVariables.player.powerBar:SetAlpha(1)
  replacement:ShowBlizzard()
end

local function restoreDefaultArt()
  local container = PlayerFrame.PlayerFrameContainer
  container.FrameTexture:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn")
  container.FrameTexture:SetTexCoord(0, 1, 0, 1)
  container.AlternatePowerFrameTexture:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-ClassResource")
  container.AlternatePowerFrameTexture:SetTexCoord(0, 1, 0, 1)
  local frameFlash = container.FrameFlash
  if not isVehicleArt() then
    -- Same atlases as PlayerFrame_UpdateFlashTextureVisuals.
    local flashAtlas = PlayerFrame.activeAlternatePowerBar and "UI-HUD-UnitFrame-Player-PortraitOn-ClassResource-InCombat" or "UI-HUD-UnitFrame-Player-PortraitOn-InCombat"
    frameFlash:SetAtlas(flashAtlas, TextureKitConstants.UseAtlasSize)
  end
  frameFlash:SetTexCoord(0, 1, 0, 1)
end

local function setup()
  -- Can run delayed after combat, the module may have been disabled in the meantime.
  if not module:IsEnabled() then
    return
  end
  local container = getHealthBarsContainer()
  replacement = addon:GetReplacementHealthBar(addon:GetUnit("player"))
  -- Both follow the geometry of Blizzard's bar, the replacement shows its own.
  replacement:AddBlizzardRegions(container.PlayerFrameTempMaxHealthLoss, container.TempMaxHealthLossDivider)
  replacement:SetLayout(getLayout())
  replacement:Activate()

  module:HookFunc("PlayerFrame_ToPlayerArt", onToPlayerArt)
  module:HookFunc("PlayerFrame_ToVehicleArt", onToVehicleArt)
  for _, statusBar in pairs(resourceBars) do
    module:HookScript(statusBar, "OnShow", function()
      if not isVehicleArt() then
        statusBar:SetAlpha(0)
      end
    end)
  end
  if isVehicleArt() then
    onToVehicleArt()
  else
    onToPlayerArt()
  end
end

local function teardown()
  if module:IsEnabled() or not replacement then
    return
  end
  replacement:Deactivate()
  restoreDefaultArt()
  for _, statusBar in pairs(resourceBars) do
    statusBar:SetAlpha(1)
  end
end

function module:OnEnable()
  -- The replacement bar is created on and the health texts are moved from protected Blizzard frames.
  if InCombatLockdown() then
    addon:DelayUntilAfterCombat(setup)
    return
  end
  setup()
end

function module:OnDisable()
  self:DisableHooks()
  if InCombatLockdown() then
    addon:DelayUntilAfterCombat(teardown)
    return
  end
  teardown()
end
