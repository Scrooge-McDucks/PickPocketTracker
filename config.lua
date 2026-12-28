-------------------------------------------------------------------------------
-- config.lua — Constants, defaults, and addon metadata
-- All magic numbers and tuning values live here. Nothing else should
-- hard-code sizes, timings, or texture paths.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Config = {}

-- Addon metadata
NS.Config.ADDON_NAME = NS.name or "PickPocketTracker"
NS.Config.VERSION = "1.13.6"

-- Pick Pocket spell ID (unchanged since Classic)
NS.Config.PICK_POCKET_SPELL_ID = 921

-- Only rogues can pickpocket
NS.Config.REQUIRED_CLASS = "ROGUE"

-- Detection window: seconds after a pickpocket cast during which
-- gold changes and loot messages are attributed to pickpocketing
NS.Config.DEFAULT_WINDOW_SECONDS = 2.0
NS.Config.MIN_WINDOW_SECONDS     = 0.1
NS.Config.MAX_WINDOW_SECONDS     = 10.0

-- How long to wait before retrying GetItemInfo on a cache miss (seconds)
NS.Config.ITEM_CACHE_RETRY_DELAY = 0.1
NS.Config.ITEM_CACHE_MAX_RETRIES = 10

-- Main haul window defaults
NS.Config.UI_DEFAULTS = {
  point         = "CENTER",
  relativePoint = "CENTER",
  offsetX       = 0,
  offsetY       = 180,
  width         = 165,
  height        = 26,
  minWidth      = 90,
  maxWidth      = 420,
  minHeight     = 20,
  maxHeight     = 80,
  hidden        = false,
  locked        = false,
  showIcon      = true,
  showLabel     = true,    -- "Haul:" / "Lifetime:" before the amount
  chatLogItems  = true,
  baseFontSize  = 12,
  minFontScale  = 0.05,
  maxFontScale  = 2.00,
  -- Auto-fit sizes the text to this share of the free width, so rounding in
  -- the measured width can't push the last digits off the end ("...").
  autoFitMargin = 0.95,
  -- Manual text size (font size in points); 0 = fit the window automatically.
  textSize      = 0,
  minTextSize   = 6,
  maxTextSize   = 32,
  iconSize      = 16,
  leftPadding   = 6,
  rightPadding  = 3,
  iconGap       = 4,
  showBarGraph  = true,
}

-- Minimap defaults (standalone button — hidden by default, compartment is primary)
NS.Config.MINIMAP_DEFAULTS = {
  hide   = true,
  angle  = 220,
  -- How far outside the minimap's edge the button's centre sits. The distance
  -- from the centre is worked out from the minimap's actual size, which
  -- differs between clients (retail's minimap is much larger than Classic's).
  edgeOffset = 5,
  -- On square minimaps, how far the button is pulled in at the corners.
  cornerRounding = 10,
}

-- Chat message colours (hex, no leading |cff)
NS.Config.COLORS = {
  TAG  = "00ff66",  -- green addon prefix
  INFO = "aaaaaa",  -- grey informational
  GOOD = "66ffcc",  -- teal success
  WARN = "ffcc66",  -- amber warning
  BAD  = "ff6666",  -- red error
  NOTE = "e6cc80",  -- artifact gold (unsellable items, notable info)
}

-- Inline money icon textures
NS.Config.MONEY_ICONS = {
  size       = 14,
  goldIcon   = "Interface/MoneyFrame/UI-GoldIcon",
  silverIcon = "Interface/MoneyFrame/UI-SilverIcon",
  copperIcon = "Interface/MoneyFrame/UI-CopperIcon",
}

-- Resize grip (bottom-right corner of haul window)
NS.Config.RESIZE_GRIP = {
  size         = 16,
  texture      = "Interface/ChatFrame/UI-ChatIM-SizeGrabber-Up",
  alpha        = 0.7,
  hitRectInset = -6,
}

-- Bar graph colours — metrics pass their own bar colour to the shared
-- chart renderer; these are only referenced by the callers, not by the
-- renderer itself.
NS.Config.BAR_COLORS = {
  rogue   = { 1.0, 0.96, 0.41 },    -- RAID_CLASS_COLORS ROGUE yellow
  monk    = { 0.00, 1.00, 0.59 },    -- Monk class green (#00FF96)
  default = { 0.5, 0.5, 0.5 },       -- grey fallback
  bg      = { 0.1, 0.1, 0.1, 0.6 },  -- bar background
}

-- Convenience accessor
function NS.Config:GetColor(name)
  return self.COLORS[name] or self.COLORS.INFO
end

-- Coins of Air display window defaults
NS.Config.COIN_WINDOW_DEFAULTS = {
  width         = 160,
  height        = 26,
  minWidth      = 100,
  maxWidth      = 300,
  minHeight     = 20,
  maxHeight     = 50,
  iconSize      = 16,
  showIcon      = true,
  point         = "CENTER",
  relativePoint = "CENTER",
  offsetX       = 0,
  offsetY       = 150,
}

-- Coins of Air currency ID (Legion pickpocket currency)
NS.Config.COINS_OF_AIR_ID = 1416

-- Coins of Air only exist on clients from Legion (interface 70000) onward.
-- Classic-family clients such as WoW Forever (16001) have no such currency,
-- so every coin feature is switched off there.
NS.Config.HAS_COINS_OF_AIR = (select(4, GetBuildInfo())) >= 70000

-- Coins of Air icon — matches the Currency tab display
-- Texture name: ability_monk_pathofmists  |  File ID: 988196
NS.Config.COINS_OF_AIR_ICON = "Interface/Icons/ability_monk_pathofmists"

-- Auto-sell defaults
NS.Config.AUTOSELL_DEFAULTS = {
  enabled      = true,
  junkOnly     = false,  -- when true, only poor-quality (grey) items are auto-sold
  junkQuality  = 0,      -- Enum.ItemQuality.Poor
  tickInterval = 0.2,  -- seconds between each sell action
  -- Consecutive ticks where a sell request visibly did nothing before we give
  -- up and tell the player. Covers a locked item as well as the API being
  -- restricted outright by a patch.
  maxStalls    = 5,
}

-- Lockbox gold tracking (lockbox.lua)
-- Forget pickpocket loot left on a corpse after this long (seconds): by then
-- the corpse has despawned.
NS.Config.LEFTOVER_MAX_AGE = 900

-- Junkboxes only ever come from Pick Pocket. Known by item ID so they are
-- recognised in every client language, even if this character never
-- pickpocketed them (or did so before the addon remembered boxes).
NS.Config.JUNKBOX_IDS = {
  [16882] = true,   -- Battered Junkbox
  [16883] = true,   -- Worn Junkbox
  [16884] = true,   -- Sturdy Junkbox
  [16885] = true,   -- Heavy Junkbox
}

NS.Config.LOCKBOX_DEFAULTS = {
  enabled    = true,
  -- Seconds after LOOT_CLOSED before the bags are checked: with auto-loot,
  -- PLAYER_MONEY and the box leaving the bags can arrive just after it.
  closeGrace = 1.5,
  -- Stop watching a loot window left open longer than this (seconds).
  maxOpen    = 60,
}

-- Shared bar chart defaults (used by chart.lua)
NS.Config.CHART_DEFAULTS = {
  maxBars        = 10,
  minBars        = 1,
  maxBarsLimit   = 10,
  barHeight      = 18,
  barWidth       = 350,
  barSpacing     = 8,   -- vertical gap between bars
  labelHeight    = 14,  -- height of name label above bar
}
