local addonName, addonTable = ...
local addon = addonTable.addon

local AceGUI = LibStub("AceGUI-3.0")
local ACD = LibStub("AceConfigDialog-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addonName)

local function createAceContainer(parentFrame)
  local scrollContainer = AceGUI:Create("ScrollFrame")
  scrollContainer:SetLayout("Fill")
  scrollContainer.frame:SetParent(parentFrame)
  scrollContainer.frame:SetPoint("TOPLEFT", parentFrame, "TOPLEFT", 25, -55)
  scrollContainer.frame:SetPoint("BOTTOMRIGHT", parentFrame, "BOTTOMRIGHT", -25, 25)
  scrollContainer.content:SetPoint("TOPLEFT", parentFrame, "TOPLEFT", 25, -55)
  scrollContainer.content:SetPoint("BOTTOMRIGHT", parentFrame, "BOTTOMRIGHT", -25, 25)
  scrollContainer.frame:SetClipsChildren(true)
  scrollContainer.frame:Show()
  return scrollContainer
end

local function createResizeHandle(parent_frame)
  local resizeHandle = CreateFrame("Button", addonName .. "OptionsResizeButton", parent_frame)
  resizeHandle:SetPoint("BOTTOMRIGHT",-1,1)
  resizeHandle:SetSize(26, 26)
  resizeHandle:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  resizeHandle:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  resizeHandle:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  resizeHandle:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then
      parent_frame:StartSizing("BOTTOMRIGHT")
    end
  end)
  resizeHandle:SetScript("OnMouseUp", function(_, button)
    if button == "LeftButton" then
      parent_frame:StopMovingOrSizing("BOTTOMRIGHT")
    end
  end)
end

local function createTabs(parentFrame, ...)
  local TabSystem = CreateFrame("Frame", nil, parentFrame, "TabSystemTemplate")
  local tabs = {}
  TabSystem:SetTabSelectedCallback(function()end)
  TabSystem:SetPoint("TOPLEFT", parentFrame, "BOTTOMLEFT", 15, 2)
  for k,v in pairs({...}) do
    TabSystem:AddTab(v)
    tabs[v] = TabSystem:GetTabButton(k)
  end
  TabSystem:SetTab(1)
  return TabSystem, tabs
end

local function clearFrame(frame)
  frame.container:ReleaseChildren()
end

local function applySkin(frame)
  local r,g,b = PANEL_BACKGROUND_COLOR:GetRGB()
  frame.Bg:SetColorTexture(r,g,b,0.9)
end

local frame = nil
function addon:GetOptionsFrame()
  if frame then
      return frame
  end
  frame = CreateFrame("Frame", "HealthBarColorOptions", UIParent, "PortraitFrameTemplate")
  frame:Hide()
  tinsert(UISpecialFrames, frame:GetName())
  frame:SetFrameStrata("DIALOG")
  frame.title = _G["HealthBarColorOptionsTitleText"]
  frame.title:SetText(addonName)
  HealthBarColorOptionsPortrait:SetTexture(addonTable.texturePaths.portraitIcon)
  frame:SetSize(950,550)
  frame:SetPoint("CENTER", UIParent, "CENTER")
  frame:SetMovable(true)
  frame:SetUserPlaced(true)
  frame:SetResizable(true)
  frame:SetResizeBounds(950,550, 950)
  frame:SetClampedToScreen(true)
  frame:SetClampRectInsets(400, -400, 0, 180)
  frame:RegisterForDrag("LeftButton")
  frame.TitleContainer:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then
      frame:StartMoving()
      frame:SetAlpha(0.5)
    end
  end)
  frame.TitleContainer:SetScript("OnMouseUp", function(_, button)
    if button == "LeftButton" then
      frame:StopMovingOrSizing()
      frame:SetAlpha(1)
    end
  end)
  frame.resizeHandle = createResizeHandle(frame)
  local container = createAceContainer(frame)
  frame.container = container
  frame.TabSystem, frame.tabs = createTabs(frame, L["healthBars_tab_label"], L["fonts_tab_label"], L["modules_tab_label"], L["colors_tab_label"], L["profiles_tab_label"])

  frame.tabs[L["healthBars_tab_label"]]:HookScript("OnClick", function()
    clearFrame(frame)
    ACD:Open("HealthBarColor_HealthBars_Tab", container)
  end)

  frame.tabs[L["fonts_tab_label"]]:HookScript("OnClick", function()
    clearFrame(frame)
    ACD:Open("HealthBarColor_Fonts_Tab", container)
  end)
  if not self:IsModuleEnabled("Font_player") then
    frame.tabs[L["fonts_tab_label"]]:Hide()
  end

  frame.tabs[L["modules_tab_label"]]:HookScript("OnClick", function()
    clearFrame(frame)
    ACD:Open("HealthBarColor_Modules_Tab", container)
  end)

  frame.tabs[L["colors_tab_label"]]:HookScript("OnClick", function()
    clearFrame(frame)
    ACD:Open("HealthBarColor_Colors_Tab", container)
  end)

  frame.tabs[L["profiles_tab_label"]]:HookScript("OnClick", function()
    clearFrame(frame)
    ACD:Open("HealthBarColor_Profiles_Tab", container)
  end)

  frame:SetScript("OnEvent", frame.Hide)
  frame:HookScript("OnShow", function()
      frame.TabSystem:SetTab(1)
      ACD:Open("HealthBarColor_HealthBars_Tab", container)
      frame:RegisterEvent("PLAYER_REGEN_DISABLED")
  end)
  frame:HookScript("OnHide",function()
      clearFrame(frame)
      frame:UnregisterEvent("PLAYER_REGEN_DISABLED")
  end)
  applySkin(frame)
  frame.TabSystem:SetTab(1)
  return frame
end

function addon:UpdateOptionsFrameTabs()
  if not frame then
    return
  end
  --[[
    Used to hide the Font tab when the module is disabled.
    /:Hide() & :Show() will update the tabs anchors
  ]]
  if not self:IsModuleEnabled("Font_player") then
    frame.tabs[L["fonts_tab_label"]]:Hide()
  else
    frame.tabs[L["fonts_tab_label"]]:Show()
  end
  local prevTab = frame.TabSystem:GetTabButton(1)
  for i=2, #frame.TabSystem.tabs do
    local tab = frame.TabSystem:GetTabButton(i)
    if tab:IsShown() then
      tab:ClearAllPoints()
      tab:SetPoint("LEFT", prevTab, "RIGHT", 0, 0)
      prevTab = tab
    end
  end
end

function addon:UpdateOptionsFrame()
  if not frame then
    return
  end
  self:UpdateOptionsFrameTabs()
end
