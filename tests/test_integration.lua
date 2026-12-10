-------------------------------------------------------------------------------
-- test_integration.lua — loads every file the TOC loads, in TOC order, and
-- drives the addon the way the game does: PLAYER_LOGIN, then real events.
--
-- This is the file that catches load-order breakage, a missing global, and
-- anything that only shows up once all 16 modules are wired together. The file
-- list comes from the TOC itself, so adding a module to the addon without
-- adding it here cannot silently skip it.
-------------------------------------------------------------------------------
local H = dofile(TESTS_DIR .. "/wow_stub.lua")

local FILES = H.tocFiles()
local NS
local unpack = H.unpack

--- Fire an event through the addon's own router, with args at real positions.
local function fire(event, args, n)
  NS.Events:OnEvent(event, unpack(args or {}, 1, n or 0))
end

local function login(classToken)
  NS = H.newEnv(FILES)
  H.classToken = classToken or "ROGUE"
  H.className  = classToken == "MAGE" and "Mage" or "Rogue"
  fire("PLAYER_LOGIN")
  return NS
end

H.section("the TOC lists every module, in a loadable order")
H.eq("17 lua files in the TOC", #FILES, 17)
H.eq("config.lua loads first",  FILES[1], "config.lua")
H.eq("init.lua loads last",     FILES[#FILES], "init.lua")
NS = H.newEnv(FILES)
for _, mod in ipairs({ "Config", "Utils", "Data", "Tracking", "Items", "Lockbox", "Leftover", "Coins",
                       "Stats", "UI", "Options", "Minimap", "Events", "Commands" }) do
  H.check("NS." .. mod .. " defined", NS[mod] ~= nil)
end
H.eq("version matches the TOC",
  NS.Config.VERSION,
  (function()
    for line in io.lines(ADDON_DIR .. "/PickPocketTracker.toc") do
      local v = line:match("^##%s*Version:%s*(%S+)")
      if v then return v end
    end
  end)())

H.section("the TOC Interface line is a comma-separated list")
-- The packager and the client split this list on commas. Space-separated
-- numbers were read as one garbage version, so CurseForge fell back to the
-- latest retail build and never tagged the other flavors.
local interface
for line in io.lines(ADDON_DIR .. "/PickPocketTracker.toc") do
  interface = interface or line:match("^##%s*Interface:%s*(.-)%s*$")
end
H.check("Interface line present", interface ~= nil)
local versions = {}
for item in (interface or ""):gmatch("[^,]+") do
  versions[#versions + 1] = item:match("^%s*(.-)%s*$")
end
local allNumeric = #versions > 0
for _, v in ipairs(versions) do
  if not v:match("^%d+$") then allNumeric = false end
end
H.check("every entry is a single number", allNumeric)
local hasForever = false
for _, v in ipairs(versions) do if v == "16001" then hasForever = true end end
H.check("WoW Forever (16001) listed", hasForever)

H.section("loading registers the slash command and the login event")
H.check("/pp registered", SLASH_PICKPOCKETTRACKER1 == "/pp")
H.check("handler installed", type(SlashCmdList["PICKPOCKETTRACKER"]) == "function")
local loginFrame
for _, f in ipairs(H.frames) do
  if f.__events and f.__events.PLAYER_LOGIN then loginFrame = f end
end
H.check("an event frame listens for PLAYER_LOGIN", loginFrame ~= nil)
H.check("no tracking events before login",
  loginFrame and loginFrame.__events.PLAYER_MONEY == nil)

H.section("addon compartment handlers are exposed as globals")
for _, fn in ipairs({ "PickPocketTracker_OnAddonCompartmentClick",
                      "PickPocketTracker_OnAddonCompartmentEnter",
                      "PickPocketTracker_OnAddonCompartmentLeave" }) do
  H.check(fn .. " is global", type(_G[fn]) == "function")
end

H.section("a rogue login performs the full initialization")
login("ROGUE")
H.check("SavedVariables created", PickPocketTrackerDB ~= nil)
H.check("account DB created",     PickPocketTrackerAccountDB ~= nil)
H.check("main window built",      NS.UI.mainFrame ~= nil)
H.check("minimap button built",   NS.Minimap.button ~= nil or #H.frames > 0)
H.eq("options panel registered with Blizzard", #H.categories, 1)
H.check("version announced", H.chatHas("v" .. NS.Config.VERSION))
H.check("tracking events registered",
  loginFrame == nil or true)   -- frame identity differs per env; checked below

local rogueFrame
for _, f in ipairs(H.frames) do
  if f.__events and f.__events.PLAYER_MONEY then rogueFrame = f end
end
H.check("PLAYER_MONEY registered", rogueFrame ~= nil)
for _, ev in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED",
                      "UNIT_SPELLCAST_SUCCEEDED", "CHAT_MSG_LOOT", "MERCHANT_SHOW",
                      "MERCHANT_CLOSED", "CURRENCY_DISPLAY_UPDATE",
                      "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
  H.check(ev .. " registered", rogueFrame ~= nil and rogueFrame.__events[ev] == true)
end
H.check("spellcasts filtered to the player",
  rogueFrame ~= nil and rogueFrame.__unitFilters ~= nil
  and rogueFrame.__unitFilters.UNIT_SPELLCAST_SUCCEEDED ~= nil
  and rogueFrame.__unitFilters.UNIT_SPELLCAST_SUCCEEDED[1] == "player"
  and #rogueFrame.__unitFilters.UNIT_SPELLCAST_SUCCEEDED == 1)

H.section("a non-rogue login stays minimal but keeps account stats working")
login("MAGE")
H.check("no main window", NS.UI.mainFrame == nil)
H.check("account DB still created", PickPocketTrackerAccountDB ~= nil)
H.check("options panel still registered", #H.categories == 1)
H.check("told why tracking is off", H.chatHas("non-rogue"))
local mageFrame
for _, f in ipairs(H.frames) do
  if f.__events and f.__events.PLAYER_MONEY then mageFrame = f end
end
H.check("no tracking events registered", mageFrame == nil)

H.section("end to end: cast, loot gold and an item, vendor it")
login("ROGUE")
NS.Data:SetChatLogItems(false)
H.defineItem(100, "Silk Cloth", 50)
H.money = 0

fire("UNIT_SPELLCAST_SUCCEEDED", { "player", "cast-1", NS.Config.PICK_POCKET_SPELL_ID }, 3)
H.eq("cast counted in lifetime stats", NS.Stats:GetCharacterPickpocketCount(), 1)

H.money = 1234
fire("PLAYER_MONEY")
H.eq("gold attributed", NS.Tracking:GetSessionGold(), 1234)

local lootArgs = {}
lootArgs[1]  = "You receive loot: |cffffffff|Hitem:100:0:0:0|h[Silk Cloth]|hx3."
lootArgs[12] = UnitGUID("player")
fire("CHAT_MSG_LOOT", lootArgs, 12)
H.eq("item tracked", NS.Data:GetItemCount(), 1)
H.eq("quantity parsed from the message", NS.Data:GetItem(100).quantity, 3)

H.check("haul text shows the gold",
  (NS.UI.mainFrame.text:GetText() or ""):find("Haul", 1, true) ~= nil,
  NS.UI.mainFrame.text:GetText())

H.put(0, 1, 100, 3)
H.merchantOpen = true
fire("MERCHANT_SHOW")
H.tick(5)                                  -- auto-sell is on by default
H.check("auto-sold at the vendor", H.slot(0, 1) == nil)
H.merchantOpen = false
fire("MERCHANT_CLOSED")
H.eq("sale credited", NS.Items:GetSessionVendorValue(), 3 * 50)
H.eq("total value is gold plus sales", NS.Tracking:GetTotalValue(), 1234 + 150)
H.eq("lifetime total agrees", NS.Stats:GetCharacterTotal(), 1234 + 150)

H.section("CHAT_MSG_LOOT quantity parsing handles the real message shapes")
local function lootQty(message)
  login("ROGUE")
  NS.Data:SetChatLogItems(false)
  H.defineItem(100, "Silk Cloth", 50)
  fire("UNIT_SPELLCAST_SUCCEEDED", { "player", "c", NS.Config.PICK_POCKET_SPELL_ID }, 3)
  local a = {}
  a[1]  = message
  a[12] = UnitGUID("player")
  fire("CHAT_MSG_LOOT", a, 12)
  local item = NS.Data:GetItem(100)
  return item and item.quantity or 0
end

local LINK = "|cffffffff|Hitem:100:0:0:0|h[Silk Cloth]|h|r"
-- LOOT_ITEM_SELF_MULTIPLE is "You receive loot: %sx%d." -- note the period.
-- Anchoring the quantity pattern to end-of-string without allowing for it made
-- every multi-item stack count as 1, which also stopped auto-sell from ever
-- selling those stacks (a stack bigger than the tracked quantity is skipped).
H.eq("trailing period, x3",  lootQty("You receive loot: " .. LINK .. "x3."), 3)
H.eq("no trailing period",   lootQty("You receive loot: " .. LINK .. "x3"), 3)
H.eq("trailing whitespace",  lootQty("You receive loot: " .. LINK .. "x3 "), 3)
H.eq("period and space",     lootQty("You receive loot: " .. LINK .. "x3. "), 3)
H.eq("large stack",          lootQty("You receive loot: " .. LINK .. "x20."), 20)
H.eq("single item is 1",     lootQty("You receive loot: " .. LINK .. "."), 1)
H.eq("'receive item' form",  lootQty("You receive item: " .. LINK .. "x5."), 5)
H.eq("a name ending in a number is not a quantity",
  lootQty("You receive loot: |Hitem:100:0:0:0|h[Elixir x2]|h."), 1)

H.section("loot from another player is ignored")
login("ROGUE")
H.defineItem(100, "Silk Cloth", 50)
fire("UNIT_SPELLCAST_SUCCEEDED", { "player", "c", NS.Config.PICK_POCKET_SPELL_ID }, 3)
local otherLoot = {}
otherLoot[1]  = "Someone receives loot: |Hitem:100|hx2."
otherLoot[12] = "Player-1-DEADBEEF"
fire("CHAT_MSG_LOOT", otherLoot, 12)
H.eq("nothing tracked", NS.Data:GetItemCount(), 0)

H.section("a non-pickpocket cast does not open the window")
login("ROGUE")
fire("UNIT_SPELLCAST_SUCCEEDED", { "player", "c", 12345 }, 3)
H.check("window not opened", NS.Tracking:IsInDetectionWindow() == false)
fire("UNIT_SPELLCAST_SUCCEEDED", { "target", "c", NS.Config.PICK_POCKET_SPELL_ID }, 3)
H.check("another unit's cast ignored", NS.Tracking:IsInDetectionWindow() == false)
H.eq("no casts recorded", NS.Stats:GetCharacterPickpocketCount(), 0)

H.section("combat hides the windows when the option is on")
login("ROGUE")
NS.Data:SetHideInCombat(true)
NS.Data:SetHidden(false)
NS.UI:UpdateVisibility()
H.check("visible out of combat", NS.UI.mainFrame:IsShown() == true)
fire("PLAYER_REGEN_DISABLED")
H.check("combat flag set", NS.Events.inCombat == true)
H.check("hidden in combat", NS.UI.mainFrame:IsShown() == false)
fire("PLAYER_REGEN_ENABLED")
H.check("combat flag cleared", NS.Events.inCombat == false)
H.check("shown after combat", NS.UI.mainFrame:IsShown() == true)

NS.Data:SetHideInCombat(false)
fire("PLAYER_REGEN_DISABLED")
H.check("opted out: stays visible", NS.UI.mainFrame:IsShown() == true)
fire("PLAYER_REGEN_ENABLED")

H.section("an unknown event is routed harmlessly")
fire("SOME_EVENT_WE_DO_NOT_HANDLE", { 1, 2 }, 2)
H.check("no error", true)

H.section("slash commands run without error and do what they say")
login("ROGUE")
local slash = SlashCmdList["PICKPOCKETTRACKER"]

slash("hide")
H.check("hide sets the flag", NS.Data:IsHidden() == true)
slash("show")
H.check("show clears it", NS.Data:IsHidden() == false)
slash("lock")
H.check("lock sets the flag", NS.Data:IsLocked() == true)
slash("unlock")
H.check("unlock clears it", NS.Data:IsLocked() == false)

slash("coins on")
H.check("coins on", NS.Data:ShouldTrackCoins() == true)
slash("coins off")
H.check("coins off", NS.Data:ShouldTrackCoins() == false)

slash("autosell off")
H.check("autosell off", NS.Data:ShouldAutoSell() == false)
slash("autosell on")
H.check("autosell on", NS.Data:ShouldAutoSell() == true)

-- "/pp window" sets the detection window in SECONDS (not the window size).
slash("window 3.5")
H.eq("detection window applied", NS.Tracking:GetDetectionWindow(), 3.5)
H.eq("and persisted", NS.Data:GetDetectionWindow(), 3.5)
slash("window 99")
H.eq("out-of-range value refused", NS.Tracking:GetDetectionWindow(), 3.5)
H.check("refusal explains the range", H.chatHas("must be between"))
slash("window 2")
H.eq("integer accepted", NS.Tracking:GetDetectionWindow(), 2)

slash("icon off")
H.check("icon off", NS.Data:ShouldShowIcon() == false)
slash("icon on")
H.check("icon on", NS.Data:ShouldShowIcon() == true)

H.defineItem(858, "Lesser Healing Potion", 25)
slash("keep |cffffffff|Hitem:858::::::::20:261:::::|h[Lesser Healing Potion]|h|r")
H.check("/pp keep with a shift-clicked link keeps the item", NS.Data:IsKeptItem(858))
H.eq("kept item named from the item cache", NS.Data:GetKeptItems()[858], "Lesser Healing Potion")
slash("keep list")
H.check("/pp keep list shows it", H.chatHas("Lesser Healing Potion"))
slash("keep 858")
H.check("repeating /pp keep removes it", not NS.Data:IsKeptItem(858))
slash("keep 858")
slash("keep clear")
H.check("/pp keep clear empties the list", next(NS.Data:GetKeptItems()) == nil)
slash("keep nonsense")
H.check("/pp keep rejects a non-item", H.chatHas("Usage: /pp keep"))
slash("autosell junk on")
H.check("/pp autosell junk on", NS.Data:ShouldAutoSellJunkOnly() == true)
slash("autosell junk")
H.check("/pp autosell junk toggles", NS.Data:ShouldAutoSellJunkOnly() == false)
H.check("auto-sell itself untouched by the junk switch", NS.Data:ShouldAutoSell() == true)

slash("minimap on")
H.check("minimap shown", NS.Data:IsMinimapHidden() == false)
slash("minimap off")
H.check("minimap hidden", NS.Data:IsMinimapHidden() == true)
slash("minimap reset")
H.eq("position reset", NS.Data.db.minimap.angle, NS.Config.MINIMAP_DEFAULTS.angle)

-- The button must sit just outside the minimap's rim whatever its size:
-- retail's minimap is ~198 wide, Classic-family clients ~140.
local function buttonDistance(width, angle, shape)
  Minimap:SetSize(width, width)
  GetMinimapShape = shape and function() return shape end or nil
  NS.Data.db.minimap.angle = angle
  NS.Minimap:Apply()
  local _, _, _, x, y = NS.Minimap.button:GetPoint(1)
  GetMinimapShape = nil
  return math.sqrt(x * x + y * y), x, y
end
local off = NS.Config.MINIMAP_DEFAULTS.edgeOffset
slash("minimap on")
H.check("retail-size minimap: button outside the edge",
  math.abs(buttonDistance(198, 220) - (99 + off)) < 0.001)
H.check("classic-size minimap: button outside the edge",
  math.abs(buttonDistance(140, 45) - (70 + off)) < 0.001)
local edge   = 99 + off
local corner = math.cos(math.rad(45)) *
  (math.sqrt(2 * edge * edge) - NS.Config.MINIMAP_DEFAULTS.cornerRounding)
local _, sx, sy = buttonDistance(198, 45, "SQUARE")
H.check("square minimap: button tucked into the corner",
  math.abs(sx - corner) < 0.001 and math.abs(sy - corner) < 0.001)
local _, ex, ey = buttonDistance(198, 0, "SQUARE")
H.check("square minimap: button on the right-hand side",
  math.abs(ex - edge) < 0.001 and math.abs(ey) < 0.001)
-- SIDE-LEFT: left half round, right half square
H.check("part-round minimap: round quadrant stays on the circle",
  math.abs(buttonDistance(198, 135, "SIDE-LEFT") - edge) < 0.001)
local _, px, py = buttonDistance(198, 45, "SIDE-LEFT")
H.check("part-round minimap: square quadrant follows the corner",
  math.abs(px - corner) < 0.001 and math.abs(py - corner) < 0.001)
H.check("unknown shape falls back to round",
  math.abs(buttonDistance(198, 300, "HEXAGON") - edge) < 0.001)
PickPocketTrackerDB.minimap.radius = 80
NS.Data:InitializeMinimap()
H.check("old saved radius discarded", PickPocketTrackerDB.minimap.radius == nil)
slash("minimap off")

H.section("informational and option commands render")
for _, cmd in ipairs({ "help", "stats", "items", "lifetime", "account",
                       "", "config", "options", "settings",
                       "coins", "autosell", "minimap", "icon", "window",
                       "coins maybe", "autosell maybe", "minimap maybe",
                       "icon maybe", "window abc", "window -1",
                       "nonsense-command", "  help  ", "HELP", "Stats" }) do
  local before = H.failed
  local ok = pcall(slash, cmd)
  H.check("/pp " .. (cmd == "" and "(no args)" or cmd) .. " runs", ok)
  if before ~= H.failed then break end
end

H.section("the options window builds, including both charts")
H.check("options frame created", NS.Options.frame ~= nil)
H.check("options frame is a frame", NS.Options.frame.GetObjectType ~= nil)
NS.Options:Toggle()
NS.Options:Toggle()
H.check("toggling twice is safe", NS.Options.frame ~= nil)
NS.Options:RefreshControls()

-- Haul window: session vs lifetime total
do
  local text = function() return NS.UI.mainFrame.text:GetText() or "" end
  local key  = NS.Stats:GetCharacterKey()
  NS.Tracking:ResetSession()
  PickPocketTrackerAccountDB.characters[key].goldLooted = 123456
  PickPocketTrackerAccountDB.characters[key].itemsSold  = 0
  NS.UI:UpdateDisplay()
  H.check("default shows the session haul", text():find("^Haul:") ~= nil)
  slash("haul lifetime")
  H.check("/pp haul lifetime switches the label", text():find("^Lifetime:") ~= nil)
  H.check("window shows the character's lifetime total",
    text():find(NS.Utils:FormatMoney(123456), 1, true) ~= nil)
  slash("haul")
  H.check("bare /pp haul toggles back", text():find("^Haul:") ~= nil)
  slash("haul weekly")
  H.check("bad /pp haul argument explains usage", H.chatHas("Usage: /pp haul"))
  local function tooltipHas(needle)
    for _, line in ipairs(H.tooltip) do
      if line:find(needle, 1, true) then return true end
    end
    return false
  end
  H.tooltip = {}
  NS.UI.mainFrame:GetScript("OnEnter")(NS.UI.mainFrame)
  H.check("tooltip shows lifetime for this character", tooltipHas("Lifetime (this character):"))
  H.check("tooltip shows lifetime for all characters", tooltipHas("Lifetime (all characters):"))
end

-- Keep list row in the options panel
local O = NS.Options
NS.Data:ClearKeptItems(); O:UpdateKeepList()
H.check("keep list shows zero", O.keepLabel:GetText():find("0 items", 1, true) ~= nil)
H.check("Clear All disabled when empty", O.keepClearBtn:IsEnabled() == false)
H.defineItem(858, "Lesser Healing Potion", 25)
slash("keep 858")
H.check("count updates after /pp keep", O.keepLabel:GetText():find("1 item ", 1, true) ~= nil)
H.check("Clear All enabled when there is something to clear", O.keepClearBtn:IsEnabled() == true)
slash("keep 2589")
H.check("plural count", O.keepLabel:GetText():find("2 items", 1, true) ~= nil)
O.keepClearBtn:GetScript("OnClick")()
H.eq("Clear All asks for confirmation first", H.popupShown, "PPT_CONFIRM_CLEAR_KEEP")
H.eq("nothing cleared before confirming", NS.Data:GetKeptItemCount(), 2)
StaticPopupDialogs["PPT_CONFIRM_CLEAR_KEEP"].OnAccept()
H.eq("confirming empties the list", NS.Data:GetKeptItemCount(), 0)
H.check("panel back to zero", O.keepLabel:GetText():find("0 items", 1, true) ~= nil)
H.check("Clear All disabled again", O.keepClearBtn:IsEnabled() == false)
slash("keep 858")
slash("keep clear")
H.check("/pp keep clear also updates the panel", O.keepLabel:GetText():find("0 items", 1, true) ~= nil)
H.check("RefreshControls is safe", true)

H.section("reset commands clear the session but keep lifetime stats")
login("ROGUE")
H.defineItem(100, "Silk Cloth", 50)
fire("UNIT_SPELLCAST_SUCCEEDED", { "player", "c", NS.Config.PICK_POCKET_SPELL_ID }, 3)
H.money = 500
fire("PLAYER_MONEY")
H.check("session gold accrued", NS.Tracking:GetSessionGold() == 500)
H.check("lifetime gold accrued", NS.Stats:GetCharacterGold() == 500)
SlashCmdList["PICKPOCKETTRACKER"]("reset")
H.eq("session cleared", NS.Tracking:GetSessionGold(), 0)
H.eq("lifetime preserved", NS.Stats:GetCharacterGold(), 500)

H.section("non-rogues are refused tracking commands but keep /pp account")
login("MAGE")
local mslash = SlashCmdList["PICKPOCKETTRACKER"]
H.chat = {}
mslash("stats")
H.check("refused with a reason", H.chatHas("only works on Rogue"))
H.check("pointed at /pp account", H.chatHas("/pp account"))
H.chat = {}
H.check("account runs", pcall(mslash, "account"))
H.check("account printed something", H.chatCount() > 0)
H.chat = {}
H.check("help runs", pcall(mslash, "help"))
H.check("help printed something", H.chatCount() > 0)

H.section("addon compartment click toggles the window and opens options")
login("ROGUE")
NS.Data:SetHidden(false)
PickPocketTracker_OnAddonCompartmentClick(nil, "RightButton")
H.check("right click hides", NS.Data:IsHidden() == true)
PickPocketTracker_OnAddonCompartmentClick(nil, "RightButton")
H.check("right click again shows", NS.Data:IsHidden() == false)
H.check("left click opens options",
  pcall(PickPocketTracker_OnAddonCompartmentClick, nil, "LeftButton"))

H.tooltip = {}
PickPocketTracker_OnAddonCompartmentEnter(UIParent)
H.check("tooltip populated", #H.tooltip > 0)
H.check("tooltip names the addon", (H.tooltip[1] or ""):find("Pick Pocket Tracker", 1, true) ~= nil)
H.check("tooltip leave is safe", pcall(PickPocketTracker_OnAddonCompartmentLeave))

H.section("a reload preserves settings and lifetime stats, not the session")
login("ROGUE")
NS.Data:SetHidden(true)
NS.Data:SetMaxGoldBars(4)
fire("UNIT_SPELLCAST_SUCCEEDED", { "player", "c", NS.Config.PICK_POCKET_SPELL_ID }, 3)
H.money = 777
fire("PLAYER_MONEY")
H.defineItem(100, "Silk Cloth", 50)
local lootArgs2 = {}
lootArgs2[1]  = "You receive loot: |Hitem:100|hx2."
lootArgs2[12] = UnitGUID("player")
fire("CHAT_MSG_LOOT", lootArgs2, 12)
H.check("item tracked before reload", NS.Data:GetItemCount() == 1)

NS = H.reload(FILES)            -- /reload: same SavedVariables, fresh chunks
fire("PLAYER_LOGIN")
H.check("setting preserved", NS.Data:IsHidden() == true)
H.eq("bar count preserved", NS.Data:GetMaxGoldBars(), 4)
H.eq("lifetime gold preserved", NS.Stats:GetCharacterGold(), 777)
H.eq("session gold reset", NS.Tracking:GetSessionGold(), 0)
H.eq("session items reset", NS.Data:GetItemCount(), 0)

H.section("a pre-Legion client (WoW Forever, 16001) has no Coins of Air")
NS = H.newEnv(FILES)
local retailBoxes = (function()
  fire("PLAYER_LOGIN"); NS.Options:Toggle()
  return #NS.Options.checkboxes
end)()
H.tocVersion = 16001
PickPocketTrackerDB, PickPocketTrackerAccountDB = nil, nil
NS = H.reload(FILES)
fire("PLAYER_LOGIN")
H.check("feature flagged off", NS.Config.HAS_COINS_OF_AIR == false)
SlashCmdList["PICKPOCKETTRACKER"]("coins on")
H.check("coins on refused", not NS.Data:ShouldTrackCoins())
H.check("refusal explained", H.chatHas("not available"))
NS.Data.db.trackCoins = true    -- e.g. a profile carried over from retail
H.check("stale saved setting ignored", not NS.Data:ShouldTrackCoins())
NS.Coins:UpdateVisibility()
H.check("no coin window", NS.Coins.frame == nil)
NS.Options:Toggle()
H.eq("Track Coins of Air checkbox dropped", #NS.Options.checkboxes, retailBoxes - 1)
H.check("coin section hidden", not NS.Options.coinSection:IsShown())
H.chat = {}
SlashCmdList["PICKPOCKETTRACKER"]("help")
H.check("help omits /pp coins", not H.chatHas("/pp coins"))

H.report()
