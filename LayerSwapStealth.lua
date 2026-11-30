local PREFIX = "|cfffff569LayerSwap Stealth|r: "
local function say(msg) print(PREFIX .. msg) end

local function getDB()
  if type(LayerSwapStealthDB) ~= "table" then LayerSwapStealthDB = {} end
  return LayerSwapStealthDB
end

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

local function turnOff()
  local db = getDB()
  if runLS("off", db.loud) and hostOn() == false then
    if not db.loud then say("Host kept off. /lss for options.") end
  else
    say("|cffff5555couldn't turn Host off|r - LayerSwap may have changed. Type /ls off to do it yourself.")
  end
  if options and options:IsShown() then options.sync() end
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
  if options and options:IsShown() then options.sync() end
end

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

local function buildOptions()
  if options then return end
  local o = CreateFrame("Frame", "LayerSwapStealthOptions", UIParent)
  o.name = "LayerSwap Stealth"
  o:Hide()

  local title = o:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", o, "TOPLEFT", 16, -16)
  title:SetText("LayerSwap |cfffff569Stealth|r")
  local sub = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetPoint("RIGHT", o, "RIGHT", -16, 0)
  sub:SetJustifyH("LEFT")
  sub:SetText("Keeps LayerSwap's Host off across logins unless you turn it on yourself. Settings are per character.")

  o.checks = {}
  local y = -58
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
    end)
    o.checks[#o.checks + 1] = cb
    y = y - 44
    return cb
  end

  check("Active", "Keep Host off when I log in",
    "If you log out with Host off, Stealth turns it off again at your next login.",
    function() return not getDB().paused end,
    function(v) getDB().paused = (not v) or nil end)

  check("AfterSwap", "Keep Host off after a swap",
    "LayerSwap turns Host on for 4 minutes after you swap. Stealth turns it straight back off.",
    function() return not getDB().allowSwapHost end,
    function(v) getDB().allowSwapHost = (not v) or nil end)

  check("Quiet", "Quiet login",
    "Hide LayerSwap's status lines and print one short line instead.",
    function() return not getDB().loud end,
    function(v) getDB().loud = (not v) or nil end)

  check("Dead", "Swap while dead (WoW Forever)",
    "Lets LayerSwap ask for a swap while you're dead or a ghost. Needs the LayerSwap patch.",
    function() return getDB().allowDead == true end,
    function(v) getDB().allowDead = v or nil end)

  check("Combat", "Swap in combat (WoW Forever)",
    "Lets LayerSwap ask in combat and right after it. Needs the LayerSwap patch.",
    function() return getDB().allowCombat == true end,
    function(v) getDB().allowCombat = v or nil end)

  local patch = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  patch:SetPoint("TOPLEFT", o, "TOPLEFT", 20, y + 4)
  patch:SetPoint("RIGHT", o, "RIGHT", -16, 0)
  patch:SetJustifyH("LEFT")
  y = y - 24

  y = y - 8
  local host = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  host:SetPoint("TOPLEFT", o, "TOPLEFT", 20, y)
  local nextLogin = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nextLogin:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 0, -4)
  nextLogin:SetPoint("RIGHT", o, "RIGHT", -16, 0)
  nextLogin:SetJustifyH("LEFT")

  local toggle = CreateFrame("Button", "LayerSwapStealthOptionsHost", o, "UIPanelButtonTemplate")
  toggle:SetSize(160, 22)
  toggle:SetPoint("TOPLEFT", nextLogin, "BOTTOMLEFT", -2, -10)
  toggle:SetScript("OnClick", function()
    local on = hostOn()
    if on == nil then return end
    runLS(on and "off" or "on", false)
    o.sync()
  end)

  o.sync = function()
    for _, cb in ipairs(o.checks) do cb:SetChecked(cb.get()) end
    patch:SetText(LayerSwapStealthPatched
      and "LayerSwap patch: |cff55ff55applied|r"
      or "LayerSwap patch: |cffff5555not applied|r - run tools\\patch-layerswap.ps1, then /reload. Needed again after each LayerSwap update.")
    host:SetText(hostText())
    nextLogin:SetText(nextLoginText())
    local on = hostOn()
    toggle:SetText(on and "Turn Host off" or "Turn Host on")
    if on == nil then toggle:Disable() else toggle:Enable() end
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
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1, afterSwapCheck) end
    return
  end

  if event == "PLAYER_LOGOUT" then
    local on = hostOn()
    if on ~= nil then db.hostOn = on end
    return
  end

  self:UnregisterEvent("PLAYER_ENTERING_WORLD")
  if (db.allowDead or db.allowCombat) and not LayerSwapStealthPatched then
    C_Timer.After(3, function()
      say("|cffffff00Swap while dead/in combat is on, but LayerSwap isn't patched|r (likely updated). Run tools\\patch-layerswap.ps1 again, then /reload.")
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
  elseif msg == "options" or msg == "config" or msg == "settings" then
    openOptions()
  else
    say("/lss - status   /lss options - settings   /lss pause - stop keeping Host off on this character   /lss resume - start again")
  end
  if options and options:IsShown() then options.sync() end
end
