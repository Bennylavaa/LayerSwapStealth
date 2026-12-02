local PREFIX = "|cfffff569LayerSwap Stealth|r: "
local function say(msg) print(PREFIX .. msg) end

local function getDB()
  if type(LayerSwapStealthDB) ~= "table" then LayerSwapStealthDB = {} end
  return LayerSwapStealthDB
end

local TOC = select(4, GetBuildInfo()) or 0
local FOREVER = TOC >= 16000 and TOC < 20000

-- nil when LayerSwap's setting can't be read
local function hostOn()
  if type(LayerSwapDB) ~= "table" then return nil end
  return LayerSwapDB.hosting == true
end

-- Runs LayerSwap's /ls, with its chat output held back unless loud is set.
-- Lines about removed guests always get through.
local function runLS(arg, loud)
  local cmd = SlashCmdList and SlashCmdList["LAYERSWAP"]
  if not cmd then return false end
  if loud then
    local ok, err = pcall(cmd, arg)
    if not ok then geterrorhandler()(err) end
    return ok
  end
  local realPrint, held = print, {}
  print = function(...) held[#held + 1] = strjoin(" ", tostringall(...)) end
  local ok, err = pcall(cmd, arg)
  print = realPrint
  for _, line in ipairs(held) do
    if string.find(line, "removed", 1, true) then realPrint(line) end
  end
  if not ok then geterrorhandler()(err) end
  return ok
end

local options   -- the settings panel, once built
local function syncOptions() if options and options:IsShown() then options.sync() end end

local function turnOff()
  local db = getDB()
  if runLS("off", db.loud) and hostOn() == false then
    if not db.loud then say("Host kept off. /lss for options.") end
  else
    say("|cffff5555couldn't turn Host off|r - LayerSwap may have changed. Type /ls off to do it yourself.")
  end
  syncOptions()
end

-- LayerSwap 1.14.62+ turns Host on for 4 min after a swap that worked, if it was off. It marks that by
-- setting LayerSwapDB.hostOn to a table (cleared when the player turns Host on or off themselves, and at
-- login), so Host on with that marker means "on because of the swap" - turn it straight back off.
local function swapTurnedHostOn()
  return type(LayerSwapDB) == "table" and LayerSwapDB.hosting == true and type(LayerSwapDB.hostOn) == "table"
end

local function afterSwapCheck()
  local db = getDB()
  if db.paused or db.allowSwapHost or not swapTurnedHostOn() then return end
  if runLS("off", false) and hostOn() == false then
    say("Host kept off after the swap.")
  end
  syncOptions()
end

-- ---------------------------------------------------------------------------------------
-- Swap while dead or in combat (WoW Forever)
--
-- LayerSwap won't ask for a swap while you're dead, a ghost, in combat or just out of it. Stealth
-- asks on its own instead: it reads your layer, finds players in your zone with a /who search and
-- sends them the same hidden request LayerSwap sends. Their LayerSwap answers it like any other ask.
-- As LayerSwap's "r3" askers do, an invite the game marks as coming from your own layer is declined.

local Ask = {
  PREFIX = "LayerSwap",   -- LayerSwap's addon-message prefix (LayerSwap registers it)
  REST = 6,               -- LayerSwap also refuses for this many seconds after a fight
  BURST = 8,              -- whispers per second
  ROUNDS = 12,            -- seconds of whispering at most
  WAIT = 60,              -- how long an ask waits for an invite
  WHO_EVERY = 5,          -- the server's gap between /who searches
  WHO_TIMEOUT = 15,
  REMEMBER = 300,         -- a player asked is not asked again for this long
  LEAVE_AFTER = 4,        -- seconds in the host's group after the move, as LayerSwap's Auto leave
  JOIN_TIMEOUT = 45,      -- no move seen by then: the player decides
  CLASSES = { 1, 2, 3, 4, 5, 7, 8, 9, 11 },
  recent = {}, round = 0, movedAt = 0,
}

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) == true end
local function plain(v) return not secret(v) and type(v) == "string" and v ~= "" end
local function shortName(name) if plain(name) then return (string.match(name, "^([^%-]+)")) end end
local function flag(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn, ...)
  return ok and not secret(v) and v == true
end

-- the zone-level map the player is in (LayerSwap names zones by this map id)
local function zoneMap()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo) then return nil end
  local ok, id = pcall(C_Map.GetBestMapForUnit, "player")
  if not ok or secret(id) or type(id) ~= "number" or id <= 0 then return nil end
  local zoneType = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3
  local map = id
  for _ = 1, 6 do
    local okI, info = pcall(C_Map.GetMapInfo, map)
    if not okI or type(info) ~= "table" or secret(info.mapType) or type(info.mapType) ~= "number" then break end
    if info.mapType == zoneType then return map end
    local up = info.parentMapID
    if info.mapType < zoneType or secret(up) or type(up) ~= "number" or up <= 0 then break end
    map = up
  end
  return id
end

local function mapName(map)
  if not (map and C_Map and C_Map.GetMapInfo) then return nil end
  local ok, info = pcall(C_Map.GetMapInfo, map)
  local name = ok and type(info) == "table" and info.name or nil
  return plain(name) and name or nil
end

local function mapSpot(map)
  if not (map and C_Map and C_Map.GetPlayerMapPosition) then return nil end
  local ok, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
  if not ok or secret(pos) or type(pos) ~= "table" then return nil end
  local x, y = pos.x, pos.y
  if type(pos.GetXY) == "function" then x, y = pos:GetXY() end
  if secret(x) or secret(y) or type(x) ~= "number" or type(y) ~= "number" then return nil end
  if x < 0 or x > 1 or y < 0 or y > 1 then return nil end
  return x, y
end

local function isDead() return flag(UnitIsDeadOrGhost, "player") end
local function inFight() return Ask.fighting or flag(UnitAffectingCombat, "player") end

-- "dead" or "combat" while LayerSwap's own swap is blocked and Stealth may ask instead; nil otherwise
function Ask.blocked()
  if not FOREVER then return nil end
  local db = getDB()
  if isDead() then return db.allowDead ~= false and "dead" or nil end
  if inFight() or (Ask.foughtAt and GetTime() - Ask.foughtAt < Ask.REST) then
    return db.allowCombat ~= false and "combat" or nil
  end
end

-- The layer: a creature's GUID carries it (Creature-0-<server>-<map>-<zoneUID>-...), the same id LayerSwap uses.
function Ask.read(unit)
  if GetTime() < (Ask.staleUntil or 0) then return end
  local okG, guid = pcall(UnitGUID, unit)
  if not okG or not plain(guid) then return end
  local kind, _, server, _, zoneUID = strsplit("-", guid)
  if (kind ~= "Creature" and kind ~= "Vehicle") or not server or not zoneUID then return end
  if flag(UnitPlayerControlled, unit) then return end   -- pets and totems carry where they were made
  local id = server .. "-" .. zoneUID
  Ask.seen = { id = id, zone = zoneMap(), at = time() }
  local j = Ask.joined
  -- only the server part names the layer (LayerSwap: the second part differs between players on one layer)
  if j and not j.movedAt and server ~= string.match(j.layer, "^([^%-]+)") and GetTime() - j.at > 1 then Ask.moved() end
end

-- our own reading, or the layer LayerSwap read last in this zone - whichever is newer and since the last move
function Ask.layer(zone)
  local best, bestAt
  local s = Ask.seen
  if s and s.zone == zone and s.at >= Ask.movedAt then best, bestAt = s.id, s.at end
  local name = mapName(zone)
  local list = type(LayerSwapDB) == "table" and LayerSwapDB.layers
  if name and type(list) == "table" then
    for id, l in pairs(list) do
      if type(id) == "string" and type(l) == "table" and l.zone == name and type(l.last) == "number"
         and l.last >= Ask.movedAt and (not bestAt or l.last > bestAt) then
        best, bestAt = id, l.last
      end
    end
  end
  return best
end

function Ask.shifted()
  Ask.seen, Ask.movedAt, Ask.staleUntil = nil, time(), GetTime() + 3
end

local refreshButtons   -- set below

-- the /who window and chat stay out of it while our search runs
function Ask.hush(req)
  req.muted = {}
  for _, name in ipairs({ "FriendsFrame", "WhoFrame", "LFGWhoListFrame" }) do
    local f = _G[name]
    if f and f.IsEventRegistered and f.UnregisterEvent then
      local okR, reg = pcall(f.IsEventRegistered, f, "WHO_LIST_UPDATE")
      local okV, vis = pcall(f.IsVisible, f)
      if okR and okV and reg == true and vis ~= true then
        pcall(f.UnregisterEvent, f, "WHO_LIST_UPDATE")
        req.muted[#req.muted + 1] = f
      end
    end
  end
end

function Ask.unhush(req)
  if not req.muted then return end
  for _, f in ipairs(req.muted) do pcall(f.RegisterEvent, f, "WHO_LIST_UPDATE") end
  req.muted = nil
  local open = false
  for _, name in ipairs({ "WhoFrame", "LFGWhoListFrame" }) do
    local f = _G[name]
    if f and f.IsVisible then
      local ok, vis = pcall(f.IsVisible, f)
      if ok and vis == true then open = true end
    end
  end
  if not open and C_FriendList and C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, false) end
end

function Ask.stop(line)
  local req = Ask.req
  Ask.req = nil
  if req then
    req.over = true
    Ask.unhush(req)
  end
  if line then say(line) end
  if refreshButtons then refreshButtons() end
end

function Ask.start()
  if Ask.req then Ask.stop("swap request cancelled."); return end
  if not FOREVER then say("swapping while dead or in combat is for WoW Forever only."); return end
  local why = Ask.blocked()
  if not why then
    say("nothing is stopping LayerSwap's own Swap button right now - use that.")
    return
  end
  if type(LayerSwapDB) ~= "table" then say("LayerSwap isn't loaded."); return end
  if IsInGroup() then say("leave your group first."); return end
  if flag(IsInInstance) then say("swaps work in the open world only."); return end
  if flag(UnitOnTaxi, "player") then say("land first."); return end
  if not (C_FriendList and C_FriendList.SendWho and C_FriendList.GetNumWhoResults and C_FriendList.GetWhoInfo
          and C_ChatInfo and C_ChatInfo.SendAddonMessage) then
    say("this client can't search for players.")
    return
  end
  local now = GetTime()
  if now - (Ask.otherWhoAt or -100) < Ask.WHO_TIMEOUT then say("the player search is busy - try again in a few seconds."); return end
  if now - (Ask.whoAt or -100) < Ask.WHO_EVERY then say("wait a few seconds between swap requests."); return end
  local zone = zoneMap()
  local zname = mapName(zone)
  if not zone or not zname then say("can't read your zone."); return end
  local layer = Ask.layer(zone)
  if not layer then say("your layer isn't known yet - target or mouse over a nearby NPC, then try again."); return end

  local x, y = mapSpot(zone)
  local line = "inv layer <LS " .. zone .. " not " .. layer .. " r3"
    .. (x and string.format(" %.1f,%.1f", x * 100, y * 100) or "") .. ">"
  local req = { zone = zone, layer = layer, line = line, queue = {}, asked = {}, heard = {}, hosts = 0,
                sent = 0, rounds = 0, phase = "search", why = why }
  Ask.req = req
  Ask.hush(req)
  if C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, true) end

  -- the zone's map, then a class at a time on later clicks, so each search can find other players
  local class = Ask.round > 0 and Ask.CLASSES[Ask.round] or nil
  Ask.round = (Ask.round + 1) % (#Ask.CLASSES + 1)
  local tag = plain(WHO_TAG_ZONE) and WHO_TAG_ZONE or "z-"
  local text = tag .. '"' .. zname .. '"'
  local origin = (Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social) or 1
  local filters = { classIDs = class and { class } or {}, raceIDs = {}, uiMapIDs = { zone } }
  Ask.ownWho = true
  local ok, err = pcall(C_FriendList.SendWho, text, origin, filters)
  if not ok then ok, err = pcall(C_FriendList.SendWho, text, origin) end
  Ask.ownWho = false
  if not ok then
    Ask.stop("the player search failed: " .. tostring(err))
    return
  end
  Ask.whoAt = now
  say("asking for a swap (" .. (why == "dead" and "dead" or "in combat") .. ") - searching " .. zname .. "...")
  refreshButtons()
  C_Timer.After(Ask.WHO_TIMEOUT, function()
    if Ask.req == req and req.phase == "search" then Ask.stop("the player search timed out - try again.") end
  end)
end

function Ask.results()
  local req = Ask.req
  if not req or req.phase ~= "search" then return end
  Ask.unhush(req)
  if IsInGroup() or zoneMap() ~= req.zone then Ask.stop("stopped - your zone or group changed."); return end
  local ok, n = pcall(C_FriendList.GetNumWhoResults)
  if not ok or secret(n) or type(n) ~= "number" then Ask.stop("couldn't read the player search."); return end
  local me = shortName(UnitName("player"))
  local now = time()
  for name, at in pairs(Ask.recent) do
    if now - at >= Ask.REMEMBER then Ask.recent[name] = nil end
  end
  for i = 1, math.min(n, 50) do
    local okI, info = pcall(C_FriendList.GetWhoInfo, i)
    local full = okI and type(info) == "table" and not secret(info) and info.fullName or nil
    local short = shortName(full)
    if short and short ~= me and not req.asked[short] and not Ask.recent[full] then
      req.asked[short] = true
      req.queue[#req.queue + 1] = full
    end
  end
  if #req.queue == 0 then
    Ask.stop("found nobody new to ask in this zone - try again in a moment (each search looks at different players).")
    return
  end
  req.phase = "send"
  Ask.send(req)
end

function Ask.send(req)
  if Ask.req ~= req then return end
  req.rounds = req.rounds + 1
  local n = 0
  while #req.queue > 0 and n < Ask.BURST do
    local name = req.queue[1]
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, Ask.PREFIX, req.line, "WHISPER", name)
    if ok and not secret(res) and res == 3 then break end   -- held back by the client: try the rest next second
    table.remove(req.queue, 1)
    n = n + 1
    if ok and (res == nil or res == 0 or res == true) then
      req.sent = req.sent + 1
      Ask.recent[name] = time()
    end
  end
  if #req.queue > 0 and req.rounds < Ask.ROUNDS then
    C_Timer.After(1, function() Ask.send(req) end)
    return
  end
  if req.sent == 0 then Ask.stop("the game held back every request - try again in a moment."); return end
  req.phase = "wait"
  say("asked " .. req.sent .. (req.sent == 1 and " player" or " players") .. " - accept a host's invite when it comes.")
  refreshButtons()
  C_Timer.After(Ask.WAIT, function()
    if Ask.req == req then Ask.stop("no host invited you in time - try again.") end
  end)
end

-- "heard <asker>|<their layer>|<zone>|<mark>" from a LayerSwap user we asked; "h" means it will invite
function Ask.heard(text, sender)
  local req = Ask.req
  local from = shortName(sender)
  if not req or not from or not req.asked[from] or req.heard[from] then return end
  local who, _, _, mark = string.match(text, "^heard ([^|]*)|([^|]*)|([^|]*)|([^|]*)$")
  if shortName(who) ~= shortName(UnitName("player")) then return end
  req.heard[from] = true
  if mark == "h" then
    req.hosts = req.hosts + 1
    if req.hosts == 1 then say("a host heard you - an invite is on the way.") end
  end
end

local function closeInvite()
  if type(DeclineGroup) == "function" then pcall(DeclineGroup) end
  if type(StaticPopup_Hide) == "function" then
    pcall(StaticPopup_Hide, "PARTY_INVITE")
    C_Timer.After(0, function() pcall(StaticPopup_Hide, "PARTY_INVITE") end)
  end
end

-- a friend's invite stays the player's, as LayerSwap leaves it
local function isFriend(name)
  if not (C_FriendList and C_FriendList.GetFriendInfo) then return false end
  local ok, info = pcall(C_FriendList.GetFriendInfo, name)
  return ok and type(info) == "table"
end

function Ask.invite(name, otherShard)
  local req = Ask.req
  local from = shortName(name)
  if not req or not from or not req.asked[from] then return end
  if not secret(otherShard) and otherShard == false and not isFriend(name) then
    -- the game says this host is on your own layer: joining would change nothing
    closeInvite()
    say("a host on your own layer invited you - declined, still waiting for another.")
    return
  end
  req.inviter, req.inviteAt = from, GetTime()
  say("invite from " .. from .. " - accept it to swap.")
end

function Ask.join()
  local req = Ask.req
  if not req then return end
  if not req.inviter or GetTime() - req.inviteAt > 65 then Ask.stop("you joined a group - swap request stopped."); return end
  local j = { leader = req.inviter, layer = req.layer, at = GetTime() }
  Ask.stop()
  Ask.joined = j
  refreshButtons()
  C_Timer.After(Ask.JOIN_TIMEOUT, function()
    if Ask.joined == j and not j.movedAt then
      Ask.joined = nil
      say("no layer change seen - if the swap didn't happen, leave the group yourself.")
      refreshButtons()
    end
  end)
end

local function leaderShort()
  for i = 1, 4 do
    local unit = "party" .. i
    if flag(UnitExists, unit) and flag(UnitIsGroupLeader, unit) then
      local ok, name = pcall(UnitName, unit)
      if ok then return shortName(name) end
    end
  end
end

function Ask.moved()
  local j = Ask.joined
  if not j or j.movedAt then return end
  j.movedAt = GetTime()
  if type(LayerSwapDB) == "table" and LayerSwapDB.stayInGroup then   -- LayerSwap's Auto leave is off
    say("swapped. LayerSwap's Auto leave is off, so you're still in the group.")
    Ask.joined = nil
    refreshButtons()
    return
  end
  C_Timer.After(Ask.LEAVE_AFTER, function()
    if Ask.joined ~= j then return end
    Ask.joined = nil
    refreshButtons()
    if not IsInGroup() then return end
    if leaderShort() ~= j.leader then say("swapped - the group changed, so leave it yourself."); return end
    local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
    if type(leave) ~= "function" or not pcall(leave) then say("swapped - couldn't leave the group, leave it yourself."); return end
    say("swapped - left the host's group.")
  end)
end

-- the button: on LayerSwap's mini bar and under its panel, only while it's needed

local miniButton, panelButton

local function buttonText()
  if Ask.req then return Ask.req.phase == "wait" and "Stop waiting" or "Cancel swap" end
  if Ask.joined then return "Swapping..." end
  local why = Ask.blocked()
  return why == "dead" and "Swap (dead)" or "Swap (combat)"
end

local function wanted()
  local db = getDB()
  return db.swapButton ~= false and (Ask.req ~= nil or Ask.joined ~= nil or Ask.blocked() ~= nil)
end

local function tooltip(self)
  if not GameTooltip then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText("LayerSwap Stealth: " .. buttonText())
  if not Ask.req and not Ask.joined then
    GameTooltip:AddLine("LayerSwap won't ask right now, so Stealth asks for you.", 1, 1, 1, true)
  end
  GameTooltip:Show()
end

local function attachButtons()
  local mini = _G.LayerSwapMini
  if not miniButton and mini then
    local b = CreateFrame("Button", "LayerSwapStealthMiniSwap", mini, "UIPanelButtonTemplate")
    b:SetSize(24, 24)
    b:SetPoint("LEFT", mini, "RIGHT", 2, 0)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
    icon:SetTexture("Interface\\Icons\\Ability_Stealth")
    b.icon = icon
    b:SetScript("OnClick", function() Ask.start() end)
    b:SetScript("OnEnter", tooltip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:Hide()
    miniButton = b
  end
  local panel = _G.LayerSwapPanel
  if not panelButton and panel then
    local b = CreateFrame("Button", "LayerSwapStealthPanelSwap", panel, "UIPanelButtonTemplate")
    b:SetSize(130, 22)
    b:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", 0, -2)
    b:SetScript("OnClick", function() Ask.start() end)
    b:SetScript("OnEnter", tooltip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:Hide()
    panelButton = b
  end
end

refreshButtons = function()
  if not FOREVER then return end
  attachButtons()
  local show = wanted()
  local text = buttonText()
  if miniButton then
    miniButton:SetShown(show)
    if Ask.req then miniButton.icon:SetVertexColor(1, 0.5, 0.5) else miniButton.icon:SetVertexColor(1, 1, 1) end
    if GameTooltip and GameTooltip:IsOwned(miniButton) then tooltip(miniButton) end
  end
  if panelButton then
    panelButton:SetShown(show)
    panelButton:SetText(text)
  end
end

local askFrame = CreateFrame("Frame")
if FOREVER then
  for _, ev in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
                        "WHO_LIST_UPDATE", "CHAT_MSG_ADDON", "PARTY_INVITE_REQUEST", "GROUP_JOINED", "GROUP_LEFT",
                        "ZONE_CHANGED_NEW_AREA", "SHARD_TRANSFER", "PLAYER_ENTERING_WORLD",
                        "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }) do
    pcall(askFrame.RegisterEvent, askFrame, ev)
  end
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, Ask.PREFIX) end
  if C_FriendList and C_FriendList.SendWho and hooksecurefunc then
    -- another addon's or the player's own /who: our search's results would be mixed up with it
    pcall(hooksecurefunc, C_FriendList, "SendWho", function()
      if Ask.ownWho then return end
      Ask.otherWhoAt = GetTime()
      if Ask.req and Ask.req.phase == "search" then Ask.stop("another player search came in - click again in a moment.") end
    end)
  end
end

askFrame:SetScript("OnEvent", function(_, ev, a1, a2, a3, a4, _, a6)
  if ev == "PLAYER_REGEN_DISABLED" then
    Ask.fighting = true
  elseif ev == "PLAYER_REGEN_ENABLED" then
    Ask.fighting, Ask.foughtAt = false, GetTime()
  elseif ev == "WHO_LIST_UPDATE" then
    Ask.results()
  elseif ev == "CHAT_MSG_ADDON" then
    if not secret(a1) and a1 == Ask.PREFIX and not secret(a3) and a3 == "WHISPER" and plain(a2) then Ask.heard(a2, a4) end
  elseif ev == "PARTY_INVITE_REQUEST" then
    Ask.invite(not secret(a1) and a1 or nil, a6)
  elseif ev == "GROUP_JOINED" then
    Ask.join()
  elseif ev == "GROUP_LEFT" then
    Ask.joined = nil
  elseif ev == "SHARD_TRANSFER" then
    Ask.shifted()
    if Ask.joined then Ask.moved() end
    if Ask.req then Ask.stop("stopped - your layer changed.") end
  elseif ev == "ZONE_CHANGED_NEW_AREA" or ev == "PLAYER_ENTERING_WORLD" then
    Ask.shifted()
    if Ask.req and ev == "ZONE_CHANGED_NEW_AREA" then Ask.stop("stopped - you changed zone.") end
  elseif ev == "PLAYER_TARGET_CHANGED" then
    Ask.read("target")
  elseif ev == "UPDATE_MOUSEOVER_UNIT" then
    Ask.read("mouseover")
  elseif ev == "NAME_PLATE_UNIT_ADDED" then
    if plain(a1) then Ask.read(a1) end
  end
  refreshButtons()
end)

-- ---------------------------------------------------------------------------------------
-- Options -> AddOns -> LayerSwap Stealth

local category

local function hostText()
  local on = hostOn()
  if on == nil then return "|cffff5555LayerSwap isn't loaded.|r" end
  return "LayerSwap Host is " .. (on and "|cff55ff55ON|r" or "|cffaaaaaaOFF|r") .. "."
end

local function nextLoginText()
  local db, on = getDB(), hostOn()
  if db.paused then return "At your next login LayerSwap turns Host on as usual." end
  if on then return "Host is on, so it stays on at your next login." end
  return "At your next login Stealth turns Host off again."
end

local function otherAddonLoaded()
  local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  return type(f) == "function" and f("LayerSwapWhileDead") and true or false
end

local function buildOptions()
  if options then return end
  local o = CreateFrame("Frame", "LayerSwapStealthOptions", UIParent)
  o.name = "LayerSwap Stealth"
  o:Hide()

  local title = o:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", o, "TOPLEFT", 16, -16)
  title:SetText("LayerSwap |cfffff569Stealth|r")
  local version = o:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  version:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 1)
  local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local v = type(getMeta) == "function" and getMeta("LayerSwapStealth", "Version") or nil
  version:SetText(v and ("v" .. v) or "")
  local sub = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetPoint("RIGHT", o, "RIGHT", -16, 0)
  sub:SetJustifyH("LEFT")
  sub:SetText("Keeps LayerSwap's Host off unless you turn it on yourself, and lets you swap while dead or in combat. Settings are per character.")

  o.checks = {}
  local y = -66
  local function header(text)
    local h = o:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    h:SetPoint("TOPLEFT", o, "TOPLEFT", 16, y)
    h:SetText(text)
    y = y - 26
  end
  local function check(key, label, note, get, set)
    local cb = CreateFrame("CheckButton", "LayerSwapStealthOption" .. key, o, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", o, "TOPLEFT", 16, y)
    local name = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    name:SetPoint("RIGHT", o, "RIGHT", -16, 0)
    name:SetJustifyH("LEFT")
    name:SetText(label)
    local line = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    line:SetPoint("RIGHT", o, "RIGHT", -16, 0)
    line:SetJustifyH("LEFT")
    line:SetText(note)
    cb.get = get
    cb:SetScript("OnClick", function(self)
      set(self:GetChecked() and true or false)
      o.sync()
      refreshButtons()
    end)
    o.checks[#o.checks + 1] = cb
    y = y - 44
    return cb
  end

  header("Host")

  check("Active", "Keep Host off when I log in",
    "If you log out with Host off, Stealth turns it off again at your next login.",
    function() return not getDB().paused end,
    function(on) getDB().paused = (not on) or nil end)

  check("AfterSwap", "Keep Host off after a swap",
    "LayerSwap turns Host on for 4 minutes after you swap. Stealth turns it straight back off.",
    function() return not getDB().allowSwapHost end,
    function(on) getDB().allowSwapHost = (not on) or nil end)

  check("Quiet", "Quiet login",
    "Hide LayerSwap's status lines and print one short line instead.",
    function() return not getDB().loud end,
    function(on) getDB().loud = (not on) or nil end)

  local host = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  host:SetPoint("TOPLEFT", o, "TOPLEFT", 20, y - 4)
  local nextLogin = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nextLogin:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 0, -4)
  nextLogin:SetPoint("RIGHT", o, "RIGHT", -16, 0)
  nextLogin:SetJustifyH("LEFT")

  local toggle = CreateFrame("Button", "LayerSwapStealthOptionsHost", o, "UIPanelButtonTemplate")
  toggle:SetSize(160, 22)
  toggle:SetPoint("TOPLEFT", nextLogin, "BOTTOMLEFT", -2, -8)
  toggle:SetScript("OnClick", function()
    local on = hostOn()
    if on == nil then return end
    runLS(on and "off" or "on", false)
    o.sync()
  end)
  y = y - 82

  header("Swapping" .. (FOREVER and "" or " |cffaaaaaa(WoW Forever only)|r"))

  check("Dead", "Swap while dead",
    "LayerSwap won't ask for a swap while you're dead or a ghost. Stealth asks for you instead.",
    function() return getDB().allowDead ~= false end,
    function(on) if on then getDB().allowDead = nil else getDB().allowDead = false end end)

  check("Combat", "Swap in combat",
    "LayerSwap won't ask in combat or for " .. Ask.REST .. " seconds after it. Stealth asks for you instead.",
    function() return getDB().allowCombat ~= false end,
    function(on) if on then getDB().allowCombat = nil else getDB().allowCombat = false end end)

  check("Button", "Show the swap button",
    "A Stealth button beside LayerSwap's mini bar and under its panel, shown only while LayerSwap won't swap. /lss swap does the same (put it in a macro for a key).",
    function() return getDB().swapButton ~= false end,
    function(on) if on then getDB().swapButton = nil else getDB().swapButton = false end end)
  y = y - 12   -- that note runs to two lines

  local warn = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  warn:SetPoint("TOPLEFT", o, "TOPLEFT", 20, y - 2)
  warn:SetPoint("RIGHT", o, "RIGHT", -16, 0)
  warn:SetJustifyH("LEFT")

  o.sync = function()
    for _, cb in ipairs(o.checks) do cb:SetChecked(cb.get()) end
    host:SetText(hostText())
    nextLogin:SetText(nextLoginText())
    local on = hostOn()
    toggle:SetText(on and "Turn Host off" or "Turn Host on")
    if on == nil then toggle:Disable() else toggle:Enable() end
    warn:SetText(otherAddonLoaded()
      and "|cffffff00LayerSwapWhileDead is also loaded.|r Turn it off in the AddOns list - Stealth does the same now, and two buttons would ask twice."
      or "")
  end
  o:SetScript("OnShow", o.sync)

  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, o, o.name)
    if ok and cat then
      category = cat
      pcall(Settings.RegisterAddOnCategory, cat)
    end
  elseif InterfaceOptions_AddCategory then
    pcall(InterfaceOptions_AddCategory, o)
  end
  options = o
end

local function openOptions()
  if InCombatLockdown and InCombatLockdown() then say("the options open after combat."); return end
  buildOptions()
  if category and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(category.GetID and category:GetID() or category.ID)
  elseif InterfaceOptionsFrame_OpenToCategory then
    -- twice: the old frame doesn't scroll to the entry on the first call
    InterfaceOptionsFrame_OpenToCategory(options)
    InterfaceOptionsFrame_OpenToCategory(options)
  end
end

-- ---------------------------------------------------------------------------------------
-- events

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(self, event, isLogin)
  local db = getDB()

  if event == "PLAYER_LOGIN" then
    buildOptions()
    if C_Timer and C_Timer.NewTicker then
      C_Timer.NewTicker(1, function()
        afterSwapCheck()
        refreshButtons()   -- the rest after a fight runs out, LayerSwap's mini bar appears late
      end)
    end
    return
  end

  if event == "PLAYER_LOGOUT" then
    local on = hostOn()
    if on ~= nil then db.hostOn = on end
    return
  end

  self:UnregisterEvent("PLAYER_ENTERING_WORLD")
  if FOREVER and otherAddonLoaded() then
    C_Timer.After(3, function()
      say("|cffffff00LayerSwapWhileDead is also loaded|r - Stealth swaps while dead or in combat now, so turn that addon off.")
    end)
  end
  local first = not db.loaded
  db.loaded = true
  if db.paused then return end
  if not (first or (isLogin and not db.hostOn)) then return end
  C_Timer.After(2, turnOff)
end)

-- ---------------------------------------------------------------------------------------
-- /lss

local function status()
  local db = getDB()
  say("Stealth is " .. (db.paused and "|cffffff00paused|r" or "|cff55ff55active|r")
    .. " on this character. " .. hostText())
  say(nextLoginText())
end

SLASH_LAYERSWAPSTEALTH1 = "/lss"
SLASH_LAYERSWAPSTEALTH2 = "/layerswapstealth"
SlashCmdList["LAYERSWAPSTEALTH"] = function(msg)
  msg = string.lower(strtrim(tostring(msg or "")))
  local db = getDB()
  if msg == "" or msg == "status" then
    status()
  elseif msg == "pause" then
    db.paused = true
    say("paused on this character. LayerSwap will turn Host on at your next login. /lss resume to undo.")
  elseif msg == "resume" then
    db.paused = nil
    say("active again on this character.")
    status()
  elseif msg == "swap" then
    Ask.start()
  elseif msg == "options" or msg == "config" or msg == "settings" then
    openOptions()
  else
    say("/lss - status   /lss options - settings   /lss swap - swap while dead or in combat   /lss pause - stop keeping Host off on this character   /lss resume - start again")
  end
  syncOptions()
end
