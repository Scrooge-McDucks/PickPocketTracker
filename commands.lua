-------------------------------------------------------------------------------
-- commands.lua — Slash command registration and dispatch
-- All /pp subcommands are handled here, each delegating to the appropriate
-- module. Non-rogue characters can only access /pp account and /pp help.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Commands = {}

local string_format = string.format
local tonumber      = tonumber

function NS.Commands:Register()
  SLASH_PICKPOCKETTRACKER1 = "/pp"

  SlashCmdList["PICKPOCKETTRACKER"] = function(msg)
    NS.Commands:HandleCommand(msg)
  end
end

--- Gate: returns true and prints a message if the character is not a Rogue.
local function RequireRogue()
  if NS.Data and NS.Data:IsRogue() then return false end
  NS.Utils:PrintError("Pick Pocket Tracker only works on Rogue characters.")
  NS.Utils:PrintInfo("Use /pp account to view account-wide stats.")
  return true
end

function NS.Commands:HandleCommand(msg)
  msg = NS.Utils:TrimString(msg:lower())

  -- Commands available to all classes
  if msg == "help" then
    self:HandleHelp()
    return
  elseif msg == "account" then
    self:HandleAccount()
    return
  end

  -- Everything else requires a Rogue
  if RequireRogue() then return end

  if msg == "" then
    self:HandleOptions()
  elseif msg == "config" or msg == "options" or msg == "settings" then
    self:HandleOptions()
  elseif msg == "stats" or msg == "items" then
    self:HandleStats()
  elseif msg == "lifetime" then
    self:HandleLifetime()
  elseif msg == "reset" then
    self:HandleReset()
  elseif msg == "hide" then
    self:HandleHide()
  elseif msg == "show" then
    self:HandleShow()
  elseif msg == "lock" then
    self:HandleLock()
  elseif msg == "unlock" then
    self:HandleUnlock()
  elseif msg:match("^minimap") then
    self:HandleMinimapCommand(msg)
  elseif msg:match("^money") then
    self:HandleMoneyCommand(msg)
  elseif msg:match("^label") then
    self:HandleLabelCommand(msg)
  elseif msg:match("^icon") then
    self:HandleIconCommand(msg)
  elseif msg:match("^window") then
    self:HandleWindowCommand(msg)
  elseif msg:match("^coins") then
    self:HandleCoinsCommand(msg)
  elseif msg:match("^autosell") then
    self:HandleAutoSellCommand(msg)
  elseif msg:match("^haul") then
    self:HandleHaulCommand(msg)
  elseif msg:match("^keep") then
    self:HandleKeepCommand(msg)
  elseif msg:match("^lockbox") then
    self:HandleLockboxCommand(msg)
  elseif msg:match("^textsize") then
    self:HandleTextSizeCommand(msg)
  else
    NS.Utils:PrintError("Unknown command: " .. msg)
    NS.Utils:PrintInfo("Type /pp help for available commands")
  end
end

-- Command handlers
function NS.Commands:HandleOptions()
  if NS.Options then
    NS.Options:Show()
  else
    NS.Utils:PrintError("Options module not loaded")
  end
end

function NS.Commands:HandleHelp()
  NS.Utils:PrintInfo("Available Commands:")
  NS.Utils:Print(nil, "  /pp - Open options window")
  NS.Utils:Print(nil, "  /pp options - Open options window")
  NS.Utils:Print(nil, "  /pp stats - Show detailed item breakdown")
  NS.Utils:Print(nil, "  /pp lifetime - Show lifetime statistics")
  NS.Utils:Print(nil, "  /pp account - Show account-wide stats (any class)")
  NS.Utils:Print(nil, "  /pp reset - Reset session (clear all data)")
  NS.Utils:Print(nil, "  /pp hide - Hide the display window")
  NS.Utils:Print(nil, "  /pp show - Show the display window")
  NS.Utils:Print(nil, "  /pp lock - Lock window (prevent resize)")
  NS.Utils:Print(nil, "  /pp unlock - Unlock window (allow resize)")
  NS.Utils:Print(nil, "  /pp icon on|off - Show/hide icon")
  NS.Utils:Print(nil, "  /pp label on|off - Show/hide \"Haul:\" / \"Lifetime:\" in the window")
  NS.Utils:Print(nil, string.format("  /pp textsize auto|%d-%d - Haul window text size (auto fits the window)",
    NS.Config.UI_DEFAULTS.minTextSize, NS.Config.UI_DEFAULTS.maxTextSize))
  NS.Utils:Print(nil, "  /pp money text|icons - Show money as g/s/c text or coin icons")
  NS.Utils:Print(nil, "  /pp minimap on|off|reset - Standalone minimap button")
  NS.Utils:Print(nil, "  /pp window <seconds> - Detection window (0.1-10)")
  if NS.Config.HAS_COINS_OF_AIR then
    NS.Utils:Print(nil, "  /pp coins - Toggle Coins of Air tracking")
    NS.Utils:Print(nil, "  /pp coins on|off - Enable/disable tracking")
    NS.Utils:Print(nil, "  /pp coins icon on|off - Show/hide coin icon")
    NS.Utils:Print(nil, "  /pp coins window show|hide - Show/hide coin window")
    NS.Utils:Print(nil, "  /pp coins reset - Reset coin session count")
  end
  NS.Utils:Print(nil, "  /pp autosell - Toggle auto-sell fence items")
  NS.Utils:Print(nil, "  /pp autosell on|off - Enable/disable auto-sell")
  NS.Utils:Print(nil, "  /pp haul session|lifetime - What the haul window shows")
  NS.Utils:Print(nil, "  /pp autosell junk on|off - Auto-sell only grey (junk) items")
  NS.Utils:Print(nil, "  /pp keep [item] - Keep an item out of auto-sell (shift-click it; repeat to undo)")
  NS.Utils:Print(nil, "  /pp keep list|clear - Show or empty the keep list")
  NS.Utils:Print(nil, "  /pp lockbox - Toggle counting gold from pickpocketed lockboxes")
  NS.Utils:Print(nil, "  /pp lockbox on|off - Enable/disable lockbox gold")
  NS.Utils:Print(nil, "  /pp help - Show this help")
end

function NS.Commands:HandleStats()
  if not NS.Items then
    NS.Utils:PrintError("Items module not loaded")
    return
  end
  print(NS.Items:GetDetailedStats())
end

function NS.Commands:HandleLifetime()
  if not NS.Stats then
    NS.Utils:PrintError("Stats module not loaded")
    return
  end
  print(NS.Stats:GetCharacterStatsFormatted())
  print("")
  print(NS.Stats:GetAccountStatsFormatted())
end

--- Account-wide stats — works on any class.
function NS.Commands:HandleAccount()
  if not NS.Stats then
    -- Try to initialize just the account DB
    if PickPocketTrackerAccountDB then
      NS.Utils:PrintInfo("Account stats (raw):")
      local db = PickPocketTrackerAccountDB
      NS.Utils:PrintInfo(string_format("  Total gold: %s",
        NS.Utils:FormatMoney(db.totalGold or 0)))
      NS.Utils:PrintInfo(string_format("  Total items sold: %s",
        NS.Utils:FormatMoney(db.totalItemsSold or 0)))
      NS.Utils:PrintInfo(string_format("  Total pickpockets: %d",
        db.totalPickpockets or 0))
    else
      NS.Utils:PrintInfo("No account data yet. Play a Rogue first!")
    end
    return
  end
  print(NS.Stats:GetAccountStatsFormatted())
end

function NS.Commands:HandleReset()
  if NS.Tracking then NS.Tracking:ResetSession() end
  if NS.Items then NS.Items:ResetSession() end
  if NS.Coins then NS.Coins:ResetSession() end
  if NS.Leftover then NS.Leftover:ResetSession() end
  if NS.UI then NS.UI:UpdateDisplay() end
  NS.Utils:PrintWarning("Session reset - all data cleared")
end

function NS.Commands:HandleHide()
  NS.Data:SetHidden(true)
  NS.UI:UpdateVisibility()
  NS.Utils:PrintWarning("Window hidden")
end

function NS.Commands:HandleShow()
  NS.Data:SetHidden(false)
  NS.UI:UpdateVisibility()
  NS.Utils:PrintWarning("Window shown")
end

function NS.Commands:HandleLock()
  NS.Data:SetLocked(true)
  NS.UI:OnLockSettingChanged()
  NS.Utils:PrintWarning("Window locked (Shift-drag still moves)")
end

function NS.Commands:HandleUnlock()
  NS.Data:SetLocked(false)
  NS.UI:OnLockSettingChanged()
  NS.Utils:PrintWarning("Window unlocked (drag and resize enabled)")
end

function NS.Commands:HandleMinimapCommand(msg)
  local subCmd = msg:match("^minimap%s+(%S+)$")

  if not subCmd then
    NS.Utils:PrintError("Usage: /pp minimap on|off|reset")
    return
  end

  if subCmd == "on" then
    NS.Data:SetMinimapHidden(false)
    if NS.Minimap then NS.Minimap:Apply() end
    NS.Utils:PrintWarning("Minimap icon shown")
  elseif subCmd == "off" then
    NS.Data:SetMinimapHidden(true)
    if NS.Minimap then NS.Minimap:Apply() end
    NS.Utils:PrintWarning("Minimap icon hidden")
  elseif subCmd == "reset" then
    NS.Data:ResetMinimapPosition()
    if NS.Minimap then NS.Minimap:Apply() end
    NS.Utils:PrintWarning("Minimap icon position reset")
  else
    NS.Utils:PrintError("Usage: /pp minimap on|off|reset")
  end
end

function NS.Commands:HandleIconCommand(msg)
  local subCmd = msg:match("^icon%s+(%S+)$")

  if not subCmd then
    NS.Utils:PrintError("Usage: /pp icon on|off")
    return
  end

  if subCmd == "on" then
    NS.Data:SetShowIcon(true)
    NS.UI:OnIconSettingChanged()
    NS.Utils:PrintWarning("Icon shown")
  elseif subCmd == "off" then
    NS.Data:SetShowIcon(false)
    NS.UI:OnIconSettingChanged()
    NS.Utils:PrintWarning("Icon hidden")
  else
    NS.Utils:PrintError("Usage: /pp icon on|off")
  end
end

function NS.Commands:HandleMoneyCommand(msg)
  local subCmd = msg:match("^money%s+(%S+)$")

  if subCmd == "text" then
    NS.Data:SetUseTextMoney(true)
    NS.UI:UpdateDisplay()
    NS.Utils:PrintWarning("Money shown as text")
  elseif subCmd == "icons" then
    NS.Data:SetUseTextMoney(false)
    NS.UI:UpdateDisplay()
    NS.Utils:PrintWarning("Money shown with coin icons")
  else
    NS.Utils:PrintError("Usage: /pp money text|icons")
  end
end

function NS.Commands:HandleWindowCommand(msg)
  local seconds = msg:match("^window%s+(%d+%.?%d*)$")

  if not seconds then
    NS.Utils:PrintError("Usage: /pp window <seconds> (0.1 to 10)")
    return
  end

  seconds = tonumber(seconds)
  if not seconds then
    NS.Utils:PrintError("Invalid number")
    return
  end

  if NS.Tracking:SetDetectionWindow(seconds) then
    NS.Utils:PrintWarning(string_format("Detection window set to %.1fs", seconds))
  else
    NS.Utils:PrintError(string_format("Window must be between %.1f and %.1f seconds",
      NS.Config.MIN_WINDOW_SECONDS, NS.Config.MAX_WINDOW_SECONDS))
  end
end

function NS.Commands:HandleCoinsCommand(msg)
  if not NS.Config.HAS_COINS_OF_AIR then
    NS.Utils:PrintError("Coins of Air are not available in this version of WoW")
    return
  end

  local subCmd = msg:match("^coins%s+(.+)$")

  if not subCmd then
    -- Toggle tracking on/off
    local enabled = not NS.Data:ShouldTrackCoins()
    NS.Data:SetTrackCoins(enabled)
    if NS.Coins then NS.Coins:UpdateVisibility() end
    if enabled then
      NS.Utils:PrintSuccess("Coins of Air tracking enabled")
    else
      NS.Utils:PrintWarning("Coins of Air tracking disabled")
    end
    return
  end

  if subCmd == "icon on" then
    NS.Data:SetShowCoinIcon(true)
    if NS.Coins then NS.Coins:OnIconSettingChanged() end
    NS.Utils:PrintWarning("Coin icon shown")
  elseif subCmd == "icon off" then
    NS.Data:SetShowCoinIcon(false)
    if NS.Coins then NS.Coins:OnIconSettingChanged() end
    NS.Utils:PrintWarning("Coin icon hidden")
  elseif subCmd == "show" or subCmd == "on" then
    NS.Data:SetTrackCoins(true)
    if NS.Coins then NS.Coins:UpdateVisibility() end
    NS.Utils:PrintSuccess("Coins of Air tracking enabled")
  elseif subCmd == "hide" or subCmd == "off" then
    NS.Data:SetTrackCoins(false)
    if NS.Coins then NS.Coins:UpdateVisibility() end
    NS.Utils:PrintWarning("Coins of Air tracking disabled")
  elseif subCmd == "window show" then
    NS.Data:SetCoinWindowHidden(false)
    if NS.Coins then NS.Coins:UpdateVisibility() end
    NS.Utils:PrintWarning("Coins of Air window shown")
  elseif subCmd == "window hide" then
    NS.Data:SetCoinWindowHidden(true)
    if NS.Coins then NS.Coins:UpdateVisibility() end
    NS.Utils:PrintWarning("Coins of Air window hidden")
  elseif subCmd == "reset" then
    if NS.Coins then NS.Coins:ResetSession() end
    NS.Utils:PrintWarning("Coins of Air session reset")
  else
    NS.Utils:PrintError("Usage: /pp coins [on|off|icon on|off|window show|hide|reset]")
  end
end

function NS.Commands:HandleAutoSellCommand(msg)
  -- /pp autosell junk [on|off]
  local junkArg = msg:match("^autosell%s+junk%s*(%S*)$")
  if junkArg then
    local enabled
    if junkArg == "" then
      enabled = not NS.Data:ShouldAutoSellJunkOnly()
    elseif junkArg == "on" then
      enabled = true
    elseif junkArg == "off" then
      enabled = false
    else
      NS.Utils:PrintError("Usage: /pp autosell junk [on|off]")
      return
    end
    NS.Data:SetAutoSellJunkOnly(enabled)
    if NS.UI then NS.UI:UpdateDisplay() end   -- pending value changes
    if enabled then
      NS.Utils:PrintSuccess("Auto-sell now sells only grey (junk) items")
    else
      NS.Utils:PrintWarning("Auto-sell now sells all tracked pickpocket items")
    end
    return
  end

  local subCmd = msg:match("^autosell%s+(%S+)$")

  if not subCmd then
    -- Toggle
    local enabled = not NS.Data:ShouldAutoSell()
    NS.Data:SetAutoSell(enabled)
    if enabled then
      NS.Utils:PrintSuccess("Auto-sell fence items enabled")
    else
      NS.Utils:PrintWarning("Auto-sell fence items disabled")
    end
    return
  end

  if subCmd == "on" then
    NS.Data:SetAutoSell(true)
    NS.Utils:PrintSuccess("Auto-sell fence items enabled")
  elseif subCmd == "off" then
    NS.Data:SetAutoSell(false)
    NS.Utils:PrintWarning("Auto-sell fence items disabled")
  else
    NS.Utils:PrintError("Usage: /pp autosell [on|off|junk on|off]")
  end
end

function NS.Commands:HandleLockboxCommand(msg)
  local subCmd = msg:match("^lockbox%s+(%S+)$")
  local enabled

  -- /pp lockbox debug: print what the addon sees when a loot window opens
  if subCmd == "debug" then
    NS.Lockbox.debug = not NS.Lockbox.debug
    NS.Utils:PrintInfo("Lockbox debug " .. (NS.Lockbox.debug and "on" or "off")
      .. (NS.Lockbox.debug and " - open a box and the details print to chat" or ""))
    return
  end

  if not subCmd then
    enabled = not NS.Data:ShouldTrackLockboxes()
  elseif subCmd == "on" then
    enabled = true
  elseif subCmd == "off" then
    enabled = false
  else
    NS.Utils:PrintError("Usage: /pp lockbox [on|off|debug]")
    return
  end

  NS.Data:SetTrackLockboxes(enabled)
  if enabled then
    NS.Utils:PrintSuccess("Lockbox gold counting enabled")
  else
    NS.Utils:PrintWarning("Lockbox gold counting disabled")
  end
end

--- /pp keep <item link or ID>  toggles an item on the keep list
--- /pp keep list               shows the list
--- /pp keep clear              empties it
function NS.Commands:HandleKeepCommand(msg)
  local arg = NS.Utils:TrimString(msg:match("^keep%s*(.*)$") or "")

  if arg == "" or arg == "list" then
    local names = {}
    for id, name in pairs(NS.Data:GetKeptItems()) do
      names[#names + 1] = type(name) == "string" and name or ("item:" .. id)
    end
    if #names == 0 then
      NS.Utils:PrintInfo("Keep list is empty. Type /pp keep and shift-click an item to keep it out of auto-sell.")
    else
      table.sort(names)
      NS.Utils:PrintInfo("Kept out of auto-sell (" .. #names .. "):")
      for _, name in ipairs(names) do NS.Utils:Print(nil, "  " .. name) end
    end
    return
  end

  if arg == "clear" then
    NS.Data:ClearKeptItems()
    NS.Utils:PrintWarning("Keep list cleared")
    if NS.UI then NS.UI:UpdateDisplay() end
    if NS.Options then NS.Options:UpdateKeepList() end
    return
  end

  -- An item link ("...item:858:...") or a bare item ID
  local itemID = tonumber(arg:match("item:(%d+)") or arg:match("^(%d+)$"))
  if not itemID then
    NS.Utils:PrintError("Usage: /pp keep [shift-click an item] | list | clear")
    return
  end

  if NS.Data:IsKeptItem(itemID) then
    local name = NS.Data:GetKeptItems()[itemID]
    NS.Data:RemoveKeptItem(itemID)
    NS.Utils:PrintWarning((type(name) == "string" and name or ("item:" .. itemID))
      .. " removed from the keep list - auto-sell may sell it again")
  else
    NS.Data:SetKeptItem(itemID)
    NS.Utils:PrintSuccess("item:" .. itemID .. " will be kept out of auto-sell")
    -- Fill in the real name once the client has it (may be a cache miss)
    NS.Utils:GetItemInfo(itemID, function(id, name)
      if NS.Data:IsKeptItem(id) then NS.Data:SetKeptItem(id, name) end
    end)
  end
  if NS.UI then NS.UI:UpdateDisplay() end
  if NS.Options then NS.Options:UpdateKeepList() end
end

--- /pp haul [session|lifetime] — what the haul window shows (bare toggles)
function NS.Commands:HandleHaulCommand(msg)
  local arg = msg:match("^haul%s*(%S*)$")
  local lifetime
  if arg == "" then
    lifetime = not NS.Data:ShouldShowLifetimeHaul()
  elseif arg == "lifetime" then
    lifetime = true
  elseif arg == "session" then
    lifetime = false
  else
    NS.Utils:PrintError("Usage: /pp haul [session|lifetime]")
    return
  end
  NS.Data:SetShowLifetimeHaul(lifetime)
  if NS.UI then NS.UI:UpdateDisplay() end
  if NS.Options and NS.Options.RefreshControls and NS.Options.frame then
    NS.Options:RefreshControls()
  end
  NS.Utils:PrintSuccess(lifetime and "Haul window now shows your lifetime total"
                                  or "Haul window now shows this session")
end

function NS.Commands:HandleTextSizeCommand(msg)
  local d   = NS.Config.UI_DEFAULTS
  local arg = msg:match("^textsize%s+(%S+)$")
  local usage = string.format("Usage: /pp textsize auto|%d-%d", d.minTextSize, d.maxTextSize)

  if not arg then
    local size = NS.Data:GetTextSize()
    NS.Utils:PrintInfo(size > 0 and string.format("Text size: %d", size)
      or "Text size: auto (fits the window)")
    NS.Utils:PrintInfo(usage)
    return
  end

  local size = (arg == "auto") and 0 or tonumber(arg)
  if not size or not NS.Data:SetTextSize(size) then
    NS.Utils:PrintError(usage)
    return
  end
  NS.UI:ScaleTextToFit()
  if NS.Options and NS.Options.RefreshTextSize then NS.Options:RefreshTextSize() end
  NS.Utils:PrintWarning(size > 0 and string.format("Text size set to %d", NS.Data:GetTextSize())
    or "Text size: auto (fits the window)")
end

function NS.Commands:HandleLabelCommand(msg)
  local subCmd = msg:match("^label%s+(%S+)$")
  if subCmd ~= "on" and subCmd ~= "off" then
    NS.Utils:PrintError("Usage: /pp label on|off")
    return
  end
  NS.Data:SetShowLabel(subCmd == "on")
  NS.UI:UpdateDisplay()
  if NS.Options and NS.Options.RefreshControls then NS.Options:RefreshControls() end
  NS.Utils:PrintWarning(subCmd == "on" and "Window label shown" or "Window label hidden")
end
