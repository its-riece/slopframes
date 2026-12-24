-- SlopFrames: a row per enemy player in 10 and 15 player battlegrounds, to
-- click to target or right click to focus, with a health bar.
--
-- This file stands alone: nothing else in the addon calls it, and removing
-- its line from the .toc removes the feature. It reads the shared style and
-- hooks ns.Apply and ns.SetUnlocked; Options.lua adds ns.BgEnemiesPage to the
-- panel when it exists.
--
-- An enemy has no unit token of its own. The team comes from the scoreboard
-- (C_PvP.GetScoreInfo: name, faction and classToken are NeverSecret). A row
-- targets and focuses its enemy by name. Health comes from whichever unit tokens show
-- that enemy at the moment (your target, focus, nameplates, teammates'
-- targets), matched by name: UnitName is SecretWhenUnitNameIdentityRestricted,
-- which exempts players in PvP. Health values go into the StatusBar as they
-- come and are never read.
--
-- Rows are secure buttons, so which enemy a row shows, its size and whether
-- it shows only change out of combat.

local _, ns = ...
local LSM = LibStub("LibSharedMedia-3.0")

local MAX_ROWS = 15
-- A row whose enemy no unit shows keeps its last health, drawn this much
-- darker.
local UNSEEN = 0.45
local SEPARATOR = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
local PREFIX = "SlopFrames: "

-- Width, spacing and style keys fall back to the Raid layout and from there
-- to All frames. anchor is { point, x, y }: a corner of the list and its
-- offset from the middle of the screen.
local DEFAULTS = {
  enabled = true,
  anchor = { "TOPLEFT", 300, 180 },
  height = 24,
}

local settings
local container, overlay
local rows = {}

-- The enemy team in row order, and each enemy by every form its name can
-- take. An enemy is { name, class, row, health, healthMax, hasHealth, seen,
-- direct, viaTeam }; known keeps the records between scoreboard reads.
local roster, known, lookup = {}, {}, {}
-- Unit token -> the enemy it shows, for target, focus and nameplates.
local bound = {}

local active = false -- in a battleground with the list enabled
local testing = false
local pending = false -- a change waits for combat to end
local stopped = false
local ticker, ticks

local DIRECT = { "target", "focus" }
local TEAM_TARGETS = {}
for index = 1, 40 do
  DIRECT[#DIRECT + 1] = "nameplate" .. index
  TEAM_TARGETS[index] = "raid" .. index .. "target"
end

-- Made-up enemies for the test and unlock mode.
local FAKE = {}
for index, entry in ipairs({
  { "Aldrena Vale", "PRIEST" }, { "Borgrim Ironhide", "WARRIOR" }, { "Cyrelle Frostwind", "MAGE" },
  { "Dakthar Nightblade", "ROGUE" }, { "Elowen Mossheart", "DRUID" }, { "Fenrik Longshot", "HUNTER" },
  { "Gorvash Emberfall", "WARLOCK" }, { "Halindra Dawnlight", "PALADIN" }, { "Ishkar Stormcall", "SHAMAN" },
  { "Jorvik Stonewall", "WARRIOR" },
}) do
  FAKE[index] = {
    name = entry[1], class = entry[2], hasHealth = true, health = 100 - (index - 1) * 9, healthMax = 100,
    seen = index % 4 ~= 0,
  }
end

local function Preview()
  return testing or ns.IsUnlocked()
end

-- Names ------------------------------------------------------------------------

-- The enemy a unit shows. UnitName returns the name and the surname. A
-- teammate or a pet can carry an enemy's name, so only a player you can
-- attack counts.
local function Find(unit)
  if not UnitIsPlayer(unit) or not UnitCanAttack("player", unit) then return nil end
  local name, surname = UnitName(unit)
  if not name or issecretvalue(name) then return nil end
  if surname and not issecretvalue(surname) and surname ~= "" then
    local enemy = lookup[name .. SEPARATOR .. surname] or lookup[name .. "-" .. surname]
    if enemy then return enemy end
  end
  return lookup[name]
end

-- Up to the surname separator, or the hyphen before a realm.
local FIRST_NAME = "^([^%-" .. (SEPARATOR:gsub("%p", "%%%0")) .. "]+)"

local function FirstName(name)
  return name:match(FIRST_NAME) or name
end

-- Painting -----------------------------------------------------------------------

local function Paint(enemy)
  local row = enemy.row
  if not row then return end
  local r, g, b = C_ClassColor.GetClassColor(enemy.class):GetRGB()
  local shade = enemy.seen and 1 or UNSEEN
  row.health:SetStatusBarColor(r * shade, g * shade, b * shade)
  if enemy.hasHealth then
    row.health:SetMinMaxValues(0, enemy.healthMax)
    row.health:SetValue(enemy.health)
  else
    row.health:SetMinMaxValues(0, 1)
    row.health:SetValue(1)
  end
end

local function ReadHealth(enemy, unit)
  enemy.health, enemy.healthMax, enemy.hasHealth = UnitHealth(unit), UnitHealthMax(unit), true
end

-- Binding units to enemies -------------------------------------------------------

local function Unbind(unit)
  local enemy = bound[unit]
  if not enemy then return end
  bound[unit] = nil
  enemy.direct = enemy.direct - 1
  enemy.seen = enemy.direct > 0 or enemy.viaTeam
  Paint(enemy)
end

local function Bind(unit)
  local enemy = UnitExists(unit) and Find(unit) or nil
  if bound[unit] ~= enemy then
    Unbind(unit)
  end
  if not enemy then return end
  if bound[unit] ~= enemy then
    bound[unit] = enemy
    enemy.direct = enemy.direct + 1
  end
  enemy.seen = true
  ReadHealth(enemy, unit)
  Paint(enemy)
end

local function BindAll()
  wipe(bound)
  for _, enemy in ipairs(roster) do
    enemy.direct = 0
  end
  for _, unit in ipairs(DIRECT) do
    Bind(unit)
  end
end

-- A teammate's target sends no health events, so it's read on the tick. A
-- unit out of sight has no health to read.
local function ReadTeamTargets()
  for _, enemy in ipairs(roster) do
    enemy.viaTeam = false
  end
  for index = 1, math.min(GetNumGroupMembers(), 40) do
    local unit = TEAM_TARGETS[index]
    local enemy = UnitExists(unit) and Find(unit)
    if enemy then
      local visible = UnitIsVisible(unit)
      if not issecretvalue(visible) and visible then
        enemy.viaTeam = true
        if enemy.direct == 0 then
          ReadHealth(enemy, unit)
        end
      end
    end
  end
  for _, enemy in ipairs(roster) do
    enemy.seen = enemy.direct > 0 or enemy.viaTeam
    Paint(enemy)
  end
end

-- Rows ---------------------------------------------------------------------------

-- Gives each row its enemy. Protected, so in combat the rows keep what they
-- have and this runs again when combat ends.
local function Refresh()
  if not container then return end
  if InCombatLockdown() then
    pending = true
    return
  end
  local preview = settings.enabled and Preview()
  local list = preview and FAKE or roster
  -- More enemies than rows is a 40 player battleground.
  local shown = preview or (active and #roster > 0 and #roster <= MAX_ROWS)
  for _, row in ipairs(rows) do
    if row.enemy then
      row.enemy.row = nil
    end
  end
  local count = 0
  for index, row in ipairs(rows) do
    local enemy = shown and list[index] or nil
    row.enemy = enemy
    if enemy then
      count = index
      enemy.row = row
      row:SetAttribute("macrotext", not preview and "/targetexact " .. enemy.name or nil)
      row:SetAttribute("macrotext2", not preview and "/focus " .. enemy.name or nil)
      row.name:SetText(settings.showSurnames and enemy.name or FirstName(enemy.name))
      Paint(enemy)
    else
      row:SetAttribute("macrotext", nil)
      row:SetAttribute("macrotext2", nil)
    end
    row:SetShown(enemy ~= nil)
  end
  count = math.max(count, 1)
  container:SetHeight(count * container.rowHeight + (count - 1) * container.rowSpacing)
  container:SetShown(shown)
  overlay:SetShown(settings.enabled and ns.IsUnlocked())
end

local function OnEnter(row)
  row.highlight:Show()
end

local function OnLeave(row)
  row.highlight:Hide()
end

local function CreateRow(index)
  local row = CreateFrame("Button", "SlopFramesBgEnemy" .. index, container, "SecureActionButtonTemplate")
  -- SecureActionButton_OnClick (SecureTemplates.lua) runs the action on the
  -- press with ActionButtonUseKeyDown on and on the release with it off, so
  -- the row takes both.
  row:RegisterForClicks("AnyUp", "AnyDown")
  -- A macro for every mouse button. The right button runs macrotext2, the
  -- focus; the others fall back to macrotext, the target
  -- (SecureButton_GetModifiedAttribute, SecureTemplates.lua).
  row:SetAttribute("type", "macro")
  row.backdrop = row:CreateTexture(nil, "BACKGROUND")
  local health = ns.CreatePart("StatusBar", row)
  health:SetAllPoints()
  health.background = health:CreateTexture(nil, "BACKGROUND")
  health.background:SetAllPoints()
  row.health = health
  row.name = health:CreateFontString(nil, "OVERLAY")
  row.name:SetPoint("LEFT", 4, 0)
  row.name:SetPoint("RIGHT", -4, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.highlight = health:CreateTexture(nil, "OVERLAY")
  row.highlight:SetAllPoints()
  row.highlight:Hide()
  row:SetScript("OnEnter", OnEnter)
  row:SetScript("OnLeave", OnLeave)
  row:Hide()
  return row
end

-- Layout -------------------------------------------------------------------------

local function Place()
  local point, x, y = unpack(settings.anchor)
  container:ClearAllPoints()
  container:SetPoint(point, UIParent, "CENTER", x, y)
end

-- Sizes and styles the rows from the settings. Whole screen pixels, as the
-- party and raid cells are, so every row's border is the same width.
local function Layout()
  local scale = container:GetEffectiveScale()
  local height = PixelUtil.GetNearestPixelSize(settings.height, scale, 1)
  local width = PixelUtil.GetNearestPixelSize(settings.barWidth, scale, 1)
  local spacing = PixelUtil.GetNearestPixelSize(settings.cellSpacing, scale)
  local border = PixelUtil.GetNearestPixelSize(settings.borderSize, scale, settings.borderSize > 0 and 1 or nil)
  local texture = LSM:Fetch("statusbar", settings.texture)
  local font = LSM:Fetch("font", settings.font)
  local outline = settings.fontOutline ~= "NONE" and settings.fontOutline or ""
  local shadow = settings.fontShadow and 1 or 0
  container.rowHeight, container.rowSpacing = height, spacing
  container:SetWidth(width)
  for index, row in ipairs(rows) do
    row:SetSize(width, height)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -(index - 1) * (height + spacing))
    row.backdrop:ClearAllPoints()
    row.backdrop:SetPoint("TOPLEFT", -border, border)
    row.backdrop:SetPoint("BOTTOMRIGHT", border, -border)
    row.backdrop:SetColorTexture(unpack(settings.backdropColor))
    row.health:SetStatusBarTexture(texture)
    row.health.background:SetTexture(texture)
    row.health.background:SetVertexColor(unpack(settings.background))
    row.name:SetFont(font, settings.fontSize, outline)
    row.name:SetTextColor(unpack(ns.shared.fontColor))
    row.name:SetShadowColor(0, 0, 0, 1)
    row.name:SetShadowOffset(shadow, -shadow)
    row.highlight:SetColorTexture(unpack(settings.mouseoverColor))
    ns.RoundParts(row)
  end
end

local function Apply()
  if not container then return end
  if InCombatLockdown() then
    pending = true
    return
  end
  Layout()
  Place()
  Refresh()
end

-- Dragging in unlock mode saves the list's corner as an offset from the
-- middle of the screen.
local function OnDragStop()
  container:StopMovingOrSizing()
  container:SetUserPlaced(false)
  local point = settings.anchor[1]
  local left, bottom, width, height = container:GetRect()
  local centerX, centerY = UIParent:GetCenter()
  local x = point:find("LEFT") and left or left + width
  local y = point:find("TOP") and bottom + height or bottom
  settings.anchor = { point, Round(x - centerX), Round(y - centerY) }
  Place()
  ns.Refresh()
end

local function Create()
  container = CreateFrame("Frame", "SlopFramesBgEnemies", UIParent)
  container:SetMovable(true)
  container:Hide()
  for index = 1, MAX_ROWS do
    rows[index] = CreateRow(index)
  end
  overlay = CreateFrame("Frame", nil, container)
  overlay:SetAllPoints()
  overlay:SetFrameLevel(container:GetFrameLevel() + 13)
  overlay:EnableMouse(true)
  overlay:RegisterForDrag("LeftButton")
  overlay:SetScript("OnDragStart", function() container:StartMoving() end)
  overlay:SetScript("OnDragStop", OnDragStop)
  local tint = overlay:CreateTexture(nil, "BACKGROUND")
  tint:SetAllPoints()
  tint:SetColorTexture(0, 0.63, 1, 0.3)
  local label = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  label:SetPoint("CENTER")
  label:SetText("Battleground enemies")
  overlay:Hide()
  Apply()
end

-- The scoreboard ---------------------------------------------------------------------

local function ByClass(a, b)
  if a.class ~= b.class then
    return a.class < b.class
  end
  return a.name < b.name
end

-- Reads the enemy team: class, then name, so a row keeps its place while the
-- team stays the same.
local function Scan()
  local count = GetNumBattlefieldScores()
  if issecretvalue(count) then return end
  local mine = GetBattlefieldArenaFaction()
  local seenNames = {}
  wipe(roster)
  wipe(lookup)
  for index = 1, count do
    local info = C_PvP.GetScoreInfo(index)
    if info and info.name and info.classToken and info.faction ~= mine then
      local enemy = known[info.name]
      if not enemy or enemy.class ~= info.classToken then
        enemy = { name = info.name, class = info.classToken, direct = 0, viaTeam = false, seen = false }
        known[info.name] = enemy
      end
      roster[#roster + 1] = enemy
      lookup[info.name] = enemy
      seenNames[info.name] = true
    end
  end
  for name in pairs(known) do
    if not seenNames[name] then
      known[name] = nil
    end
  end
  -- A first name alone finds its enemy while no other enemy shares it.
  local firsts = {}
  for _, enemy in ipairs(roster) do
    local first = FirstName(enemy.name)
    firsts[first] = firsts[first] == nil and enemy or false
  end
  for first, enemy in pairs(firsts) do
    if enemy and not lookup[first] then
      lookup[first] = enemy
    end
  end
  table.sort(roster, ByClass)
  BindAll()
  Refresh()
end

-- Events -----------------------------------------------------------------------------

local events = CreateFrame("Frame")
local MATCH_EVENTS = {
  "UPDATE_BATTLEFIELD_SCORE", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "NAME_PLATE_UNIT_ADDED",
  "NAME_PLATE_UNIT_REMOVED", "UNIT_HEALTH", "UNIT_MAXHEALTH",
}

local function Tick()
  ticks = ticks + 1
  -- Players join and leave; the scoreboard only answers when asked.
  if ticks % 5 == 0 then
    RequestBattlefieldScoreData()
  end
  ReadTeamTargets()
end

local Guard

-- Starts or stops following the match as you enter or leave a battleground.
local function UpdateZone()
  local _, kind = GetInstanceInfo()
  local now = settings.enabled and kind == "pvp"
  if now == active then return end
  active = now
  wipe(roster)
  wipe(known)
  wipe(lookup)
  wipe(bound)
  for _, event in ipairs(MATCH_EVENTS) do
    if now then
      events:RegisterEvent(event)
    else
      events:UnregisterEvent(event)
    end
  end
  if ticker then
    ticker:Cancel()
    ticker = nil
  end
  if now then
    ticks = 0
    ticker = C_Timer.NewTicker(1, Guard(Tick))
    RequestBattlefieldScoreData()
  end
  Refresh()
end

local handlers = {
  PLAYER_ENTERING_WORLD = UpdateZone,
  ZONE_CHANGED_NEW_AREA = UpdateZone,
  UPDATE_BATTLEFIELD_SCORE = Scan,
  PLAYER_TARGET_CHANGED = function() Bind("target") end,
  PLAYER_FOCUS_CHANGED = function() Bind("focus") end,
  NAME_PLATE_UNIT_ADDED = Bind,
  NAME_PLATE_UNIT_REMOVED = Unbind,
  UNIT_HEALTH = function(unit)
    local enemy = bound[unit]
    if enemy then
      ReadHealth(enemy, unit)
      Paint(enemy)
    end
  end,
  -- Fires before lockdown starts, so the test can still end.
  PLAYER_REGEN_DISABLED = function()
    if testing then
      testing = false
      Refresh()
    end
  end,
  PLAYER_REGEN_ENABLED = function()
    if not container then
      Create()
    elseif pending then
      pending = false
      Apply()
    end
  end,
}
handlers.UNIT_MAXHEALTH = handlers.UNIT_HEALTH

-- An error here would repeat on every nameplate and health event of the
-- match, so the first one stops the list until the next reload and says why.
function Guard(func)
  return function(...)
    if stopped then return end
    local ok, err = pcall(func, ...)
    if not ok then
      stopped = true
      events:UnregisterAllEvents()
      if ticker then
        ticker:Cancel()
      end
      print(PREFIX .. "Battleground enemies stopped after an error and start again on /reload")
      print(PREFIX .. tostring(err))
    end
  end
end

events:SetScript("OnEvent", Guard(function(_, event, ...)
  handlers[event](...)
end))

-- Settings panel ---------------------------------------------------------------------

local CORNERS = { TOPLEFT = "Top left", TOPRIGHT = "Top right", BOTTOMLEFT = "Bottom left", BOTTOMRIGHT = "Bottom right" }
local CORNER_ORDER = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }

local function Break(order)
  return { type = "description", order = order, name = "", width = "full" }
end

-- AceConfig doesn't pass a group's `disabled` down once the panel has wrapped
-- each control's own (Options.lua, LockInCombat), so every control has it.
local function Off()
  return not settings.enabled
end

-- A slider on one of the list's own keys.
local function Range(key, order, name, min, max, desc)
  return {
    type = "range", order = order, name = name, desc = desc, min = min, max = max, step = 1, disabled = Off,
    get = function() return settings[key] end,
    set = function(_, value)
      settings[key] = value
      Apply()
    end,
  }
end

-- A slider on one slot of the anchor, which is replaced whole.
local function Offset(slot, order, name, desc)
  return {
    type = "range", order = order, name = name, desc = desc, min = -2000, max = 2000, softMin = -1000, softMax = 1000,
    step = 1, disabled = Off,
    get = function() return settings.anchor[slot] end,
    set = function(_, value)
      local anchor = { unpack(settings.anchor) }
      anchor[slot] = value
      settings.anchor = anchor
      Apply()
    end,
  }
end

function ns.BgEnemiesPage(order)
  return {
    type = "group", order = order, name = "Battleground enemies",
    args = {
      enabled = {
        type = "toggle", order = 1, width = 1.5, name = "Show battleground enemies",
        desc = "Shows a row to click for each enemy player in 10 and 15 player battlegrounds",
        get = function() return settings.enabled end,
        set = function(_, value)
          settings.enabled = value
          testing = testing and value
          UpdateZone()
          Refresh()
        end,
      },
      break1 = Break(1.9),
      test = {
        type = "execute", order = 2,
        name = function() return testing and "Stop test" or "Test layout" end,
        disabled = Off,
        func = function()
          testing = not testing
          Refresh()
        end,
      },
      break2 = Break(2.9),
      anchor = {
        type = "group", inline = true, order = 3, name = "Anchor",
        args = {
          corner = {
            type = "select", order = 1, name = "Layout's point", values = CORNERS, sorting = CORNER_ORDER,
            disabled = Off,
            desc = "The corner of this layout that's attached to the middle of the screen",
            get = function() return settings.anchor[1] end,
            set = function(_, value)
              local anchor = { unpack(settings.anchor) }
              anchor[1] = value
              settings.anchor = anchor
              Apply()
            end,
          },
          x = Offset(2, 2, "X", "Moves this layout right (positive) or left (negative), in pixels"),
          y = Offset(3, 3, "Y", "Moves this layout up (positive) or down (negative), in pixels"),
          break1 = Break(3.9),
        },
      },
      rows = {
        type = "group", inline = true, order = 4, name = "Rows",
        args = {
          height = Range("height", 1, "Height", 8, 100),
          barWidth = Range("barWidth", 2, "Width", 20, 600),
          cellSpacing = Range("cellSpacing", 3, "Row spacing", 0, 20, "Sets the gap between rows"),
          break1 = Break(3.9),
          fontSize = Range("fontSize", 4, "Font size", 6, 32),
          break2 = Break(4.9),
        },
      },
    },
  }
end

-- Start ------------------------------------------------------------------------------

-- Runs at PLAYER_LOGIN after SlopFrames.lua's own factory function, which
-- loads the saved settings.
ns.oUF:Factory(Guard(function()
  SlopFramesDB.bgEnemies = SlopFramesDB.bgEnemies or {}
  setmetatable(DEFAULTS, { __index = ns.settings.raid })
  settings = setmetatable(SlopFramesDB.bgEnemies, { __index = DEFAULTS })
  -- A change to All frames or the Raid layout restyles the rows; unlock mode
  -- shows the list to drag.
  hooksecurefunc(ns, "Apply", Guard(Apply))
  hooksecurefunc(ns, "SetUnlocked", Guard(Refresh))
  for event in pairs(handlers) do
    if not tContains(MATCH_EVENTS, event) then
      events:RegisterEvent(event)
    end
  end
  if not InCombatLockdown() then
    Create()
  end
  UpdateZone()
end))
