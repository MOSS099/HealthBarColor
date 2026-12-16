-- BiggerPetHealthBar for retail and WoW Forever (game type "camelot").
-- The pet frame uses the target of target art (UI-HUD-UnitFrame-TargetofTarget-PortraitOn). This module
-- replaces it by a copy without the divider between the health and the mana field, hides the power bar and
-- stretches the health bar over both fields.
-- The textures are 256x128 crops of the atlas file around the frame art
-- (_forever_\BlizzardInterfaceArt\_exports\BiggerPetHealthBar\build_pet.py, the Forever mask is cleaned up
-- by fix_pet_c60_mask.ps1). The atlas rect is read with
-- C_Texture.GetAtlasInfo at runtime and mapped into the crop, so tex coords and geometry follow the atlas.
local _, addonTable = ...
local addon = addonTable.addon

local module = addon:NewModule("BiggerPetHealthBar")
Mixin(module, addonTable.hooks)

local paths = addonTable.texturePaths

local frameAtlas = "UI-HUD-UnitFrame-TargetofTarget-PortraitOn"
local maskAtlas = "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health-Mask" -- Blizzard uses the party mask on purpose.
local fillAtlas = "UI-HUD-UnitFrame-TargetofTarget-PortraitOn-Bar-Health"
local statusAtlas = "UI-HUD-UnitFrame-TargetofTarget-PortraitOn-Status" -- PetAttackModeTexture
-- The custom textures are crops of the file that holds the player frame art: an atlas in another file is
-- different art, even at the same coords (e.g. Forever's UIUnitFrame2x vs uiunitframe2xc60).
local referenceAtlas = "UI-HUD-UnitFrame-Player-PortraitOn"

-- All values in atlas file pixels (2x art), crop rects relative to the crop origin, end exclusive.
local layouts =
{
  retail =
  {
    fileSize = {2048, 1024}, -- Interface\HUD\UIUnitFrame2x
    cropSize = {256, 128},
    cropOrigins = {{384, 312}},
    -- Merged health/mana field (flood filled mask area).
    field = {83, 36, 231, 72},
    -- The field reaches under the portrait ring (ring edge at x 90 in the field's middle rows),
    -- the left health text starts right of it.
    textLeft = 92,
    -- Default layout from PetFrame.xml.
    defaultHealthBar = {point = {"BOTTOMLEFT", "PetPortrait", "RIGHT", 2, -3.5}, size = {70, 10}},
    defaultMaskOffset = {-29, 3},
    -- The retail ToT fill has no transparent margin, so the default atlas is kept.
    fill = nil,
    -- The attack mode glow has a divider line as well.
    status = {path = paths.biggerPetHealthBarStatus, cropOrigins = {{864, 312}}},
  },
  camelot =
  {
    fileSize = {2048, 1024}, -- uiunitframe2xc60 (FileID 8036209)
    cropSize = {256, 128},
    -- The ToT frame art exists twice (pixel identical) in the file, either one can be the atlas.
    cropOrigins = {{0, 448}, {0, 748}},
    field = {91, 40, 230, 76},
    -- The field starts right of the panel border, no inset needed.
    textLeft = 91,
    -- Forever layout from PetFrameMixin:OnLoad (Blizzard_UnitFrame/Camelot/PetFrame.lua).
    defaultHealthBar = {point = {"BOTTOMLEFT", "PetPortrait", "RIGHT", 3, -5}, size = {70, 11}},
    defaultMaskOffset = {-28, 3},
    -- The ToT fill has round corners and a transparent margin that leave gaps on the bigger bar,
    -- so a borderless crop of it is used while the Textures module is off.
    fill = paths.biggerPetHealthBarFill,
    -- The ToT glows in uiunitframe2xc60 have no divider line, the default attack mode glow is kept.
    status = nil,
  },
}
local layout = addonTable.isCamelot and layouts.camelot or layouts.retail

local healthBar = _G.PetFrameHealthBar
local mask = _G.PetFrameHealthBarMask
local powerBar = _G.PetFrameManaBar
local frameTexture = _G.PetFrameTexture
local statusTexture = _G.PetAttackModeTexture

local function round(value)
  return math.floor(value + 0.5)
end

-- Maps an atlas rect into one of the crops.
-- Returns the atlas info and its rect in crop pixels, or nil if the atlas is not where a crop expects it.
local function mapAtlasIntoCrop(atlas, cropOrigins)
  local info = C_Texture.GetAtlasInfo(atlas)
  local reference = C_Texture.GetAtlasInfo(referenceAtlas)
  if not info or not reference or info.file ~= reference.file then
    return
  end
  local fileWidth, fileHeight = unpack(layout.fileSize)
  local cropWidth, cropHeight = unpack(layout.cropSize)
  local left, right = round(info.leftTexCoord * fileWidth), round(info.rightTexCoord * fileWidth)
  local top, bottom = round(info.topTexCoord * fileHeight), round(info.bottomTexCoord * fileHeight)
  for _, origin in ipairs(cropOrigins) do
    local x, y = origin[1], origin[2]
    if left >= x and right <= x + cropWidth and top >= y and bottom <= y + cropHeight then
      return info, left - x, right - x, top - y, bottom - y
    end
  end
end

local function getTexCoords(left, right, top, bottom)
  local cropWidth, cropHeight = unpack(layout.cropSize)
  return {left / cropWidth, right / cropWidth, top / cropHeight, bottom / cropHeight}
end

-- Frame texture and health bar geometry, nil if the frame atlas is not the expected art.
local function getGeometry()
  local info, left, right, top, bottom = mapAtlasIntoCrop(frameAtlas, layout.cropOrigins)
  if not info then
    return
  end
  local cropWidth, cropHeight = unpack(layout.cropSize)
  local scale = info.width / (right - left) -- UI units per pixel
  local fieldLeft, fieldTop, fieldRight, fieldBottom = unpack(layout.field)
  return {
    width = info.width,
    height = info.height,
    texCoords = getTexCoords(left, right, top, bottom),
    -- Relative to the frame texture's TOPLEFT.
    healthBarTopLeft = {(fieldLeft - left) * scale, (top - fieldTop) * scale},
    healthBarSize = {(fieldRight - fieldLeft) * scale, (fieldBottom - fieldTop) * scale},
    -- Relative to the health bar's TOPLEFT: the mask covers the whole crop.
    maskTopLeft = {(-fieldLeft) * scale, fieldTop * scale},
    maskSize = {cropWidth * scale, cropHeight * scale},
    -- Visible part of the bar left of the portrait ring.
    textLeftInset = (layout.textLeft - fieldLeft) * scale,
  }
end

-- Blizzard anchors the health texts to the health bar itself (PetFrame.xml) and never moves them. The pet frame
-- has no temporary max health loss bar, so the bar's width only changes here and the texts may follow it.
local healthTexts =
{
  left = _G.PetFrameHealthBarTextLeft,
  middle = _G.PetFrameHealthBarText,
  right = _G.PetFrameHealthBarTextRight,
}
local function anchorHealthTexts(leftInset)
  healthTexts.left:SetPoint("LEFT", healthBar, "LEFT", leftInset, 0)
  healthTexts.middle:SetPoint("CENTER", healthBar, "CENTER", leftInset / 2, 0)
  healthTexts.right:SetPoint("RIGHT", healthBar, "RIGHT", 0, 0)
end

-- The attack mode glow keeps its size and anchor, only the art is swapped. Blizzard only changes its
-- vertex color and visibility (PetFrameMixin:Update / OnUpdate), so setting it once is enough.
local function applyStatusTexture()
  local status = layout.status
  if not status then
    return
  end
  local info, left, right, top, bottom = mapAtlasIntoCrop(statusAtlas, status.cropOrigins)
  if info then
    statusTexture:SetTexture(status.path)
    statusTexture:SetTexCoord(unpack(getTexCoords(left, right, top, bottom)))
  end
end

-- The Textures module sets its own (borderless) fill and wins while it is enabled.
local function isTexturesModuleEnabled()
  local texturesModule = addon:GetModule("Textures", true)
  return texturesModule and texturesModule:IsEnabled()
end

local function applyHealthBarFill()
  if layout.fill and not isTexturesModuleEnabled() then
    healthBar:SetStatusBarTexture(layout.fill)
  end
end

local function apply()
  if InCombatLockdown() then
    -- The pet frame is a secure unit button.
    addon:DelayUntilAfterCombat(function()
      if module:IsEnabled() then
        apply()
      end
    end)
    return
  end
  local geometry = getGeometry()
  if not geometry then
    addon:Print("BiggerPetHealthBar: unknown pet frame art, the module has no effect.")
    return
  end
  frameTexture:SetTexture(paths.biggerPetHealthBarFrameTexture)
  frameTexture:SetTexCoord(unpack(geometry.texCoords))
  frameTexture:SetSize(geometry.width, geometry.height)
  applyStatusTexture()

  -- PetFrameTexture is centered on PetFrame. The bar is anchored to PetFrame, not to the texture, to stay
  -- inside its own frame's anchor chain (see the Forever BiggerHealthBar module).
  local x, y = unpack(geometry.healthBarTopLeft)
  healthBar:ClearAllPoints()
  healthBar:SetPoint("TOPLEFT", PetFrame, "CENTER", x - geometry.width / 2, y + geometry.height / 2)
  healthBar:SetSize(unpack(geometry.healthBarSize))

  mask:SetTexture(paths.biggerPetHealthBarMask)
  mask:SetTexCoord(0, 1, 0, 1)
  mask:ClearAllPoints()
  mask:SetPoint("TOPLEFT", healthBar, "TOPLEFT", unpack(geometry.maskTopLeft))
  mask:SetSize(unpack(geometry.maskSize))
  anchorHealthTexts(geometry.textLeftInset)
  applyHealthBarFill()
end

local function restore()
  if InCombatLockdown() then
    addon:DelayUntilAfterCombat(function()
      if not module:IsEnabled() then
        restore()
      end
    end)
    return
  end
  frameTexture:SetAtlas(frameAtlas, TextureKitConstants.UseAtlasSize)
  frameTexture:SetTexCoord(0, 1, 0, 1)
  if layout.status then
    statusTexture:SetAtlas(statusAtlas, TextureKitConstants.UseAtlasSize)
    statusTexture:SetTexCoord(0, 1, 0, 1)
  end

  local default = layout.defaultHealthBar
  local point, relativeTo, relativePoint, x, y = unpack(default.point)
  healthBar:ClearAllPoints()
  healthBar:SetPoint(point, _G[relativeTo], relativePoint, x, y)
  healthBar:SetSize(unpack(default.size))

  mask:SetAtlas(maskAtlas, TextureKitConstants.UseAtlasSize)
  mask:SetTexCoord(0, 1, 0, 1)
  mask:ClearAllPoints()
  mask:SetPoint("TOPLEFT", healthBar, "TOPLEFT", unpack(layout.defaultMaskOffset))
  anchorHealthTexts(0)
  if layout.fill and not isTexturesModuleEnabled() then
    healthBar:GetStatusBarTexture():SetAtlas(fillAtlas)
  end
end

function module:OnEnable()
  -- Disabling the Textures module restores the default fill atlas, which leaves gaps on the bigger bar.
  local texturesModule = addon:GetModule("Textures", true)
  if texturesModule and layout.fill then
    self:HookFunc(texturesModule, "OnDisable", function()
      healthBar:SetStatusBarTexture(layout.fill)
    end)
  end
  powerBar:SetAlpha(0) -- hiding it can cause taint
  self:HookScript(powerBar, "OnShow", function()
    powerBar:SetAlpha(0)
  end)
  apply()
end

function module:OnDisable()
  self:DisableHooks()
  powerBar:SetAlpha(1)
  restore()
end
