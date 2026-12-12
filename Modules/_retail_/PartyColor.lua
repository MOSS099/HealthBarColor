local _, addonTable = ...
local addon = addonTable.addon

local UnitClass = UnitClass
local TextureKitConstants = TextureKitConstants
local MAX_PARTY_MEMBERS = MAX_PARTY_MEMBERS

-- UnitClass like Blizzard's own unit frames (CompactUnitFrame): UnitClassBase gave wrong colors for AI followers.
-- The class token can be secret (SecretWhenUnitIdentityRestricted) and must never be used as a table key.
local isSecret = issecretvalue or function() return false end

-- Shared by Retail and Forever: both load the same Mainline PartyMemberFrame code.
-- White "-Status" fills are tinted with the class gradient, the plain atlases are Blizzard's defaults.
local ATLAS_PLAYER_STATUS = "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health-Status"
local ATLAS_PLAYER_DEFAULT = "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health"
local ATLAS_CHARACTER_STATUS = "UI-HUD-UnitFrame-CharacterFrameOnParty-PortraitOn-Bar-Health-Status"
local ATLAS_CHARACTER_DEFAULT = "UI-HUD-UnitFrame-CharacterFrameOnParty-PortraitOn-Bar-Health"

local module = addon:NewModule("PartyColor")
Mixin(module, addonTable.hooks)

-- PartyFrame:InitializePartyMemberFrames assigns the parent keys MemberFrame1..MAX_PARTY_MEMBERS.
local function for_each_member_frame(callback)
  for i = 1, MAX_PARTY_MEMBERS do
    local memberFrame = PartyFrame["MemberFrame" .. i]
    if memberFrame then
      callback(memberFrame)
    end
  end
end

local function get_health_texture(memberFrame)
  return memberFrame.HealthBarContainer.HealthBar.HealthBarTexture
end

local function reset_texture(texture, defaultAtlas)
  texture:SetAtlas(defaultAtlas, TextureKitConstants.UseAtlasSize)
  texture:SetVertexColor(1, 1, 1)
end

local function apply_class_color(memberFrame, statusAtlas, defaultAtlas)
  local texture = get_health_texture(memberFrame)
  local class = select(2, UnitClass(memberFrame.unit))
  -- Check for a secret first: a secret token must not be compared or tested.
  if isSecret(class) then
    local color = addon:GetSecretClassColor(class)
    if not color then
      reset_texture(texture, defaultAtlas)
      return
    end
    -- SetGradient refuses secret colors, so a secret class gets a flat bar in Blizzard's class color.
    texture:SetAtlas(statusAtlas, TextureKitConstants.UseAtlasSize)
    texture:SetVertexColor(color:GetRGB())
    return
  end
  local colors = class and addonTable.colorMixins.classColors[class]
  if not colors then
    -- Unknown class: fall back to Blizzard's look instead of keeping a previous member's color.
    reset_texture(texture, defaultAtlas)
    return
  end
  -- Desaturation would not work after reloading, but changing texture always seems to work.
  texture:SetAtlas(statusAtlas, TextureKitConstants.UseAtlasSize)
  texture:SetGradient("HORIZONTAL", colors.classColorStart, colors.classColorEnd)
end

local function on_to_player_art(memberFrame)
  apply_class_color(memberFrame, ATLAS_PLAYER_STATUS, ATLAS_PLAYER_DEFAULT)
end

-- Only used when frameType is "CharacterFrameOn"; currently no Blizzard code sets it, hooked for safety.
local function on_to_character_style_art(memberFrame)
  apply_class_color(memberFrame, ATLAS_CHARACTER_STATUS, ATLAS_CHARACTER_DEFAULT)
end

-- SetAtlas keeps the vertex colors, so the vehicle bar would otherwise stay tinted.
local function on_to_vehicle_art(memberFrame)
  get_health_texture(memberFrame):SetVertexColor(1, 1, 1)
end

local function update_art(memberFrame)
  if memberFrame.state == "vehicle" then
    on_to_vehicle_art(memberFrame)
  elseif memberFrame.frameType == "CharacterFrameOn" then
    on_to_character_style_art(memberFrame)
  else
    on_to_player_art(memberFrame)
  end
end

-- PartyFrame (re)acquires its member frames from a pool in every OnShow.
-- Hooking InitializePartyMemberFrames covers frames the pool creates after the module was enabled.
function module:HookMemberFrames()
  for_each_member_frame(function(memberFrame)
    -- HookFunc is idempotent per object and function name.
    self:HookFunc(memberFrame, "ToPlayerArt", on_to_player_art)
    self:HookFunc(memberFrame, "ToCharacterStyleArt", on_to_character_style_art)
    self:HookFunc(memberFrame, "ToVehicleArt", on_to_vehicle_art)
    if memberFrame.unit then
      update_art(memberFrame)
    end
  end)
end

function module:OnEnable()
  self:HookFunc(PartyFrame, "InitializePartyMemberFrames", function()
    self:HookMemberFrames()
  end)
  self:HookMemberFrames()
end

function module:OnDisable()
  self:DisableHooks()
  for_each_member_frame(function(memberFrame)
    local texture = get_health_texture(memberFrame)
    if memberFrame.state == "vehicle" then
      texture:SetVertexColor(1, 1, 1)
    elseif memberFrame.frameType == "CharacterFrameOn" then
      reset_texture(texture, ATLAS_CHARACTER_DEFAULT)
    else
      reset_texture(texture, ATLAS_PLAYER_DEFAULT)
    end
  end)
end
