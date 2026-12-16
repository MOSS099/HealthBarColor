local addonName, addonTable = ...
local addon = addonTable.addon
local L = LibStub("AceLocale-3.0"):GetLocale(addonName)

-- Resets all colors of an entry, e.g. category "classColors" and key "MAGE".
local function createResetButton(category, key)
  return
  {
    order = 5,
    type = "execute",
    name = L["colorResetButton_name"],
    desc = L["colorResetButton_desc"],
    func = function()
      local defaults = addon:GetDefaultDbValues()
      addon.db.profile.addonColors[category][key] = CopyTable(defaults.profile.addonColors[category][key])
      addon:ReloadConfig()
    end,
    width = 0.5,
  }
end

local options =
{
  name = " ",
  handler = addon,
  type = "group",
  childGroups = "tab",
  args =
  {
    classColors =
    {
      order = 1,
      name = L["classColors"],
      type = "group",
      args =
      {
      },
    },
    reactionColors =
    {
      order = 2,
      name = L["reactionColors"],
      type = "group",
      args =
      {
      },
    },
    powerColors =
    {
      order = 3,
      name = L["powerColors"],
      type = "group",
      args =
      {
      },
    },
    debuffColors =
    {
      order = 4,
      name = L["debuffColors"],
      type = "group",
      args =
      {
      },
    },
    healthColors =
    {
      order = 5,
      name = L["healthColors"],
      type = "group",
      args =
      {
        HIT_POINT =
        {
          order = 5,
          name = L["HIT_POINT"],
          type = "group",
          inline = true,
          args =
          {
            maxHealth =
            {
              order = 1,
              type = "color",
              name = L["maxHealth"],
              desc = "",
              get = "GetAddonColor",
              set = "SetAddonColor",
            },
            midHealth =
            {
              order = 2,
              type = "color",
              name = L["midHealth"],
              desc = "",
              get = "GetAddonColor",
              set = "SetAddonColor",
            },
            lowHealth =
            {
              order = 3,
              type = "color",
              name = L["lowHealth"],
              desc = "",
              get = "GetAddonColor",
              set = "SetAddonColor",
              width = 2.3,
            },
            resetColors = createResetButton("healthColors", "HIT_POINT"),
          },
        },
      },
    },
  },
}

local classIconCoords =
{
  ["DEATHKNIGHT"] =
  {
    0.00048828125,
    0.06298828125,
    0.0009765625,
    0.1259765625,
  },
  ["DEMONHUNTER"] =
  {
    0.00048828125,
    0.06298828125,
    0.1279296875,
    0.2529296875,
  },
  ["DRUID"] =
  {
    0.00048828125,
    0.06298828125,
    0.2548828125,
    0.3798828125,
  },
  ["EVOKER"] =
  {
    0.00048828125,
    0.06298828125,
    0.3818359375,
    0.5068359375
  },
  ["HUNTER"] =
  {
    0.00048828125,
    0.06298828125,
    0.5087890625,
    0.6337890625,
  },
  ["MAGE"] =
  {
    0.00048828125,
    0.06298828125,
    0.6357421875,
    0.7607421875,
  },
  ["MONK"] =
  {
    0.00048828125,
    0.06298828125,
    0.7626953125,
    0.8876953125,
  },
  ["PALADIN"] =
  {
    0.06396484375,
    0.12646484375,
    0.0009765625,
    0.1259765625,
  },
  ["PRIEST"] =
  {
    0.06396484375,
    0.12646484375,
    0.1279296875,
    0.2529296875,
  },
  ["ROGUE"] =
  {
    0.06396484375,
    0.12646484375,
    0.2548828125,
    0.3798828125,
  },
  ["SHAMAN"] =
  {
    0.06396484375,
    0.12646484375,
    0.3818359375,
    0.5068359375,
  },
  ["WARLOCK"] =
  {
    0.06396484375,
    0.12646484375,
    0.5087890625,
    0.6337890625,
  },
  ["WARRIOR"] =
  {
    0.06396484375,
    0.12646484375,
    0.6357421875,
    0.7607421875,
  },
}

-- The color, gradient start and gradient end pickers plus the reset button of one entry.
-- colorKey is the db key of the color, the gradient uses the same key with the suffix Start / End.
local function createColorEntry(category, colorKey, key, name, order)
  return
  {
    order = order,
    name = name,
    type = "group",
    inline = true,
    args =
    {
      [colorKey] =
      {
        order = 2,
        type = "color",
        name = L[colorKey .. "_name"],
        desc = L["singleColor_desc"],
        get = "GetAddonColor",
        set = "SetAddonColor",
      },
      [colorKey .. "Start"] =
      {
        order = 3,
        type = "color",
        name = L["gradientStart_name"],
        desc = L["gradientStart_desc"],
        get = "GetAddonColor",
        set = "SetAddonColor",
      },
      [colorKey .. "End"] =
      {
        order = 4,
        type = "color",
        name = L["gradientEnd_name"],
        desc = L["gradientEnd_desc"],
        get = "GetAddonColor",
        set = "SetAddonColor",
        width = 2.3,
      },
      resetColors = createResetButton(category, key),
    },
  }
end

local function createClassColorEntrys()
  local numClasses = 13 --GetNumClasses() -- https://github.com/Stanzilla/WoWUIBugs/issues/559 --@TODO Check from time to time.
  for i = 1, numClasses do
    local _, class = GetClassInfo(i)
    if class then
      local entry = createColorEntry("classColors", "classColor", class, L[class], i)
      entry.args.classIcon =
      {
        order = 1,
        name = "",
        image = "Interface\\AddOns\\HealthBarColor\\Media\\Textures\\CharacterCreateIcons.BLP", -- I made a copy so that we are unaffected by changes
        imageCoords = classIconCoords[class] or {0,1,0,1},
        imageWidth = 28,
        imageHeight = 28,
        type = "description",
        width = 0.3,
      }
      entry.args.classColorEnd.width = 2 -- The icon needs some of the space.
      options.args.classColors.args[class] = entry
    end
  end
end

local reactions = {"Hostile", "Unfriendly", "Neutral", "Friendly", "PlayerPet"}

local function createReactionColorEntrys()
  for i, reaction in ipairs(reactions) do
    options.args.reactionColors.args[reaction] = createColorEntry("reactionColors", "reactionColor", reaction, L[reaction], i)
  end
end

local function createPowerColorEntrys()
  for powerType in pairs(addon.db.profile.addonColors.powerColors) do
    options.args.powerColors.args[powerType] = createColorEntry("powerColors", "powerColor", powerType, L[powerType], 1)
  end
end

local function createDebuffColorEntrys()
  for debuffType in pairs(addon.db.profile.addonColors.debuffColors) do
    local entry = createColorEntry("debuffColors", "debuffColor", debuffType, debuffType, 1) --TODO add locales
    -- SetGradient does not accept secret values. So right now there is no use for this.
    entry.args.debuffColorStart.hidden = true
    entry.args.debuffColorEnd.hidden = true
    options.args.debuffColors.args[debuffType] = entry
  end
end

function addon:GetColorsTabOptions()
  createClassColorEntrys()
  createReactionColorEntrys()
  createPowerColorEntrys()
  createDebuffColorEntrys()
  return options
end

function addon:GetAddonColor(info)
  local color = self.db.profile.addonColors[info[#info-2]][info[#info-1]][info[#info]] or {r = 1, g = 1, b = 1, a = 1}
  return color.r, color.g, color.b, color.a
end

function addon:SetAddonColor(info, r, g, b, a)
  local color =
  {
    r = r,
    g = g,
    b = b,
    a = a,
  }
  self.db.profile.addonColors[info[#info-2]][info[#info-1]][info[#info]] = color
  self:ReloadConfig()
end
