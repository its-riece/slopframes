-- Indicator groups: icons for a unit's state (combat, resting, leader, tank,
-- ready check, resurrection, PvP, raid marker, quest), in groups the player places like texts. A frame's `indicators`
-- is a list of groups; each group holds some of the icons and is anchored to
-- a part of the frame. One oUF element (SlopIndicators) updates every group
-- on the frame.
--
-- A row closes up around hidden icons without Lua placing them: each icon
-- has a slot, an invisible StatusBar one icon plus spacing long, and the
-- next slot is anchored to the end of this slot's fill. A shown icon's slot
-- is full, a hidden one's empty (value 0), so the game moves the icons after
-- it. The value comes from C_CurveUtil.EvaluateColorValueFromBoolean, which
-- takes a secret answer as well and returns a number SetValue accepts
-- (both AllowedWhenTainted): an icon whose state is secret packs the same
-- way. A centred row starts where a second chain of half-length "shadow"
-- slots, chained backwards from the anchor, ends.

local _, ns = ...
local oUF = ns.oUF

-- Blizzard's player frame combat swords and resting loop (Mainline
-- PlayerFrame.xml), the group leader's crown (oUF's leader element), the
-- party frame's tank role icon (Mainline PartyMemberFrame.lua), the PvP
-- badges (Camelot TargetFrame.lua ShowPvPIcon), the raid marker sheet
-- (TargetFrame.lua SetRaidTargetIconTexture, 4 x 4 cells), the target
-- frame's quest badge (Mainline TargetFrame.xml QuestIcon), the raid
-- frames' ready check marks (Mainline ReadyCheck.lua) and their
-- resurrection icon (CompactUnitFrame.lua centerStatusSetupData).
local COMBAT, RESTING = "UI-HUD-UnitFrame-Player-CombatIcon", "UI-HUD-UnitFrame-Player-Rest-Flipbook"
local LEADER = "UI-HUD-UnitFrame-Player-Group-LeaderIcon"
local TANK = "roleicon-tiny-tank"
local QUEST = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Quest"
local PVP_FFA = "UI-HUD-UnitFrame-Player-PVP-FFAIcon"
local PVP_FACTIONS = {
  Horde = "UI-HUD-UnitFrame-SmallCircle-Horde",
  Alliance = "UI-HUD-UnitFrame-SmallCircle-Alliance",
}
local READY = {
  ready = "UI-LFG-ReadyMark-Raid",
  notready = "UI-LFG-DeclineMark-Raid",
  waiting = "UI-LFG-PendingMark-Raid",
}
-- Seconds an answer stays up after the check ends (Blizzard's
-- DEFAULT_READY_CHECK_STAY_TIME).
local READY_LINGER = 10
local RES = "RaidFrame-Icon-Rez"
-- Seconds a resurrection counts as waiting to be accepted: how long the
-- accept dialog stays up (GameDialogDefs.lua RESURRECT).
local RES_WAIT = 60
-- The icon's tint while the resurrection waits to be accepted.
local RES_WAITING = { 0.3, 1, 0.3 }
local MARKERS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local MARKER_ROWS, MARKER_COLUMNS = 4, 4
local FILL = "Interface\\Buttons\\WHITE8X8"

-- Atlases that are flipbook sheets, drawn as one still cell: the sheet's
-- columns and rows, and the cell's column and row counted from 0.
local STILLS = {
  -- The last frame with the whole "zZZ"; the frames after it fade out.
  [RESTING] = { columns = 6, rows = 7, column = 0, row = 6 },
}

-- Draws picture (an atlas or a texture path) with zoom: the
-- middle (1 - zoom / 2) shows on each axis. A sheet atlas shows one cell.
-- After SetAtlas, tex coords run 0 to 1 across the atlas, not the file.
local function DrawPicture(texture, picture, zoom)
  local atlas = ns.SetPicture(texture, picture)
  local left, top, width, height = 0, 0, 1, 1
  local still = atlas and STILLS[picture]
  if still then
    width, height = 1 / still.columns, 1 / still.rows
    left, top = still.column * width, still.row * height
  end
  local insetX, insetY = width * zoom / 4, height * zoom / 4
  texture:SetTexCoord(left + insetX, left + width - insetX, top + insetY, top + height - insetY)
end

-- The leader's answer is secret while unit identity is restricted; a secret
-- answer counts as not leader (as oUF's leader element).
local function IsLeader(unit)
  local isLeader
  if IsInInstance() then
    isLeader = UnitIsGroupLeader(unit)
  else
    isLeader = UnitLeadsAnyGroup(unit)
  end
  return not issecretvalue(isLeader) and isLeader
end

-- The game marks a tank two ways, and either counts: the group role and the
-- raid's Main Tank assignment. UnitGroupRolesAssignedEnum is secret while
-- unit identity is restricted, and GetPartyAssignment isn't in the API
-- documentation; a secret answer from either counts as not that mark.
local function IsTank(unit)
  local role = UnitGroupRolesAssignedEnum(unit)
  if not issecretvalue(role) and role == Enum.LFGRole.Tank then
    return true
  end
  local isMainTank = GetPartyAssignment("MAINTANK", unit)
  if issecretvalue(isMainTank) then
    return false
  end
  return isMainTank and true or false
end

-- The unit's answer to a ready check: GetReadyCheckStatus gives "ready",
-- "notready" or "waiting" during a check and nil outside one. It isn't in
-- the API documentation, so a secret answer shows nothing. The game drops
-- the answers when the check ends, so the last one read for each group unit
-- token is kept in `answers` and shown until `lingerUntil`, with "waiting"
-- turned into "notready" (as CompactUnitFrame_FinishReadyCheck). Only
-- tokens that keep their member are kept: a target or nameplate can change
-- unit while the answers linger.
local answers, lingerUntil = {}, 0

local function KeepsAnswer(unit)
  return unit == "player" or unit:find("^party%d$") or unit:find("^raid%d+$")
end

local function Ready(unit)
  local lingering = GetTime() < lingerUntil
  local status = lingering and answers[unit]
  if not status then
    status = GetReadyCheckStatus(unit)
    if issecretvalue(status) then
      return false
    end
    if status and not lingering and KeepsAnswer(unit) then
      answers[unit] = status
    end
  end
  local mark = READY[status]
  return mark ~= nil, mark
end

-- A resurrection on the unit. UnitHasIncomingResurrection is true only while
-- one is being cast on it, and nothing says another unit has one to accept.
-- So a cast that ends on a unit that's still a corpse counts as waiting:
-- `resWaits` holds when each group unit token's wait runs out, and
-- `resCasts` the tokens with a cast on them. A cancelled cast ends the same
-- way, so it counts as waiting too. The function isn't in the API
-- documentation, so a secret answer shows nothing. Returns whether the icon
-- shows and whether the resurrection is waiting.
local resCasts, resWaits = {}, {}

-- Dead and not released. Neither call is secret.
local function IsCorpse(unit)
  return UnitIsDeadOrGhost(unit) and not UnitIsGhost(unit)
end

local function Res(unit)
  local incoming = UnitHasIncomingResurrection(unit)
  if issecretvalue(incoming) then
    return false
  elseif incoming then
    return true, false
  end
  local waitUntil = resWaits[unit]
  return waitUntil ~= nil and GetTime() < waitUntil and IsCorpse(unit), true
end

-- Free-for-all PvP, else the faction's badge while flagged, as Blizzard's
-- target frame (Camelot TargetFrame.lua CheckFaction). UnitIsPVP is secret
-- while unit identity is restricted, and a secret flag counts as not
-- flagged. UnitIsPVPFreeForAll and UnitFactionGroup aren't secret.
local function PvP(unit)
  if UnitIsPVPFreeForAll(unit) then
    return true, PVP_FFA
  end
  local flagged = UnitIsPVP(unit)
  local badge = PVP_FACTIONS[UnitFactionGroup(unit)]
  if badge and not issecretvalue(flagged) and flagged then
    return true, badge
  end
  return false
end

-- The raid marker's index is secret (SecretReturns); an unmarked unit
-- returns a plain nil, so whether it shows is known. The secret index goes
-- to SetSpriteSheetCell, which takes it.
local function Marker(unit)
  local index = GetRaidTargetIndex(unit)
  return issecretvalue(index) or index ~= nil, index
end

-- A non-player unit tied to one of your active quests
-- (C_QuestLog.UnitIsRelatedToActiveQuest, not secret) while an objective on
-- its tooltip is unfinished. Tooltip lines aren't in the API documentation:
-- a secret line type or completed flag counts as unfinished, so the icon
-- shows. A unit with no objective lines shows it too. In a group the tooltip
-- lists every member's objectives, so anyone's unfinished one counts.
local OBJECTIVE = Enum.TooltipDataLineType.QuestObjective

local function HasUnfinishedObjective(unit)
  local data = C_TooltipInfo.GetUnit(unit)
  if not data or not data.lines then
    return true
  end
  local objectives = false
  for _, line in ipairs(data.lines) do
    local lineType, completed = line.type, line.completed
    if issecretvalue(lineType) or issecretvalue(completed) then
      return true
    elseif lineType == OBJECTIVE then
      objectives = true
      if not completed then
        return true
      end
    end
  end
  return not objectives
end

local function Quest(unit)
  return not UnitIsPlayer(unit) and C_QuestLog.UnitIsRelatedToActiveQuest(unit) and HasUnfinishedObjective(unit)
end

-- The icons, in their default order in a group (a group's `order` comes
-- first): a row lists them in order and One at a time shows the first shown. State(unit) returns
-- whether the icon shows (never secret) and a value for Draw(icon, value,
-- config). `picture` is the atlas it draws; the ready
-- check and PvP draw the mark or badge for the unit's state instead, and
-- the marker a cell of `sheet`. The resurrection's Draw tints its picture.
local KINDS = {
  {
    key = "combat", picture = COMBAT,
    -- Players only. UnitIsPlayer and UnitAffectingCombat aren't secret.
    State = function(unit) return UnitIsPlayer(unit) and UnitAffectingCombat(unit) end,
  },
  {
    key = "resting", picture = RESTING,
    -- IsResting isn't secret; it's only yours.
    State = function(unit) return unit == "player" and IsResting() end,
  },
  { key = "leader", picture = LEADER, State = IsLeader },
  { key = "tank", picture = TANK, State = IsTank },
  {
    key = "ready", State = Ready,
    Draw = function(icon, mark, config) DrawPicture(icon, mark, config.zoom) end,
  },
  {
    key = "res", picture = RES, State = Res,
    Draw = function(icon, waiting)
      if waiting then
        icon:SetVertexColor(unpack(RES_WAITING))
      else
        icon:SetVertexColor(1, 1, 1)
      end
    end,
  },
  {
    key = "pvp", State = PvP,
    Draw = function(icon, badge, config) DrawPicture(icon, badge, config.zoom) end,
  },
  {
    key = "marker", sheet = MARKERS, State = Marker,
    Draw = function(icon, index) icon:SetSpriteSheetCell(index, MARKER_ROWS, MARKER_COLUMNS) end,
  },
  { key = "quest", picture = QUEST, State = Quest },
}
ns.INDICATOR_KINDS = KINDS
local KIND_BY_KEY = {}
for _, kind in ipairs(KINDS) do
  KIND_BY_KEY[kind.key] = kind
end

-- A group's ticked icons in priority order: those its `order` lists, then
-- the rest in KINDS order.
function ns.OrderedIndicators(config)
  local list, seen = {}, {}
  local function Add(kind)
    if kind and config.icons[kind.key] and not seen[kind.key] then
      seen[kind.key] = true
      list[#list + 1] = kind
    end
  end
  for _, key in ipairs(config.order) do
    Add(KIND_BY_KEY[key])
  end
  for _, kind in ipairs(KINDS) do
    Add(kind)
  end
  return list
end

-- A group's keys left out of a saved group (import may leave any out).
local GROUP_DEFAULTS = {
  icons = {},
  -- Icon keys in priority order; icons left out follow in KINDS order.
  order = {},
  -- "row" or "one" (one at a time).
  arrangement = "row",
  -- RIGHT, LEFT, UP, DOWN, CENTER or CENTER_VERTICAL.
  growth = "RIGHT",
  size = 16,
  spacing = 1,
  zoom = 0,
  -- { point, part, relativePoint, x, y }; part "health", "power", "frame"
  -- or "portrait". The point is on the group's first icon (a centred row
  -- centres on it).
  anchor = { "CENTER", "frame", "CENTER", 0, 0 },
  background = false,
  backgroundColor = { 0, 0, 0, 0.75 },
  -- The box's size across the row (or the whole box for One at a time);
  -- along a row it reaches as far past the end icons.
  backgroundSize = 20,
}

function ns.PrepareIndicators(list)
  for _, group in ipairs(list) do
    setmetatable(group, { __index = GROUP_DEFAULTS })
  end
end

-- A group of default indicators for FRAME_DEFAULTS.
function ns.Indicators(icons, values)
  local group = { icons = {} }
  for _, key in ipairs(icons) do
    group.icons[key] = true
  end
  for key, value in pairs(values) do
    group[key] = value
  end
  return group
end

-- How a row runs: the bars' orientation and fill direction, the edge a row
-- starts from, and for a centred row the direction its shadows run.
local AXES = {
  RIGHT = { orientation = "HORIZONTAL", reverse = false, start = "LEFT", finish = "RIGHT" },
  LEFT = { orientation = "HORIZONTAL", reverse = true, start = "RIGHT", finish = "LEFT" },
  UP = { orientation = "VERTICAL", reverse = false, start = "BOTTOM", finish = "TOP" },
  DOWN = { orientation = "VERTICAL", reverse = true, start = "TOP", finish = "BOTTOM" },
}
AXES.CENTER = setmetatable({ shadows = "LEFT" }, { __index = AXES.RIGHT })
AXES.CENTER_VERTICAL = setmetatable({ shadows = "UP" }, { __index = AXES.DOWN })

-- Box corners for a row: the corner at the row's start (on the first slot)
-- and at its end (on the last slot's fill), and which way each offset
-- reaches past the icons.
local BOX = {
  RIGHT = { "TOPLEFT", -1, 1, "BOTTOMRIGHT", 1, -1 },
  LEFT = { "TOPRIGHT", 1, 1, "BOTTOMLEFT", -1, -1 },
  UP = { "BOTTOMLEFT", -1, -1, "TOPRIGHT", 1, 1 },
  DOWN = { "TOPLEFT", -1, 1, "BOTTOMRIGHT", 1, -1 },
}
BOX.CENTER, BOX.CENTER_VERTICAL = BOX.RIGHT, BOX.DOWN

local function Slot(parent)
  local slot = ns.CreatePart("StatusBar", parent)
  slot:SetMinMaxValues(0, 1)
  slot:SetStatusBarTexture(FILL)
  slot:SetStatusBarColor(0, 0, 0, 0)
  return slot
end

-- A group's frames, made on first use and kept: the origin (the first
-- icon's spot, which the anchor places), the box and, per icon, a texture,
-- a slot and a shadow.
local function CreateGroup(self)
  local group = ns.CreatePart("Frame", self.textLayer)
  group:SetFrameLevel(self.textLayer:GetFrameLevel() + 2)
  group.box = group:CreateTexture(nil, "BACKGROUND")
  group.icons, group.slots, group.shadows = {}, {}, {}
  for _, kind in ipairs(KINDS) do
    group.icons[kind.key] = group:CreateTexture(nil, "ARTWORK")
    group.slots[kind.key] = Slot(group)
    group.shadows[kind.key] = Slot(group)
  end
  return group
end

local PARTS = { health = "Health", power = "Power", portrait = "Portrait" }

-- Whether the part a group is anchored to shows: a group on a hidden power
-- bar or portrait hides with it. Cells have no portrait.
local function PartShown(self, part)
  if part == "frame" or part == "health" then
    return true
  end
  local region = self[PARTS[part]]
  return region ~= nil and region:IsShown()
end

-- Lays out one group from its settings: the anchor, the icons' pictures and
-- sizes, and the chain of slots.
local function LayoutGroup(self, group, config)
  local point, part, relativePoint, x, y = unpack(config.anchor, 1, 5)
  local size, spacing = config.size, config.spacing
  group.config = config
  group.kinds = ns.OrderedIndicators(config)
  group.partShown = PartShown(self, part)
  group:ClearAllPoints()
  group:SetPoint(point, self[PARTS[part]] or self, relativePoint, x, y)
  group:SetSize(size, size)

  local row = config.arrangement == "row"
  local axis = AXES[config.growth]
  local horizontal = axis.orientation == "HORIZONTAL"
  local length = size + spacing
  for _, kind in ipairs(KINDS) do
    local icon, slot, shadow = group.icons[kind.key], group.slots[kind.key], group.shadows[kind.key]
    icon:ClearAllPoints()
    icon:SetSize(size, size)
    if kind.picture then
      DrawPicture(icon, kind.picture, config.zoom)
    elseif kind.sheet then
      icon:SetTexture(kind.sheet)
    end
    icon:Hide()
    for _, bar in ipairs({ slot, shadow }) do
      bar:SetOrientation(axis.orientation)
      bar:ClearAllPoints()
      bar:Hide()
    end
    slot:SetReverseFill(axis.reverse)
    slot:SetSize(horizontal and length or size, horizontal and size or length)
    local shadowAxis = AXES[axis.shadows or config.growth]
    shadow:SetReverseFill(shadowAxis.reverse)
    shadow:SetSize(horizontal and length / 2 or size, horizontal and size or length / 2)
  end

  local box = group.box
  box:Hide()
  box:ClearAllPoints()
  box:SetColorTexture(unpack(config.backgroundColor))
  -- How far the box reaches past the icons on each side.
  local margin = (config.backgroundSize - size) / 2
  if not row then
    for _, kind in ipairs(group.kinds) do
      group.icons[kind.key]:SetPoint("CENTER", group)
    end
    box:SetPoint("TOPLEFT", group, "TOPLEFT", -margin, margin)
    box:SetPoint("BOTTOMRIGHT", group, "BOTTOMRIGHT", margin, -margin)
    return
  end

  -- A centred row starts where its shadows end: they run backwards from the
  -- group's centre, half a slot each, so the row's middle sits there. The
  -- last shown icon's spacing trails, so the shadows start half a spacing
  -- further on.
  local start = group
  local startPoint = axis.start
  if axis.shadows then
    local shadowAxis = AXES[axis.shadows]
    local shift = spacing / 2
    local previous
    for _, kind in ipairs(group.kinds) do
      local shadow = group.shadows[kind.key]
      if previous then
        shadow:SetPoint(shadowAxis.start, previous:GetStatusBarTexture(), shadowAxis.finish)
      else
        shadow:SetPoint(shadowAxis.start, group, "CENTER", horizontal and shift or 0, horizontal and 0 or -shift)
      end
      shadow:Show()
      previous = shadow
    end
    if previous then
      start, startPoint = previous:GetStatusBarTexture(), shadowAxis.finish
    end
  end

  local previous
  for _, kind in ipairs(group.kinds) do
    local slot = group.slots[kind.key]
    if previous then
      slot:SetPoint(axis.start, previous:GetStatusBarTexture(), axis.finish)
    else
      slot:SetPoint(axis.start, start, startPoint)
    end
    slot:Show()
    group.icons[kind.key]:SetPoint(axis.start, slot, axis.start)
    previous = slot
  end
  if previous then
    -- Around the icons: from the first slot to the end of the last slot's
    -- fill, less the trailing spacing.
    local corners = BOX[config.growth]
    local first = group.slots[group.kinds[1].key]
    local startCorner, sx, sy, endCorner, ex, ey = unpack(corners)
    local trail = margin - spacing
    box:SetPoint(startCorner, first, startCorner, sx * margin, sy * margin)
    box:SetPoint(endCorner, previous:GetStatusBarTexture(), endCorner,
      ex * (horizontal and trail or margin), ey * (horizontal and margin or trail))
  end
end

-- Updates every group on the frame from the unit's state. Called by oUF for
-- the element, and on its events.
local function Update(self, _, unit)
  if unit and unit ~= self.__unit then return end
  unit = self.__unit
  local element = self.SlopIndicators
  local exists = UnitExists(unit)
  local states, indices = {}, {}
  -- Only icons a group shows: the quest state reads the unit's tooltip.
  local used = element.used or {}
  for _, kind in ipairs(KINDS) do
    if exists and used[kind.key] then
      states[kind.key], indices[kind.key] = kind.State(unit)
    end
  end
  for _, group in ipairs(element.groups) do
    local config = group.config
    if config and group:IsShown() then
      local any = false
      local row = config.arrangement == "row"
      for _, kind in ipairs(group.kinds) do
        local shown = states[kind.key] or false
        local icon = group.icons[kind.key]
        -- One at a time: the first shown icon only.
        if not row and any then
          shown = false
        end
        if shown and kind.Draw then
          kind.Draw(icon, indices[kind.key], config)
        end
        icon:SetShown(shown)
        if row then
          local value = C_CurveUtil.EvaluateColorValueFromBoolean(shown, 1, 0)
          group.slots[kind.key]:SetValue(value)
          if config.growth == "CENTER" or config.growth == "CENTER_VERTICAL" then
            group.shadows[kind.key]:SetValue(value)
          end
        end
        any = any or shown
      end
      group.box:SetShown(config.background and any)
    end
  end
end

local function Path(self, ...)
  return Update(self, ...)
end

local function ForceUpdate(element)
  return Path(element.__owner, "ForceUpdate")
end

local function Enable(self)
  local element = self.SlopIndicators
  if not element then return end
  element.__owner = self
  element.ForceUpdate = ForceUpdate
  self:RegisterEvent("UNIT_FLAGS", Path)
  -- PvP flag changes.
  self:RegisterEvent("UNIT_FACTION", Path)
  self:RegisterEvent("PLAYER_UPDATE_RESTING", Path, true)
  self:RegisterEvent("PARTY_LEADER_CHANGED", Path, true)
  self:RegisterEvent("GROUP_ROSTER_UPDATE", Path, true)
  -- Your own role changes (oUF's group role element); other members' and
  -- Main Tank assignments come with GROUP_ROSTER_UPDATE.
  self:RegisterEvent("PLAYER_ROLES_ASSIGNED", Path, true)
  self:RegisterEvent("RAID_TARGET_UPDATE", Path, true)
  return true
end

local function Disable(self)
  self:UnregisterEvent("UNIT_FLAGS", Path)
  self:UnregisterEvent("UNIT_FACTION", Path)
  self:UnregisterEvent("PLAYER_UPDATE_RESTING", Path)
  self:UnregisterEvent("PARTY_LEADER_CHANGED", Path)
  self:UnregisterEvent("GROUP_ROSTER_UPDATE", Path)
  self:UnregisterEvent("PLAYER_ROLES_ASSIGNED", Path)
  self:UnregisterEvent("RAID_TARGET_UPDATE", Path)
end

oUF:AddElement("SlopIndicators", Path, Enable, Disable)

-- Redraws every frame that has the icon `key` in a group.
local function Redraw(key)
  for _, frame in ipairs(oUF.objects) do
    local element = frame.SlopIndicators
    if element and element.used and element.used[key] and frame.__unit then
      Update(frame)
    end
  end
end

-- Quest progress fires no event for the units it's about, and the player's
-- UNIT_QUEST_LOG_CHANGED wouldn't reach a frame registered for its own unit.
local questLog = CreateFrame("Frame")
questLog:RegisterEvent("QUEST_LOG_UPDATE")
questLog:RegisterUnitEvent("UNIT_QUEST_LOG_CHANGED", "player")
questLog:SetScript("OnEvent", function() Redraw("quest") end)

-- One frame handles the ready check for every unit frame, so the kept
-- answers change before any frame redraws.
local readyCheck = CreateFrame("Frame")
readyCheck:RegisterEvent("READY_CHECK")
readyCheck:RegisterEvent("READY_CHECK_CONFIRM")
readyCheck:RegisterEvent("READY_CHECK_FINISHED")
readyCheck:RegisterEvent("GROUP_ROSTER_UPDATE")
readyCheck:SetScript("OnEvent", function(_, event)
  if event == "READY_CHECK" then
    wipe(answers)
    lingerUntil = 0
  elseif event == "READY_CHECK_FINISHED" then
    for unit, status in pairs(answers) do
      if status == "waiting" then
        answers[unit] = "notready"
      end
    end
    lingerUntil = GetTime() + READY_LINGER
    C_Timer.After(READY_LINGER, function() Redraw("ready") end)
  elseif event == "GROUP_ROSTER_UPDATE" then
    -- A unit token can name another member now.
    wipe(answers)
  end
  Redraw("ready")
end)

-- One frame follows resurrections for every unit frame too. It listens to
-- UNIT_HEALTH only while a resurrection waits: coming back to life or
-- releasing changes the unit's health, and that ends the wait.
local resWatch = CreateFrame("Frame")
resWatch:RegisterEvent("INCOMING_RESURRECT_CHANGED")
resWatch:RegisterEvent("GROUP_ROSTER_UPDATE")

local function ResChanged()
  if next(resWaits) then
    resWatch:RegisterEvent("UNIT_HEALTH")
  else
    resWatch:UnregisterEvent("UNIT_HEALTH")
  end
  Redraw("res")
end

local function ExpireWaits()
  local now = GetTime()
  for unit, waitUntil in pairs(resWaits) do
    if now >= waitUntil then
      resWaits[unit] = nil
    end
  end
  ResChanged()
end

resWatch:SetScript("OnEvent", function(_, event, unit)
  if event == "GROUP_ROSTER_UPDATE" then
    -- A unit token can name another member now.
    wipe(resCasts)
    wipe(resWaits)
  elseif event == "UNIT_HEALTH" then
    if not resWaits[unit] or IsCorpse(unit) then return end
    resWaits[unit] = nil
  elseif KeepsAnswer(unit) then
    local incoming = UnitHasIncomingResurrection(unit)
    if issecretvalue(incoming) then
      resCasts[unit], resWaits[unit] = nil, nil
    elseif incoming then
      resCasts[unit], resWaits[unit] = true, nil
    elseif resCasts[unit] then
      resCasts[unit] = nil
      if IsCorpse(unit) then
        resWaits[unit] = GetTime() + RES_WAIT
        C_Timer.After(RES_WAIT, ExpireWaits)
      end
    end
  end
  ResChanged()
end)

-- Layout's part: one group per entry in the frame's indicators, reusing the
-- frames made before; groups past the list hide. Pet cells have none.
function ns.LayoutIndicators(self)
  local element = self.SlopIndicators
  if not element then return end
  local list = self.settings.indicators
  element.used = {}
  for i, config in ipairs(list) do
    local group = element.groups[i] or CreateGroup(self)
    element.groups[i] = group
    LayoutGroup(self, group, config)
    group:SetShown(group.partShown)
    for _, kind in ipairs(group.kinds) do
      element.used[kind.key] = true
    end
  end
  for i = #list + 1, #element.groups do
    element.groups[i].config = nil
    element.groups[i]:Hide()
  end
  if UnitExists(self.__unit) then
    Update(self)
  end
end
