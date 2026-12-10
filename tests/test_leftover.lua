-------------------------------------------------------------------------------
-- test_leftover.lua — pickpocket loot left behind and looted from the corpse
--
-- With a Pick Pocket + Ambush macro the pickpocket loot window can close
-- before it is looted. The game then adds that loot to the mob's corpse, which
-- is looted long after the detection window. Loads the whole addon and drives
-- it with real events.
-------------------------------------------------------------------------------
local H = dofile(TESTS_DIR .. "/wow_stub.lua")

local FILES  = H.tocFiles()
local unpack = H.unpack
local NS

local CLOTH, TRINKET = 100, 101
local MOB   = "Creature-0-1-2-3-4-0000000001"
local MOB2  = "Creature-0-1-2-3-4-0000000002"

local function fire(event, args, n)
  NS.Events:OnEvent(event, unpack(args or {}, 1, n or 0))
end

local function login()
  NS = H.newEnv(FILES)
  fire("PLAYER_LOGIN")
  NS.Data:SetChatLogItems(false)
  H.defineItem(CLOTH, "Silk Cloth", 50)
  H.defineItem(TRINKET, "Shiny Trinket", 300)
  H.merchantOpen = false
  H.autoRunAfters = true
  H.money = 0
  fire("PLAYER_MONEY")
end

local function gainMoney(copper)
  H.money = H.money + copper
  fire("PLAYER_MONEY")
end

local function lootItem(itemID, count)
  local a = {}
  a[1]  = "You receive loot: |Hitem:" .. itemID .. ":0|h[Thing]|h" ..
          (count and count > 1 and ("x" .. count) or "") .. "."
  a[12] = UnitGUID("player")
  fire("CHAT_MSG_LOOT", a, 12)
end

local function cast()
  fire("UNIT_SPELLCAST_SUCCEEDED", { "player", "c", NS.Config.PICK_POCKET_SPELL_ID }, 3)
end

--- Open a loot window with `slots`, run `take` while it is open, close it.
local function lootWindow(slots, take)
  H.loot = slots
  fire("LOOT_READY")
  fire("LOOT_OPENED")
  if take then take() end
  H.loot = {}
  fire("LOOT_CLOSED")
end

local function qty(itemID)
  local d = NS.Data:GetItem(itemID)
  return d and d.quantity or 0
end

-------------------------------------------------------------------------------
H.section("coins left in the pickpocket window are counted from the corpse")
login()
cast()
lootWindow({ { MOB, copper = 1234 }, { MOB, itemID = CLOTH, count = 2 } })   -- Ambush closes it
H.eq("nothing counted at the pickpocket", NS.Tracking:GetSessionGold(), 0)
H.advance(20)                                                               -- the fight
lootWindow({ { MOB, copper = 1234 + 500 }, { MOB, itemID = CLOTH, count = 2 } }, function()
  gainMoney(1734)         -- pickpocket coins plus the mob's own drop, one stack
  lootItem(CLOTH, 2)
end)
H.eq("only the pickpocket coins counted", NS.Tracking:GetSessionGold(), 1234)
H.eq("left-behind items counted", qty(CLOTH), 2)
H.eq("lifetime gold counted", NS.Stats.db.totalGold, 1234)

H.section("looting the same corpse again counts nothing more")
lootWindow({ { MOB, itemID = CLOTH, count = 1 } }, function() lootItem(CLOTH, 1) end)
H.eq("gold unchanged", NS.Tracking:GetSessionGold(), 1234)
H.eq("items unchanged", qty(CLOTH), 2)

-------------------------------------------------------------------------------
H.section("loot taken at the pickpocket is not counted twice")
login()
cast()
lootWindow({ { MOB, copper = 800 }, { MOB, itemID = TRINKET, count = 1 } }, function()
  gainMoney(800)
  lootItem(TRINKET, 1)
end)
H.eq("counted at the pickpocket", NS.Tracking:GetSessionGold(), 800)
H.eq("item counted once", qty(TRINKET), 1)
H.advance(20)
lootWindow({ { MOB, copper = 300 } }, function() gainMoney(300) end)
H.eq("the mob's own coins are not counted", NS.Tracking:GetSessionGold(), 800)

H.section("fast auto-loot: money before the loot window event")
login()
cast()
gainMoney(600)               -- PLAYER_MONEY beats LOOT_READY
lootWindow({ { MOB, copper = 600 } })
H.advance(20)
lootWindow({ { MOB, copper = 250 } }, function() gainMoney(250) end)
H.eq("nothing extra counted", NS.Tracking:GetSessionGold(), 600)

-------------------------------------------------------------------------------
H.section("only part of the pickpocket taken")
login()
cast()
lootWindow({ { MOB, copper = 700 }, { MOB, itemID = CLOTH, count = 3 } }, function()
  gainMoney(700)             -- took the coins, Ambush closed it before the cloth
end)
H.advance(20)
lootWindow({ { MOB, itemID = CLOTH, count = 3 }, { MOB, copper = 90 } }, function()
  lootItem(CLOTH, 3)
  gainMoney(90)
end)
H.eq("gold: only the pickpocket coins", NS.Tracking:GetSessionGold(), 700)
H.eq("cloth counted from the corpse", qty(CLOTH), 3)

-------------------------------------------------------------------------------
H.section("auto-loot: money arrives just after the corpse window closes")
login()
cast()
lootWindow({ { MOB, copper = 400 } })
H.advance(20)
H.autoRunAfters = false
lootWindow({ { MOB, copper = 400 } })
gainMoney(400)
H.runAfters()
H.eq("late money counted", NS.Tracking:GetSessionGold(), 400)
H.autoRunAfters = true

-------------------------------------------------------------------------------
H.section("other corpses and old notes are ignored")
login()
cast()
lootWindow({ { MOB, copper = 500 } })
H.advance(20)
lootWindow({ { MOB2, copper = 900 } }, function() gainMoney(900) end)
H.eq("another mob's corpse", NS.Tracking:GetSessionGold(), 0)
H.advance(NS.Config.LEFTOVER_MAX_AGE + 1)
lootWindow({ { MOB, copper = 500 } }, function() gainMoney(500) end)
H.eq("corpse long gone", NS.Tracking:GetSessionGold(), 0)

H.section("AoE loot: two pickpocketed corpses in one window")
login()
cast()
lootWindow({ { MOB, copper = 200 } })
H.advance(5)
cast()
lootWindow({ { MOB2, copper = 300 } })
H.advance(20)
lootWindow({ { MOB, copper = 260 }, { MOB2, copper = 340 } }, function() gainMoney(600) end)
H.eq("both left-behind amounts counted", NS.Tracking:GetSessionGold(), 500)

H.section("session reset forgets left-behind loot")
login()
cast()
lootWindow({ { MOB, copper = 500 } })
H.advance(20)
NS.Leftover:ResetSession()
lootWindow({ { MOB, copper = 500 } }, function() gainMoney(500) end)
H.eq("nothing counted", NS.Tracking:GetSessionGold(), 0)

H.report()
