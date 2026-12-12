-------------------------------------------------------------------------------
-- test_textsize.lua — haul window text size: fit the window, or a fixed size
-------------------------------------------------------------------------------
local H = dofile(TESTS_DIR .. "/wow_stub.lua")

local FILES = H.tocFiles()
local NS

local function login()
  NS = H.newEnv(FILES)
  NS.Events:OnEvent("PLAYER_LOGIN")
  NS.Data:SetChatLogItems(false)
end

local function slash(msg) SlashCmdList["PICKPOCKETTRACKER"](msg) end

--- Width the haul text takes on screen, and the width it may use.
local function widths()
  local d    = NS.Config.UI_DEFAULTS
  local text = NS.UI.textFontString
  local icon = NS.Data:ShouldShowIcon() and (d.iconSize + d.iconGap) or 0
  local free = NS.UI.mainFrame:GetWidth() - d.leftPadding - icon - d.rightPadding
  return text:GetStringWidth() * text:GetScale(), free
end

local function fontSize()
  local _, size = NS.UI.textFontString:GetFont()
  return size
end

-------------------------------------------------------------------------------
H.section("auto: the text fits the window with room to spare")
login()
H.eq("auto by default", NS.Data:GetTextSize(), 0)
local used, free = widths()
H.check("fits", used <= free, string.format("%.1f of %.1f", used, free))
H.check("leaves a margin", used <= free * NS.Config.UI_DEFAULTS.autoFitMargin + 0.001)
H.check("not tiny", used >= free * 0.9)

NS.Tracking.sessionGold = 123456789          -- a long amount
NS.UI:UpdateDisplay()
used, free = widths()
H.check("long amount still fits", used <= free)

-------------------------------------------------------------------------------
H.section("/pp textsize sets a fixed size")
slash("textsize 14")
H.eq("saved", NS.Data:GetTextSize(), 14)
H.eq("font size", fontSize(), 14)
H.eq("no scaling", NS.UI.textFontString:GetScale(), 1)
NS.UI:UpdateDisplay()
H.eq("kept when the haul changes", fontSize(), 14)
NS.UI.mainFrame:SetSize(300, 26)
NS.UI:ScaleTextToFit()                       -- what resizing the window calls
H.eq("kept when the window is resized", fontSize(), 14)
H.eq("still no scaling", NS.UI.textFontString:GetScale(), 1)

H.section("/pp textsize rejects bad sizes")
slash("textsize 40")
H.eq("too big", NS.Data:GetTextSize(), 14)
slash("textsize 2")
H.eq("too small", NS.Data:GetTextSize(), 14)
slash("textsize big")
H.eq("not a number", NS.Data:GetTextSize(), 14)
slash("textsize")
H.eq("no size just reports", NS.Data:GetTextSize(), 14)

H.section("/pp textsize auto goes back to fitting the window")
slash("textsize auto")
H.eq("auto saved", NS.Data:GetTextSize(), 0)
H.eq("base font size again", fontSize(), NS.Config.UI_DEFAULTS.baseFontSize)
used, free = widths()
H.check("fits the resized window", used <= free and used >= free * 0.9)

-------------------------------------------------------------------------------
H.section("the options panel slider and Auto button")
login()
NS.Options:Toggle()
local O = NS.Options
H.check("slider built", O.textSizeSlider ~= nil)
H.check("label says Auto", O.textSizeLabel:GetText():find("Auto") ~= nil)
H.eq("showing auto does not pick a size", NS.Data:GetTextSize(), 0)

O.textSizeSlider:GetScript("OnValueChanged")(O.textSizeSlider, 18)
H.eq("slider sets the size", NS.Data:GetTextSize(), 18)
H.eq("window text follows", fontSize(), 18)
H.check("label shows the size", O.textSizeLabel:GetText():find("18") ~= nil)

slash("textsize 10")
H.eq("slash command moves the slider", O.textSizeSlider:GetValue(), 10)

O:RefreshControls()
H.eq("refreshing the panel keeps the size", NS.Data:GetTextSize(), 10)

H.section("the size is saved across a reload")
NS = H.reload(FILES)
NS.Events:OnEvent("PLAYER_LOGIN")
H.eq("still 10", NS.Data:GetTextSize(), 10)
H.eq("applied at login", fontSize(), 10)

H.report()
