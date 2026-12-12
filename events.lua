-------------------------------------------------------------------------------
-- events.lua — Central event hub
-- Registers all WoW events in one place and routes them to the appropriate
-- module. Keeps individual modules decoupled from the event system.
--
-- Non-rogue characters get a minimal load: only PLAYER_LOGIN fires to
-- initialize the account DB (so /pp account stats still work), but no
-- tracking events are registered and no UI is created.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Events = {}
NS.Events.inCombat = false

local CreateFrame     = CreateFrame
local UnitGUID        = UnitGUID
local UnitAffectingCombat = UnitAffectingCombat
local string_format   = string.format

local eventFrame = CreateFrame("Frame")

--- True when combat visibility rules should hide tracking windows right now.
function NS.Events:ShouldHideForCombat()
  return self.inCombat and NS.Data and NS.Data:ShouldHideInCombat()
end

function NS.Events:Register()
  -- Always register PLAYER_LOGIN so we can check class and init account DB
  eventFrame:RegisterEvent("PLAYER_LOGIN")

  eventFrame:SetScript("OnEvent", function(_, event, ...)
    NS.Events:OnEvent(event, ...)
  end)
end

-------------------------------------------------------------------------------
-- Router
-------------------------------------------------------------------------------

local handlers = {}

function NS.Events:OnEvent(event, ...)
  local fn = handlers[event]
  if fn then fn(self, ...) end
end

--- Register rogue-only tracking events after class check passes.
local function RegisterTrackingEvents()
  -- Pick Pocket is only ever cast by the player, so let the client drop every
  -- other unit's casts (party, raid, nameplates) before they reach Lua.
  if eventFrame.RegisterUnitEvent then
    eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  else
    eventFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
  end
  eventFrame:RegisterEvent("PLAYER_MONEY")
  eventFrame:RegisterEvent("CHAT_MSG_LOOT")
  eventFrame:RegisterEvent("MERCHANT_SHOW")
  eventFrame:RegisterEvent("MERCHANT_CLOSED")
  eventFrame:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
  eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
  eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  -- Lockbox gold: LOOT_READY covers fast auto-loot, where the loot can be
  -- taken before LOOT_OPENED is delivered.
  eventFrame:RegisterEvent("LOOT_READY")
  eventFrame:RegisterEvent("LOOT_OPENED")
  eventFrame:RegisterEvent("LOOT_CLOSED")
end

-------------------------------------------------------------------------------
-- PLAYER_LOGIN — one-time init
-------------------------------------------------------------------------------

handlers.PLAYER_LOGIN = function()
  NS.Data:Initialize()

  -- Account DB always initializes (for account-wide stats on any character)
  if NS.Stats then NS.Stats:Initialize() end

  -- Register the add-on panel in Blizzard's Settings UI for all characters
  if NS.Options then NS.Options:RegisterBlizzardOptions() end

  -- Non-rogues: minimal load, no UI, no tracking
  if not NS.Data:IsRogue() then
    NS.Utils:PrintInfo(string_format("v%s loaded (non-rogue — tracking disabled, /pp account for stats).",
      NS.Config.VERSION))
    return
  end

  -- Rogue: full initialization
  RegisterTrackingEvents()

  -- Seed combat state in case we log in while already in combat
  NS.Events.inCombat = UnitAffectingCombat and UnitAffectingCombat("player") and true or false

  NS.Tracking:Initialize()
  -- Items:Initialize clears session items (consistent with sessionGold reset)
  NS.Items:Initialize()
  if NS.Lockbox then NS.Lockbox:Initialize() end
  if NS.Leftover then NS.Leftover:Initialize() end

  if NS.Coins then
    NS.Coins:Initialize()
    NS.Coins:UpdateVisibility()
  end

  if NS.Options then NS.Options:RegisterDialogs() end

  NS.UI:Initialize()

  if NS.Minimap then
    NS.Minimap:Create(function()
      NS.Data:SetHidden(not NS.Data:IsHidden())
      NS.UI:UpdateVisibility()
    end)
  end

  NS.Utils:PrintInfo(string_format("v%s loaded. Type /pp for options.", NS.Config.VERSION))
end

-------------------------------------------------------------------------------
-- Pick Pocket cast succeeded
-------------------------------------------------------------------------------

handlers.UNIT_SPELLCAST_SUCCEEDED = function(_, unit, _, spellID)
  if unit ~= "player" or spellID ~= NS.Config.PICK_POCKET_SPELL_ID then return end
  NS.Tracking:OnPickPocketCast()
  if NS.Leftover then NS.Leftover:OnPickPocketCast() end
  if NS.Coins then NS.Coins:OnPickPocketCast() end
end

-------------------------------------------------------------------------------
-- Gold change
-------------------------------------------------------------------------------

handlers.PLAYER_MONEY = function()
  if NS.Tracking:OnMoneyChanged() > 0 then
    NS.UI:UpdateDisplay()
  end
end

-------------------------------------------------------------------------------
-- Item loot — parse CHAT_MSG_LOOT for item link + quantity
-- Args: message, playerName, ..., senderGUID (arg 12)
-------------------------------------------------------------------------------

handlers.CHAT_MSG_LOOT = function(_, msg, _, _, _, _, _, _, _, _, _, _, senderGUID)
  -- Cheap check first: in a group this fires for everyone's loot, and
  -- almost none of it lands inside a pickpocket window or comes from a
  -- corpse with pickpocket loot left on it.
  local inWindow = NS.Tracking:IsInDetectionWindow()
  local leftover = not inWindow and NS.Leftover and NS.Leftover:IsLooting()
  local lockbox  = not inWindow and not leftover and NS.Lockbox and NS.Lockbox:IsLooting()
  if not inWindow and not leftover and not lockbox then return end

  local myGUID = UnitGUID("player")
  if senderGUID and myGUID and senderGUID ~= myGUID then return end

  local itemLink = msg:match("|H(item:%d+.-)|h")
  if not itemLink then return end

  itemLink = "|H" .. itemLink .. "|h"
  -- Tolerate the sentence-ending period in LOOT_ITEM_SELF_MULTIPLE
  -- ("You receive loot: [Item]x3.") as well as a bare "...x3".
  local quantity = tonumber(msg:match("x(%d+)[%s%.]*$")) or 1

  if leftover then
    NS.Leftover:OnItemLooted(itemLink, quantity)
    return
  end
  if lockbox then
    -- From a junkbox? Held until the bags show the box was opened.
    NS.Lockbox:HoldItem(NS.Items:ExtractItemID(itemLink), quantity)
    return
  end
  if NS.Leftover then NS.Leftover:OnWindowItem(NS.Items:ExtractItemID(itemLink), quantity) end
  NS.Items:OnLootReceived(itemLink, quantity)
end

-------------------------------------------------------------------------------
-- Loot window — gold from pickpocketed lockboxes
-------------------------------------------------------------------------------

handlers.LOOT_READY = function()
  if NS.Lockbox  then NS.Lockbox:OnLootOpened() end
  if NS.Leftover then NS.Leftover:OnLootOpened() end
end
handlers.LOOT_OPENED = handlers.LOOT_READY

handlers.LOOT_CLOSED = function()
  if NS.Lockbox  then NS.Lockbox:OnLootClosed() end
  if NS.Leftover then NS.Leftover:OnLootClosed() end
end

-------------------------------------------------------------------------------
-- Vendor open/close — snapshot + autosell
-------------------------------------------------------------------------------

handlers.MERCHANT_SHOW = function()
  NS.Items:OnMerchantShow()
  -- Start autosell queue if enabled (sells items one at a time)
  NS.Items:StartAutoSell()
end

handlers.MERCHANT_CLOSED = function()
  NS.Items:OnMerchantClosed()
  NS.UI:UpdateDisplay()
end

-------------------------------------------------------------------------------
-- Currency change — Coins of Air tracking
-------------------------------------------------------------------------------

handlers.CURRENCY_DISPLAY_UPDATE = function()
  if NS.Coins and NS.Data:ShouldTrackCoins() then
    NS.Coins:OnCurrencyChanged()
  end
end

-------------------------------------------------------------------------------
-- Combat state — hide tracking windows if the user opted in
-------------------------------------------------------------------------------

local function ApplyCombatVisibility()
  if NS.UI    then NS.UI:UpdateVisibility() end
  if NS.Coins then NS.Coins:UpdateVisibility() end
end

handlers.PLAYER_REGEN_DISABLED = function()
  NS.Events.inCombat = true
  ApplyCombatVisibility()
end

handlers.PLAYER_REGEN_ENABLED = function()
  NS.Events.inCombat = false
  ApplyCombatVisibility()
end
