-------------------------------------------------------------------------------
-- test_label.lua — hiding "Haul:" / "Lifetime:" in the haul window
-------------------------------------------------------------------------------
local H = dofile(TESTS_DIR .. "/wow_stub.lua")

local FILES = H.tocFiles()
local NS

local function slash(msg) SlashCmdList["PICKPOCKETTRACKER"](msg) end
local function text() return NS.UI.textFontString:GetText() or "" end

NS = H.newEnv(FILES)
NS.Events:OnEvent("PLAYER_LOGIN")
NS.Data:SetChatLogItems(false)

H.section("the label shows by default")
H.check("on by default", NS.Data:ShouldShowLabel() == true)
H.check("Haul: shown", text():find("Haul: ", 1, true) == 1)

H.section("/pp label off hides it, before the options panel was ever opened")
slash("label off")
H.check("saved", NS.Data:ShouldShowLabel() == false)
H.check("no Haul:", text():find("Haul", 1, true) == nil)
H.check("amount still shown", #text() > 0)
NS.Data:SetShowLifetimeHaul(true)
NS.UI:UpdateDisplay()
H.check("no Lifetime: either", text():find("Lifetime", 1, true) == nil)
NS.Data:SetShowLifetimeHaul(false)
NS.UI:UpdateDisplay()

H.section("the options checkbox")
NS.Options:Toggle()
local box
for _, cb in ipairs(NS.Options.checkboxes) do
  if cb.text and cb.text:GetText() == "Show Window Label" then box = cb end
end
H.check("checkbox built", box ~= nil)
H.check("checkbox unticked to match", box:GetChecked() == false)
slash("label on")
box:SetChecked(true)
box:GetScript("OnClick")(box)
H.check("ticking it shows the label", text():find("Haul: ", 1, true) == 1)
slash("label off")
H.check("slash command unticks it", box:GetChecked() == false)
slash("label on")
H.check("slash command ticks it", box:GetChecked() == true)
H.check("Haul: back", text():find("Haul: ", 1, true) == 1)

H.section("bad argument explains usage")
slash("label maybe")
H.check("usage printed", H.chatHas("Usage: /pp label"))
H.check("unchanged", NS.Data:ShouldShowLabel() == true)

H.section("the setting survives a reload")
slash("label off")
NS = H.reload(FILES)
NS.Events:OnEvent("PLAYER_LOGIN")
H.check("still hidden", NS.Data:ShouldShowLabel() == false)
H.check("hidden at login", text():find("Haul", 1, true) == nil)

H.report()
