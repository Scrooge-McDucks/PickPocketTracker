-------------------------------------------------------------------------------
-- data.lua — SavedVariables access layer
-- Provides getters/setters for all persisted settings so the rest of the
-- addon never touches PickPocketTrackerDB directly.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Data = {}

local math_max   = math.max
local math_min   = math.min
local math_floor = math.floor
local pairs      = pairs

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

--- Clamp a value between min and max.
local function Clamp(value, lo, hi)
  return math_max(lo, math_min(hi, value))
end

--- Round to nearest integer.
local function Round(x)
  return math_floor(x + 0.5)
end

-------------------------------------------------------------------------------
-- Initialization — called once on PLAYER_LOGIN
-------------------------------------------------------------------------------

function NS.Data:Initialize()
  PickPocketTrackerDB = PickPocketTrackerDB or {}

  self:InitializeUI()
  self:InitializeMinimap()
  self:InitializeItems()

  self.db = PickPocketTrackerDB
end

--- Backfill any missing keys with defaults (safe for existing installs).
function NS.Data:InitializeUI()
  local db = PickPocketTrackerDB
  local d  = NS.Config.UI_DEFAULTS

  local defaults = {
    hidden          = d.hidden,
    locked          = d.locked,
    showIcon        = d.showIcon,
    showLabel       = d.showLabel,
    chatLogItems    = d.chatLogItems,
    showBarGraph    = d.showBarGraph,
    trackCoins      = false,
    coinWindowHidden = false,
    hideInCombat    = true,
    textMoney       = false,
    autoSell        = NS.Config.AUTOSELL_DEFAULTS.enabled,
    autoSellJunkOnly = NS.Config.AUTOSELL_DEFAULTS.junkOnly,
    trackLockboxes  = NS.Config.LOCKBOX_DEFAULTS.enabled,
    haulLifetime    = false,   -- haul window shows this character's lifetime total
    textSize        = d.textSize,  -- haul window font size; 0 = fit the window
    point           = d.point,
    relativePoint   = d.relativePoint,
    offsetX         = d.offsetX,
    offsetY         = d.offsetY,
    width           = d.width,
    height          = d.height,
    maxGoldBars     = NS.Config.CHART_DEFAULTS.maxBars,
    maxCoinBars     = NS.Config.CHART_DEFAULTS.maxBars,
    detectionWindow = NS.Config.DEFAULT_WINDOW_SECONDS,
  }

  for key, default in pairs(defaults) do
    if db[key] == nil then db[key] = default end
  end
end

function NS.Data:InitializeMinimap()
  local db = PickPocketTrackerDB
  local d  = NS.Config.MINIMAP_DEFAULTS

  if db.minimap == nil then db.minimap = {} end
  local mm = db.minimap
  if mm.hide   == nil then mm.hide   = d.hide end
  if mm.angle  == nil then mm.angle  = d.angle end
  -- Pre-1.11.1 stored a fixed radius that sat inside retail's larger minimap
  mm.radius = nil
end

function NS.Data:InitializeItems()
  local db = PickPocketTrackerDB
  if db.items == nil then db.items = {} end
  -- Pickpocketed items still unopened/unsold. Unlike `items` this survives
  -- the session, so a junkbox opened days later is still recognised.
  if db.pocketed == nil then db.pocketed = {} end
  -- Items the player wants to keep: never auto-sold. { [itemID] = name|true }
  if db.keepItems == nil then db.keepItems = {} end
end

-------------------------------------------------------------------------------
-- Class check
-------------------------------------------------------------------------------

--- Returns true if the current character is a Rogue.
function NS.Data:IsRogue()
  local _, classToken = UnitClass("player")
  return classToken ~= nil and classToken == NS.Config.REQUIRED_CLASS
end

-------------------------------------------------------------------------------
-- UI settings
-------------------------------------------------------------------------------

function NS.Data:IsHidden()       return self.db.hidden end
function NS.Data:IsLocked()       return self.db.locked end
function NS.Data:ShouldShowIcon() return self.db.showIcon end
function NS.Data:ShouldChatLogItems() return self.db.chatLogItems end
function NS.Data:ShouldShowBarGraph() return self.db.showBarGraph end

function NS.Data:SetHidden(v)       self.db.hidden       = v end
function NS.Data:SetLocked(v)       self.db.locked       = v end
function NS.Data:SetShowIcon(v)     self.db.showIcon     = v end
-- "Haul:" / "Lifetime:" in front of the amount in the haul window
function NS.Data:ShouldShowLabel() return self.db.showLabel ~= false end
function NS.Data:SetShowLabel(v)    self.db.showLabel    = v and true or false end
function NS.Data:SetChatLogItems(v) self.db.chatLogItems = v end
function NS.Data:SetShowBarGraph(v) self.db.showBarGraph = v end
function NS.Data:SetTrackCoins(v)   self.db.trackCoins   = v end

-- Money as plain "5g 20s 30c" text instead of coin icons
function NS.Data:ShouldUseTextMoney() return self.db ~= nil and self.db.textMoney == true end
function NS.Data:SetUseTextMoney(v)   self.db.textMoney = v end

function NS.Data:ShouldTrackCoins()
  return NS.Config.HAS_COINS_OF_AIR and self.db.trackCoins
end

-- Coin window visibility (independent of tracking — you can track without showing)
function NS.Data:IsCoinWindowHidden()  return self.db.coinWindowHidden end
function NS.Data:SetCoinWindowHidden(v) self.db.coinWindowHidden = v end

-- Auto-sell fence items
function NS.Data:ShouldAutoSell()    return self.db.autoSell end
function NS.Data:SetAutoSell(v)      self.db.autoSell = v end

-- Auto-sell only poor-quality (grey) items, keeping everything else
function NS.Data:ShouldAutoSellJunkOnly() return self.db.autoSellJunkOnly end
function NS.Data:SetAutoSellJunkOnly(v)   self.db.autoSellJunkOnly = v end

-- Keep list: items that are never auto-sold (persistent, per character)
function NS.Data:IsKeptItem(id)        return self.db.keepItems[id] ~= nil end
function NS.Data:GetKeptItems()        return self.db.keepItems end
function NS.Data:GetKeptItemCount()
  local n = 0
  for _ in pairs(self.db.keepItems) do n = n + 1 end
  return n
end
function NS.Data:SetKeptItem(id, name) self.db.keepItems[id] = name or true end
function NS.Data:RemoveKeptItem(id)    self.db.keepItems[id] = nil end
function NS.Data:ClearKeptItems()      self.db.keepItems = {} end

-- Haul window shows the lifetime total instead of this session's
function NS.Data:ShouldShowLifetimeHaul() return self.db.haulLifetime end
function NS.Data:SetShowLifetimeHaul(v)   self.db.haulLifetime = v end

-- Haul window text size in points; 0 = fit the window automatically
function NS.Data:GetTextSize() return self.db.textSize or 0 end
--- Returns false if `size` is neither 0 (auto) nor in the allowed range.
function NS.Data:SetTextSize(size)
  local d = NS.Config.UI_DEFAULTS
  size = tonumber(size)
  if not size then return false end
  size = math.floor(size + 0.5)
  if size ~= 0 and (size < d.minTextSize or size > d.maxTextSize) then return false end
  self.db.textSize = size
  return true
end

-- Count gold found inside pickpocketed lockboxes
function NS.Data:ShouldTrackLockboxes() return self.db.trackLockboxes end
function NS.Data:SetTrackLockboxes(v)   self.db.trackLockboxes = v end

-- Hide tracking windows while in combat
function NS.Data:ShouldHideInCombat() return self.db.hideInCombat end
function NS.Data:SetHideInCombat(v)   self.db.hideInCombat = v end

-- Max chart bars (per-graph, independent values)
function NS.Data:GetMaxGoldBars()
  local v = self.db.maxGoldBars or NS.Config.CHART_DEFAULTS.maxBars
  return Clamp(v, NS.Config.CHART_DEFAULTS.minBars, NS.Config.CHART_DEFAULTS.maxBarsLimit)
end
function NS.Data:SetMaxGoldBars(v)
  self.db.maxGoldBars = Clamp(v, NS.Config.CHART_DEFAULTS.minBars, NS.Config.CHART_DEFAULTS.maxBarsLimit)
end

function NS.Data:GetMaxCoinBars()
  local v = self.db.maxCoinBars or NS.Config.CHART_DEFAULTS.maxBars
  return Clamp(v, NS.Config.CHART_DEFAULTS.minBars, NS.Config.CHART_DEFAULTS.maxBarsLimit)
end
function NS.Data:SetMaxCoinBars(v)
  self.db.maxCoinBars = Clamp(v, NS.Config.CHART_DEFAULTS.minBars, NS.Config.CHART_DEFAULTS.maxBarsLimit)
end

-- Detection window (seconds) — persisted so it survives reload/logout
function NS.Data:GetDetectionWindow()
  local v = self.db.detectionWindow or NS.Config.DEFAULT_WINDOW_SECONDS
  return Clamp(v, NS.Config.MIN_WINDOW_SECONDS, NS.Config.MAX_WINDOW_SECONDS)
end
function NS.Data:SetDetectionWindow(v)
  self.db.detectionWindow = Clamp(v, NS.Config.MIN_WINDOW_SECONDS, NS.Config.MAX_WINDOW_SECONDS)
end

function NS.Data:GetWindowPosition()
  return self.db.point, self.db.relativePoint, self.db.offsetX, self.db.offsetY
end

function NS.Data:SetWindowPosition(point, relPoint, x, y)
  self.db.point         = point
  self.db.relativePoint = relPoint
  self.db.offsetX       = Round(x)
  self.db.offsetY       = Round(y)
end

function NS.Data:GetWindowSize()
  return self.db.width, self.db.height
end

function NS.Data:SetWindowSize(width, height)
  width, height = self:ClampWindowSize(width, height)
  self.db.width  = Round(width)
  self.db.height = Round(height)
end

function NS.Data:ClampWindowSize(width, height)
  local d = NS.Config.UI_DEFAULTS
  width  = Clamp(width,  d.minWidth,  d.maxWidth)
  height = Clamp(height, d.minHeight, d.maxHeight)
  return width, height
end

-------------------------------------------------------------------------------
-- Minimap settings
-------------------------------------------------------------------------------

function NS.Data:IsMinimapHidden() return self.db.minimap.hide end

function NS.Data:SetMinimapHidden(hidden)
  self.db.minimap.hide = hidden
end

function NS.Data:ResetMinimapPosition()
  local d = NS.Config.MINIMAP_DEFAULTS
  self.db.minimap.angle = d.angle
end

-------------------------------------------------------------------------------
-- Item data (session-scoped, stored in per-character SV)
-------------------------------------------------------------------------------

function NS.Data:GetItems()        return self.db.items end
function NS.Data:GetItem(id)       return self.db.items[id] end
function NS.Data:SetItem(id, data) self.db.items[id] = data end
function NS.Data:ClearItems()      self.db.items = {} end

function NS.Data:GetItemCount()
  local n = 0
  for _ in pairs(self.db.items) do n = n + 1 end
  return n
end

-------------------------------------------------------------------------------
-- Pickpocketed items still held (persistent, per character) — lets lockbox.lua
-- tell a pickpocketed box from one obtained some other way.
-------------------------------------------------------------------------------

function NS.Data:GetPocketedCount(id) return self.db.pocketed[id] or 0 end

function NS.Data:AddPocketed(id, n)
  self.db.pocketed[id] = (self.db.pocketed[id] or 0) + (n or 1)
end

function NS.Data:RemovePocketed(id, n)
  local left = (self.db.pocketed[id] or 0) - (n or 1)
  self.db.pocketed[id] = left > 0 and left or nil
end

-------------------------------------------------------------------------------
-- Coin window position
-------------------------------------------------------------------------------

function NS.Data:GetCoinWindowPosition()
  local cw = self.db.coinWindow
  if cw then
    return cw.point, cw.relativePoint, cw.offsetX, cw.offsetY
  end
  local d = NS.Config.COIN_WINDOW_DEFAULTS
  return d.point, d.relativePoint, d.offsetX, d.offsetY
end

function NS.Data:SetCoinWindowPosition(point, relPoint, x, y)
  self.db.coinWindow = self.db.coinWindow or {}
  self.db.coinWindow.point         = point
  self.db.coinWindow.relativePoint = relPoint
  self.db.coinWindow.offsetX       = Round(x)
  self.db.coinWindow.offsetY       = Round(y)
end

function NS.Data:GetCoinWindowSize()
  local cw = self.db.coinWindow
  local d  = NS.Config.COIN_WINDOW_DEFAULTS
  if cw and cw.width then
    return cw.width, cw.height or d.height
  end
  return d.width, d.height
end

function NS.Data:SetCoinWindowSize(w, h)
  local d = NS.Config.COIN_WINDOW_DEFAULTS
  w = Clamp(w, d.minWidth,  d.maxWidth)
  h = Clamp(h, d.minHeight, d.maxHeight)
  self.db.coinWindow = self.db.coinWindow or {}
  self.db.coinWindow.width  = Round(w)
  self.db.coinWindow.height = Round(h)
end

function NS.Data:ShouldShowCoinIcon()
  if self.db.coinWindow and self.db.coinWindow.showIcon ~= nil then
    return self.db.coinWindow.showIcon
  end
  return NS.Config.COIN_WINDOW_DEFAULTS.showIcon
end

function NS.Data:SetShowCoinIcon(v)
  self.db.coinWindow = self.db.coinWindow or {}
  self.db.coinWindow.showIcon = v
end
