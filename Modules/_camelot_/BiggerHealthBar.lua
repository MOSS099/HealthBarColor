--[[
  BiggerHealthBar for WoW Forever (game type "camelot"): the player's health bar covers the health and mana area
  of the player frame. Uses the same module name as retail so DB defaults and options are shared.

  Same approach as retail (Modules\_retail_\BiggerHealthBar.lua): an own bar (Prototypes\ReplacementHealthBar.lua)
  is shown instead of Blizzard's protected health bar, and the art changes are followed with combat safe
  operations only, so the vehicle UI and the alternate power bar keep working.
  Forever overrides PlayerFrame_UpdateHealthBarVisuals / PlayerFrame_UpdateFlashTextureVisuals
  (Blizzard_UnitFrame\Camelot\PlayerFrame.lua) with its own layout and frame art, so this module uses its own
  textures and geometry.
]]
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
}

-- Only bars that exist on Forever: the retail class bars (Insanity, Stagger, Soul Fragments, Ebon Might) don't.
local resourceBars = {}
for _, bar in pairs({
  addonTable.globalUnitVariables.player.powerBar,
  _G.AlternatePowerBar,
}) do
  resourceBars[#resourceBars + 1] = bar
end

local function getHealthBarsContainer()
  return PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.HealthBarsContainer
end

-- Forever layout (see PlayerFrame_UpdateHealthBarVisuals / _UpdateManaBarVisuals in Camelot/PlayerFrame.lua):
-- HealthBarsContainer: 124x15 at TOPLEFT 87,-46; HealthBar: height 20 at container TOPLEFT 0,3 (top = -43).
-- ManaBar: height 10 at TOPLEFT 87,-61 (bottom = -71).
-- The bar stays anchored inside Blizzard's own anchor chain: anchored directly to FrameTexture the bar disappeared
-- in a test (cause not investigated). So the frame art geometry is converted to container offsets (verified in
-- game with GetRect):
--   PlayerFrame is 232x100, FrameTexture (198x71) is centered -> its TOPLEFT is at 17,-14.5.
--   ClassResource (198x74, centered 1.5px lower) has the same TOPLEFT.
--   HealthBarsContainer TOPLEFT is at 87,-46 (PlayerFrame_UpdateHealthBarVisuals).
--   Merged health/mana field of the art up to the bright bronze: x 143-384, y 62-112 (2x art pixels)
--   -> frame offsets 71.5..192.5, -31..-56.5 -> container offsets 1.5..122.5, 0.5..-25.
local function getLayout()
  return
  {
    -- 0.5 overlap on every side that the mask cuts away.
    anchor = { "TOPLEFT", getHealthBarsContainer(), "TOPLEFT", 1, 1 },
    size = { 122, 26.5 },
    -- Cut from the frame art (build_c60_mask.py, corners cleaned up by fix_c60_mask_corners.ps1) in the frame
    -- texture's 512x256 layout: full texture size in UI units, its TOPLEFT on the frame's TOPLEFT
    -- (17 - 87 - 1, -14.5 + 46 - 1 from the bar).
    mask =
    {
      texture = paths.biggerHealthBarMask,
      topLeft = { -71, 30.5 },
      size = { 256, 128 },
    },
    -- Blizzard's fill atlas has transparent margins (opaque only in 240x26 of 248x40) that leave gaps on the
    -- bigger bar, so a borderless crop of it is used while the Textures module is off (build_c60_healthbar.py).
    fillTexture = paths.biggerHealthBarFill,
    -- The segment atlas of PlayerFrameBarSegmentTemplate has the same margins, so a crop of it is used as well
    -- (build_c60_status.ps1). Its rounded corners are cut off too: segments start and end in the middle of the bar,
    -- where the mask does not hide them. Only the bright right half of its gradient is used: Blizzard shows the
    -- gradient at the segment's position, a StatusBar always shows the texture's left end.
    predictionFillTexture = paths.biggerHealthBarPredictionFill,
    -- PlayerFrame.xml (shared with retail). These atlases are in file 4642466 and have no margins: the fill
    -- (248x40 at 637,461) is opaque apart from the top row and the rounded top right corner, which the mask cuts away.
    tempMaxHealthLoss =
    {
      fillAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-TempHPLoss",
      divider =
      {
        atlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-TempHPLoss-Divider",
        maskAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-TempHPLoss-Divider-Mask",
        shadowAtlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-TempHPLoss-Divider-Shadow",
        -- Blizzard's health bar (PlayerFrame_UpdateHealthBarVisuals).
        barHeight = 20,
      },
    },
  }
end

local replacement

-- PlayerFrame.state is set by PlayerFrame_ToVehicleArt / PlayerFrame_ToPlayerArt.
local function isVehicleArt()
  return PlayerFrame.state == "vehicle"
end

-- Falls back to the Blizzard atlas if the custom texture could not be set.
local function applyTexture(region, texture, fallbackAtlas)
  if texture.path and region:SetTexture(texture.path) then
    region:SetTexCoord(unpack(texture.coords))
  else
    region:SetAtlas(fallbackAtlas)
    region:SetTexCoord(0, 1, 0, 1)
  end
end

local function applyFrameArt()
  local container = PlayerFrame.PlayerFrameContainer
  if PlayerFrame.activeAlternatePowerBar then
    applyTexture(container.AlternatePowerFrameTexture, textures.alternateFrameTexture, "UI-HUD-UnitFrame-Player-PortraitOn-ClassResource")
  else
    applyTexture(container.FrameTexture, textures.frameTexture, "UI-HUD-UnitFrame-Player-PortraitOn")
  end
  container.FrameFlash:SetAtlas(flashAtlas, TextureKitConstants.UseAtlasSize)
  container.FrameFlash:SetTexCoord(0, 1, 0, 1)
end

-- Combat safe, also called for druid shape shifts (PlayerFrame_OnAlternatePowerBarEnabled / Disabled).
local function onToPlayerArt()
  applyFrameArt()
  for _, statusBar in pairs(resourceBars) do
    statusBar:SetAlpha(0) -- hiding it can cause taint
  end
  replacement:ShowReplacement()
end

-- Combat safe. The vehicle art has its own frame texture, so Blizzard's bars are shown.
local function onToVehicleArt()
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
    -- Same atlases as Forever's PlayerFrame_UpdateFlashTextureVisuals.
    local defaultFlashAtlas = PlayerFrame.activeAlternatePowerBar and "UI-HUD-UnitFrame-Player-PortraitOn-ClassResource-InCombat" or flashAtlas
    frameFlash:SetAtlas(defaultFlashAtlas, TextureKitConstants.UseAtlasSize)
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
