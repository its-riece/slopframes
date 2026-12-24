-- Nameplates: oUF's nameplate driver (oUF:SpawnNamePlates) gives each plate
-- the SlopFrames style. Six types, by the plate's unit: a player, a player's
-- minion or an NPC, and whether you can attack it. Each type is a settings key like a frame's
-- (ns.settings[type]) and falls back to Nameplates (ns.nameplates), then
-- All frames.
--
-- The game reuses plates for whichever units are near, so a plate is laid out
-- again when its unit's type or the settings change. Plate frames aren't
-- secure, so that works in combat; pixel rounding and the engine's plate size
-- wait for combat to end. Friendly plates in instances are forbidden to
-- addons: oUF's driver never sees them and Blizzard draws them.

local _, ns = ...
local oUF = ns.oUF
local LSM = LibStub("LibSharedMedia-3.0")

local driver
-- Bumped by every applied change, so each plate lays itself out again.
local version = 0
-- Every plate frame made, with its unit while it shows one.
local plates = {}
local sizePending = false

-- UnitIsPlayer, UnitIsMinion and UnitCanAttack aren't secret. UnitIsMinion
-- is a player's pet, totem or guardian (Blizzard_NamePlateUnitFrame.lua
-- IsMinion).
function ns.PlateType(unit)
  local enemy = UnitCanAttack("player", unit)
  if UnitIsPlayer(unit) then
    return enemy and "enemyPlayer" or "friendlyPlayer"
  elseif UnitIsMinion(unit) then
    return enemy and "enemyMinion" or "friendlyMinion"
  end
  return enemy and "enemyNpc" or "friendlyNpc"
end

-- On plates borderSize counts screen pixels, for the black border and the
-- rings alike, whatever the plate's scale. The engine rounds each region's
-- edges to pixels on its own, so a border that comes to a fraction of a
-- pixel rounds one way for the backdrop's edge and another for a ring's, and
-- the target's larger scale rounds 1 unit up to 2 pixels. A plate's scale
-- changes with distance and targeting (nameplateMinScale,
-- nameplateSelectedScale), so borderWatch measures every frame and this
-- redraws only when the scale changes. A scale change also fires the plate's
-- OnSizeChanged, which redraws in the same frame; borderWatch alone would
-- draw the border a frame behind while the target's plate grows. The scale is secret while the plate
-- has the Scale aspect (SimpleFrameAPIDocumentation.lua GetEffectiveScale);
-- the border stays then.
local function LayoutBorders(self)
  local scale = self:GetEffectiveScale()
  if issecretvalue(scale) then return end
  -- PixelUtil.lua: a pixel is GetPixelToUIUnitFactor() / scale units.
  local border = self.settings.borderSize * PixelUtil.GetPixelToUIUnitFactor() / scale
  if border == self.border then return end
  self.border = border
  self.backdrop:ClearAllPoints()
  self.backdrop:SetPoint("TOPLEFT", -border, border)
  self.backdrop:SetPoint("BOTTOMRIGHT", border, -border)
  -- Both over the black border, so the plate's outline is the same size
  -- targeted or not, and bars placed under it line up with every plate.
  -- UpdatePvP colours the PvP ring and Layout the elite border; the target
  -- ring draws above both, and the aggro ring above the target ring.
  ns.LayoutRing(self.targetRing, border, self.settings.targetColor)
  ns.LayoutRing(self.aggroRing, border, ns.shared.aggroBorderColor)
  ns.LayoutRing(self.pvpRing, border)
  ns.LayoutRing(self.SlopElite, border)
end

-- How far the frame sits above the bottom of the plate's box: plateY, or
-- stackBelow where that's more. The game stacks plates so their boxes don't
-- overlap and knows nothing of rows and bars other addons put on a plate, so
-- the box holds room for them: stackBelow under the frame (this lift) and
-- stackAbove over it (PlateSize).
local function Lift(settings)
  return settings.stackBelow > settings.plateY and settings.stackBelow or settings.plateY
end

-- Lays the plate out for its unit's type, unless it already is for the
-- current settings.
local function LayoutPlate(self, unit)
  local key = ns.PlateType(unit)
  if self.plateKey == key and self.plateVersion == version then return end
  self.plateKey, self.plateVersion = key, version
  local settings = ns.settings[key]
  self.settings = settings
  self:SetPoint("BOTTOM", self:GetParent(), "BOTTOM", 0, Lift(settings))
  ns.Layout(self)
  local bars = ns.ShowsBars(settings)
  self.highlight:SetColorTexture(unpack(settings.mouseoverColor))
  self.highlight:SetShown(bars)
  self.showsRing = bars
  -- Layout has just set the backdrop from the unrounded size.
  self.border = nil
  LayoutBorders(self)
end

-- Your target's plate shows its ring. It's found by frame
-- (GetNamePlateForUnit), so no unit comparison is read. Plate opacity is
-- the engine's: it sets the plate's alpha, which other addons' rows and
-- bars placed on the plate follow too.
local function UpdateTarget(self, targetPlate)
  self.targetRing:SetShown(targetPlate ~= nil and self:GetParent() == targetPlate and self.showsRing)
end

local function UpdateAllTargets()
  local targetPlate = C_NamePlate.GetNamePlateForUnit("target")
  for self, unit in pairs(plates) do
    if unit then
      UpdateTarget(self, targetPlate)
    end
  end
end

-- An enemy-faction player's plate border shows their PvP flag: the black
-- border while you're both flagged, theyFlaggedColor while only they are,
-- unflaggedColor while they aren't. UnitIsPVP is secret while unit identity
-- is restricted, so the unit's flag only reaches SetAlphaFromBoolean and
-- EvaluateColorFromBoolean, and a secret flag of your own counts as flagged
-- (the content that restricts it flags everyone). UnitIsPlayer and
-- UnitFactionGroup aren't secret.
local function OwnFlagged()
  local flagged = UnitIsPVP("player")
  return issecretvalue(flagged) or flagged
end

local function SetRingColor(ring, r, g, b, a)
  for _, edge in ipairs(ring.edges) do
    edge:SetColorTexture(r, g, b, a)
  end
end

local function UpdatePvP(self, ownFlagged)
  local unit = plates[self]
  if not unit then return end
  local ring = self.pvpRing
  local faction = UnitFactionGroup(unit)
  local enemy = self.showsRing and UnitIsPlayer(unit) and faction ~= nil and faction ~= UnitFactionGroup("player")
  ring:SetShown(enemy)
  if not enemy then return end
  local flagged = UnitIsPVP(unit)
  local shared = ns.shared
  if ownFlagged then
    SetRingColor(ring, unpack(shared.unflaggedColor))
    ring:SetAlphaFromBoolean(flagged, 0, 1)
  else
    local color = C_CurveUtil.EvaluateColorFromBoolean(flagged,
      CreateColor(unpack(shared.theyFlaggedColor)), CreateColor(unpack(shared.unflaggedColor)))
    SetRingColor(ring, color:GetRGBA())
    ring:SetAlpha(1)
  end
end

local function UpdateAllPvP()
  local ownFlagged = OwnFlagged()
  for self in pairs(plates) do
    UpdatePvP(self, ownFlagged)
  end
end

-- An enemy NPC plate with showAggro takes aggroBorderColor on its border
-- while the unit's target is you and you're in a group: solo, every mob in
-- the fight is on you. UnitIsUnit is secret while unit comparison is
-- restricted, so its answer goes to SetAlphaFromBoolean; a unit with no
-- target gives false or nothing (RequiresComparableUnitTokens returns
-- nothing on failure), and neither is secret. IsInGroup isn't secret.
-- borderWatch reads it every frame: the plate's UNIT_TARGET isn't relied on
-- to say a mob turned to someone else.
local function UpdateAggro(self)
  local unit = plates[self]
  if not unit then return end
  local ring = self.aggroRing
  local shows = self.showsRing and self.plateKey == "enemyNpc" and self.settings.showAggro and IsInGroup()
  ring:SetShown(shows)
  if not shows then return end
  local onYou = UnitIsUnit(unit .. "target", "player")
  if issecretvalue(onYou) then
    ring:SetAlphaFromBoolean(onYou, 1, 0)
  else
    ring:SetAlpha(onYou and 1 or 0)
  end
end

-- While you're in combat, a hostile NPC that isn't takes outOfCombatColor
-- on an enemy NPC plate with showOutOfCombat, on Unit color. Neutral mobs
-- (reaction 4) keep their yellow and tapped mobs their grey. `fighting`
-- follows the REGEN events; plates spawn out of combat. UnitReaction,
-- UnitAffectingCombat and UnitIsTapDenied aren't secret.
local fighting = false

local function IsOutOfCombat(self, unit)
  if not (fighting and self.plateKey == "enemyNpc" and self.settings.showOutOfCombat and self.Health.colorReaction) then
    return false
  end
  local reaction = UnitReaction(unit, "player")
  return reaction ~= nil and reaction < 4 and not UnitAffectingCombat(unit) and not UnitIsTapDenied(unit)
end

-- The health bar's PostUpdateColor on plates: feign death as on every
-- frame, then the out of combat colour.
local function PlateColor(element, unit)
  local self = element.__owner
  self.outOfCombat = not ns.FeignColor(element, unit) and IsOutOfCombat(self, unit)
  if self.outOfCombat then
    element:SetStatusBarColor(unpack(ns.shared.outOfCombatColor))
  end
end

-- oUF recolours health on neither UNIT_FLAGS, where a unit's combat state
-- changes, nor your own combat events. A mob joining or leaving a fight also
-- changes its threat list, the event Blizzard's plates recolour on for
-- their own in-combat colour (CompactUnitFrame.lua:136).
local function CheckOutOfCombat(self)
  local unit = plates[self]
  if unit and IsOutOfCombat(self, unit) ~= self.outOfCombat then
    self.Health:ForceUpdate()
  end
end

-- The tint over the plate under the mouse. UnitIsUnit is secret while unit
-- comparison is restricted, so its answer goes to SetAlphaFromBoolean.
local function UpdateMouseover(self)
  local unit = plates[self]
  if unit then
    self.highlight:SetAlphaFromBoolean(UnitIsUnit(unit, "mouseover"), 1, 0)
  end
end

-- The click area covers the plate's frame (its bars and portrait, or a
-- name-only plate's box), or nothing with clickThrough. It's anchored to the
-- frame, so it follows later layouts. Addon code can only change it in
-- combat on the tick the plate gets its unit (CanChangeHitTestPoints).
local function SetClickArea(self)
  local plate = self:GetParent()
  if not plate:CanChangeHitTestPoints() then return end
  if self.settings.clickThrough then
    plate:ClearAllHitTestPoints()
  else
    plate:SetAllHitTestPoints(self)
  end
end

-- A plate whose unit becomes attackable or stops being (a duel, mind
-- control) changes type.
local function OnUnitChanged(self, _, unit)
  if unit ~= self.__unit or not plates[self] then return end
  LayoutPlate(self, unit)
  SetClickArea(self)
  UpdateTarget(self, C_NamePlate.GetNamePlateForUnit("target"))
  UpdatePvP(self, OwnFlagged())
  CheckOutOfCombat(self)
end

-- From the style. The frame's parts sit at the bottom centre of the plate,
-- which the engine sizes to the largest type (PlateSize). LayoutPlate
-- anchors the frame there, raised by Lift. Rows and bars other addons
-- anchor to the plate's box don't follow the frame; those anchored to the
-- frame (plate.unitFrame) do. The mouseover tint sits above the bars and
-- below the texts, and only shows with the bars.
function ns.StylePlate(self, unit)
  self.settings = ns.settings[ns.PlateType(unit)]
  self.highlight = self.textLayer:CreateTexture(nil, "BACKGROUND")
  self.highlight:SetAllPoints(self)
  self.highlight:SetAlpha(0)
  self.targetRing = ns.CreateRing(self, 3)
  self.targetRing:Hide()
  self.pvpRing = ns.CreateRing(self, 2)
  self.pvpRing:Hide()
  self.aggroRing = ns.CreateRing(self, 4)
  self.aggroRing:Hide()
  self:ClearAllPoints()
  self.Health.PostUpdateColor = PlateColor
  self:GetParent():HookScript("OnSizeChanged", function()
    if plates[self] and self.showsRing then
      LayoutBorders(self)
    end
  end)
  self:RegisterEvent("UNIT_FACTION", OnUnitChanged)
  self:RegisterEvent("UNIT_FLAGS", OnUnitChanged)
  self:RegisterEvent("UNIT_THREAT_LIST_UPDATE", CheckOutOfCombat)
  plates[self] = false
end

local function UpdateAllMouseover()
  for self in pairs(plates) do
    UpdateMouseover(self)
  end
end

-- UPDATE_MOUSEOVER_UNIT fires when the mouse reaches a unit, not when it
-- leaves. While a mouseover unit exists, this checks every frame for it to
-- go. Clicking a unit re-picks the mouseover without the event, so a plate
-- added under the cursor starts the watch itself.
local mouseoverWatch = CreateFrame("Frame")
mouseoverWatch:Hide()
mouseoverWatch:SetScript("OnUpdate", function(self)
  if not UnitExists("mouseover") then
    self:Hide()
    UpdateAllMouseover()
  end
end)

local function WatchMouseover()
  mouseoverWatch:SetShown(UnitExists("mouseover"))
end

-- The game keeps plates one frame level apart, and a frame's parts climb
-- several levels above it, so parts counted from the plate's level would
-- draw into the plates above. Each plate level gets a band of PLATE_BAND
-- levels instead, and the frame sits at the band's start: all of a higher
-- plate then draws over all of a lower one. The game doesn't keep the
-- target's plate above the rest, so the target's frame takes TARGET_BAND, a
-- band above every plate's. Rows and bars other addons place by the same
-- rule stack with the plate they belong to. Frame levels stop at 10000, so
-- plate levels past MAX_BANDS share the last band under the target's. The
-- game re-levels plates as units move, and that shifts the frame with its
-- plate, so the level is set again whenever the plate's changes.
-- GetFrameLevel can return a secret (SimpleFrameAPIDocumentation.lua); the
-- level stays then.
local PLATE_BAND = 60
local MAX_BANDS = 164
local TARGET_BAND = 165

local function FollowLevel(self, targetPlate)
  local plate = self:GetParent()
  local level = plate:GetFrameLevel()
  local isTarget = plate == targetPlate
  if issecretvalue(level) or (level == self.plateLevel and isTarget == self.plateTarget) then return end
  self.plateLevel, self.plateTarget = level, isTarget
  self:SetFrameLevel((isTarget and TARGET_BAND or math.min(level, MAX_BANDS)) * PLATE_BAND)
end

local function OnAdded(self, _, unit)
  plates[self] = unit
  FollowLevel(self, C_NamePlate.GetNamePlateForUnit("target"))
  LayoutPlate(self, unit)
  -- oUF pauses a plate's elements while its unit only shows widgets or is a
  -- game object, and resumes them when that unit leaves. Resuming runs the
  -- health element's Enable, which shows the bar, and LayoutPlate skips a
  -- plate already laid out for this type.
  self.Health:SetShown(ns.ShowsBars(self.settings))
  SetClickArea(self)
  UpdateMouseover(self)
  WatchMouseover()
  UpdateTarget(self, C_NamePlate.GetNamePlateForUnit("target"))
  UpdatePvP(self, OwnFlagged())
  UpdateAggro(self)
end

local function OnRemoved(self)
  plates[self] = false
  self.plateLevel = nil
end

-- Every plate showing a unit follows its plate's level (FollowLevel) and
-- reads its unit's target (UpdateAggro); those showing their bars, and so
-- their borders, are measured too (LayoutBorders).
local borderWatch = CreateFrame("Frame")
borderWatch:SetScript("OnUpdate", function()
  local targetPlate = C_NamePlate.GetNamePlateForUnit("target")
  for self, unit in pairs(plates) do
    if unit then
      FollowLevel(self, targetPlate)
      UpdateAggro(self)
      if self.showsRing then
        LayoutBorders(self)
      end
    end
  end
end)

-- The engine's plate size, which is also what the game stacks plates by:
-- the largest type's frame, raised by its Lift, plus its stackAbove. The
-- click area can't reach past the plate (SetNamePlateHitTestInsets,
-- NamePlateManagerDocumentation.lua), so the plate must reach the frame's
-- top.
local function PlateSize()
  local width, height = 1, 1
  for _, key in ipairs(ns.PLATES) do
    local settings = ns.settings[key]
    local portrait = settings.portrait and ns.ShowsBars(settings)
    width = math.max(width, settings.barWidth + (portrait and settings.height + settings.spacing or 0))
    height = math.max(height, settings.height + math.max(Lift(settings), 0) + settings.stackAbove)
  end
  return width, height
end

-- C_NamePlate.SetNamePlateSize has restrictions; out of combat only.
local function SetPlateSize()
  if not driver then return end
  if InCombatLockdown() then
    sizePending = true
    return
  end
  sizePending = false
  driver:SetSize(PlateSize())
end

-- Friendly plates in instances are Blizzard's. Their names inherit these
-- font objects (Blizzard_NamePlateUnitFrame.lua:209-214), which take
-- instanceFont and instanceFontOutline from Nameplates. Unset keeps
-- Blizzard's own, read here before anything changes them. The size stays
-- Blizzard's: it sets the text height from its own size option.
local BLIZZARD_FONTS = { SystemFont_NamePlate, SystemFont_NamePlate_Outlined }
local blizzardFonts = {}
for i, object in ipairs(BLIZZARD_FONTS) do
  local font, _, outline = object:GetFont()
  blizzardFonts[i] = { font = font, outline = outline }
end

-- Blizzard defines both as slug fonts (GameFonts.xml, slug="true"): drawn
-- from the glyph outlines, so a name stays sharp when SetTextHeight scales
-- it up from the font object's 9pt. SetFont replaces the flags, and without
-- SLUG the name is a 9pt bitmap stretched to that height.
local function SlugFlags(outline)
  if not outline or outline == "" or outline == "NONE" then return "SLUG" end
  return outline:find("SLUG") and outline or outline .. ", SLUG"
end

local function SetBlizzardFonts()
  local font, outline = ns.nameplates.instanceFont, ns.nameplates.instanceFontOutline
  for i, object in ipairs(BLIZZARD_FONTS) do
    local _, size = object:GetFont()
    local own = blizzardFonts[i]
    object:SetFont(font and LSM:Fetch("font", font) or own.font, size, SlugFlags(outline or own.outline))
  end
end

-- Applies the nameplate settings to every plate showing a unit. Others
-- lay out when they next get one.
function ns.ApplyPlates()
  if not driver then return end
  version = version + 1
  SetPlateSize()
  SetBlizzardFonts()
  for self, unit in pairs(plates) do
    if unit then
      LayoutPlate(self, unit)
      SetClickArea(self)
    end
  end
  UpdateAllTargets()
  UpdateAllPvP()
end

local events = CreateFrame("Frame")

-- The most plates there can be at once: one per unit token, nameplate1 to
-- nameplate40.
local MAX_PLATES = 40

-- After the frames, out of combat: the driver sets the engine's plate size.
-- A login in combat spawns when combat ends. Plates already showing (after
-- a /reload) are added straight away.
function ns.SpawnPlates()
  if InCombatLockdown() then return end
  driver = oUF:SpawnNamePlates("SlopFrames")
  driver:SetAddedCallback(OnAdded)
  driver:SetRemovedCallback(OnRemoved)
  SetPlateSize()
  SetBlizzardFonts()
  -- Blizzard's nameplate driver still runs and sets its own size on option
  -- and display changes (Blizzard_NamePlates.lua, UpdateNamePlateSize).
  EventUtil.ContinueOnAddOnLoaded("Blizzard_NamePlates", function()
    hooksecurefunc(NamePlateDriverFrame, "UpdateNamePlateSize", SetPlateSize)
  end)
  local onEvent = driver:GetScript("OnEvent")
  for i = 1, MAX_PLATES do
    local unit = "nameplate" .. i
    if UnitExists(unit) then
      onEvent(driver, "NAME_PLATE_UNIT_ADDED", unit)
    end
  end
end

events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
-- Your own PvP flag changing recolours every PvP border.
events:RegisterUnitEvent("UNIT_FACTION", "player")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_TARGET_CHANGED" then
    UpdateAllTargets()
    return
  elseif event == "UNIT_FACTION" then
    UpdateAllPvP()
    return
  elseif event == "UPDATE_MOUSEOVER_UNIT" then
    UpdateAllMouseover()
    WatchMouseover()
    return
  end
  fighting = event == "PLAYER_REGEN_DISABLED"
  if not driver then
    if not fighting then
      ns.SpawnPlates()
    end
    return
  end
  for self in pairs(plates) do
    CheckOutOfCombat(self)
  end
  if fighting then return end
  if sizePending then
    SetPlateSize()
  end
  for self in pairs(plates) do
    if self.unrounded then
      self.unrounded = nil
      ns.RoundParts(self)
    end
  end
end)
