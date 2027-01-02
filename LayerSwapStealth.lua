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
local function syncOptions() if options and options:IsShown() then options.refresh() end end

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
  LEAVE_AFTER = 3.5,      -- seconds in the host's group after the move, until the player picks a time in LayerSwap
  JOIN_TIMEOUT = 30,      -- no move seen by then: the swap failed
  LATE_MOVE = 30,         -- a move this long after a swap was given up on, still in the group, is still that swap
  CLASSES = { "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" },   -- both factions have all nine on WoW Forever
  recent = {}, round = 0, movedAt = 0,
}

-- LayerSwap 1.14.72 wraps C_ChatInfo.SendAddonMessage so that only LayerSwap's own messages go out under its prefix
-- (anything else gets 9 back). The !LayerSwapStealthLoader folder loads before LayerSwap and keeps the client's own
-- function as LayerSwapStealth_Send, so the asks go out through that. Without the loader the wrapped one is all
-- there is.
do
  local kept = rawget(_G, "LayerSwapStealth_Send")
  Ask.sendFn = type(kept) == "function" and kept or (C_ChatInfo and C_ChatInfo.SendAddonMessage)
  Ask.hasLoader = type(kept) == "function"
  Ask.BLOCKED = 9   -- LayerSwap's answer to a message it didn't send
end

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) == true end
local function plain(v) return not secret(v) and type(v) == "string" and v ~= "" end
local function shortName(name) if plain(name) then return (string.match(name, "^([^%-]+)")) end end
local function flag(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn, ...)
  return ok and not secret(v) and v == true
end

-- Maps. Requests and layers are keyed by the zone-level map, so a sub-zone, cave or building is walked up to the zone
-- that holds it (a few levels at most).
local MAP_ZONE = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3

local function mapInfo(id)
  if secret(id) or type(id) ~= "number" or id <= 0 or not (C_Map and C_Map.GetMapInfo) then return nil end
  local ok, info = pcall(C_Map.GetMapInfo, id)
  if ok and type(info) == "table" then return info end
end

local function zoneMap()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local okHere, here = pcall(C_Map.GetBestMapForUnit, "player")
  local info = okHere and mapInfo(here)
  if not info then return nil end
  local id = here
  for _ = 1, 5 do
    local kind = info.mapType
    if secret(kind) or type(kind) ~= "number" or kind < MAP_ZONE then break end   -- unreadable, or above zone level
    if kind == MAP_ZONE then return id end
    id = info.parentMapID
    info = mapInfo(id)
    if not info then break end
  end
  return here
end

local function mapName(id)
  local info = mapInfo(id)
  return info and plain(info.name) and info.name or nil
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

-- why a swap may not start now although Stealth could ask: the player turned that kind of swap off
function Ask.turnedOff()
  local db = getDB()
  if isDead() then return db.allowDead == false and "Swap while dead" or nil end
  if db.allowCombat == false and (inFight() or (Ask.foughtAt and GetTime() - Ask.foughtAt < Ask.REST)) then return "Swap in combat" end
end

-- The layer: a creature's GUID carries it (Creature-0-<server>-<map>-<zoneUID>-...), the same id LayerSwap uses.
function Ask.read(unit)
  if GetTime() < (Ask.staleUntil or 0) then return end
  local okG, guid = pcall(UnitGUID, unit)
  if not okG or not plain(guid) then return end
  -- <kind>-0-<server>-<instance>-<zoneUID>-<npc>-<spawn>; only NPCs (and vehicles) say where they stand
  local kind, server, zoneUID = string.match(guid, "^(%a+)%-%d+%-(%d+)%-%d+%-(%d+)%-")
  if kind ~= "Creature" and kind ~= "Vehicle" then return end
  if flag(UnitPlayerControlled, unit) then return end   -- pets and totems carry where they were made
  local id = string.format("%s-%s", server, zoneUID)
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

-- one /who search term: the client's own localized tag (or the English one) and the quoted value
function Ask.whoTerm(tag, fallback, value)
  return string.format('%s"%s"', plain(tag) and tag or fallback, value)
end

-- the class for this press: none on the first, then each in turn
function Ask.nextClass()
  local class = Ask.CLASSES[Ask.round]   -- round 0 has no class
  Ask.round = Ask.round < #Ask.CLASSES and Ask.round + 1 or 0
  return class
end

function Ask.start()
  if Ask.req then Ask.stop("swap request cancelled."); return end
  if not FOREVER then say("Stealth's swaps are for WoW Forever only."); return end
  local off = Ask.turnedOff()
  if off then say("\"" .. off .. "\" is turned off in /lss options."); return end
  local why = Ask.blocked()   -- nil on an ordinary swap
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
  local held = Ask.capLeft()
  if held > 0 then
    -- the zone's swaps are used up (LayerSwap's count and Stealth's together)
    say("no swaps left in this zone - the game allows " .. Ask.CAP .. ". Refresh in " .. Ask.clock(held) .. ".")
    return
  end
  local layer = Ask.layer(zone)
  if not layer then say("your layer isn't known yet - target or mouse over a nearby NPC, then try again."); return end

  local x, y = mapSpot(zone)
  local line = "inv layer <LS " .. zone .. " not " .. layer .. " r3"
    .. (x and string.format(" %.1f,%.1f", x * 100, y * 100) or "") .. ">"
  local req = { zone = zone, layer = layer, line = line, queue = {}, asked = {}, askedFirst = {}, heard = {}, heardBy = 0, hosts = 0,
                sent = 0, rounds = 0, phase = "search", why = why }
  Ask.req = req
  Ask.hush(req)
  if C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, true) end

  -- the first press searches the whole zone, each later one a single class too, so every search turns up other
  -- players. The game ignores the class filter, so the class is written into the search text instead.
  local text = Ask.whoTerm(WHO_TAG_ZONE, "z-", zname)
  local class = Ask.nextClass()
  if class then
    local shown = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[class]
    if not plain(shown) then shown = class:sub(1, 1) .. class:sub(2):lower() end
    text = text .. " " .. Ask.whoTerm(WHO_TAG_CLASS, "c-", shown)
  end
  local social = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social or 1
  local filters = { classIDs = {}, raceIDs = {}, uiMapIDs = { zone } }
  Ask.ownWho = true
  local ok, err = pcall(C_FriendList.SendWho, text, social, filters)
  if not ok then ok, err = pcall(C_FriendList.SendWho, text, social) end
  Ask.ownWho = false
  if not ok then
    Ask.stop("the player search failed: " .. tostring(err))
    return
  end
  Ask.whoAt = now
  say("asking for a swap" .. (why == "dead" and " (dead)" or why and " (in combat)" or "") .. " - searching " .. zname .. "...")
  if why == "dead" and not Ask.toldDeadRest then
    -- LayerSwap 1.14.72 hosts rest a guest that joins dead or as a ghost: no invite from that host for 24 hours
    Ask.toldDeadRest = true
    say("note: a host on LayerSwap 1.14.72 or newer won't invite you again for 24 hours after you join it dead.")
  end
  refreshButtons()
  C_Timer.After(Ask.WHO_TIMEOUT, function()
    if Ask.req == req and req.phase == "search" then Ask.stop("the player search timed out - try again.") end
  end)
end

-- a name as a key: without the realm, lower case; and its first word alone (WoW Forever surnames)
local function nameKeys(name)
  if not plain(name) then return nil end
  local bare = string.lower(string.match(name, "^([^%-]+)") or name)
  return bare, string.match(bare, "^(%S+)")
end

function Ask.markAsked(req, name)
  local whole, first = nameKeys(name)
  if whole then req.asked[whole] = true end
  if first then req.askedFirst[first] = true end
end

function Ask.wasAsked(req, name)
  local whole, first = nameKeys(name)
  return (whole and req.asked[whole]) or (first and req.askedFirst[first]) or false
end

function Ask.results()
  local req = Ask.req
  if not req or req.phase ~= "search" then return end
  Ask.unhush(req)
  if IsInGroup() or zoneMap() ~= req.zone then Ask.stop("stopped - your zone or group changed."); return end
  local ok, n = pcall(C_FriendList.GetNumWhoResults)
  if not ok or secret(n) or type(n) ~= "number" then Ask.stop("couldn't read the player search."); return end
  local me = nameKeys(GetUnitName and GetUnitName("player", false) or UnitName("player"))
  local now = time()
  for name, at in pairs(Ask.recent) do
    if now - at >= Ask.REMEMBER then Ask.recent[name] = nil end
  end
  for i = 1, math.min(n, 50) do
    local okI, info = pcall(C_FriendList.GetWhoInfo, i)
    local full = okI and type(info) == "table" and not secret(info) and info.fullName or nil
    local whole = nameKeys(full)
    if whole and whole ~= me and not Ask.wasAsked(req, full) and not Ask.recent[full] and not Ask.skipping(full) then
      Ask.markAsked(req, full)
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
    local ok, res = pcall(Ask.sendFn, Ask.PREFIX, req.line, "WHISPER", name)
    if ok and not secret(res) and res == 3 then break end   -- held back by the client: try the rest next second
    if ok and not secret(res) and res == Ask.BLOCKED then req.blocked = true; req.queue = {}; break end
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
  if req.sent == 0 then
    if req.blocked then
      Ask.stop("LayerSwap blocked the request - since 1.14.72 it lets only its own messages out. "
        .. (Ask.hasLoader and "The LayerSwap Stealth Loader loaded too late to help - another addon may load LayerSwap early."
            or "It needs the LayerSwap Stealth Loader (the !LayerSwapStealthLoader folder), which comes with LayerSwap Stealth"
               .. " 1.1.6 and newer: update LayerSwap Stealth, check the Loader is enabled in the AddOns list, and /reload."))
    else
      Ask.stop("the game held back every request - try again in a moment.")
    end
    return
  end
  req.phase, req.waitUntil = "wait", GetTime() + Ask.WAIT
  say("asked " .. req.sent .. (req.sent == 1 and " player" or " players") .. " - accept a host's invite when it comes.")
  refreshButtons()
  C_Timer.After(Ask.WAIT, function()
    if Ask.req == req then Ask.stop("no host invited you in time - try again.") end
  end)
end

-- "heard <asker>|<their layer>|<zone>|<mark>" from a LayerSwap user we asked; "h" means it will invite
function Ask.heard(text, sender)
  local req = Ask.req
  local from = nameKeys(sender)
  if not req or not from or not Ask.wasAsked(req, sender) or req.heard[from] then return end
  local who, _, _, mark = string.match(text, "^heard ([^|]*)|([^|]*)|([^|]*)|([^|]*)$")
  local _, whoFirst = nameKeys(who)
  local _, meFirst = nameKeys(UnitName("player"))
  if not whoFirst or whoFirst ~= meFirst then return end
  req.heard[from], req.heardBy = true, req.heardBy + 1
  if mark == "h" then
    req.hosts = req.hosts + 1
    if req.hosts == 1 then say("a host heard you - an invite is on the way.") end
  end
end

-- a friend's invite stays the player's, as LayerSwap leaves it
local function isFriend(name)
  if not (C_FriendList and C_FriendList.GetFriendInfo) then return false end
  local ok, info = pcall(C_FriendList.GetFriendInfo, name)
  return ok and type(info) == "table"
end

-- ---------------------------------------------------------------------------------------
-- The zone's swap limit
--
-- The game moves a character about LIMIT times an hour in each zone. Stealth keeps a log of its own swaps per zone in
-- LayerSwapStealthDB.swaps[zone] = { at = { times }, holdUntil = time }, and reads LayerSwap's count alongside it
-- without changing it (LayerSwap 1.14.79 refuses to swap once another addon has written into its saved data).

local LIMIT, HOUR = 10, 3600

-- the name LayerSwap files its count under on WoW Forever: first name and surname, joined by the game's separator
local function countName()
  if not FOREVER then return nil end
  local ok, first, surname = pcall(UnitName, "player")
  if not (ok and plain(first)) then return nil end
  if not plain(surname) then return first end
  local names = Constants and Constants.CharacterNameSeparatorConsts
  local joiner = names and names.CHARACTERNAME_SURNAME_SEPARATOR
  return first .. (plain(joiner) and joiner or " ") .. surname
end

local function zoneKey()
  local z = zoneMap()
  return z and tostring(z) or nil
end

-- LayerSwap's swaps in this zone (read only) and the time it holds the zone until, if it does
local function theirSwaps(key, now)
  local saved = type(LayerSwapDB) == "table" and LayerSwapDB.limit
  if type(saved) ~= "table" or saved.who ~= countName() or type(saved.zones) ~= "table" then return {}, nil end
  local z = saved.zones[key]
  if type(z) ~= "table" then return {}, nil end
  -- a hold LayerSwap marked unsure or maybe holds nothing (LayerSwap 1.14.70)
  local held = type(z.hold) == "number" and z.hold > now and not z.unsure and not z.maybe and z.hold or nil
  return type(z.moves) == "table" and z.moves or {}, held
end

-- Stealth's own log for this zone; made when create is set
local function ourSwaps(key, create)
  local db = getDB()
  db.limit = nil   -- the 1.1.6-1.1.9 layout; its swaps are at most two hours old and simply dropped
  if type(db.swaps) ~= "table" then
    if not create then return nil end
    db.swaps = {}
  end
  local z = db.swaps[key]
  if type(z) ~= "table" or type(z.at) ~= "table" then
    if not create then return nil end
    z = { at = {} }
    db.swaps[key] = z
  end
  return z
end

-- both counts' swaps of the last two hours, oldest first
local function recentSwaps(key, now)
  local list = {}
  local function take(times)
    for _, t in ipairs(times) do
      if type(t) == "number" and now - t <= 2 * HOUR then table.insert(list, t) end
    end
  end
  take((theirSwaps(key, now)))
  local ours = ourSwaps(key)
  if ours then take(ours.at) end
  table.sort(list)
  return list
end

-- seconds until the game moves you again in this zone; 0 when it does now
function Ask.capLeft()
  if not FOREVER then return 0 end
  local key, now = zoneKey(), time()
  if not key then return 0 end
  local _, theirHold = theirSwaps(key, now)
  local ours = ourSwaps(key)
  local untilAt = math.max(theirHold or 0, ours and type(ours.holdUntil) == "number" and ours.holdUntil or 0)
  -- LIMIT swaps inside an hour use the zone up until the earliest of them is an hour old
  local list = recentSwaps(key, now)
  local earliest = list[#list - LIMIT + 1]
  if earliest then untilAt = math.max(untilAt, earliest + HOUR) end
  return math.max(0, untilAt - now)
end

-- swaps made in this zone in the last hour (both counts), and the seconds until the earliest of them runs out
function Ask.capUsed()
  local key, now = zoneKey(), time()
  if not key then return 0 end
  local used, first = 0, nil
  for _, t in ipairs(recentSwaps(key, now)) do
    if now - t < HOUR then
      used = used + 1
      first = first or t
    end
  end
  return used, first and first + HOUR - now
end

-- the game moved you: one more of the zone's swaps
function Ask.capMoved()
  local key = zoneKey()
  if not key then return end
  local ours, now = ourSwaps(key, true), time()
  table.insert(ours.at, now)
  for i = #ours.at, 1, -1 do
    if now - ours.at[i] > 2 * HOUR then table.remove(ours.at, i) end
  end
  ours.holdUntil = nil
end

-- the game refused to move you here. With LIMIT swaps known inside the hour the zone is used up for an hour from the
-- last of them; with fewer it may not be the limit at all (the game also pulls a player back to its guild's layer, or
-- a move is slow), so nothing is held. Returns true when the zone is held.
function Ask.capRefused()
  local key = zoneKey()
  if not key then return false end
  local ours, now = ourSwaps(key, true), time()
  local list = recentSwaps(key, now)
  local last, earliest = list[#list], list[#list - LIMIT + 1]
  local full = earliest ~= nil and now - last < HOUR and last - earliest < HOUR
  ours.holdUntil = full and last + HOUR or nil
  return full
end

local function clock(sec)
  sec = math.max(0, math.ceil(sec))
  return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end
Ask.CAP, Ask.clock = LIMIT, clock   -- for the code above this section

-- the game didn't move you with this host: it's skipped for SKIP_FOR, and the refusal is counted as LayerSwap counts it.
-- Returns the line to say.
function Ask.refusal(host, pulled)
  local whole = nameKeys(host)
  if whole then Ask.skipped[whole] = time() + Ask.SKIP_FOR end
  local who = host or "the host"
  if Ask.capRefused() then
    return "the game didn't move you - this zone is used up. Try again in " .. clock(Ask.capLeft()) .. ", or try another zone."
  end
  if pulled then
    return "the game moved " .. who .. " to you instead of moving you. With fewer than " .. LIMIT .. " swaps counted that"
      .. " may not be the swap limit, so nothing is held - press Swap layer to try another host, or try another zone."
  end
  return "the game didn't move you with " .. who .. " - that host is skipped and nothing is held. Press Swap layer to"
    .. " try another."
end

-- ---------------------------------------------------------------------------------------
-- Hosts whose swap didn't hold
--
-- The game can move you back to your old layer a few seconds after you leave the host's group. That host is
-- skipped for SKIP_FOR seconds: not asked, so the next press doesn't waste a swap on it.

Ask.SKIP_FOR, Ask.BACK_WATCH, Ask.BORDER = 600, 12, 3
Ask.SAME_LEAVE = 12                 -- seconds in a group whose host shares your layer before the swap is given up on
Ask.skipped = {}

function Ask.skipping(name)
  local whole = nameKeys(name)
  local untilAt = whole and Ask.skipped[whole]
  if untilAt and time() < untilAt then return true end
  if whole then Ask.skipped[whole] = nil end
  return false
end

-- a layer transfer while watching for a move back, checked a moment later: a zone border's change of zone can
-- come just before or just after its transfer, and that is no move back
function Ask.movedBack(transferAt)
  local w = Ask.backWatch
  if not w or transferAt > w.untilAt then return false end
  if math.abs(transferAt - (Ask.zoneAt or -100)) <= Ask.BORDER then return false end
  Ask.backWatch = nil
  local whole = nameKeys(w.host)
  if whole then Ask.skipped[whole] = time() + Ask.SKIP_FOR end
  -- the reason as LayerSwap 1.14.74 gives it in its box after a move back: the game keeps a player outside a group on
  -- layers that match its Preferred Play language and region
  say("the game moved you back to your old layer when you left the host's group - it does that when your preferred"
    .. " language and region (Options - Languages and Social) aren't the ones most players around you use. Turning off"
    .. " Auto leave in LayerSwap's options keeps you in the host's group, and on the new layer. "
    .. (w.host or "That host") .. " won't be used again for " .. math.floor(Ask.SKIP_FOR / 60) .. " minutes.")
  return true
end

-- ---------------------------------------------------------------------------------------
-- The invite and the host's group

Ask.SAME_MAX, Ask.SAME_SAY = 10, 3   -- as LayerSwap (10 from 1.14.73): same-layer invites declined in one ask; the one that says "try another zone"

-- an invite from a host we asked: noted, so joining its group is seen as the swap. Accepting it is yours; only an
-- invite the game marks as from your own layer is declined, as LayerSwap declines it on its own swaps.
function Ask.invite(name, otherShard)
  local req = Ask.req
  if not req or not plain(name) or req.phase == "search" then return end
  if isFriend(name) then return end   -- a friend's invite stays the player's
  -- WoW Forever names can carry a surname ("Afarcoe Boet"), and the game doesn't spell a name the same way
  -- everywhere, so a host we asked is matched by its whole name or its first name
  if not Ask.wasAsked(req, name) then return end
  if not secret(otherShard) and otherShard == false then
    -- joining would change nothing. The mark is trusted for SAME_MAX declines in one ask; after that the invite is left to you
    req.same = (req.same or 0) + 1
    if req.same <= Ask.SAME_MAX then
      if type(DeclineGroup) == "function" then pcall(DeclineGroup) end
      if type(StaticPopup_Hide) == "function" then
        pcall(StaticPopup_Hide, "PARTY_INVITE")
        C_Timer.After(0, function() pcall(StaticPopup_Hide, "PARTY_INVITE") end)
      end
      if req.same == Ask.SAME_SAY then
        say(req.same .. " hosts in a row were on your layer - most players here seem to share it. Try another zone.")
      elseif req.same < Ask.SAME_SAY then
        say(name .. " is on your layer - invite declined, still waiting for another host.")
      end
      return
    end
    req.inviter, req.inviteAt = name, GetTime()
    say("invite from " .. name .. " - the game says they're on your layer, so it may not move you.")
    return
  end
  req.inviter, req.inviteAt = name, GetTime()
  say("invite from " .. name .. " - accept it to swap.")
end

-- the host's party unit: the group's leader
local function hostUnit()
  for i = 1, 4 do
    local unit = "party" .. i
    if flag(UnitExists, unit) and flag(UnitIsGroupLeader, unit) then return unit end
  end
end

-- the group's leader, when it's a player we asked: the host, even if its invite was never seen as one
function Ask.askedLeader(req)
  local unit = hostUnit()
  local name = unit and GetUnitName and GetUnitName(unit, false)
  if plain(name) and Ask.wasAsked(req, name) and not isFriend(name) then return name end
end

function Ask.join()
  local req = Ask.req
  if not req or not IsInGroup() then return end
  if not req.inviter then
    if not hostUnit() and not req.rosterLate then   -- the group's members can come a moment after the join
      req.rosterLate = true
      C_Timer.After(1, function() if Ask.req == req then Ask.join() end end)
      return
    end
    req.inviter, req.inviteAt = Ask.askedLeader(req), GetTime()
  end
  if not req.inviter or GetTime() - req.inviteAt > 65 then Ask.stop("you joined a group - swap request stopped."); return end
  local j = { layer = req.layer, host = req.inviter, at = GetTime() }
  Ask.stop()
  Ask.joined = j
  refreshButtons()
  Ask.watch(j)
end

-- true while the game shows the host on another layer (its party frame's "different shard")
local function hostApart()
  local unit = hostUnit()
  if not unit or type(UnitPhaseReason) ~= "function" then return nil end
  local ok, reason = pcall(UnitPhaseReason, unit)
  if not ok or secret(reason) then return nil end
  local sharding = Enum and Enum.PhaseReason and Enum.PhaseReason.Sharding
  return sharding ~= nil and reason == sharding
end

local function leaveGroup()
  if not IsInGroup() then return true end
  local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
  return type(leave) == "function" and pcall(leave)
end

-- LayerSwap's Auto leave, on its options page: whether the host's group is left for the player, and how many seconds
-- after the move (2 to 11). Only read.
local function autoLeaves() return not (type(LayerSwapDB) == "table" and LayerSwapDB.stayInGroup == true) end

local function leaveDelay()
  local picked = type(LayerSwapDB) == "table" and LayerSwapDB.leaveAfter
  if type(picked) ~= "number" or picked ~= picked then return Ask.LEAVE_AFTER end
  return math.min(11, math.max(2, picked))
end

-- the swap ends without a move: say why, and leave the group unless Auto leave is off
local function endUnmoved(j, line)
  if not autoLeaves() then
    -- Ask.joined stays until the group is left, so the button keeps offering "Leave group"
    j.gaveUpAt = GetTime()
    refreshButtons()
    say(line .. " LayerSwap's Auto leave is off, so you're still in the group - leave it before you swap again.")
    return
  end
  Ask.joined = nil
  refreshButtons()
  if leaveGroup() then say(line .. " Left the group.") else say(line .. " Leave the group yourself.") end
end

-- The group is gone. When the swap was still waiting for its move, say so: the host left first (LayerSwap 1.14.93 hosts
-- can leave guests after 10 seconds), or the player did. Stealth's own leaving clears Ask.joined before it leaves.
function Ask.groupGone()
  local j = Ask.joined
  Ask.joined = nil
  if j and not j.movedAt and not j.gaveUpAt then
    say("the group ended before the game moved you. Press Swap layer to try another host.")
  end
end

-- Once in the host's group, checked every second. The move itself is the game's layer transfer (or a creature
-- from another layer); then the group is left, as LayerSwap's Auto leave does. Without one:
--   the host stops showing on another shard although you weren't moved - the game pulled the host to you
--   instead, which it does once your swaps in the zone are used up;
--   the host still shows on another shard at JOIN_TIMEOUT - the game refused the move, or something else held it.
-- Either way the host is skipped and the refusal is counted (Ask.refusal), so Stealth waits out a used-up zone.
function Ask.watch(j)
  if Ask.joined ~= j or j.movedAt or j.gaveUpAt then return end
  if not IsInGroup() then Ask.groupGone(); refreshButtons(); return end
  local apart, now = hostApart(), GetTime()
  if apart then j.wasApart, j.hereAt = true, nil end
  if apart == false and j.wasApart then
    j.hereAt = j.hereAt or now
    if now - j.hereAt >= 3 then return endUnmoved(j, Ask.refusal(j.host, true)) end
  end
  -- a host whose party frame never showed it on another layer: you share its layer, nothing will move - out sooner
  -- than JOIN_TIMEOUT
  if not j.wasApart and apart == false and now - j.at >= Ask.SAME_LEAVE then
    return endUnmoved(j, (j.host or "the host") .. " was on your layer, so nothing changed (it cost no swap). Press Swap layer to try again.")
  end
  if now - j.at >= Ask.JOIN_TIMEOUT then
    if apart then return endUnmoved(j, Ask.refusal(j.host)) end
    return endUnmoved(j, apart == false and "the host was on your layer, so nothing changed."
      or "the swap didn't move you - try again.")
  end
  C_Timer.After(1, function() Ask.watch(j) end)
end

-- LayerSwap 1.14.81's "Greeting after a swap": the text saved on its options page, said once in the host's group
-- when the swap worked, as LayerSwap says it after its own. Only read: LayerSwap checks the text when it's saved.
function Ask.greet()
  local text = type(LayerSwapDB) == "table" and LayerSwapDB.greeting
  if type(text) ~= "string" then return end
  text = strtrim(text)
  if text == "" or not IsInGroup() then return end
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if type(send) == "function" then pcall(send, text, "PARTY") end
end

function Ask.moved()
  local j = Ask.joined
  if not j or j.movedAt then return end
  if j.gaveUpAt and GetTime() - j.gaveUpAt > Ask.LATE_MOVE then return end   -- in the group by choice: a zone border, not the swap
  j.movedAt = GetTime()
  if j.gaveUpAt then   -- a slow move after all: the host is fine
    local whole = nameKeys(j.host)
    if whole then Ask.skipped[whole] = nil end
  end
  Ask.capMoved()
  Ask.greet()
  if not autoLeaves() then
    -- Ask.joined stays until the group is left, so the button keeps offering "Leave group"
    say("swapped. LayerSwap's Auto leave is off, so you're still in the group.")
    refreshButtons()
    return
  end
  local delay = leaveDelay()
  j.leaveAt = GetTime() + delay
  say("swapped - leaving the host's group in " .. string.format("%g", delay) .. " seconds.")
  C_Timer.After(delay, function()
    if Ask.joined ~= j or not autoLeaves() then return end   -- left already, or Auto leave was turned off meanwhile
    Ask.joined = nil
    refreshButtons()
    if not leaveGroup() then say("couldn't leave the group - leave it yourself."); return end
    Ask.backWatch = { host = j.host, untilAt = GetTime() + Ask.BACK_WATCH }
  end)
end

-- How a swap is started: Stealth's own button or /lss swap, alive or not, always run by Stealth so the button can show
-- how far it is. LayerSwap's mini-bar logo and swap key stay LayerSwap's, except while it would refuse (dead, in
-- combat) or a Stealth swap is under way: then their presses go to Stealth.

local function otherAddonLoaded()
  local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  return type(f) == "function" and f("LayerSwapWhileDead") and true or false
end

-- Stealth answers a press now: its own request or swap is under way, or LayerSwap won't ask
function Ask.takes()
  if Ask.req or Ask.joined then return true end
  return Ask.blocked() ~= nil and not IsInGroup()
end

-- in the host's group after Stealth's swap, a press leaves it, as LayerSwap's "Leave group"
function Ask.press()
  local j = Ask.joined
  if j then
    Ask.joined = nil
    local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
    if IsInGroup() and type(leave) == "function" then pcall(leave) end
    refreshButtons()
    return
  end
  Ask.start()
end

function Ask.hookKey()
  if Ask.keyHooked or type(LayerSwap_SwapKey) ~= "function" then return end
  local original = LayerSwap_SwapKey
  LayerSwap_SwapKey = function(...)
    if Ask.takes() then Ask.press(); return end
    if not IsInGroup() then Ask.theirsAt = GetTime() end
    return original(...)
  end
  Ask.keyHooked, Ask.theirKey = true, original
end

-- Stealth's own Swap button. It belongs to no LayerSwap window, can be dragged anywhere, and keeps its place per
-- character as the distance of its centre from the screen's bottom left corner.
local Btn = { WIDTH = 168, HEIGHT = 40, START_Y = -170 }

-- the button's words, its icon (Media\state_<icon>), and true when it's greyed: nothing can be started now
function Btn.label()
  if Btn.placing then return "Drag me", "swap" end
  if Ask.req then return Ask.req.phase == "wait" and "Stop asking" or "Cancel swap", "stop" end
  if Ask.joined or Ask.theirs then return "Leave group", "leave" end
  if IsInGroup() then return "In a group", "group", true end
  if flag(UnitOnTaxi, "player") then return "In flight", "flight", true end
  local held = Ask.capLeft()
  if held > 0 then return "Wait " .. Ask.clock(held), "wait", true end
  return "Swap layer", "swap"
end

-- the small line under the words, and true when it asks something of the player. No layer letter: since build 71037
-- the client gives each player its own layer ids, so a letter would mean nothing.
function Btn.detail()
  if Btn.placing then return "Click when it's in place" end
  local req, j, now = Ask.req, Ask.joined, GetTime()
  if req then
    if req.phase == "search" then return "Searching for players" end
    if req.phase ~= "wait" then return "Asking players" end
    if req.inviter and now - req.inviteAt < 60 then return "Accept the invite", true end
    return "Asked " .. req.sent .. ", " .. req.heardBy .. " heard"
  end
  if j then
    if j.movedAt then
      if j.leaveAt and autoLeaves() then return "Leaving in " .. math.max(0, math.ceil(j.leaveAt - now)) .. " s" end
      return "Swapped"
    end
    if j.gaveUpAt then return "You weren't moved", true end
    return "Waiting for the move"
  end
  if Ask.theirs then return "In the host's group" end
  local on = hostOn()
  if on == nil then return "LayerSwap isn't loaded", true end
  if not IsInGroup() and not flag(UnitOnTaxi, "player") then
    if Ask.capLeft() > 0 then return "Zone's swaps used up" end
    if not Ask.layer(zoneMap()) then return "Mouse over an NPC", true end
  end
  return on and "Host on" or "Host off"
end

function Btn.wanted()
  if Btn.placing or Btn.dragging then return true end
  if getDB().hideButton or Btn.mapOn() then return false end
  return Ask.req ~= nil or Ask.joined ~= nil or not flag(IsInInstance)
end

-- a group joined through LayerSwap's own swap is LayerSwap's to leave; everything else is Stealth's
function Btn.press()
  if Ask.theirs and not Ask.joined and IsInGroup() and Ask.theirKey then Ask.theirKey(); return end
  Ask.press()
end

function Btn.place()
  local spot = getDB().buttonSpot
  Btn.frame:ClearAllPoints()
  if type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" then
    Btn.frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", spot.x, spot.y)
  else
    Btn.frame:SetPoint("CENTER", UIParent, "CENTER", 0, Btn.START_Y)
  end
end

function Btn.dropped()
  if not Btn.dragging then return end
  Btn.dragging, Btn.droppedAt = nil, GetTime()
  Btn.frame:StopMovingOrSizing()
  Btn.frame:SetUserPlaced(false)   -- the place is kept in Stealth's own settings, not the game's layout file
  local x, y = Btn.frame:GetCenter()
  if x and y then getDB().buttonSpot = { x = x, y = y } end
  Btn.place()
  refreshButtons()
end

function Btn.tooltip(owner)
  if not GameTooltip then return end
  local onMap = owner ~= Btn.frame
  GameTooltip:SetOwner(owner, onMap and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
  GameTooltip:SetText("LayerSwap Stealth")
  if onMap then   -- the minimap button has no words of its own
    local text = Btn.label()
    local small, needsYou = Btn.detail()
    if needsYou then GameTooltip:AddDoubleLine(text, small, 0.47, 0.87, 0.77, 1, 0.69, 0.25)
    else GameTooltip:AddDoubleLine(text, small, 0.47, 0.87, 0.77, 0.6, 0.6, 0.6) end
  end
  local line
  if Btn.placing then
    line = "Drag the button where you want it, then click it to finish."
  elseif Ask.req then
    line = "Asking for a swap. Click to stop."
  elseif Ask.joined or Ask.theirs then
    line = "You're in the host's group. Click to leave it."
  elseif IsInGroup() then
    line = "Leave your group first, then swap."
  elseif flag(UnitOnTaxi, "player") then
    line = "Swaps work once you land."
  elseif Ask.capLeft() > 0 then
    line = "No swaps left in this zone - the game allows " .. Ask.CAP .. " an hour. Another zone may work now."
  else
    line = "Ask LayerSwap hosts in your zone for another layer. Works alive, dead or in combat."
  end
  GameTooltip:AddLine(line, 1, 1, 1, true)
  if not Btn.placing then
    local used, back = Ask.capUsed()
    local count = used .. " of about " .. Ask.CAP .. " swaps used in this zone in the last hour."
    if back then count = count .. " The next one comes back in " .. Ask.clock(back) .. "." end
    GameTooltip:AddLine(count, 1, 0.82, 0, true)
    local req = Ask.req
    if req and req.phase == "wait" then
      GameTooltip:AddLine(req.sent .. " asked, " .. req.heardBy .. " heard you, " .. req.hosts .. " can invite. Stops in "
        .. Ask.clock(req.waitUntil - GetTime()) .. ".", 1, 1, 1, true)
    elseif not req and not IsInGroup() and not flag(UnitOnTaxi, "player") and not Ask.layer(zoneMap()) then
      GameTooltip:AddLine("Your layer isn't read yet. Target or mouse over a nearby NPC first.", 1, 0.69, 0.25, true)
    end
    local on = hostOn()
    if on ~= nil then
      GameTooltip:AddLine(on and "LayerSwap Host is on: you may invite others who ask." or "LayerSwap Host is off.", 1, 1, 1, true)
    end
    GameTooltip:AddLine(onMap and "Right-click for options. Drag to move." or "Drag to move.", 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

function Btn.build()
  local b = CreateFrame("Button", "LayerSwapStealthSwapButton", UIParent)
  Btn.frame = b
  b:SetSize(Btn.WIDTH, Btn.HEIGHT)
  b:SetClampedToScreen(true)
  b:SetMovable(true)
  b:RegisterForDrag("LeftButton")

  local rim = b:CreateTexture(nil, "BACKGROUND")
  rim:SetAllPoints(b)
  rim:SetColorTexture(0.35, 0.41, 0.64, 1)
  local fill = b:CreateTexture(nil, "BORDER")
  fill:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
  fill:SetColorTexture(0.10, 0.12, 0.22, 1)
  local glow = b:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints(fill)
  glow:SetColorTexture(1, 1, 1, 0.10)

  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(18, 18)
  icon:SetPoint("LEFT", b, "LEFT", 8, 0)
  Btn.icon = icon
  Btn.text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  Btn.text:SetPoint("LEFT", icon, "RIGHT", 7, 7)
  Btn.count = b:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")   -- swaps used in this zone, "3/10"
  Btn.count:SetPoint("RIGHT", b, "RIGHT", -7, 7)
  Btn.text:SetPoint("RIGHT", Btn.count, "LEFT", -4, 0)
  Btn.text:SetJustifyH("LEFT")
  Btn.line = b:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")   -- what Btn.detail says
  Btn.line:SetPoint("LEFT", icon, "RIGHT", 7, -8)
  Btn.line:SetPoint("RIGHT", b, "RIGHT", -7, -8)
  Btn.line:SetJustifyH("LEFT")
  Btn.line:SetWordWrap(false)

  b:SetScript("OnDragStart", function()
    Btn.dragging = true
    if GameTooltip then GameTooltip:Hide() end
    b:StartMoving()
  end)
  b:SetScript("OnDragStop", Btn.dropped)
  b:SetScript("OnHide", Btn.dropped)   -- hidden with the whole interface in the middle of a drag
  b:SetScript("OnClick", function()
    -- letting go after a drag is not a press
    if Btn.dragging or GetTime() - (Btn.droppedAt or -1) < 0.2 then return end
    if Btn.placing then Btn.setPlacing(false); return end
    Btn.press()
  end)
  b:SetScript("OnEnter", function()
    Btn.wake()
    Btn.tooltip(b)
  end)
  b:SetScript("OnLeave", function()
    Btn.wake()   -- the idle time starts when the mouse leaves
    if GameTooltip then GameTooltip:Hide() end
  end)
  b:Hide()
  Btn.place()
end

-- Left alone for IDLE seconds, the big button fades to IDLE_ALPHA. The mouse over it, a drag or a swap brings it back.
Btn.IDLE, Btn.IDLE_ALPHA, Btn.FADE_TIME = 30, 0.15, 1

function Btn.wake()
  Btn.usedAt = GetTime()
  if not Btn.frame then return end
  Btn.frame:SetScript("OnUpdate", nil)
  Btn.frame:SetAlpha(1)
  Btn.faded = nil
end

local function fadeStep(frame, elapsed)
  local alpha = frame:GetAlpha() - (1 - Btn.IDLE_ALPHA) * elapsed / Btn.FADE_TIME
  if alpha <= Btn.IDLE_ALPHA then
    alpha = Btn.IDLE_ALPHA
    frame:SetScript("OnUpdate", nil)
  end
  frame:SetAlpha(alpha)
end

-- once a second and on every change, while the button is shown
function Btn.idleCheck()
  local busy = getDB().noFade or Btn.placing or Btn.dragging or Ask.req or Ask.joined or Ask.theirs or Btn.frame:IsMouseOver()
  if busy or not Btn.usedAt then Btn.wake(); return end
  if Btn.faded or GetTime() - Btn.usedAt < Btn.IDLE then return end
  Btn.faded = true
  Btn.frame:SetScript("OnUpdate", fadeStep)
end

-- shown over everything, the options window too, until it's clicked
function Btn.setPlacing(on)
  Btn.placing = on or nil
  refreshButtons()
  if Btn.frame then Btn.frame:SetFrameStrata(on and "FULLSCREEN_DIALOG" or "MEDIUM") end
end

function Btn.resetSpot()
  local db = getDB()
  db.buttonSpot = nil
  if Btn.frame then Btn.place(); Btn.wake() end
  if type(db.minimapIcon) == "table" then db.minimapIcon.minimapPos = nil end
  if Btn.mapMade then Btn.mapLib:Refresh(Btn.MAP_NAME, db.minimapIcon) end
end

-- The minimap button, used instead of the big one when db.minimap is set. LibDBIcon draws it, places it around the
-- minimap and saves its place in db.minimapIcon; LayerSwap loads that library before Stealth. Without it the big button stays.
Btn.MAP_NAME = "LayerSwapStealth"

function Btn.mapReady()
  if Btn.mapLib then return true end
  if Btn.mapFailed or type(LibStub) ~= "table" then return false end
  local broker, icons = LibStub("LibDataBroker-1.1", true), LibStub("LibDBIcon-1.0", true)
  if not (broker and icons) then return false end
  Btn.mapBroker, Btn.mapLib = broker, icons
  return true
end

function Btn.mapOn() return FOREVER and getDB().minimap == true and Btn.mapReady() end

function Btn.mapBuild()
  local db = getDB()
  if type(db.minimapIcon) ~= "table" then db.minimapIcon = {} end
  local ok = pcall(function()
    Btn.mapData = Btn.mapBroker:NewDataObject(Btn.MAP_NAME, {
      type = "data source",
      text = "Swap layer",
      icon = "Interface\\AddOns\\LayerSwapStealth\\Media\\state_swap",
      OnClick = function(_, mouse)
        if mouse == "RightButton" then Btn.openOptions() else Btn.press() end
      end,
      OnEnter = function(owner) Btn.tooltip(owner) end,
      OnLeave = function() if GameTooltip then GameTooltip:Hide() end end,
    })
    Btn.mapLib:Register(Btn.MAP_NAME, Btn.mapData, db.minimapIcon)
  end)
  Btn.mapMade = ok
  if not ok then Btn.mapLib, Btn.mapFailed = nil, true end   -- the big button takes over
end

function Btn.mapRefresh()
  local on = Btn.mapOn()
  if on and not Btn.mapMade then
    Btn.mapBuild()
    on = Btn.mapMade
  end
  if not Btn.mapMade then return end
  if Btn.mapShown ~= on then
    Btn.mapShown = on
    getDB().minimapIcon.hide = (not on) or nil
    Btn.mapLib:Refresh(Btn.MAP_NAME, getDB().minimapIcon)
  end
  if not on then return end
  local text, icon, greyed = Btn.label()
  local _, needsYou = Btn.detail()
  local r, g, b = 0.47, 0.87, 0.77
  if needsYou then r, g, b = 1, 0.69, 0.25 elseif greyed then r, g, b = 0.6, 0.6, 0.6 end
  local data = Btn.mapData
  data.text, data.icon = text, "Interface\\AddOns\\LayerSwapStealth\\Media\\state_" .. icon
  data.iconR, data.iconG, data.iconB = r, g, b
  local made = Btn.mapLib:GetMinimapButton(Btn.MAP_NAME)
  if made and GameTooltip and GameTooltip:IsOwned(made) then Btn.tooltip(made) end
end

-- the minimap button in place of the big one, or the big one back
function Btn.useMap(on)
  local db = getDB()
  if on and not FOREVER then say("the Swap button is for WoW Forever only."); return end
  if on and not Btn.mapReady() then say("can't add a minimap button - LayerSwap's minimap library isn't loaded."); return end
  if on and Btn.placing then Btn.setPlacing(false) end
  db.minimap = on or nil
  db.hideButton = nil
  refreshButtons()
end

refreshButtons = function()
  if not FOREVER then return end
  Ask.hookKey()
  Btn.mapRefresh()
  local show = Btn.wanted()
  if not Btn.frame then
    if not show then return end
    Btn.build()
  end
  if show then
    local text, icon, greyed = Btn.label()
    Btn.text:SetText(text)
    local line, needsYou = Btn.detail()
    Btn.line:SetText(line)
    if needsYou then Btn.line:SetTextColor(1, 0.69, 0.25) else Btn.line:SetTextColor(0.6, 0.6, 0.6) end
    local used = Ask.capUsed()
    Btn.count:SetText(Btn.placing and "" or used .. "/" .. Ask.CAP)
    if used >= Ask.CAP - 2 then Btn.count:SetTextColor(1, 0.82, 0) else Btn.count:SetTextColor(0.6, 0.6, 0.6) end
    if Btn.shownIcon ~= icon then
      Btn.shownIcon = icon
      Btn.icon:SetTexture("Interface\\AddOns\\LayerSwapStealth\\Media\\state_" .. icon)
    end
    if greyed then
      Btn.text:SetTextColor(0.6, 0.6, 0.6)
      Btn.icon:SetVertexColor(0.6, 0.6, 0.6)
    else
      Btn.text:SetTextColor(1, 1, 1)
      Btn.icon:SetVertexColor(0.47, 0.87, 0.77)
    end
  end
  if show and not Btn.frame:IsShown() then Btn.wake() end
  Btn.frame:SetShown(show)
  if show then Btn.idleCheck() end
  if show and not Btn.dragging and GameTooltip and GameTooltip:IsOwned(Btn.frame) then Btn.tooltip(Btn.frame) end
end

local askFrame = CreateFrame("Frame")
if FOREVER then
  for _, ev in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
                        "WHO_LIST_UPDATE", "CHAT_MSG_ADDON", "PARTY_INVITE_REQUEST", "GROUP_JOINED", "GROUP_LEFT",
                        "GROUP_ROSTER_UPDATE",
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
    local inviter = not secret(a1) and a1 or nil
    Ask.invite(inviter, a6)
  elseif ev == "GROUP_JOINED" or ev == "GROUP_ROSTER_UPDATE" then
    -- the roster update catches a join the game sent no GROUP_JOINED for
    if Ask.req and Ask.req.inviter and IsInGroup() then Ask.join() end
    if ev == "GROUP_JOINED" and Ask.req and IsInGroup() then Ask.join() end
    if ev == "GROUP_JOINED" and not Ask.req and not Ask.joined and GetTime() - (Ask.theirsAt or -1000) < 90 then Ask.theirs = true end
  elseif ev == "GROUP_LEFT" then
    Ask.groupGone()
    Ask.theirs, Ask.theirsAt = nil, nil
  elseif ev == "SHARD_TRANSFER" then
    if Ask.req and Ask.req.inviter and IsInGroup() then Ask.join() end   -- moved before the join was noticed
    Ask.shifted()
    if Ask.joined then Ask.moved() end
    if Ask.req then Ask.stop("stopped - your layer changed.") end
    if Ask.backWatch then
      local at = GetTime()
      C_Timer.After(Ask.BORDER + 0.5, function() Ask.movedBack(at) end)
    end
  elseif ev == "ZONE_CHANGED_NEW_AREA" or ev == "PLAYER_ENTERING_WORLD" then
    if ev == "ZONE_CHANGED_NEW_AREA" then Ask.zoneAt = GetTime() end
    Ask.shifted()
    if Ask.req and ev == "ZONE_CHANGED_NEW_AREA" then Ask.stop("stopped - you changed zone.") end
  elseif ev == "PLAYER_TARGET_CHANGED" then
    return Ask.read("target")      -- these three come often and change nothing on the button by themselves
  elseif ev == "UPDATE_MOUSEOVER_UNIT" then
    return Ask.read("mouseover")
  elseif ev == "NAME_PLATE_UNIT_ADDED" then
    if plain(a1) then Ask.read(a1) end
    return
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

-- The page is laid out top to bottom with a running cursor: every block is placed at it, then moves it down by its
-- own height, so wrapped notes never overlap what follows.
local PAGE_WIDTH = 580

-- the panel's entry in the game's options: the Settings canvas on current clients, the old list otherwise
local function addToGameOptions(panel)
  local settings = Settings
  if settings and settings.RegisterCanvasLayoutCategory then
    local made, entry = pcall(settings.RegisterCanvasLayoutCategory, panel, panel.name)
    if not (made and entry) then return nil end
    if settings.RegisterAddOnCategory then pcall(settings.RegisterAddOnCategory, entry) end
    return entry
  end
  if InterfaceOptions_AddCategory then pcall(InterfaceOptions_AddCategory, panel) end
  return nil
end

local function buildOptions()
  if options then return end
  local panel = CreateFrame("Frame", "LayerSwapStealthSettings", UIParent)
  panel.name = "LayerSwap Stealth"
  panel:Hide()

  local cursor = -14
  local toggles = {}

  -- a block of text at the cursor; wide text wraps at the page width
  local function addText(font, indent, content)
    local fs = panel:CreateFontString(nil, "ARTWORK", font)
    fs:SetPoint("TOPLEFT", panel, "TOPLEFT", indent, cursor)
    fs:SetWidth(PAGE_WIDTH - indent)
    fs:SetJustifyH("LEFT")
    fs:SetText(content or " ")
    return fs
  end
  local function below(fs, gap)
    cursor = cursor - math.max(12, math.ceil(fs:GetStringHeight() or 12)) - (gap or 0)
  end

  local heading = addText("GameFontNormalLarge", 14, "LayerSwap |cfffff569Stealth|r")
  local metadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local version = type(metadata) == "function" and metadata("LayerSwapStealth", "Version")
  if plain(version) then heading:SetText(heading:GetText() .. "  |cff808080v" .. version .. "|r") end
  below(heading, 8)
  below(addText("GameFontHighlight", 14, "Keeps LayerSwap's Host off unless you turn it on yourself, and lets you swap "
    .. "while dead or in combat. Every setting here is per character."), 14)

  local function section(name)
    local fs = addText("GameFontNormal", 14, name)
    local from = 14 + math.ceil(fs:GetStringWidth() or 0) + 8
    local rule = panel:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(1, 0.82, 0, 0.25)
    rule:SetSize(math.max(1, PAGE_WIDTH - from), 1)
    rule:SetPoint("TOPLEFT", panel, "TOPLEFT", from, cursor - 7)
    below(fs, 6)
  end

  -- a checkbox with its label beside it and a short explanation under the label
  local function toggle(key, label, note, isOn, setOn)
    local box = CreateFrame("CheckButton", "LayerSwapStealth_" .. key, panel, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    box:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, cursor + 3)
    local caption = box.Text or box.text or box:CreateFontString(nil, "ARTWORK")
    caption:SetFontObject("GameFontHighlight")
    caption:ClearAllPoints()
    caption:SetPoint("LEFT", box, "RIGHT", 2, 0)
    caption:SetText(label)
    cursor = cursor - 22
    below(addText("GameFontDisableSmall", 48, note), 6)
    box:SetScript("OnClick", function(self)
      setOn(not not self:GetChecked())
      panel.refresh()
      refreshButtons()
    end)
    toggles[#toggles + 1] = function() box:SetChecked(isOn()) end
  end

  local function button(name, width, x, label, onClick)
    local b = CreateFrame("Button", name, panel, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", x, cursor)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
  end

  section("Host")
  toggle("KeepOff", "Keep Host off when I log in",
    "If you log out with Host off, Stealth turns it off again at your next login.",
    function() return not getDB().paused end,
    function(on) getDB().paused = (not on) or nil end)
  toggle("OffAfterSwap", "Keep Host off after a swap",
    "LayerSwap turns Host on for 4 minutes after you swap. Stealth turns it straight back off.",
    function() return not getDB().allowSwapHost end,
    function(on) getDB().allowSwapHost = (not on) or nil end)
  toggle("QuietLogin", "Quiet login",
    "Hide LayerSwap's status lines and print one short line instead.",
    function() return not getDB().loud end,
    function(on) getDB().loud = (not on) or nil end)

  local hostLine = addText("GameFontNormal", 22)
  below(hostLine, 2)
  local loginLine = addText("GameFontHighlightSmall", 22)
  below(loginLine, 6)
  local hostButton = button("LayerSwapStealth_HostButton", 160, 20, "", function()
    local on = hostOn()
    if on == nil then return end
    runLS(on and "off" or "on", false)
    panel.refresh()
  end)
  cursor = cursor - 22 - 18

  section("Swapping" .. (FOREVER and "" or " |cffaaaaaa(WoW Forever only)|r"))
  toggle("WhileDead", "Swap while dead",
    "LayerSwap won't ask for a swap while you're dead or a ghost. Stealth asks for you instead.",
    function() return getDB().allowDead ~= false end,
    function(on) if on then getDB().allowDead = nil else getDB().allowDead = false end end)
  toggle("InCombat", "Swap in combat",
    "LayerSwap won't ask in combat or for " .. Ask.REST .. " seconds after it. Stealth asks for you instead.",
    function() return getDB().allowCombat ~= false end,
    function(on) if on then getDB().allowCombat = nil else getDB().allowCombat = false end end)
  toggle("ShowButton", "Show the Swap button",
    "One button for every swap, whether you're alive, dead or in combat. Drag it anywhere.",
    function() return not getDB().hideButton and not getDB().minimap end,
    function(on)
      getDB().hideButton = (not on) or nil
      if on then getDB().minimap = nil end
    end)
  toggle("FadeButton", "Fade the button when it's idle",
    "After 30 seconds it fades to 15%. Hover over it or start a swap to bring it back.",
    function() return not getDB().noFade end,
    function(on) getDB().noFade = (not on) or nil end)
  toggle("Minimap", "Use a minimap button instead",
    "A small button by the minimap does the same as the big one. Right-click it for these options.",
    function() return getDB().minimap == true end, Btn.useMap)
  button("LayerSwapStealth_MoveButton", 130, 46, "Move the button", function()
    if not FOREVER then say("the Swap button is for WoW Forever only."); return end
    if Btn.mapOn() then say("drag the minimap button around the minimap to move it."); return end
    Btn.setPlacing(not Btn.placing)
  end)
  button("LayerSwapStealth_ResetButton", 130, 182, "Reset its place", Btn.resetSpot)
  cursor = cursor - 22 - 10
  below(addText("GameFontHighlightSmall", 22, "/lss swap, LayerSwap's mini bar logo and your swap key work too. A host "
    .. "whose swap didn't hold is skipped for 10 minutes."), 10)

  local otherLine = addText("GameFontHighlightSmall", 22)
  below(otherLine, 6)
  local otherButton = button("LayerSwapStealth_OtherButton", 240, 20, "Turn off LayerSwapWhileDead and reload", function()
    local disable = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
    if type(disable) ~= "function" then return end
    pcall(disable, "LayerSwapWhileDead", UnitGUID("player"))
    ReloadUI()
  end)

  panel.refresh = function()
    for _, update in ipairs(toggles) do update() end
    hostLine:SetText(hostText())
    loginLine:SetText(nextLoginText())
    local on = hostOn()
    hostButton:SetText(on and "Turn Host off" or "Turn Host on")
    hostButton:SetEnabled(on ~= nil)
    local other = otherAddonLoaded()
    otherLine:SetText(other and ("|cffffff00LayerSwapWhileDead is also loaded.|r Stealth does the same "
      .. "now, so you don't need both.") or "")
    otherButton:SetShown(other)
  end
  panel:SetScript("OnShow", panel.refresh)

  category = addToGameOptions(panel)
  options = panel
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

Btn.openOptions = openOptions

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
        refreshButtons()   -- the rest after a fight runs out, a wait counts down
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
      say("|cffffff00LayerSwapWhileDead is also loaded|r - Stealth swaps while dead or in combat itself now. /lss options has a button to turn it off.")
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
    Ask.press()
  elseif msg == "minimap" then
    Btn.useMap(not db.minimap)
  elseif msg == "options" or msg == "config" or msg == "settings" then
    openOptions()
  else
    say("/lss - status   /lss options - settings   /lss swap - swap layers   /lss minimap - minimap button or big button   /lss pause - stop keeping Host off on this character   /lss resume - start again")
  end
  syncOptions()
end
