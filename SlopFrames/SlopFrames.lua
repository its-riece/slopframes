-- SlopFrames: unit frames for the player, target, target of target, focus,
-- target of focus and pet, party and raid frames, and nameplates, drawn with
-- the embedded oUF (ns.oUF). This file holds the saved settings, the oUF
-- style, the spawns, applying changes and unlock mode. Groups.lua holds the
-- party and raid layouts, Plates.lua the nameplates, Options.lua the
-- settings panel.
--
-- Every frame is [portrait][health over power], portrait on either side.
-- Three numbers size it: height, bar width and power height. The health bar
-- takes the rest of the height and the portrait is height x height. Spacing
-- separates the parts; a backdrop behind them shows in the gaps and as a
-- border around the frame. Party and raid cells are the same frame without
-- a portrait.

local _, ns = ...
local oUF = ns.oUF
local LSM = LibStub("LibSharedMedia-3.0")

-- The addon's own fonts and bar texture, listed for every addon that reads
-- LibSharedMedia. Register keeps the first file given a name, so a copy
-- another addon registered first stays in use. The mask names the locales
-- the fonts have glyphs for.
local MEDIA = "Interface\\AddOns\\SlopFrames\\Media\\"
local FONT_LOCALES = LSM.LOCALE_BIT_western + LSM.LOCALE_BIT_ruRU
LSM:Register("font", "Fira Sans Condensed Medium", MEDIA .. "FiraSansCondensed-Medium.ttf", FONT_LOCALES)
LSM:Register("font", "Fira Sans Condensed Regular", MEDIA .. "FiraSansCondensed-Regular.ttf", FONT_LOCALES)
LSM:Register("font", "Fira Sans Regular", MEDIA .. "FiraSans-Regular.ttf", FONT_LOCALES)
LSM:Register("statusbar", "Clean", MEDIA .. "Statusbar_Clean.blp")

-- Spawn order.
local UNITS = { "player", "target", "targettarget", "focus", "focustarget", "pet" }
ns.UNITS = UNITS
-- The party and raid layouts (Groups.lua), smallest group first.
local GROUPS = { "party", "raid", "largeRaid" }
ns.GROUPS = GROUPS
-- The nameplate types (Plates.lua), in panel order.
local PLATES = { "friendlyPlayer", "friendlyNpc", "friendlyMinion", "enemyPlayer", "enemyNpc", "enemyMinion" }
ns.PLATES = PLATES
local IS_PLATE = {}
for _, key in ipairs(PLATES) do
  IS_PLATE[key] = true
end
ns.IS_PLATE = IS_PLATE
-- Every settings key: the single frames, the layouts, the nameplate types.
local KEYS = {}
for _, list in ipairs({ UNITS, GROUPS, PLATES }) do
  for _, key in ipairs(list) do
    KEYS[#KEYS + 1] = key
  end
end
ns.KEYS = KEYS
ns.NAMES = {
  player = "Player",
  target = "Target",
  targettarget = "Target of target",
  focustarget = "Target of focus",
  focus = "Focus",
  pet = "Pet",
  party = "Party",
  raid = "Raid",
  largeRaid = "Large raid",
  friendlyPlayer = "Friendly players",
  friendlyNpc = "Friendly NPCs",
  enemyPlayer = "Enemy players",
  enemyNpc = "Enemy NPCs",
  friendlyMinion = "Friendly minions",
  enemyMinion = "Enemy minions",
}

-- Power types with their own colour setting, keyed by UnitPowerType's token.
local POWER = {
  { token = "MANA", key = "powerMana", name = "Mana" },
  { token = "RAGE", key = "powerRage", name = "Rage" },
  { token = "ENERGY", key = "powerEnergy", name = "Energy" },
  { token = "FOCUS", key = "powerFocus", name = "Focus" },
}
ns.POWER = POWER

-- Style shared by every frame (the "All frames" page). Any frame can
-- override any of these, except the colours and group sizes below, which
-- are read from ns.shared alone.
local DEFAULTS = {
  texture = "Solid", -- LibSharedMedia statusbar name
  background = { 0.1, 0.1, 0.1, 0.8 },
  -- "unit" (offline, tapped, class for players, reaction for the rest) or
  -- "custom" (healthColor); "power" (the power type's colour) or "custom"
  -- (powerColor).
  healthColorBy = "unit",
  healthColor = { 0.19, 0.81, 0.15 },
  powerColorBy = "power",
  powerColor = { 0.3, 0.5, 0.85 },
  -- Behind the frame: reaches borderSize past its edges and shows in the
  -- spacing between portrait, health and power.
  backdropColor = { 0, 0, 0, 0.8 },
  borderSize = 1,
  spacing = 1,
  -- Texts. A text falls back to its frame for these, the frame to here.
  font = LSM:GetDefault("font"), -- LibSharedMedia font name
  fontSize = 12,
  fontOutline = "NONE", -- or "OUTLINE", "THICKOUTLINE"
  fontShadow = true,
  -- Number codes in full below this, shortened from it: 0 (never), 1000,
  -- 10000 or 1000000 (ABBREVIATIONS in Texts.lua).
  abbreviateFrom = 10000,
  -- [name] adds players' surnames.
  showSurnames = false,
  -- Party and raid cells only. The ring around the cell you target; opacity
  -- out of range and offline; the highlight under the mouse.
  targetColor = { 0.85, 0.85, 0.85, 0.74 },
  outOfRangeAlpha = 0.33,
  offlineAlpha = 1,
  -- Nameplates take targetColor and mouseoverColor too.
  mouseoverColor = { 1, 1, 1, 0.22 },
  -- Nameplates only: the frame's offset up from the bottom of the engine's
  -- plate box.
  plateY = 0,
  -- Nameplates only: room in the engine's plate box above and below the
  -- frame, for what other addons put there. The game stacks plates by that
  -- box.
  stackAbove = 0,
  stackBelow = 0,
  -- Global from here: read from ns.shared only (the "Colors" page, and the
  -- layout pages for the group sizes).
  -- Unit color for a mob someone else tagged and for an offline player.
  tappedColor = { 0.6, 0.6, 0.6 },
  offlineColor = { 0.6, 0.6, 0.6 },
  -- Unit color for a player feigning death (the hunter class colour).
  feignColor = { 0.67, 0.83, 0.45 },
  -- Health of a party or raid member you can attack (mind control, a duel).
  hostileColor = { 1, 0.1, 0.1 },
  -- The ring inside a cell or a frame with threat (UnitThreatSituation 1
  -- to 3).
  threatColor1 = { 1, 0.94, 0, 0.7 },
  threatColor2 = { 1, 0.5, 0, 0.62 },
  threatColor3 = { 1, 0, 0, 0.62 },
  powerMana = { 0.3, 0.5, 0.85 },
  powerRage = { 0.9, 0.2, 0.3 },
  powerEnergy = { 1, 0.85, 0.1 },
  powerFocus = { 1, 0.5, 0.25 },
  -- On the health bar: your incoming heals, everyone else's, shields, and
  -- the line at its end when shields are larger than the missing health.
  healColor = { 0.573, 1, 0.663, 0.6 },
  otherHealColor = { 0.75, 0.6, 1, 0.6 },
  shieldColor = { 0.573, 0.973, 1, 0.75 },
  shieldOverflowColor = { 1, 1, 1, 1 },
  -- The glow in that line's place while incoming heals exceed the missing health
  -- by more than overhealLimit, a share of maximum health.
  overhealColor = { 0, 1, 0 },
  overhealLimit = 0.25,
  -- Texts whose colour is Default; a Custom text holds its own fontColor.
  fontColor = { 1, 1, 1 },
  -- [level] of units you can't attack (Blizzard's, TargetFrame.lua CheckLevel).
  levelColor = { 1, 0.82, 0 },
  -- [classification] and [shortClassification]; rare elites use rareColor.
  eliteColor = { 1, 0.81, 0 },
  rareColor = { 0, 0.63, 1 },
  -- The border of an enemy-faction player's plate while they're flagged for
  -- PvP and you aren't, and while they aren't flagged.
  theyFlaggedColor = { 1, 0.82, 0 },
  unflaggedColor = { 0.573, 0.973, 1 },
  -- The border of a frame or plate with showElite while its unit is elite.
  eliteBorderColor = { 1, 0.82, 0 },
  -- Health of a hostile NPC that isn't in combat while you are, on a plate
  -- with showOutOfCombat.
  outOfCombatColor = { 0.3, 0.1, 0.08 },
  -- The border of an NPC that is targeting you, on a plate with showAggro.
  aggroBorderColor = { 1, 0, 0 },
  -- Hit text (HitText.lua): the damage a unit takes and the heals it gets.
  hitDamageColor = { 1, 0.2, 0.2 },
  hitHealColor = { 0.2, 1, 0.2 },
}
ns.DEFAULTS = DEFAULTS

-- A text: a line of codes (Texts.lua), its anchor { point, bar, relativePoint,
-- x, y } with bar "health", "power" or "frame", its justification and width
-- (0: as wide as its text). Its colour is Default (the global fontColor),
-- Unit color (unitColor true) or Custom (its own fontColor). It may also
-- hold alpha: its opacity, 1 when absent.
local function Text(codes, side, bar, x, width)
  return { codes = codes, anchor = { side, bar, side, x, 0 }, justify = side, width = width or 0 }
end

-- The single frames' indicators: combat (and on yours resting, which combat
-- hides) over the portrait's centre, in a box.
local function PortraitIndicators(...)
  return {
    ns.Indicators({ ... }, {
      arrangement = "one", size = 22, anchor = { "CENTER", "portrait", "CENTER", 0, 0 }, background = true,
    }),
  }
end

-- Settings only a frame has. anchor is { point, attachTo, relativePoint, x, y }:
-- attachTo is another frame's unit, or nil for the screen. indicators is a
-- list of indicator groups (Indicators.lua). showThreat shows the threat
-- ring cells have (Groups.lua), showDispel their dispel ring, showElite the
-- elite border.
local FRAME_DEFAULTS = {
  player = {
    anchor = { "CENTER", nil, "CENTER", -250, -200 },
    height = 44,
    barWidth = 180,
    powerHeight = 10,
    showPower = true,
    portrait = true,
    classIcon = true,
    portraitSide = "LEFT",
    showThreat = true,
    showDispel = true,
    indicators = PortraitIndicators("combat", "resting"),
    texts = {
      Text("[name]", "LEFT", "health", 3, 110),
      Text("[health]/[maxHealth]", "RIGHT", "health", -3),
      Text("[power]/[maxPower]", "RIGHT", "power", -3),
    },
  },
  target = {
    anchor = { "CENTER", nil, "CENTER", 250, -200 },
    height = 44,
    barWidth = 180,
    powerHeight = 10,
    showPower = true,
    portrait = true,
    classIcon = true,
    portraitSide = "RIGHT",
    showThreat = false,
    showElite = true,
    indicators = PortraitIndicators("combat"),
    texts = {
      Text("[level] [name] [shortClassification]", "LEFT", "health", 3, 110),
      Text("[health] [healthPercent]%", "RIGHT", "health", -3),
      Text("[power]/[maxPower]", "RIGHT", "power", -3),
    },
  },
  targettarget = {
    anchor = { "TOPLEFT", "target", "TOPRIGHT", 6, 0 },
    height = 24,
    barWidth = 100,
    powerHeight = 4,
    showPower = true,
    portrait = false,
    classIcon = true,
    portraitSide = "RIGHT",
    showThreat = false,
    indicators = PortraitIndicators("combat"),
    texts = {
      Text("[name]", "LEFT", "health", 3, 94),
    },
  },
  focus = {
    anchor = { "BOTTOM", "target", "TOP", 0, 80 },
    height = 36,
    barWidth = 150,
    powerHeight = 8,
    showPower = true,
    portrait = true,
    classIcon = true,
    portraitSide = "RIGHT",
    showThreat = false,
    showElite = true,
    indicators = PortraitIndicators("combat"),
    texts = {
      Text("[level] [name] [shortClassification]", "LEFT", "health", 3, 90),
      Text("[healthPercent]%", "RIGHT", "health", -3),
    },
  },
  focustarget = {
    anchor = { "TOPLEFT", "focus", "TOPRIGHT", 6, 0 },
    height = 24,
    barWidth = 100,
    powerHeight = 4,
    showPower = true,
    portrait = false,
    classIcon = true,
    portraitSide = "RIGHT",
    showThreat = false,
    indicators = PortraitIndicators("combat"),
    texts = {
      Text("[name]", "LEFT", "health", 3, 94),
    },
  },
  pet = {
    anchor = { "TOPRIGHT", "player", "TOPLEFT", -6, 0 },
    height = 24,
    barWidth = 100,
    powerHeight = 4,
    showPower = true,
    portrait = false,
    classIcon = true,
    portraitSide = "LEFT",
    showThreat = false,
    indicators = PortraitIndicators("combat"),
    texts = {
      Text("[name]", "LEFT", "health", 3, 94),
    },
  },
}
-- Hit text (HitText.lua) on every single frame, shown on yours: its font
-- size and its anchor { point, part, relativePoint, x, y }, as an indicator
-- group's.
for _, unit in ipairs(UNITS) do
  FRAME_DEFAULTS[unit].showHitText = unit == "player"
  FRAME_DEFAULTS[unit].hitTextSize = 20
  FRAME_DEFAULTS[unit].hitTextAnchor = { "CENTER", "health", "CENTER", 0, 0 }
end

-- The dispel gradient (Groups.lua), on every single frame and layout: the
-- dispel type's colour down from the top of the health bar, on a frame
-- whose dispel ring shows. Its height, and how far down it (0 to 1) it is
-- at half strength.
local function DispelGradient(defaults)
  defaults.dispelGradient = true
  defaults.dispelGradientHeight = 16
  defaults.dispelGradientMidpoint = 0.5
end
for _, unit in ipairs(UNITS) do
  DispelGradient(FRAME_DEFAULTS[unit])
end

-- A party or raid layout: anchor, cell height and width, then its pets'
-- width, height, how many show at most and where their column goes
-- (petVertical fills their health bars upwards):
-- petAnchor is { point, relativePoint, x, y }, the pet column's point
-- attached to a point on the player cells. petMode "owner" puts each pet by
-- its owner instead: ownerPetAnchor, the same shape, attaches it to a point
-- on its owner's cell. Nothing makes room for it. Cells have no portrait;
-- their indicators are a row of combat and leader at the health bar's top
-- left.
local function Group(anchor, height, width, petWidth, petHeight, petCount, petAnchor)
  return {
    anchor = anchor,
    height = height,
    barWidth = width,
    powerHeight = 4,
    showPower = true,
    cellSpacing = 2,
    showPets = true,
    petWidth = petWidth,
    petHeight = petHeight,
    petCount = petCount,
    petAnchor = petAnchor,
    petVertical = false,
    petMode = "column",
    ownerPetAnchor = { "TOPLEFT", "TOPRIGHT", 2, 0 },
    indicators = {
      ns.Indicators({ "combat", "leader" }, { size = 12, anchor = { "TOPLEFT", "health", "TOPLEFT", 2, -2 } }),
      ns.Indicators({ "ready", "res" }, { arrangement = "one", anchor = { "CENTER", "health", "CENTER", 0, 0 } }),
    },
    -- The status text shortens from 1,000 (1.2k).
    texts = {
      { codes = "[statusOrMissing]", anchor = { "TOP", "health", "TOP", 0, -16 }, justify = "CENTER", width = 0, fontSize = 14, fontColor = { 0.6, 0.6, 0.6 }, abbreviateFrom = 1000 },
      { codes = "[name]", anchor = { "BOTTOM", "health", "BOTTOM", 0, 1 }, justify = "CENTER", width = 0, fontSize = 10 },
    },
  }
end
-- Pets below the first column, or right of the last, a cell spacing apart.
local PETS_BELOW = { "TOPLEFT", "BOTTOMLEFT", 0, -2 }
local PETS_RIGHT = { "TOPLEFT", "TOPRIGHT", 2, 0 }
FRAME_DEFAULTS.party = Group({ "TOPLEFT", nil, "TOPLEFT", 300, -216 }, 56, 120, 120, 25, 5, PETS_BELOW)
-- Your own cell and pet; the headers ignore it in a raid.
FRAME_DEFAULTS.party.showPlayer = true
FRAME_DEFAULTS.raid = Group({ "TOPLEFT", nil, "TOPLEFT", 193, -264 }, 56, 100, 60, 22, 15, PETS_RIGHT)
FRAME_DEFAULTS.largeRaid = Group({ "TOPLEFT", nil, "TOPLEFT", 20, -103 }, 52, 72, 36, 21, 12, PETS_RIGHT)
for _, key in ipairs(GROUPS) do
  DispelGradient(FRAME_DEFAULTS[key])
end

-- A nameplate type: a frame's size and parts, plus showHealth and
-- clickThrough. With showHealth off a plate is name-only: no bars, portrait
-- or backdrop, only its texts. The hidden health bar keeps its place, so
-- texts on it stay where they were; the frame is barWidth x height.
-- clickThrough: the plate ignores the mouse. The NPC types also have
-- showElite, the elite border, and enemy NPCs showOutOfCombat
-- (Plates.lua, IsOutOfCombat) and showAggro (Plates.lua, UpdateAggro).
local function Plate(showHealth, texts)
  return {
    height = 14,
    barWidth = 130,
    powerHeight = 3,
    showPower = false,
    showHealth = showHealth,
    portrait = false,
    classIcon = true,
    portraitSide = "LEFT",
    clickThrough = false,
    indicators = {},
    texts = texts,
  }
end
local friendlyNpcName = Text("[name]", "CENTER", "frame", 0)
friendlyNpcName.unitColor = true
FRAME_DEFAULTS.friendlyPlayer = Plate(true, { Text("[name]", "CENTER", "health", 0) })
FRAME_DEFAULTS.friendlyNpc = Plate(false, { friendlyNpcName })
FRAME_DEFAULTS.enemyPlayer = Plate(true, {
  Text("[name]", "LEFT", "health", 3, 90),
  Text("[healthPercent]%", "RIGHT", "health", -3),
})
FRAME_DEFAULTS.enemyNpc = Plate(true, {
  Text("[level] [name][( )shortClassification]", "LEFT", "health", 3, 90),
  Text("[healthPercent]%", "RIGHT", "health", -3),
})
FRAME_DEFAULTS.friendlyNpc.showElite = true
FRAME_DEFAULTS.enemyNpc.showElite = true
FRAME_DEFAULTS.enemyNpc.showOutOfCombat = true
FRAME_DEFAULTS.enemyNpc.showAggro = true
-- Players' pets, totems and guardians: smaller, name only.
for _, key in ipairs({ "friendlyMinion", "enemyMinion" }) do
  local minionName = Text("[name]", "CENTER", "health", 0)
  minionName.fontSize = 10
  FRAME_DEFAULTS[key] = Plate(true, { minionName })
  FRAME_DEFAULTS[key].height = 10
  FRAME_DEFAULTS[key].barWidth = 80
end

-- Saved settings -------------------------------------------------------------
-- SlopFramesDB = { shared = { ... }, nameplates = { ... }, frames = { [unit] =
-- { ... } } }, shared by every character. Each table holds only what was
-- changed from its defaults. Inheritance: frame -> FRAME_DEFAULTS[unit] ->
-- shared -> DEFAULTS, so clearing a frame's key falls back to the shared
-- value. A nameplate type falls back to nameplates ("Nameplates") before
-- shared. Tables (anchor, colours) are replaced whole, never edited in place:
-- an in-place edit would write into the table it was inherited from.
--
-- A frame's texts and indicators lists are the exception: the frame uses
-- FRAME_DEFAULTS' list until an entry is edited, then owns a copy
-- (ns.OwnTexts, ns.OwnIndicators) that's edited in place. Each text falls
-- back to its frame for the font keys; each indicator group to the group
-- defaults (Indicators.lua).

local function PrepareText(unit, text)
  return setmetatable(text, { __index = ns.settings[unit] })
end

-- The frame's own texts list, copied from its defaults on first use.
function ns.OwnTexts(unit)
  local settings = ns.settings[unit]
  if not rawget(settings, "texts") then
    local texts = {}
    for i, text in ipairs(FRAME_DEFAULTS[unit].texts) do
      texts[i] = PrepareText(unit, CopyTable(text))
    end
    settings.texts = texts
  end
  return settings.texts
end

-- The frame's own indicators list, copied from its defaults on first use.
function ns.OwnIndicators(unit)
  local settings = ns.settings[unit]
  if not rawget(settings, "indicators") then
    local list = {}
    for i, group in ipairs(FRAME_DEFAULTS[unit].indicators) do
      list[i] = CopyTable(group)
    end
    ns.PrepareIndicators(list)
    settings.indicators = list
  end
  return settings.indicators
end

function ns.AddText(unit)
  local texts = ns.OwnTexts(unit)
  texts[#texts + 1] = PrepareText(unit, { codes = "[name]", anchor = { "CENTER", "health", "CENTER", 0, 0 }, justify = "CENTER", width = 0 })
  return #texts
end

-- A new group starts empty, at the frame's centre.
function ns.AddIndicators(unit)
  local list = ns.OwnIndicators(unit)
  list[#list + 1] = { icons = {} }
  ns.PrepareIndicators(list)
  return #list
end

local function PrepareFrame(unit)
  local settings = ns.settings[unit]
  for _, text in ipairs(settings.texts) do
    PrepareText(unit, text)
  end
  ns.PrepareIndicators(settings.indicators)
end

local function LoadSettings()
  SlopFramesDB = SlopFramesDB or {}
  local db = SlopFramesDB
  db.shared = db.shared or {}
  db.nameplates = db.nameplates or {}
  db.frames = db.frames or {}
  setmetatable(db.shared, { __index = DEFAULTS })
  setmetatable(db.nameplates, { __index = db.shared })
  ns.shared = db.shared
  ns.nameplates = db.nameplates
  ns.settings = {}
  for _, unit in ipairs(KEYS) do
    db.frames[unit] = db.frames[unit] or {}
    setmetatable(FRAME_DEFAULTS[unit], { __index = IS_PLATE[unit] and db.nameplates or db.shared })
    ns.settings[unit] = setmetatable(db.frames[unit], { __index = FRAME_DEFAULTS[unit] })
    PrepareFrame(unit)
  end
end

-- Replaces every setting with an imported config (Share.lua). The saved
-- tables are refilled in place, since the frames and the panel hold them.
function ns.ReplaceSettings(config)
  local function Fill(saved, values)
    wipe(saved)
    for key, value in pairs(values) do
      saved[key] = value
    end
  end
  Fill(ns.shared, config.shared)
  Fill(ns.nameplates, config.nameplates)
  for _, unit in ipairs(KEYS) do
    Fill(ns.settings[unit], config.frames[unit])
    PrepareFrame(unit)
  end
  ns.Apply()
end

-- Placement ------------------------------------------------------------------

local frames = {}

-- Whether attaching unit's frame to other's would close a loop: following
-- other's chain of attachments leads back to unit. A chain longer than the
-- number of frames is a loop further on that unit isn't part of.
function ns.WouldLoop(unit, other)
  for _ = 1, #UNITS do
    if not ns.settings[other] then return false end
    if other == unit then return true end
    other = ns.settings[other].anchor[2]
  end
  return false
end

-- The anchor has a hole at 2 when attached to the screen, so its length is
-- unreliable: always unpack with explicit bounds.
local function Anchor(unit)
  return unpack(ns.settings[unit].anchor, 1, 5)
end

-- What unit's frame attaches to. A frame in a loop, or attached to a frame
-- that doesn't exist, goes to the screen at its own offset.
local function RelativeTo(unit)
  local _, attachTo = Anchor(unit)
  return attachTo and not ns.WouldLoop(unit, attachTo) and frames[attachTo] or UIParent
end

-- frames[key] is a layout's container for the party and raid layouts.
local function Place(unit)
  local point, _, relativePoint, x, y = Anchor(unit)
  local frame = frames[unit]
  frame:ClearAllPoints()
  frame:SetPoint(point, RelativeTo(unit), relativePoint, x, y)
end
ns.frames = frames
ns.Place = Place

-- Frame style ------------------------------------------------------------------

-- Players show their class icon (with classIcon on), everything else its
-- face. A secret class has no route to an atlas, so those players show their
-- face too. Layout's SetElement redraws it when classIcon changes. It's
-- redrawn on every call, so it never keeps the previous unit's picture.
-- oUF keeps the frame's unit in __unit; frame.unit is never set. Unitless
-- events (PORTRAITS_UPDATED) come with no unit and redraw too.
local function UpdatePortrait(self, _, unit)
  if unit and unit ~= self.__unit then return end
  unit = self.__unit
  local portrait = self.Portrait
  local _, class = UnitClass(unit)
  if self.settings.classIcon and UnitIsPlayer(unit) and class and not issecretvalue(class) then
    portrait:SetAtlas(GetClassAtlas(class))
  else
    SetPortraitTexture(portrait, unit, true)
  end
end

-- Blizzard's UnitFrame_UpdateTooltip (UnitFrame.lua:396), on oUF's __unit:
-- UnitFrame_OnEnter reads frame.unit. GameTooltip calls UpdateTooltip on its
-- owner to keep the tooltip current.
local function UpdateTooltip(self)
  GameTooltip_SetDefaultAnchor(GameTooltip, self)
  if GameTooltip:SetUnit(self.__unit) then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    GameTooltip_AddInstructionLine(GameTooltip, UNIT_POPUP_RIGHT_CLICK)
    GameTooltip:Show()
    self.UpdateTooltip = UpdateTooltip
  else
    self.UpdateTooltip = nil
  end
end
ns.UpdateTooltip = UpdateTooltip

-- Child frames SlopFrames makes on its frames. Other addons parent frames of
-- their own to ours (SlopAuras' aura rows on cells), and aura buttons refuse
-- every addon call while auras are secret, so rounding stays inside these.
local parts = {}

local function CreatePart(frameType, parent)
  local part = CreateFrame(frameType, nil, parent)
  parts[part] = true
  return part
end
ns.CreatePart = CreatePart

-- PixelUtil.SetRoundLayoutToNearestPixelRecursively (Blizzard_SharedXML
-- PixelUtil.lua), descending only into parts.
local function RoundParts(frame)
  frame:SetRoundLayoutToNearestPixel(true)
  for _, region in ipairs({ frame:GetRegions() }) do
    region:SetRoundLayoutToNearestPixel(true)
  end
  for _, child in ipairs({ frame:GetChildren() }) do
    if parts[child] then
      RoundParts(child)
    end
  end
end
ns.RoundParts = RoundParts

local function CreateBar(self)
  local bar = CreatePart("StatusBar", self)
  bar.background = bar:CreateTexture(nil, "BACKGROUND")
  bar.background:SetAllPoints()
  return bar
end

local function StyleBar(bar, texture, background)
  bar:SetStatusBarTexture(texture)
  bar.background:SetTexture(texture)
  bar.background:SetVertexColor(unpack(background))
end

-- Turns an oUF element on or off. Turning it on, or refreshing one that's on,
-- fills it straight away, unless its Enable refused the frame's current
-- unit. A frame without a
-- unit waits: oUF updates every element when the frame shows a unit. An
-- empty party or raid cell's unit is the header's guess ("party", "raid"),
-- which isn't a unit.
local function SetElement(self, name, on)
  if on then
    self:EnableElement(name)
    if self:IsElementEnabled(name) and UnitExists(self.__unit) then
      self[name]:ForceUpdate()
    end
  else
    self:DisableElement(name)
  end
end
ns.SetElement = SetElement

-- Draws picture (an atlas or a texture path) on texture. Returns the
-- atlas's info when it's an atlas.
function ns.SetPicture(texture, picture)
  local atlas = C_Texture.GetAtlasInfo(picture)
  if atlas then
    texture:SetAtlas(picture)
  else
    texture:SetTexture(picture)
  end
  return atlas
end

-- Tex coords (upper left, lower left, upper right, lower right) that turn a
-- texture a quarter left: its right edge, where a fill ends, goes to the
-- top. The shield overflow glow is a vertical strip; along a vertical bar's
-- top it lies flat.
local TURNED = { 1, 0, 0, 0, 1, 1, 0, 1 }

-- Whether a frame shows its bars. Only nameplate types have showHealth: off
-- makes a name-only plate.
local function ShowsBars(settings)
  return settings.showHealth ~= false
end
ns.ShowsBars = ShowsBars

-- Applies the frame's settings to its size, parts and style. Unit frames
-- and cells are secure, so their size is protected: out of combat only.
-- Nameplates aren't, and are laid out in combat too.
local function Layout(self)
  local settings = self.settings
  local height, barWidth, spacing = settings.height, settings.barWidth, settings.spacing
  -- A header anchors each cell to the edge of the one before, and the
  -- engine rounds each one's rect to whole pixels, so fractional sizes add
  -- up down a header and drift from cells placed another way (the pet
  -- column, the next group). Whole-pixel sizes leave nothing to round;
  -- ApplyGroup does the same for the spacing. The border too: the target
  -- ring lies two borders out, and a fractional border puts it a pixel
  -- further out than the border's own width.
  local border = settings.borderSize
  if self.isCell then
    local scale = self:GetEffectiveScale()
    height = PixelUtil.GetNearestPixelSize(height, scale, 1)
    barWidth = PixelUtil.GetNearestPixelSize(barWidth, scale, 1)
    border = PixelUtil.GetNearestPixelSize(border, scale, border > 0 and 1 or nil)
  end
  local bars = ShowsBars(settings)
  -- Party and raid cells have no portrait.
  local portrait = self.Portrait ~= nil and settings.portrait and bars
  -- Without a power bar, health takes its height and the gap above it. The
  -- health bar keeps at least a pixel.
  local showPower = settings.showPower and bars
  local powerHeight = showPower and math.min(settings.powerHeight, height - spacing - 1) or 0
  local powerGap = showPower and spacing or 0
  local side = settings.portraitSide
  local barSide = portrait and side == "LEFT" and "RIGHT" or "LEFT"

  self:SetSize(barWidth + (portrait and height + spacing or 0), height)

  self.backdrop:ClearAllPoints()
  self.backdrop:SetPoint("TOPLEFT", -border, border)
  self.backdrop:SetPoint("BOTTOMRIGHT", border, -border)
  self.backdrop:SetColorTexture(unpack(settings.backdropColor))
  self.backdrop:SetShown(bars)

  if self.Portrait then
    self.Portrait:ClearAllPoints()
    self.Portrait:SetPoint("TOP" .. side)
    self.Portrait:SetSize(height, height)
    SetElement(self, "Portrait", portrait)
  end

  -- A name-only plate hides the health bar but keeps its element, whose
  -- updates redraw the texts.
  self.Health:SetShown(bars)
  self.Health:ClearAllPoints()
  self.Health:SetPoint("TOP" .. barSide)
  self.Health:SetSize(barWidth, height - powerHeight - powerGap)

  self.Power:ClearAllPoints()
  self.Power:SetPoint("BOTTOM" .. barSide)
  self.Power:SetSize(barWidth, powerHeight)

  local texture = LSM:Fetch("statusbar", settings.texture)
  StyleBar(self.Health, texture, settings.background)
  StyleBar(self.Power, texture, settings.background)

  -- A vertical health bar fills from the bottom, so missing health shows at
  -- the top. Only pet cells set it (Groups.lua, PetSettings); they have no
  -- power bar. The bar texture keeps its own direction.
  local vertical = settings.vertical == true
  local orientation = vertical and "VERTICAL" or "HORIZONTAL"
  local health = self.Health
  health:SetOrientation(orientation)

  -- Each bar starts where the one before it ends: the health fill, other
  -- players' incoming heals, yours, then shields. Others' come first so the
  -- bar's edge never cuts them off. oUF sizes and fills them, along the
  -- bar's orientation; anchored here because a fill texture exists only once
  -- SetStatusBarTexture has run.
  local global = ns.shared
  local stack = { health.HealingOther, health.HealingPlayer, health.DamageAbsorb }
  -- A 4px glow filling the bar's last 4px, added onto what's under it, and
  -- the overheal glow that takes its place.
  local overflow, overheal = health.OverDamageAbsorbIndicator, health.overhealLine
  local before = health
  for _, bar in ipairs(stack) do
    bar:ClearAllPoints()
    if vertical then
      bar:SetPoint("LEFT", health)
      bar:SetPoint("RIGHT", health)
      bar:SetPoint("BOTTOM", before:GetStatusBarTexture(), "TOP")
    else
      bar:SetPoint("TOP", health)
      bar:SetPoint("BOTTOM", health)
      bar:SetPoint("LEFT", before:GetStatusBarTexture(), "RIGHT")
    end
    bar:SetOrientation(orientation)
    bar:SetStatusBarTexture(texture)
    before = bar
  end
  for _, line in ipairs({ overflow, overheal }) do
    line:ClearAllPoints()
    if vertical then
      line:SetPoint("LEFT", health, "TOPLEFT", 0, -2)
      line:SetPoint("RIGHT", health, "TOPRIGHT", 0, -2)
      line:SetHeight(4)
      line:SetTexCoord(unpack(TURNED))
    else
      line:SetPoint("TOP", health, "TOPRIGHT", -2, 0)
      line:SetPoint("BOTTOM", health, "BOTTOMRIGHT", -2, 0)
      line:SetWidth(4)
      line:SetTexCoord(0, 1, 0, 1)
    end
  end
  health.HealingOther:SetStatusBarColor(unpack(global.otherHealColor))
  health.HealingPlayer:SetStatusBarColor(unpack(global.healColor))
  health.DamageAbsorb:SetStatusBarColor(unpack(global.shieldColor))
  overflow:SetVertexColor(unpack(global.shieldOverflowColor))
  local r, g, b = unpack(global.overhealColor)
  overheal:SetVertexColor(r, g, b)
  -- Heals count as clamped once they pass the missing health by this much.
  health.overheal:SetIncomingHealOverflowPercent(1 + global.overhealLimit)

  -- Unit color: offline, then tapped by someone else, then class for
  -- players and reaction for everything else (oUF checks them in that
  -- order). colorClass passes UnitClass, which can be secret, to
  -- C_ClassColor.GetClassColor, which accepts it. Tapping and connection
  -- aren't secret. Custom: colorHealth alone, from colors.health.
  local unitColored = settings.healthColorBy == "unit"
  health.colorDisconnected = unitColored
  health.colorTapping = unitColored
  health.colorClass = unitColored
  health.colorReaction = unitColored
  -- Custom power: oUF sets no colour without colorPower, so this one stays.
  local power = self.Power
  power.colorPower = settings.powerColorBy == "power"
  if not power.colorPower then
    power:SetStatusBarColor(unpack(settings.powerColor))
  end

  -- oUF colours the bars from self.colors (power[token], tapped,
  -- disconnected, health). The frame's own table holds the set colours and
  -- falls back to oUF's for the rest.
  local powerColors = {}
  for _, entry in ipairs(POWER) do
    powerColors[entry.token] = oUF:CreateColor(unpack(global[entry.key]))
  end
  self.colors = setmetatable({
    power = setmetatable(powerColors, { __index = oUF.colors.power }),
    tapped = oUF:CreateColor(unpack(global.tappedColor)),
    disconnected = oUF:CreateColor(unpack(global.offlineColor)),
    health = not unitColored and oUF:CreateColor(unpack(settings.healthColor)) or nil,
  }, { __index = oUF.colors })
  if UnitExists(self.__unit) then
    self.Health:ForceUpdate()
  end
  SetElement(self, "Power", showPower)

  if self.isCell then
    ns.LayoutCell(self, border)
  elseif self.SlopThreat then
    ns.LayoutRing(self.SlopThreat, settings.borderSize, nil, true)
    SetElement(self, "SlopThreat", settings.showThreat)
    ns.LayoutRing(self.SlopDispel.guide, settings.borderSize, nil, true)
    -- The ring covers the health bar's edges that are the frame's: its top,
    -- the side away from the portrait, and both sides without one.
    local ring = settings.borderSize
    ns.LayoutDispelFade(self, (barSide == "LEFT") and ring or 0, (barSide == "RIGHT" or not portrait) and ring or 0, ring)
    SetElement(self, "SlopDispel", settings.showDispel)
  end
  -- Over the backdrop's border, which a name-only plate hides. A plate
  -- lays the ring out again in screen pixels (Plates.lua, LayoutBorders).
  if self.SlopElite then
    ns.LayoutRing(self.SlopElite, border, global.eliteBorderColor)
    SetElement(self, "SlopElite", settings.showElite and bars)
  end
  ns.LayoutTexts(self)
  -- After the parts are placed and shown, since groups hide with theirs.
  ns.LayoutIndicators(self)
  ns.LayoutHitText(self)

  -- At most UI scales a UI unit isn't a whole number of screen pixels, so
  -- edges and text land between pixels and blur. The engine rounds every
  -- region's final rect to whole pixels instead. Per region, and the bars'
  -- fill textures and the font strings only exist from here on, so it runs
  -- after them (as Blizzard's nameplates do, Blizzard_NamePlateUnitFrame.lua).
  -- SetRoundLayoutToNearestPixel is protected: a plate laid out in combat is
  -- rounded when combat ends (Plates.lua).
  if InCombatLockdown() then
    self.unrounded = true
  else
    RoundParts(self)
  end
end
ns.Layout = Layout

-- Unlock mode ------------------------------------------------------------------
-- Every frame shows the player, under an overlay that takes the mouse and
-- drags the frame. Changing a frame's unit is protected, so unlock mode
-- ends when combat starts (PLAYER_REGEN_DISABLED fires before lockdown).

local unlocked = false
local dragging -- the overlay being dragged

-- Screen position of point on region. Every frame is a child of UIParent at
-- its scale, so positions compare directly.
local function PointXY(region, point)
  local left, bottom, width, height = region:GetRect()
  local x = point:find("LEFT") and left or point:find("RIGHT") and left + width or left + width / 2
  local y = point:find("TOP") and bottom + height or point:find("BOTTOM") and bottom or bottom + height / 2
  return x, y
end

local function OnDragStart(overlay)
  dragging = overlay
  overlay:GetParent():StartMoving()
end

-- Keeps the frame's points and attachment and saves the offset it was
-- dragged to.
local function OnDragStop(overlay)
  dragging = nil
  local frame, unit = overlay:GetParent(), overlay.unit
  frame:StopMovingOrSizing()
  -- Not into the game's layout cache: Place positions the frame.
  frame:SetUserPlaced(false)
  local point, attachTo, relativePoint = Anchor(unit)
  local x, y = PointXY(frame, point)
  local relativeX, relativeY = PointXY(RelativeTo(unit), relativePoint)
  ns.settings[unit].anchor = { point, attachTo, relativePoint, Round(x - relativeX), Round(y - relativeY) }
  Place(unit)
  ns.Refresh()
end

local function CreateOverlay(self, unit)
  local overlay = CreatePart("Frame", self)
  overlay:SetAllPoints()
  -- Over the hit text, the frame's highest part (+11).
  overlay:SetFrameLevel(self:GetFrameLevel() + 13)
  overlay:EnableMouse(true)
  overlay:RegisterForDrag("LeftButton")
  overlay:SetScript("OnDragStart", OnDragStart)
  overlay:SetScript("OnDragStop", OnDragStop)
  local tint = overlay:CreateTexture(nil, "BACKGROUND")
  tint:SetAllPoints()
  tint:SetColorTexture(0, 0.63, 1, 0.3)
  local label = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  label:SetPoint("CENTER")
  label:SetText(ns.NAMES[unit])
  overlay.unit = unit
  overlay:Hide()
  return overlay
end
ns.CreateOverlay = CreateOverlay

function ns.IsUnlocked()
  return unlocked
end

-- Ending unlock mode gives each frame its unit back. oUF follows the unit
-- attribute; a unit that doesn't exist hides the frame, and oUF picks the
-- unit up when it shows again. The party and raid layouts keep their units
-- and show an overlay while they show (Groups.lua).
function ns.SetUnlocked(on)
  if on == unlocked or InCombatLockdown() then return end
  if dragging then
    OnDragStop(dragging)
  end
  unlocked = on
  for _, unit in ipairs(UNITS) do
    frames[unit]:SetAttribute("unit", on and "player" or unit)
    frames[unit].overlay:SetShown(on)
  end
  ns.ShowGroupOverlays()
  ns.Refresh()
end

-- Applying changes -------------------------------------------------------------
-- Size and position are protected, so a change made in combat waits for
-- PLAYER_REGEN_ENABLED and then applies to every frame.

local pending = false

local IS_GROUP = {}
for _, key in ipairs(GROUPS) do
  IS_GROUP[key] = true
end

-- "nameplates" (Nameplates) or a nameplate type applies to every plate.
local function ApplyFrame(unit)
  if IS_GROUP[unit] then
    ns.ApplyGroup(unit)
  elseif IS_PLATE[unit] or unit == "nameplates" then
    ns.ApplyPlates()
  else
    Layout(frames[unit])
    Place(unit)
  end
end

-- Applies a frame's, layout's or nameplate type's settings (unit is its
-- key), or every one's without a key.
function ns.Apply(unit)
  if InCombatLockdown() then
    pending = true
    ns.Refresh()
    return
  end
  if unit then
    ApplyFrame(unit)
  else
    for _, each in ipairs(KEYS) do
      if not IS_PLATE[each] then
        ApplyFrame(each)
      end
    end
    ns.ApplyPlates()
  end
end

function ns.IsPending()
  return pending
end

-- The panel locks in combat: an edit's apply can run past the game's script
-- time limit there. PLAYER_REGEN_DISABLED runs before InCombatLockdown() is
-- true, and on a /reload mid-fight no REGEN event comes, so both count.
local inCombat = false

function ns.EditLocked()
  return inCombat or InCombatLockdown()
end

-- Options.lua replaces this once the panel is registered.
function ns.Refresh() end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
-- Cells are sized in whole screen pixels (Layout).
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_ENABLED" then
    inCombat = false
  end
  if event == "PLAYER_REGEN_DISABLED" then
    inCombat = true
    ns.SetUnlocked(false)
    ns.SetTest(nil)
  elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
    -- Before the spawn there are no frames to apply.
    if ns.settings then
      ns.Apply()
    end
  elseif pending then
    pending = false
    ns.Apply()
  end
  ns.Refresh()
end)

-- Spawning ---------------------------------------------------------------------

-- Grid2's vertical glow (zlib licence, Media/Grid2-LICENSE.txt).
local GLOW = "Interface\\AddOns\\SlopFrames\\Media\\glowv"
-- The same glow altered to white all through, so it takes a vertex colour.
local GLOW_WHITE = "Interface\\AddOns\\SlopFrames\\Media\\glowv-white"

-- What the codes read that health and power updates don't cover.
local TEXT_EVENTS = { "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED", "UNIT_FACTION", "UNIT_CONNECTION", "UNIT_PHASE", "UNIT_FLAGS", "PLAYER_FLAGS_CHANGED" }

-- Whether unit's bars show empty: it's dead or a ghost. A ghost has 1 health
-- and both keep their power, which would draw a sliver of each. Offline
-- members keep oUF's full bars, and a feigning hunter, who can also read as
-- dead, keeps its health. None of the three answers is secret.
local function IsDead(unit)
  return UnitIsConnected(unit) and UnitIsDeadOrGhost(unit) and not UnitIsFeignDeath(unit)
end

-- oUF's PostUpdate callbacks get the element, after oUF has filled it.
local function PowerUpdated(element, unit)
  if IsDead(unit) then
    element:SetValue(0)
  end
  ns.UpdateTexts(element.__owner)
end

-- Dying and coming back change health, and power not always, so the power
-- bar is filled again when the state changes. A dead unit shows no dispel
-- gradient (Groups.lua).
local function HealthUpdated(element, unit)
  local frame = element.__owner
  local dead = IsDead(unit)
  if dead then
    element:SetValue(0)
  end
  if dead ~= frame.dead then
    frame.dead = dead
    if frame:IsElementEnabled("Power") then
      frame.Power:ForceUpdate()
    end
    if frame.SlopDispel then
      ns.LayoutDispelFade(frame)
    end
  end
  -- The flag is secret; the alpha setter takes it.
  UnitGetDetailedHealPrediction(unit, nil, element.overheal)
  local _, _, _, overhealed = element.overheal:GetIncomingHeals()
  element.overhealHolder:SetAlphaFromBoolean(overhealed, 1, 0)
  element.overflowHolder:SetAlphaFromBoolean(overhealed, 0, 1)
  ns.UpdateTexts(frame)
end

-- Feign death on Unit color, after offline: the health bar's PostUpdateColor
-- (cells call it from their own). The game reports it for you and your group
-- only, so an enemy hunter feigning looks dead. UnitIsFeignDeath isn't
-- secret. Returns whether it coloured the bar.
function ns.FeignColor(element, unit)
  local frame = element.__owner
  frame.feigning = element.colorClass and UnitIsConnected(unit) and UnitIsFeignDeath(unit)
  if frame.feigning then
    element:SetStatusBarColor(unpack(ns.shared.feignColor))
  end
  return frame.feigning
end

-- oUF's health element doesn't listen to UNIT_FLAGS (its colour only with
-- colorSelection), which is where feign death changes and where a unit can
-- turn dead or alive without a health update.
local function FlagsChanged(self, _, unit)
  if unit ~= self.__unit then
    return
  end
  local feignChanged = self.Health.colorClass and UnitIsFeignDeath(unit) ~= self.feigning
  if feignChanged or IsDead(unit) ~= self.dead then
    self.Health:ForceUpdate()
  end
end

-- The elite border: a ring over the backdrop's border in eliteBorderColor
-- while the unit is elite, on single frames and plates with showElite.
-- Blizzard's nameplates count the same three classifications as elite
-- (Blizzard_NamePlateClassificationFrame.lua). UnitClassification isn't
-- secret.
local ELITE = { elite = true, rareelite = true, worldboss = true }

local function UpdateElite(self, _, unit)
  if unit and unit ~= self.__unit then return end
  self.SlopElite:SetShown(ELITE[UnitClassification(self.__unit)] == true)
end

local function ForceElite(ring)
  return UpdateElite(ring.__owner)
end

local function EnableElite(self)
  local ring = self.SlopElite
  if ring then
    ring.__owner = self
    ring.ForceUpdate = ForceElite
    self:RegisterEvent("UNIT_CLASSIFICATION_CHANGED", UpdateElite)
    return true
  end
end

local function DisableElite(self)
  self:UnregisterEvent("UNIT_CLASSIFICATION_CHANGED", UpdateElite)
  self.SlopElite:Hide()
end

oUF:AddElement("SlopElite", UpdateElite, EnableElite, DisableElite)

-- What the game asks the frame under a ping (GetTargetPingReceiverInfo_Insecure
-- in Blizzard_PingUI/Blizzard_PingManager.lua), answered as Blizzard's player
-- frame does (PingableType_PlayerUnitFrameMixin, Blizzard_SharedXML/
-- PingableType.lua): over the portrait a ping is on you as a unit, with the
-- wheel; anywhere else on the frame it is isPlayerResource, a ping of your
-- health and power, sent at once.
local function OverPortrait(self)
  return self.Portrait:IsVisible() and self.Portrait:IsMouseOver()
end

local PLAYER_PING = {
  GetIsPingable = function() return true end,
  GetAllowRadialWheel = OverPortrait,
  GetTargetInfo = function(self)
    return { guid = UnitGUID("player"), isPlayerResource = not OverPortrait(self) }
  end,
}

-- isSingle: oUF:Spawn's frames and nameplates (isNamePlate, Plates.lua);
-- the rest are party and raid cells, made by a layout's group headers
-- (Groups.lua), which pre-create every cell out of combat. RegisterForClicks
-- and the sizes Layout sets are protected. Nameplates take no mouse (the
-- plate's hit area does) and can be styled in combat.
local function Style(self, unit, isSingle)
  local isPlate = self.isNamePlate
  if isSingle and not isPlate then
    self.settings = ns.settings[unit]
  elseif not isSingle then
    ns.PrepareCell(self)
  end
  if not isPlate then
    -- The clicks Blizzard's unit frames take (UnitFrame.lua:81). oUF sets the
    -- secure actions for them: target and togglemenu.
    self:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  end
  if isSingle and not isPlate then
    self:SetScript("OnEnter", UpdateTooltip)
    self:SetScript("OnLeave", UnitFrame_OnLeave)
    self:SetMovable(true)
  end

  -- Below the portrait (ARTWORK) and the bars, which are child frames.
  self.backdrop = self:CreateTexture(nil, "BACKGROUND", nil, -8)

  local health = CreateBar(self)
  -- Layout sets the other colour flags (healthColorBy).
  health.colorHealth = true
  health.PostUpdateColor = ns.FeignColor
  self:RegisterEvent("UNIT_FLAGS", FlagsChanged)
  self.Health = health

  -- Incoming heals and shields (Layout places them). oUF reads both through
  -- the game's heal prediction calculator, which clamps them to the missing
  -- health, and shows the overflow line with SetAlphaFromBoolean when
  -- shields are larger than that: no secret value is read here.
  health.HealingOther = CreatePart("StatusBar", health)
  health.HealingPlayer = CreatePart("StatusBar", health)
  health.DamageAbsorb = CreatePart("StatusBar", health)
  -- Each is a whole bar long from where it starts, so they reach past the
  -- bar's far edge. On a frame's first show the shields bar's fill drew out
  -- there and drained back in; the bar cuts its children at its edges.
  health:SetClipsChildren(true)
  -- Heals keep their size up to a whole bar. Cut to the missing health, the
  -- game takes your heal first and gives the others' what is left, which is
  -- nothing once yours fills the gap.
  health.incomingHealClampMode = Enum.UnitIncomingHealClampMode.MaximumHealth
  -- On the shields bar so they draw above the heals and shields (Layout
  -- places them). The shield glow has a frame of its own, which
  -- HealthUpdated hides while the overheal glow shows: oUF sets the glow's
  -- own alpha.
  health.overflowHolder = CreatePart("Frame", health.DamageAbsorb)
  health.overflowHolder:SetAllPoints(health)
  local overflow = health.overflowHolder:CreateTexture(nil, "OVERLAY")
  overflow:SetTexture(GLOW)
  overflow:SetBlendMode("ADD")
  health.OverDamageAbsorbIndicator = overflow
  -- A calculator of its own for the overheal glow: its "clamped" flag
  -- needs heals cut to the missing health, which the bars' one doesn't do.
  -- HealthUpdated shows the glow's frame from the flag, so colouring the
  -- glow can't show it.
  health.overheal = CreateUnitHealPredictionCalculator()
  health.overhealHolder = CreatePart("Frame", health.DamageAbsorb)
  health.overhealHolder:SetAllPoints(health)
  health.overhealHolder:SetAlpha(0)
  health.overhealLine = health.overhealHolder:CreateTexture(nil, "OVERLAY")
  health.overhealLine:SetTexture(GLOW_WHITE)

  local power = CreateBar(self)
  power.frequentUpdates = true
  self.Power = power

  -- Texts redraw with every health and power update, which also covers a
  -- change of unit (oUF updates every element). The events cover the rest.
  -- oUF polls the target of target and ignores its events.
  health.PostUpdate = HealthUpdated
  power.PostUpdate = PowerUpdated
  for _, event in ipairs(TEXT_EVENTS) do
    self:RegisterEvent(event, ns.UpdateTexts)
  end
  -- Above the bars, below the unlock overlay.
  self.textLayer = CreatePart("Frame", self)
  self.textLayer:SetAllPoints()
  self.textLayer:SetFrameLevel(self:GetFrameLevel() + 8)
  self.textStrings = {}
  -- Indicator groups (Indicators.lua); pet cells have none.
  if not self.isPet then
    self.SlopIndicators = { groups = {} }
  end

  if isPlate then
    ns.StylePlate(self, unit)
  elseif not isSingle then
    ns.StyleCell(self)
    return
  end

  -- oUF enables it on every frame; Layout turns it off where it's hidden,
  -- as it does the power bar.
  local portrait = self:CreateTexture(nil, "ARTWORK")
  portrait.Override = UpdatePortrait
  self.Portrait = portrait
  -- Just outside the frame's edge, under a plate's target ring (+3).
  -- Layout turns it on with showElite.
  self.SlopElite = ns.CreateRing(self, 2)
  self.SlopElite:Hide()
  if isPlate then return end

  -- Over the bars (+1), their heal and shield bars (+2) and the portrait,
  -- under the texts (+8), as on cells. Layout turns them on with showThreat
  -- and showDispel; the dispel ring (+4 to +7) covers the threat ring.
  self.SlopThreat = ns.CreateRing(self, 3)
  self.SlopDispel = ns.CreateDispel(self, 4)
  ns.CreateHitText(self)
  self.overlay = CreateOverlay(self, unit)

  -- A ping goes to the frame under the cursor that has this attribute. It is
  -- protected on a unit button; the frames are made at login.
  if unit == "player" then
    Mixin(self, PLAYER_PING)
    self:SetAttribute("ping-receiver", true)
  end
end

oUF:RegisterStyle("SlopFrames", Style)

-- oUF:Factory runs this at PLAYER_LOGIN, after saved settings have loaded.
oUF:Factory(function()
  LoadSettings()
  oUF:SetActiveStyle("SlopFrames")
  for _, unit in ipairs(UNITS) do
    frames[unit] = oUF:Spawn(unit)
  end
  -- After every spawn, so each frame's attach target exists. The layouts
  -- and nameplates apply as they spawn.
  ns.Apply()
  ns.SpawnGroups()
  ns.SpawnPlates()
  ns.InitOptions()
end)
