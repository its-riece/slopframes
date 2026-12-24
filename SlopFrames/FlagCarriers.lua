-- SlopFrames: a frame per flag carrier in a battleground.
--
-- This file stands alone: nothing else in the addon calls it, and removing
-- its line from the .toc removes the feature. It reads the shared style and
-- hooks ns.Apply and ns.SetUnlocked; Options.lua adds ns.FlagCarriersPage to
-- the panel when it exists.
--
-- In a battleground the game gives the flag carriers the arena unit tokens
-- (Blizzard_Deprecated_ArenaUI.lua, UpdatePlayer). Each frame is an oUF
-- frame in the SlopFrames style, so it has what a single frame has: heals,
-- shields, the dispel border, clicks and the tooltip.
--
-- One frame is your team's carrier and one the enemy's, the Alliance
-- carrier's on top. Which token that is changes in combat, where addon code
-- can't set a frame's unit, so a state driver does it from macro
-- conditionals. A carrier too far away stops existing as a unit, and a unit
-- watch would hide its frame, so the frames have none: they stay shown all
-- battleground and this file sets their alpha, which isn't protected.

local _, ns = ...

local UNITS = { "arena1", "arena2" }
local OTHER = { arena1 = "arena2", arena2 = "arena1" }
local OPPOSITE = { friendly = "enemy", enemy = "friendly" }
local PREFIX = "SlopFrames: "

-- A state per frame: the token whose unit you can assist, or attack. With
-- one carrier known to be yours the other token is the enemy's, seen or not.
-- "keep" leaves the frame on the token it has.
local DRIVERS = {
  friendly = "[@arena1,help] arena1; [@arena2,help] arena2; keep",
  enemy = "[@arena1,harm] arena1; [@arena2,harm] arena2; [@arena1,help] arena2; [@arena2,help] arena1; keep",
}
-- With one flag the one frame takes whichever token has a carrier in sight.
local SOLO_DRIVER = "[@arena1,exists] arena1; [@arena2,exists] arena2; keep"
local ON_STATE = [[
  if newstate ~= "keep" then
    self:GetFrameRef("%s"):SetAttribute("unit", newstate)
  end
]]

-- Both frames read one settings table: the saved one, then these, then the
-- Raid layout and All frames. anchor is { point, x, y }: a point of the
-- list and its offset from the middle of the screen; soloAnchor is the same
-- for a battleground with one flag, whose score is laid out differently.
-- The rest are the keys a single frame's Layout reads that a layout doesn't
-- have.
local DEFAULTS = {
  enabled = true,
  anchor = { "TOPLEFT", 300, 240 },
  soloAnchor = { "TOP", 0, 240 },
  height = 24,
  showPower = false,
  portrait = false,
  portraitSide = "LEFT",
  showThreat = false,
  showElite = false,
  showDispel = true,
  showHitText = false,
  hitTextSize = 20,
  hitTextAnchor = { "CENTER", "health", "CENTER", 0, 0 },
  texts = {
    { codes = "[name]", anchor = { "LEFT", "health", "LEFT", 4, 0 }, justify = "LEFT", width = 0 },
  },
  indicators = {},
}

local settings
local container, overlay, driver
local frames = {}
-- Per token: held (someone carries a flag on it) and side ("friendly" or
-- "enemy", nil while unknown).
local carriers = { arena1 = {}, arena2 = {} }

local active = false -- in a battleground with the frames enabled
local testing = false
local pending = false -- a change waits for combat to end
local stopped = false

local events = CreateFrame("Frame")
local Guard

local function Preview()
  return settings.enabled and (testing or ns.IsUnlocked())
end

-- Nothing in the game says how many flags a battleground has, so the ones
-- with two are listed by GetInstanceInfo's instance ID: Warsong Gulch and
-- Twin Peaks. Every other battleground counts as having one.
local TWO_FLAGS = { [489] = true, [726] = true }

local solo = false -- this battleground has one flag
local editing = "anchor" -- the anchor the panel's controls set

-- The test and unlock mode show the anchor the panel is set to, so either
-- can be placed from anywhere.
local function AnchorKey()
  if Preview() then
    return editing
  end
  return solo and "soloAnchor" or "anchor"
end

-- With one flag there is one carrier, so one frame: the first, whichever
-- side holds the flag.
local function Single()
  return AnchorKey() == "soloAnchor"
end

local function Place()
  local point, x, y = unpack(settings[AnchorKey()])
  local count = Single() and 1 or #frames
  container:SetSize(settings.barWidth, count * settings.height + (count - 1) * settings.cellSpacing)
  container:ClearAllPoints()
  container:SetPoint(point, UIParent, "CENTER", x, y)
end

-- Carriers -----------------------------------------------------------------------

-- Which side a token's carrier is on, or nil. A carrier out of sight can
-- still have a faction. Neither answer is secret.
local function Side(unit)
  if UnitExists(unit) then
    return UnitCanAttack("player", unit) and "enemy" or "friendly"
  end
  local faction = UnitFactionGroup(unit)
  if faction then
    return faction == UnitFactionGroup("player") and "friendly" or "enemy"
  end
end

-- reason is ARENA_OPPONENT_UPDATE's: "seen", "unseen", "destroyed" or
-- "cleared" (the flag was dropped or captured). Without one, the game still
-- knows the class of a carrier it holds (Blizzard_Deprecated_ArenaUI.lua,
-- OnLoad), secret or not.
local function Read(unit, reason)
  local carrier = carriers[unit]
  if reason == "cleared" then
    carrier.held, carrier.side = false, nil
    return
  end
  if not reason then
    local _, class = UnitClass(unit)
    carrier.held = UnitExists(unit) or issecretvalue(class) or class ~= nil
  else
    carrier.held = true
  end
  if carrier.held then
    carrier.side = Side(unit) or carrier.side
    local other = carriers[OTHER[unit]]
    if carrier.side and other.held and not other.side then
      other.side = OPPOSITE[carrier.side]
    elseif not carrier.side and other.side then
      carrier.side = OPPOSITE[other.side]
    end
  end
end

-- A carrier in sight says its side itself. The kept side is for one out of
-- sight, and can be the last carrier's: a token changes hands with no event
-- that names the new side.
local function Resolve()
  for _, unit in ipairs(UNITS) do
    local carrier = carriers[unit]
    if carrier.held and UnitExists(unit) then
      carrier.side = Side(unit)
    end
  end
end

-- A frame shows while its token holds a carrier of its side, faded like a
-- member out of range while that carrier is out of sight. oUF takes a
-- frame's new token only if its unit exists at that moment (ouf.lua,
-- updateActiveUnit) and isn't told when the unit comes into sight: until
-- then it keeps drawing the token the frame had before, which can be the
-- other carrier's. So the first time the unit exists on this token the
-- frame's OnShow script, oUF's own, runs here: it reads the token again and
-- draws it. Until then the frame stays clear.
local function Paint()
  if not container or Preview() then return end
  Resolve()
  for _, frame in ipairs(frames) do
    local unit = frame:GetAttribute("unit")
    local carrier = carriers[unit]
    local alpha = 0
    if active and carrier and carrier.held and (solo or carrier.side == frame.carrierSide) then
      local exists = UnitExists(unit)
      if exists and frame.drawn ~= unit then
        frame:GetScript("OnShow")(frame)
        frame.drawn = unit
      end
      if frame.drawn == unit then
        alpha = exists and 1 or settings.outOfRangeAlpha
      end
    end
    frame:SetAlpha(alpha)
  end
end

-- Out of combat, puts each frame on the token known to hold its side's
-- carrier: one out of sight meets no macro conditional.
local function Assign()
  if InCombatLockdown() then return end
  Resolve()
  for _, frame in ipairs(frames) do
    for _, unit in ipairs(UNITS) do
      local carrier = carriers[unit]
      local theirs = solo or carrier.side == frame.carrierSide
      if carrier.held and theirs and frame:GetAttribute("unit") ~= unit then
        frame:SetAttribute("unit", unit)
      end
    end
  end
end

-- The state driver changes a frame's unit in combat too.
local function OnAttributeChanged(frame, name, value)
  if name ~= "unit" then return end
  if frame.drawn ~= value then
    frame.drawn = nil
  end
  Paint()
end

-- Shows the frames and starts the state drivers in a battleground, or shows
-- you in both for the test and unlock mode. Protected, so in combat it waits
-- for combat to end.
local function Refresh()
  if not container then return end
  if InCombatLockdown() then
    pending = true
    return
  end
  local preview = Preview()
  Place()
  local single = Single()
  for index, frame in ipairs(frames) do
    local side = frame.carrierSide
    local used = index == 1 or not single
    if active and not preview and used then
      RegisterStateDriver(driver, side, solo and SOLO_DRIVER or DRIVERS[side])
    else
      UnregisterStateDriver(driver, side)
    end
    if preview then
      frame:SetAttribute("unit", "player")
      frame:SetAlpha(1)
    elseif not carriers[frame:GetAttribute("unit")] then
      frame:SetAttribute("unit", UNITS[index])
    end
    frame:SetShown(used and (preview or active))
  end
  if not preview then
    for _, unit in ipairs(UNITS) do
      Read(unit)
    end
    Assign()
    Paint()
  end
  overlay:SetShown(settings.enabled and ns.IsUnlocked())
end

local function Apply()
  if not container then return end
  if InCombatLockdown() then
    pending = true
    return
  end
  local height, spacing = settings.height, settings.cellSpacing
  for index, frame in ipairs(frames) do
    ns.Layout(frame)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -(index - 1) * (height + spacing))
  end
  Refresh()
end

-- Dragging in unlock mode saves the list's point as an offset from the
-- middle of the screen.
local function OnDragStop()
  container:StopMovingOrSizing()
  container:SetUserPlaced(false)
  local key = AnchorKey()
  local point = settings[key][1]
  local left, bottom, width, height = container:GetRect()
  local centerX, centerY = UIParent:GetCenter()
  local x = left + (point:find("LEFT") and 0 or point:find("RIGHT") and width or width / 2)
  local y = bottom + (point:find("BOTTOM") and 0 or point:find("TOP") and height or height / 2)
  settings[key] = { point, Round(x - centerX), Round(y - centerY) }
  Place()
  ns.Refresh()
end

local function Create()
  container = CreateFrame("Frame", "SlopFramesFlagCarriers", UIParent)
  container:SetMovable(true)
  driver = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
  -- The battleground's score lists the Alliance first.
  local sides = UnitFactionGroup("player") == "Horde" and { "enemy", "friendly" } or { "friendly", "enemy" }
  for index, unit in ipairs(UNITS) do
    -- The style takes a single frame's settings from ns.settings by unit.
    ns.settings[unit] = settings
    local frame = ns.oUF:Spawn(unit)
    ns.settings[unit] = nil
    -- oUF shows an arena frame with made-up bars while an arena's opponents
    -- are only known by spec.
    frame:SetAttribute("oUF-enableArenaPrep", false)
    -- oUF's unit watch.
    frame:Disable()
    -- Right click sets the focus to the carrier, in place of oUF's unit menu.
    frame:SetAttribute("*type2", "focus")
    frame.carrierSide = sides[index]
    frame:HookScript("OnAttributeChanged", Guard(OnAttributeChanged))
    driver:SetFrameRef(frame.carrierSide, frame)
    driver:SetAttribute("_onstate-" .. frame.carrierSide, ON_STATE:format(frame.carrierSide))
    frames[index] = frame
  end
  overlay = CreateFrame("Frame", nil, container)
  overlay:SetAllPoints()
  -- Over the frames' highest part, their own unlock overlay (+13).
  overlay:SetFrameLevel(frames[1]:GetFrameLevel() + 20)
  overlay:EnableMouse(true)
  overlay:RegisterForDrag("LeftButton")
  overlay:SetScript("OnDragStart", function() container:StartMoving() end)
  overlay:SetScript("OnDragStop", OnDragStop)
  local tint = overlay:CreateTexture(nil, "BACKGROUND")
  tint:SetAllPoints()
  tint:SetColorTexture(0, 0.63, 1, 0.3)
  local label = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  label:SetPoint("CENTER")
  label:SetText("Flag carriers")
  overlay:Hide()
  Apply()
end

-- Events -----------------------------------------------------------------------------

-- The frames follow their units in a battleground only: in an arena the
-- same tokens are the opponents.
local function UpdateZone()
  local _, kind, _, _, _, _, _, instance = GetInstanceInfo()
  local now = settings.enabled and kind == "pvp"
  local one = kind == "pvp" and not TWO_FLAGS[instance]
  if now == active and one == solo then return end
  active, solo = now, one
  -- The panel starts on the anchor of the battleground you're in.
  if kind == "pvp" then
    editing = solo and "soloAnchor" or "anchor"
  end
  Refresh()
end

local handlers = {
  PLAYER_ENTERING_WORLD = UpdateZone,
  ZONE_CHANGED_NEW_AREA = UpdateZone,
  ARENA_OPPONENT_UPDATE = function(unit, reason)
    if carriers[unit] then
      Read(unit, reason)
      if reason == "cleared" then
        -- The token's next carrier is someone else.
        for _, frame in ipairs(frames) do
          if frame.drawn == unit then
            frame.drawn = nil
          end
        end
      end
      Assign()
      Paint()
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
    else
      Assign()
      Paint()
    end
  end,
}

-- The first error stops this file's own work until the next reload and says
-- why. The frames keep running as oUF frames.
function Guard(func)
  return function(...)
    if stopped then return end
    local ok, err = pcall(func, ...)
    if not ok then
      stopped = true
      events:UnregisterAllEvents()
      print(PREFIX .. "Flag carriers stopped after an error and start again on /reload")
      print(PREFIX .. tostring(err))
    end
  end
end

events:SetScript("OnEvent", Guard(function(_, event, ...)
  handlers[event](...)
end))

-- Settings panel ---------------------------------------------------------------------

local POINTS = {
  TOPLEFT = "Top left", TOP = "Top", TOPRIGHT = "Top right",
  LEFT = "Left", CENTER = "Center", RIGHT = "Right",
  BOTTOMLEFT = "Bottom left", BOTTOM = "Bottom", BOTTOMRIGHT = "Bottom right",
}
local POINT_ORDER = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }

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
    get = function() return settings[editing][slot] end,
    set = function(_, value)
      local anchor = { unpack(settings[editing]) }
      anchor[slot] = value
      settings[editing] = anchor
      Apply()
    end,
  }
end

-- A checkbox on one of the list's own keys.
local function Toggle(key, order, name, desc, disabled)
  return {
    type = "toggle", order = order, width = 1.5, name = name, desc = desc, disabled = disabled or Off,
    get = function() return settings[key] end,
    set = function(_, value)
      settings[key] = value
      Apply()
    end,
  }
end

-- The gradient shows with the border, so its controls are off without it.
local function NoBorder()
  return Off() or not settings.showDispel
end

local function NoGradient()
  return NoBorder() or not settings.dispelGradient
end

function ns.FlagCarriersPage(order)
  local height = Range("dispelGradientHeight", 3, "Gradient height", 4, 64,
    "Sets how far down the health bar the dispel gradient reaches, in pixels")
  height.disabled = NoGradient
  local midpoint = Range("dispelGradientMidpoint", 4, "Gradient midpoint", 0.1, 0.9,
    "Sets how far down the dispel gradient fades to half strength")
  midpoint.step, midpoint.isPercent, midpoint.disabled = 0.01, true, NoGradient
  return {
    type = "group", order = order, name = "Flag carriers",
    args = {
      enabled = {
        type = "toggle", order = 1, width = 1.5, name = "Show flag carriers",
        desc = "Shows a frame for each flag carrier in battlegrounds",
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
          editing = {
            type = "select", order = 0.5, name = "Battlegrounds with", disabled = Off,
            values = { anchor = "Two flag carriers", soloAnchor = "One flag carrier" },
            sorting = { "anchor", "soloAnchor" },
            desc = "Picks the battlegrounds this anchor is for. Test layout and Unlock frames show the anchor picked here.",
            get = function() return editing end,
            set = function(_, value)
              editing = value
              Refresh()
            end,
          },
          break0 = Break(0.9),
          corner = {
            type = "select", order = 1, name = "Layout's point", values = POINTS, sorting = POINT_ORDER,
            disabled = Off,
            desc = "The point of this layout that's attached to the middle of the screen",
            get = function() return settings[editing][1] end,
            set = function(_, value)
              local anchor = { unpack(settings[editing]) }
              anchor[1] = value
              settings[editing] = anchor
              Apply()
            end,
          },
          x = Offset(2, 2, "X", "Moves this layout right (positive) or left (negative), in pixels"),
          y = Offset(3, 3, "Y", "Moves this layout up (positive) or down (negative), in pixels"),
          break1 = Break(3.9),
        },
      },
      rows = {
        type = "group", inline = true, order = 4, name = "Frames",
        args = {
          height = Range("height", 1, "Height", 8, 100),
          barWidth = Range("barWidth", 2, "Width", 20, 600),
          cellSpacing = Range("cellSpacing", 3, "Spacing", 0, 20, "Sets the gap between the two frames"),
          break1 = Break(3.9),
          fontSize = Range("fontSize", 4, "Font size", 6, 32),
          break2 = Break(4.9),
        },
      },
      dispel = {
        type = "group", inline = true, order = 5, name = "Dispel",
        args = {
          showDispel = Toggle("showDispel", 1, "Dispel border",
            "Colors the inside of each frame's edge by debuff type while its unit has a magic, curse, disease or poison debuff"),
          dispelGradient = Toggle("dispelGradient", 2, "Dispel gradient",
            "Colors the top of each frame's health bar by debuff type while its unit has a magic, curse, disease or poison debuff",
            NoBorder),
          break1 = Break(2.9),
          dispelGradientHeight = height,
          dispelGradientMidpoint = midpoint,
          break2 = Break(4.9),
        },
      },
    },
  }
end

-- Start ------------------------------------------------------------------------------

-- Runs at PLAYER_LOGIN after SlopFrames.lua's own factory function, which
-- loads the saved settings and sets the active style.
ns.oUF:Factory(Guard(function()
  SlopFramesDB.flagCarriers = SlopFramesDB.flagCarriers or {}
  setmetatable(DEFAULTS, { __index = ns.settings.raid })
  settings = setmetatable(SlopFramesDB.flagCarriers, { __index = DEFAULTS })
  -- Each text falls back to the frames' settings for its font keys.
  for _, text in ipairs(DEFAULTS.texts) do
    setmetatable(text, { __index = settings })
  end
  -- A change to All frames or the Raid layout restyles the frames; unlock
  -- mode shows the list to drag.
  hooksecurefunc(ns, "Apply", Guard(Apply))
  hooksecurefunc(ns, "SetUnlocked", Guard(Refresh))
  for event in pairs(handlers) do
    events:RegisterEvent(event)
  end
  if not InCombatLockdown() then
    Create()
  end
  UpdateZone()
end))
