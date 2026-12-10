-------------------------------------------------------------------------------
-- leftover.lua — Pickpocket loot left behind and taken from the corpse later
--
-- If the pickpocket loot window is closed before everything is taken (common
-- with a Pick Pocket + Ambush macro, where combat starts straight away), the
-- coins and items left in it are added to the mob's corpse loot. Looting the
-- corpse happens long after the detection window in tracking.lua, so that
-- loot would never be counted.
--
--   1. When the pickpocket loot window opens, the coins and items in it are
--      noted against the mob's GUID, minus anything already received since
--      the cast (fast auto-loot can beat the loot window event).
--   2. Coins and items that arrive inside the detection window are taken off
--      that note, so whatever is left on it was left behind.
--   3. When a loot window opens from a corpse with a note, gold gained while
--      it is open (and just after it closes) is credited, up to the amount
--      left behind; the mob's own coin drop on top of that is not. Items on
--      the note are credited as they are looted, up to the count left behind.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Leftover = {}

local GetTime       = GetTime
local type          = type
local pairs         = pairs
local math_min      = math.min
local math_max      = math.max
local tostring      = tostring
local string_format = string.format

-- Session-only state
--   pending = { [mobGUID] = { copper, items = {[itemID]=count}, at } }
--   cast    = { gold, items = {[itemID]=count}, entry }   (latest Pick Pocket)
--   active  = { entries = {entry...}, guids = {guid...}, held, openedAt, closeAt }
NS.Leftover.pending = {}
NS.Leftover.cast    = nil
NS.Leftover.active  = nil
NS.Leftover.debug   = false

local MONEY_SLOT = (Enum and Enum.LootSlotType and Enum.LootSlotType.Money) or 2

function NS.Leftover:Initialize()
  self.pending = {}
  self.cast    = nil
  self.active  = nil
end
NS.Leftover.ResetSession = NS.Leftover.Initialize

function NS.Leftover:Debug(fmt, ...)
  if self.debug then NS.Utils:PrintInfo("[leftover] " .. string_format(fmt, ...)) end
end

local function IsEmpty(entry)
  if entry.copper > 0 then return false end
  for _, n in pairs(entry.items) do
    if n > 0 then return false end
  end
  return true
end

--- Forget notes for corpses that have surely despawned.
function NS.Leftover:Prune()
  local now = GetTime()
  for guid, entry in pairs(self.pending) do
    if IsEmpty(entry) or now - entry.at > NS.Config.LEFTOVER_MAX_AGE then
      self.pending[guid] = nil
    end
  end
end

-------------------------------------------------------------------------------
-- The pickpocket itself
-------------------------------------------------------------------------------

function NS.Leftover:OnPickPocketCast()
  self.cast = { gold = 0, items = {} }
end

--- Gold credited inside the detection window (tracking.lua).
function NS.Leftover:OnWindowGold(amount)
  local c = self.cast
  if not c then return end
  c.gold = c.gold + amount
  if c.entry then c.entry.copper = math_max(0, c.entry.copper - amount) end
end

--- An item received inside the detection window (events.lua).
function NS.Leftover:OnWindowItem(itemID, quantity)
  local c = self.cast
  if not c or not itemID then return end
  c.items[itemID] = (c.items[itemID] or 0) + quantity
  local e = c.entry
  if e and e.items[itemID] then
    e.items[itemID] = math_max(0, e.items[itemID] - quantity)
  end
end

--- Read the open loot window: the creature it belongs to, the coins in it,
--- and { [itemID] = count }. Returns nil if it isn't from a creature.
local function ReadLootWindow()
  if not GetNumLootItems or not GetLootSourceInfo then return nil end
  local guid, copper, items = nil, 0, {}
  for i = 1, GetNumLootItems() do
    local src, qty = GetLootSourceInfo(i)
    if type(src) == "string" and src:find("^Creature%-") then
      guid = guid or src
      if GetLootSlotType and GetLootSlotType(i) == MONEY_SLOT then
        copper = copper + (tonumber(qty) or 0)
      else
        local link = GetLootSlotLink and GetLootSlotLink(i)
        local id   = link and NS.Items:ExtractItemID(link)
        if id then
          local _, _, count = GetLootSlotInfo(i)
          items[id] = (items[id] or 0) + (tonumber(count) or 1)
        end
      end
    end
  end
  return guid, copper, items
end

--- Every creature GUID that is a source in the open loot window.
local function LootSourceGUIDs()
  local guids, seen = {}, {}
  if not GetNumLootItems or not GetLootSourceInfo then return guids end
  for i = 1, GetNumLootItems() do
    local src = GetLootSourceInfo(i)
    if type(src) == "string" and not seen[src] then
      seen[src] = true
      guids[#guids + 1] = src
    end
  end
  return guids
end

-------------------------------------------------------------------------------
-- Loot windows
-------------------------------------------------------------------------------

function NS.Leftover:OnLootOpened()
  -- The pickpocket window: note what's in it (once; LOOT_OPENED follows LOOT_READY).
  local c = self.cast
  if c and not c.entry and NS.Tracking:IsInDetectionWindow() then
    local guid, copper, items = ReadLootWindow()
    if guid then
      local entry = { copper = math_max(0, copper - c.gold), items = {}, at = GetTime() }
      for id, count in pairs(items) do
        entry.items[id] = math_max(0, count - (c.items[id] or 0))
      end
      c.entry = entry
      self.pending[guid] = entry
      self:Debug("pickpocket window: %s copper=%d", guid, copper)
      return
    end
  end

  if self.active then
    if not self.active.closeAt then return end   -- same window, second event
    self:Finish()
  end

  -- A corpse we pickpocketed and left something on?
  self:Prune()
  if not next(self.pending) then return end
  local entries, guids = {}, {}
  for _, guid in ipairs(LootSourceGUIDs()) do
    local entry = self.pending[guid]
    if entry and not (c and c.entry == entry and NS.Tracking:IsInDetectionWindow()) then
      entries[#entries + 1] = entry
      guids[#guids + 1]     = guid
    end
  end
  if #entries == 0 then return end
  self:Debug("corpse window: %d pickpocketed corpse(s) with loot left", #entries)
  self.active = { entries = entries, guids = guids, held = 0, openedAt = GetTime() }
end

--- True while a corpse with leftover pickpocket loot is being looted.
function NS.Leftover:IsLooting()
  local a = self.active
  if not a then return false end
  if a.closeAt then
    if GetTime() > a.closeAt + 5 then self:Finish() end
  elseif GetTime() - a.openedAt > NS.Config.LOCKBOX_DEFAULTS.maxOpen then
    self.active = nil
  end
  return self.active ~= nil
end

--- Gold gained outside the detection window while IsLooting() is true.
function NS.Leftover:Hold(amount)
  if self.active and amount > 0 then
    self.active.held = self.active.held + amount
  end
end

--- An item looted outside the detection window. Credits it if it was left
--- behind on a corpse being looted now. Returns true if it was counted.
function NS.Leftover:OnItemLooted(itemLink, quantity)
  if not self:IsLooting() then return false end
  local itemID = NS.Items:ExtractItemID(itemLink)
  if not itemID then return false end
  for _, entry in ipairs(self.active.entries) do
    local left = entry.items[itemID] or 0
    if left > 0 then
      local n = math_min(left, quantity)
      entry.items[itemID] = left - n
      NS.Items:OnLeftoverLooted(itemID, n)
      self:Debug("item %d x%d counted from corpse", itemID, n)
      return true
    end
  end
  return false
end

function NS.Leftover:OnLootClosed()
  local a = self.active
  if not a or a.closeAt then return end
  -- With auto-loot, PLAYER_MONEY can arrive just after LOOT_CLOSED.
  a.closeAt = GetTime() + NS.Config.LOCKBOX_DEFAULTS.closeGrace
  C_Timer.After(NS.Config.LOCKBOX_DEFAULTS.closeGrace, function()
    if self.active == a then self:Finish() end
  end)
end

--- Credit gold from the corpse, up to the coins left behind on it.
function NS.Leftover:Finish()
  local a = self.active
  self.active = nil
  if not a then return end

  local left = 0
  for _, entry in ipairs(a.entries) do left = left + entry.copper end
  local credit = math_min(a.held, left)
  self:Debug("corpse closed: gold=%d left behind=%d -> %d counted", a.held, left, credit)

  if credit > 0 then
    -- Take the credited coins off the notes, oldest first.
    local rest = credit
    for _, entry in ipairs(a.entries) do
      local n = math_min(rest, entry.copper)
      entry.copper = entry.copper - n
      rest = rest - n
    end
    NS.Tracking:CreditLeftoverGold(credit)
    if NS.Data:ShouldChatLogItems() then
      NS.Utils:PrintInfo(string_format("Pickpocket gold from the corpse: %s",
        NS.Utils:FormatMoney(credit)))
    end
    if NS.UI then NS.UI:UpdateDisplay() end
  end
  -- The corpse's coins are one stack: once any were taken, none are left.
  if a.held > 0 then
    for _, entry in ipairs(a.entries) do entry.copper = 0 end
  end
  self:Prune()
end
