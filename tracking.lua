-------------------------------------------------------------------------------
-- tracking.lua — Gold detection via PLAYER_MONEY + time-window attribution
-- When gold increases within `detectionWindowSeconds` of a Pick Pocket cast,
-- the delta is attributed to pickpocketing. Gold looted from a pickpocketed
-- lockbox (see lockbox.lua) is attributed too, however long after the cast.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Tracking = {}

local GetMoney = GetMoney
local GetTime  = GetTime

-- Session-only state (not persisted)
NS.Tracking.sessionGold             = 0
NS.Tracking.sessionLockboxGold      = 0   -- portion of sessionGold from lockboxes
NS.Tracking.lastPickPocketTime      = 0
NS.Tracking.lastMoneyAmount         = 0
NS.Tracking.detectionWindowSeconds  = NS.Config.DEFAULT_WINDOW_SECONDS

function NS.Tracking:Initialize()
  self.sessionGold            = 0
  self.sessionLockboxGold     = 0
  self.lastPickPocketTime     = 0
  self.lastMoneyAmount        = GetMoney()
  -- Load persisted detection window (survives reload/logout)
  self.detectionWindowSeconds = NS.Data:GetDetectionWindow()
end

function NS.Tracking:ResetSession()
  self.sessionGold        = 0
  self.sessionLockboxGold = 0
  self.lastPickPocketTime = 0
  self.lastMoneyAmount    = GetMoney()
end

--- Validate and apply a new detection window (seconds). Returns false if
--- the value is out of range.  Persists to SavedVariables via NS.Data.
function NS.Tracking:SetDetectionWindow(seconds)
  if not seconds
    or seconds < NS.Config.MIN_WINDOW_SECONDS
    or seconds > NS.Config.MAX_WINDOW_SECONDS then
    return false
  end
  self.detectionWindowSeconds = seconds
  NS.Data:SetDetectionWindow(seconds)
  return true
end

--- Called on UNIT_SPELLCAST_SUCCEEDED for Pick Pocket.
function NS.Tracking:OnPickPocketCast()
  self.lastPickPocketTime = GetTime()
  if NS.Stats then NS.Stats:RecordPickpocket() end
end

--- Called on PLAYER_MONEY. Returns the gold delta if it was attributed
--- to pickpocketing, or 0 otherwise.
function NS.Tracking:OnMoneyChanged()
  local current = GetMoney()
  local delta   = current - self.lastMoneyAmount
  self.lastMoneyAmount = current

  if delta <= 0 then return 0 end

  if self:IsInDetectionWindow() then
    self.sessionGold = self.sessionGold + delta
    if NS.Stats then NS.Stats:RecordGoldLooted(delta) end
    if NS.Leftover then NS.Leftover:OnWindowGold(delta) end
    return delta
  end

  -- Outside the window: possibly coins left in the pickpocket loot window,
  -- now being looted from the corpse. Held until the loot window closes.
  if NS.Leftover and NS.Leftover:IsLooting() then
    NS.Leftover:Hold(delta)
    return 0
  end

  -- Outside the window: possibly a pickpocketed lockbox being looted. The
  -- gold is held until lockbox.lua confirms the box left the bags.
  if NS.Lockbox and NS.Lockbox:IsLooting() then
    NS.Lockbox:Hold(delta)
  end

  return 0
end

--- Credit gold confirmed as coming from a pickpocketed lockbox.
function NS.Tracking:CreditLockboxGold(amount)
  if amount <= 0 then return end
  self.sessionGold        = self.sessionGold        + amount
  self.sessionLockboxGold = self.sessionLockboxGold + amount
  if NS.Stats then NS.Stats:RecordLockboxGold(amount) end
end

--- Credit pickpocket gold that was left behind and looted from the corpse.
function NS.Tracking:CreditLeftoverGold(amount)
  if amount <= 0 then return end
  self.sessionGold = self.sessionGold + amount
  if NS.Stats then NS.Stats:RecordGoldLooted(amount) end
end

--- True if we're still within the detection window after the last cast.
function NS.Tracking:IsInDetectionWindow()
  return (GetTime() - self.lastPickPocketTime) <= self.detectionWindowSeconds
end

-- Public getters
function NS.Tracking:GetDetectionWindow() return self.detectionWindowSeconds end
function NS.Tracking:GetSessionGold()     return self.sessionGold end
function NS.Tracking:GetSessionLockboxGold() return self.sessionLockboxGold end

--- Confirmed session value = looted gold + sold items.
function NS.Tracking:GetTotalValue()
  local itemValue = NS.Items and NS.Items:GetSessionVendorValue() or 0
  return self.sessionGold + itemValue
end
