local _, addonTable = ...
local addon = addonTable.addon

-- 12.1: UnitClass returns a secret class token when the unit's identity is restricted (e.g. enemy players in PvP).
-- A secret token can't index the addon's color tables, but C_ClassColor.GetClassColor accepts it
-- (SecretArguments=AllowedWhenTainted) and returns Blizzard's class color with secret RGB values.
-- Those can be passed to SetVertexColor / SetTextColor, but not to SetGradient (AllowedWhenUntainted).
-- Returns the ColorMixin, or false if there is none.
function addon:GetSecretClassColor(secretClass)
  local color = C_ClassColor.GetClassColor(secretClass)
  if type(color) == "table" and canaccesstable(color) then
    return color
  end
  return false
end

function addon:ConvertDbNumberToOutlinemode(number)
  local outlinemodes = {
      [1] = "",
      [2] = "OUTLINE",
      [3] = "THICKOUTLINE",
      [4] = "MONOCHROME",
      [5] = "MONOCHROME,OUTLINE",
      [6] = "MONOCHROME,THICKOUTLINE",
  }
  return addon:NormalizeFontFlags(outlinemodes[number])
end

function addon:NormalizeFontFlags(flags)
  if flags == nil or flags == false or flags == "" or flags == "NONE" then
    return ""
  end

  if type(flags) ~= "string" then
    return ""
  end

  if flags == "MONOCHROMEOUTLINE" then
    return "MONOCHROME,OUTLINE"
  end

  if flags == "MONOCHROMETHICKOUTLINE" then
    return "MONOCHROME,THICKOUTLINE"
  end

  return flags
end
