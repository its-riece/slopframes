-- Party and raid frames: three fixed layouts. Party shows in a party, Raid
-- in a raid with everyone in groups 1 to 4, Large raid in any other raid.
-- Each layout is a container holding a secure group header per raid group
-- and one for pets. A secure switch (SWITCH) shows the layout that fits the
-- group, so the change also happens in combat.
--
-- Cells are oUF frames in the SlopFrames style without a portrait, plus the
-- parts below (StyleCell, LayoutCell). A header makes a cell only when a
-- slot first needs one, which can be in combat, where sizing a cell and
-- RegisterForClicks are protected. So every cell is made out of combat when
-- its layout spawns: a negative startingIndex makes a header lay out that
-- many empty slots before its units (SecureGroupHeaders.lua,
-- configureChildren).
--
-- Test mode shows one layout and puts the player in its empty slots.

local _, ns = ...
local oUF = ns.oUF

-- Raid groups per column, left to right. A column stacks its groups
-- downwards. The Party layout shows only a party, which the headers report
-- as group 1, and Raid only groups 1 to 4.
local COLUMNS = {
  party = { { 1 } },
  raid = { { 1 }, { 2 }, { 3 }, { 4 } },
  largeRaid = { { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 } },
}
-- Header names, so other addons can tell party cells from raid cells by
-- name (LibGetFrame's lists match "^oUF_.-Party" and "^oUF_.-Raid").
local HEADER_NAMES = { party = "oUF_SlopFramesParty", raid = "oUF_SlopFramesRaid", largeRaid = "oUF_SlopFramesLargeRaid" }
local CONTAINER_NAMES = { party = "SlopFramesPartyLayout", raid = "SlopFramesRaidLayout", largeRaid = "SlopFramesLargeRaidLayout" }
local PER_GROUP = MEMBERS_PER_RAID_GROUP or 5
-- UnitReaction's friendly standing, as for your pets.
local FRIENDLY = 5
local MAX_PLAYERS = MAX_RAID_MEMBERS or 40

-- [key] = { key, container, columns = { { header, ... }, ... }, headers
-- (every group header), players (the box the pets attach to), pets,
-- petSettings, overlay }.
local groups = {}

local testing -- the key of the layout under test
local counting -- Fill is counting a header's own units

-- Pet cells read their layout's settings with the pet size and orientation,
-- no power bar and no texts.
local function PetSettings(key)
  local settings = ns.settings[key]
  return setmetatable({ showPower = false, texts = {} }, {
    __index = function(_, name)
      if name == "height" then
        return settings.petHeight
      elseif name == "barWidth" then
        return settings.petWidth
      elseif name == "vertical" then
        return settings.petVertical
      end
      return settings[name]
    end,
  })
end

-- Cell parts --------------------------------------------------------------------

-- A ring just outside the cell, over the backdrop's border and as wide, or
-- inside along the cell's edge. gap moves it that far further out: a
-- nameplate's target ring sits outside the backdrop's border instead of
-- over it. Four edges, so the inside stays clear.
local function CreateRing(self, level)
  local ring = ns.CreatePart("Frame", self)
  ring:SetFrameLevel(self:GetFrameLevel() + level)
  ring.edges = {}
  for i = 1, 4 do
    ring.edges[i] = ring:CreateTexture(nil, "BORDER")
  end
  return ring
end

local function LayoutRing(ring, size, color, inside, gap)
  local top, bottom, left, right = unpack(ring.edges)
  local outset = (inside and 0 or size) + (gap or 0)
  ring:ClearAllPoints()
  ring:SetPoint("TOPLEFT", -outset, outset)
  ring:SetPoint("BOTTOMRIGHT", outset, -outset)
  top:ClearAllPoints()
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT")
  top:SetHeight(size)
  bottom:ClearAllPoints()
  bottom:SetPoint("BOTTOMLEFT")
  bottom:SetPoint("BOTTOMRIGHT")
  bottom:SetHeight(size)
  left:ClearAllPoints()
  left:SetPoint("TOPLEFT", 0, -size)
  left:SetPoint("BOTTOMLEFT", 0, size)
  left:SetWidth(size)
  right:ClearAllPoints()
  right:SetPoint("TOPRIGHT", 0, -size)
  right:SetPoint("BOTTOMRIGHT", 0, size)
  right:SetWidth(size)
  if color then
    for _, edge in ipairs(ring.edges) do
      edge:SetColorTexture(unpack(color))
    end
  end
end
ns.CreateRing = CreateRing
ns.LayoutRing = LayoutRing

-- The target ring, around the cell's other rings. UnitIsUnit is secret
-- while unit comparison is restricted, so the ring takes its alpha from it with
-- SetAlphaFromBoolean. PLAYER_TARGET_CHANGED comes with no unit.
local function UpdateBorders(self)
  self.SlopBorders.target:SetAlphaFromBoolean(UnitIsUnit(self.__unit, "target"), 1, 0)
end

local function EnableBorders(self)
  if self.SlopBorders then
    self:RegisterEvent("PLAYER_TARGET_CHANGED", UpdateBorders, true)
    return true
  end
end

local function DisableBorders(self)
  self:UnregisterEvent("PLAYER_TARGET_CHANGED", UpdateBorders)
  self.SlopBorders.target:SetAlpha(0)
end

oUF:AddElement("SlopBorders", UpdateBorders, EnableBorders, DisableBorders)

-- The threat ring: over the backdrop's border on cells, inside along the
-- frame's edge on single frames with showThreat. UnitThreatSituation
-- without a mob gives the unit's highest threat state on any mob. It's
-- secret while threat state is
-- restricted; the ring shows nothing then. Solo, whoever you fight is on
-- you, so the ring only shows in a group.
local function UpdateThreat(self, _, unit)
  if unit and unit ~= self.__unit then return end
  local ring = self.SlopThreat
  local status = IsInGroup() and UnitThreatSituation(self.__unit)
  if not issecretvalue(status) and status and status > 0 then
    for _, edge in ipairs(ring.edges) do
      edge:SetColorTexture(unpack(ns.shared["threatColor" .. status]))
    end
    ring:Show()
  else
    ring:Hide()
  end
end

local function ForceThreat(ring)
  return UpdateThreat(ring.__owner)
end

local function EnableThreat(self)
  local ring = self.SlopThreat
  if ring then
    ring.__owner = self
    ring.ForceUpdate = ForceThreat
    self:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE", UpdateThreat)
    self:RegisterEvent("GROUP_ROSTER_UPDATE", UpdateThreat, true)
    return true
  end
end

local function DisableThreat(self)
  self:UnregisterEvent("UNIT_THREAT_SITUATION_UPDATE", UpdateThreat)
  self:UnregisterEvent("GROUP_ROSTER_UPDATE", UpdateThreat)
  self.SlopThreat:Hide()
end

oUF:AddElement("SlopThreat", UpdateThreat, EnableThreat, DisableThreat)

-- The dispel ring: the threat ring's place, one level above it, so it covers
-- the threat ring while the unit has a debuff of a type players dispel,
-- whether or not you can. Addon code can't read an aura's dispel type while
-- auras are secret, so an aura container picks the debuffs and the game
-- colours the ring: a slot's button holds the four edges, registered as
-- dispel type textures. PreserveAsset keeps the white texture and tints it
-- Blizzard's colour for the type, and a type in DISPEL_COLORS gets that
-- colour instead (Blizzard_CustomAuraButton.lua,
-- ApplyCustomDispelTypeTextureColor).
--
-- Which type shows when a unit has several can't be chosen in Lua either,
-- and a slot's sort methods know nothing of types. So each type has a slot
-- of its own, all on the same ring, one frame level apart: the highest one
-- holding a debuff is the one seen. Lowest first.
local DISPEL_FILTER = "HARMFUL"
local DISPEL_ORDER = { "Curse", "Poison", "Disease", "Magic" }
-- Blizzard's Disease brown (0.6, 0.4, 0) is hard to tell from a druid's
-- health bar and from the threat ring's orange.
local DISPEL_COLORS = { Disease = CreateColor(0.45, 0.15, 0) }
local DISPEL_TEXTURE = {
  style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
  customDispelColorMap = DISPEL_COLORS,
}
-- The gradient is drawn in stripes, and each stripe stacks the types in one
-- of these orders, lowest first, taken in turn across the bar. Every type
-- the unit has draws in every stripe, and a stripe's order says which is in
-- front: that one is the stripe's colour where the fade is strong, and the
-- ones behind show through as it thins. So one type fills every stripe, and
-- several share them: every type is in front in one order, and of any two
-- types each is in front of the other in two.
local STRIPE_ORDERS = {
  DISPEL_ORDER,
  { "Poison", "Curse", "Magic", "Disease" },
  { "Magic", "Disease", "Poison", "Curse" },
  { "Disease", "Magic", "Curse", "Poison" },
}
-- A stripe's width, rounded to whole pixels when laid out.
local STRIPE = 7
-- White, four pixels wide: four fades stacked top to bottom, each opaque
-- along its top edge and clear along its bottom, easing out of the one and
-- into the other (1 - smoothstep), the nth in the nth column only. Repeated
-- across, the nth fade is every fourth stripe.
local STRIPES = "Interface\\AddOns\\SlopFrames\\Media\\stripes"
-- Each fade is cut into this many slices.
local FADE_SLICES = 8
-- How often the file repeats across a slice. A slice has to cover the
-- widest bar (600) plus the tallest gradient (64), and rounding can take a
-- pixel off a stripe.
local STRIPE_REPEATS = 28

-- A button can only be set up in initializeFrame: the game locks it right
-- after (Blizzard_AuraContainerFrameProviders.lua, CreateFrame). So its
-- edges follow guide, a ring with nothing drawn that LayoutRing can resize
-- at any time. The container only marks a spot. Its Edit Mode preview is
-- off: placeholder auras would light every frame. Takes the frame levels
-- from `level` to `level` + 3.
--
-- The gradient is on the same buttons: the game tints a dispel type texture
-- with SetVertexColor (AuraUtil.SetAuraBorderColor), which would replace a
-- SetGradient, so the fade is in the texture file. A dispel type texture
-- can sit on any frame under its button (Blizzard_AuraContainerUtil.lua,
-- ValidateInboundScriptObjectInternal), so a button has a frame per stripe
-- order, at the level that order gives its type, showing that order's
-- stripes of the file as FADE_SLICES textures, top to bottom. Every order's
-- textures have the same place and the same span of the file across, so
-- with NEAREST each pixel is opaque in exactly one of them: one type's four
-- sets of stripes add up to a plain gradient. The textures follow
-- guide.fade's pieces, which LayoutDispelFade places: stretching the upper
-- slices or the lower ones moves where the gradient is at half strength.
-- The slices reach past the bar, so a frame between the button and the
-- stripes cuts them to guide.window.
--
-- The stripes slant at 45 degrees: a slice's bottom corners sit left of its
-- top ones by the slice's height (SetVertexOffset), and each slice starts
-- where the one above ended. That is a call on the button's own textures,
-- which the lock refuses while auras are secret, so guide.slices keeps
-- them, by slice, for LayoutDispelFade to move when it may.
local function CreateDispel(self, level)
  local guide = CreateRing(self, level)
  guide.fade, guide.slices = {}, {}
  for slice = 1, FADE_SLICES do
    guide.fade[slice] = guide:CreateTexture(nil, "BORDER")
    guide.slices[slice] = {}
  end
  guide.window = guide:CreateTexture(nil, "BORDER")
  guide.insetLeft, guide.insetRight, guide.insetTop = 0, 0, 0
  local container = CreateFrame("AuraContainer", nil, self, "CustomAuraContainerTemplate")
  container.guide = guide
  container:SetSize(1, 1)
  container:SetPoint("TOPLEFT")
  container:SetEditModePreviewEnabled(false)
  container:Hide()
  for i, kind in ipairs(DISPEL_ORDER) do
    container:AddAuraSlot("dispel " .. kind, DISPEL_FILTER, {
      candidateFilters = { includeDispelTypes = { [kind] = true } },
      initializeFrame = function(button)
        button:SetSize(1, 1)
        button:SetPoint("TOPLEFT", container)
        button:SetFrameLevel(guide:GetFrameLevel() + i - 1)
        button:EnableMouse(false)
        for _, edge in ipairs(guide.edges) do
          local texture = button:CreateTexture(nil, "BORDER")
          texture:SetTexture("Interface\\Buttons\\WHITE8X8")
          texture:SetAllPoints(edge)
          texture:SetRoundLayoutToNearestPixel(true)
          button:AddDispelTypeTexture(texture, DISPEL_TEXTURE)
        end
        local window = CreateFrame("Frame", nil, button)
        window:SetAllPoints(guide.window)
        window:SetClipsChildren(true)
        for column, order in ipairs(STRIPE_ORDERS) do
          local stripes = CreateFrame("Frame", nil, window)
          stripes:SetAllPoints()
          for place, name in ipairs(order) do
            if name == kind then
              stripes:SetFrameLevel(guide:GetFrameLevel() + place - 1)
            end
          end
          for slice, piece in ipairs(guide.fade) do
            local texture = stripes:CreateTexture(nil, "BORDER")
            texture:SetTexture(STRIPES, "REPEAT", "CLAMP", "NEAREST")
            texture:SetTexCoord(0, STRIPE_REPEATS,
              (column - 1 + (slice - 1) / FADE_SLICES) / #STRIPE_ORDERS,
              (column - 1 + slice / FADE_SLICES) / #STRIPE_ORDERS)
            texture:SetAllPoints(piece)
            texture:SetRoundLayoutToNearestPixel(true)
            -- LayoutDispelFade works in whole pixels, and snapping would
            -- move the slanted corners back.
            texture:SetSnapToPixelGrid(false)
            texture:SetTexelSnappingBias(0)
            button:AddDispelTypeTexture(texture, DISPEL_TEXTURE)
            table.insert(guide.slices[slice], texture)
          end
        end
      end,
    })
  end
  return container
end
ns.CreateDispel = CreateDispel

-- The dispel gradient's place: the top of the health bar, dispelGradientHeight
-- tall or the bar's height if that's less. A fade is at half strength half
-- way down; raising a slice's place in it (0 to 1) to a power gives its
-- place in the gradient, and the power is the one that puts the fade's
-- middle dispelGradientMidpoint of the way down. The game shows the
-- textures, so switched off, or on a dead unit (the health bar's PostUpdate
-- lays it out again when that changes), the pieces have no height and
-- nothing draws.
--
-- A slice's slant is its height, so the two go together as the gradient's
-- shape: how far below the bar's top each slice ends, in whole pixels, from
-- 0 for the top of the first. guide.shape is the shape the textures slant
-- for. A new shape while auras are secret has to wait: the frame keeps the
-- one it has and goes in slantWaiting. A frame with none yet shows the new
-- one with upright stripes. Dead and switched off aren't part of the shape,
-- so a unit that comes back to life in a fight gets its slant back.
--
-- With the slant, the middle of a pixel would fall exactly on the line
-- between two stripes, where NEAREST can pick either. So every corner also
-- moves left half a pixel, which puts the line between pixels.
--
-- left, right and top are how far the gradient stays inside the bar's
-- edges, kept for the calls without them. A single frame's dispel ring lies
-- over the bar's edge, and the stripes of one type are at the frame level
-- of another type's ring, so there the gradient stays inside the ring.
local slantWaiting = {}
local newShape = {}

local function LayoutDispelFade(self, left, right, top)
  local settings, health = self.settings, self.Health
  local guide = self.SlopDispel.guide
  if left then
    guide.insetLeft, guide.insetRight, guide.insetTop = left, right, top
  end
  local scale = health:GetEffectiveScale()
  local height = math.min(settings.dispelGradientHeight, health:GetHeight())
  local power = math.log(settings.dispelGradientMidpoint) / math.log(0.5)
  local shape = guide.shape
  local same = shape ~= nil
  newShape.half = PixelUtil.GetPixelToUIUnitFactor() / scale / 2
  for slice = 0, FADE_SLICES do
    newShape[slice] = PixelUtil.GetNearestPixelSize(height * (slice / FADE_SLICES) ^ power, scale)
    same = same and shape[slice] == newShape[slice]
  end
  same = same and shape.half == newShape.half
  if not same and not C_Secrets.ShouldAurasBeSecret() then
    shape = shape or {}
    guide.shape = shape
    for key, value in pairs(newShape) do
      shape[key] = value
    end
    for slice, textures in ipairs(guide.slices) do
      local upper = -shape.half
      local lower = upper - (shape[slice] - shape[slice - 1])
      for _, texture in ipairs(textures) do
        texture:SetVertexOffset(UPPER_LEFT_VERTEX, upper, 0)
        texture:SetVertexOffset(UPPER_RIGHT_VERTEX, upper, 0)
        texture:SetVertexOffset(LOWER_LEFT_VERTEX, lower, 0)
        texture:SetVertexOffset(LOWER_RIGHT_VERTEX, lower, 0)
      end
    end
    same = true
  end
  slantWaiting[self] = not same or nil

  -- Without a shape the textures have no slant, and each slice starts at
  -- the bar's left edge.
  local slant = shape and 1 or 0
  shape = shape or newShape
  local shown = settings.dispelGradient and not self.dead
  local bottom = shown and shape[FADE_SLICES] or 0
  local span = PixelUtil.GetNearestPixelSize(STRIPE, scale, 1) * #STRIPE_ORDERS * STRIPE_REPEATS
  guide.window:ClearAllPoints()
  guide.window:SetPoint("TOPLEFT", health, "TOPLEFT", guide.insetLeft, -math.min(guide.insetTop, bottom))
  guide.window:SetPoint("BOTTOMRIGHT", health, "TOPRIGHT", -guide.insetRight, -bottom)
  for slice, piece in ipairs(guide.fade) do
    local pieceTop = shown and shape[slice - 1] or 0
    local pieceLeft = -pieceTop * slant
    piece:ClearAllPoints()
    piece:SetPoint("TOPLEFT", health, "TOPLEFT", pieceLeft, -pieceTop)
    piece:SetPoint("BOTTOMRIGHT", health, "TOPLEFT", pieceLeft + span, shown and -shape[slice] or 0)
  end
end
ns.LayoutDispelFade = LayoutDispelFade

-- Fires after a restriction ends, and auras can stay secret under another.
local slantWatch = CreateFrame("Frame")
slantWatch:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
slantWatch:SetScript("OnEvent", function()
  if C_Secrets.ShouldAurasBeSecret() then return end
  for frame in pairs(slantWaiting) do
    LayoutDispelFade(frame)
  end
end)

-- The container reads the unit's auras itself, on UNIT_AURA for its token.
-- oUF updates a frame when someone else takes the token (a new target, a
-- new flag carrier on arena1), which sends no UNIT_AURA and which SetUnit
-- ignores for the token it has, so the container is told to read again
-- (TargetFrame.lua, UpdateAuras, does the same); that only marks it dirty.
-- An offline member keeps the debuffs it left with, so the container hides
-- while the unit is offline (UnitIsConnected isn't secret). A hidden
-- container does no work (it updates on RunWhenVisibleOnce,
-- Blizzard_ManagedAuraContainer.lua) and refreshes in full when shown.
local function UpdateDispel(self, _, unit)
  if unit and unit ~= self.__unit then return end
  local container = self.SlopDispel
  if container:GetUnit() == self.__unit then
    container:UpdateAllAuras()
  else
    container:SetUnit(self.__unit)
  end
  container:SetShown(UnitIsConnected(self.__unit))
end

local function ForceDispel(container)
  return UpdateDispel(container.__owner)
end

local function EnableDispel(self)
  local container = self.SlopDispel
  if container then
    container.__owner = self
    container.ForceUpdate = ForceDispel
    self:RegisterEvent("UNIT_CONNECTION", UpdateDispel)
    return true
  end
end

local function DisableDispel(self)
  self:UnregisterEvent("UNIT_CONNECTION", UpdateDispel)
  self.SlopDispel:Hide()
end

oUF:AddElement("SlopDispel", UpdateDispel, EnableDispel, DisableDispel)

-- oUF's range element, with offline members at offlineAlpha. UnitInRange is
-- secret, so its answer goes to SetAlphaFromBoolean. The player's own cell
-- (and every test cell) stays opaque: Blizzard's raid frames skip the player
-- through UnitInRange's second return, which is secret too. UnitInParty is
-- false for a member's pet, so pets are asked for by the two calls that
-- count them; none of the three is secret.
local function UpdateRange(self)
  local unit, settings = self.__unit, self.settings
  if not UnitIsConnected(unit) then
    self:SetAlpha(settings.offlineAlpha)
  elseif unit ~= "player" and (UnitInParty(unit) or UnitPlayerOrPetInParty(unit) or UnitPlayerOrPetInRaid(unit)) then
    self:SetAlphaFromBoolean(UnitInRange(unit), 1, settings.outOfRangeAlpha)
  else
    self:SetAlpha(1)
  end
end

-- Pets are read again on a timer: UNIT_IN_RANGE_UPDATE and the health events
-- don't reach a pet cell every time, and the cell would keep the opacity or
-- the bar of its last update, an empty bar on a pet that is alive.
local PET_INTERVAL = 0.5
local petCells = {}

C_Timer.NewTicker(PET_INTERVAL, function()
  for _, cell in ipairs(petCells) do
    if cell:IsVisible() and UnitExists(cell.__unit) then
      UpdateRange(cell)
      cell.Health:ForceUpdate()
    end
  end
end)

-- Feign death first (ns.FeignColor), then members you can attack (mind
-- control, a duel) take hostileColor, unless they're offline. UnitCanAttack
-- isn't secret. A pet cell showing a player is a test slot (FillEmpty); on
-- Unit color it takes the friendly reaction colour real pets get, instead of
-- the player's class colour.
local function IsHostile(unit)
  return UnitIsConnected(unit) and UnitCanAttack(unit, "player")
end

local function PostUpdateColor(element, unit)
  local frame = element.__owner
  frame.hostile = IsHostile(unit)
  if ns.FeignColor(element, unit) then
    return
  elseif frame.hostile then
    element:SetStatusBarColor(unpack(ns.shared.hostileColor))
  elseif frame.isPet and element.colorReaction and UnitIsPlayer(unit) then
    element:SetStatusBarColor(frame.colors.reaction[FRIENDLY]:GetRGB())
  end
end

-- Recolours a cell whose member became attackable or stopped being so.
local function CheckHostile(self)
  local unit = self.__unit
  if UnitExists(unit) and IsHostile(unit) ~= self.hostile then
    self.Health:ForceUpdate()
  end
end

-- oUF's health colour listens to UNIT_FACTION only on Unit color and never
-- to UNIT_FLAGS, so every cell checks on both for its own unit.
local function HostileEvent(self, _, unit)
  if unit == self.__unit then
    CheckHostile(self)
  end
end

-- Mind control on you changes whether you can attack every member, with
-- events for you and none for them.
local charmWatch = CreateFrame("Frame")
charmWatch:RegisterUnitEvent("UNIT_FLAGS", "player")
charmWatch:RegisterUnitEvent("UNIT_FACTION", "player")
charmWatch:SetScript("OnEvent", function()
  for _, frame in ipairs(oUF.objects) do
    if frame.isCell then
      CheckHostile(frame)
    end
  end
end)

local function OnEnter(self)
  ns.UpdateTooltip(self)
  self.highlight:Show()
end

local function OnLeave(self)
  UnitFrame_OnLeave(self)
  self.highlight:Hide()
end

-- A cell's settings: its layout's, or the layout's pet settings. A pet
-- inside a cell (Templates.xml) has the cell as its owner, styled just
-- before it. It draws over its owner's parts and the cells around it, and
-- keeps its own opacity while its owner fades out of range.
function ns.PrepareCell(self)
  local header = self:GetParent()
  local owner
  if not header.key then
    owner, header = header, header:GetParent()
    -- Over the owner's texts and target ring (+8), under its indicators (+10).
    self:SetFrameLevel(owner:GetFrameLevel() + 9)
    self:SetIgnoreParentAlpha(true)
  end
  local group = groups[header.key]
  self.isCell = true
  self.owner = owner
  self.isPet = header.isPet or owner ~= nil
  self.settings = self.isPet and group.petSettings or ns.settings[header.key]
end

-- The parts party and raid cells add to the style. Hooked, not set: the
-- headers' cell template runs secure enter and leave handlers.
function ns.StyleCell(self)
  -- The threat ring (+3) lies under the dispel ring (+4 to +7). The target
  -- ring reaches into the gap between cells, where the next cell's border
  -- and rings are, so it is above every cell's rings (+8). It keeps its own
  -- opacity while the cell fades out of range or offline.
  self.SlopThreat = CreateRing(self, 3)
  self.SlopDispel = CreateDispel(self, 4)
  self.SlopBorders = { target = CreateRing(self, 8) }
  self.SlopBorders.target:SetIgnoreParentAlpha(true)
  self.Range = { Override = UpdateRange }
  if self.isPet then
    petCells[#petCells + 1] = self
  end
  self.Health.PostUpdateColor = PostUpdateColor
  self:RegisterEvent("UNIT_FLAGS", HostileEvent)
  self:RegisterEvent("UNIT_FACTION", HostileEvent)
  -- Above the bars, below the texts.
  self.highlight = self.textLayer:CreateTexture(nil, "BACKGROUND")
  self.highlight:SetAllPoints(self)
  self.highlight:Hide()
  self:HookScript("OnEnter", OnEnter)
  self:HookScript("OnLeave", OnLeave)
end

-- Layout's part for cells. border is the border's width in whole pixels.
function ns.LayoutCell(self, border)
  local settings = self.settings
  if self.owner then
    local point, relativePoint, x, y = unpack(settings.ownerPetAnchor, 1, 4)
    self:ClearAllPoints()
    self:SetPoint(point, self.owner, relativePoint, x, y)
    -- oUF's header setup gives it a unit watch, which would also show it
    -- with the pet column.
    if settings.showPets and settings.petMode == "owner" then
      RegisterUnitWatch(self)
    else
      UnregisterUnitWatch(self)
      self:Hide()
    end
  end
  -- Threat and dispel cover the backdrop's border, which keeps the cell's
  -- inside clear for aura icons; the target ring goes around them.
  LayoutRing(self.SlopThreat, border)
  LayoutRing(self.SlopDispel.guide, border)
  LayoutDispelFade(self)
  LayoutRing(self.SlopBorders.target, border, settings.targetColor, false, border)
  self.highlight:SetColorTexture(unpack(settings.mouseoverColor))
  if UnitExists(self.__unit) then
    UpdateBorders(self)
    UpdateThreat(self)
    UpdateDispel(self)
    UpdateRange(self)
  end
end

-- oUF enables a frame's elements after the style has run, so a cell is laid
-- out from here. Cells are made out of combat (Precreate).
oUF:RegisterInitCallback(function(self)
  if self.isCell then
    ns.Layout(self)
  end
end)

-- Headers -----------------------------------------------------------------------

-- Runs the header's update now. The update runs restricted snippets
-- (oUF's per-cell setup), which CallRestrictedClosure refuses from insecure
-- code (RestrictedExecution.lua), so addon code can't call
-- SecureGroupHeader_Update itself. An attribute change runs it from the
-- header's OnAttributeChanged, which the game starts securely. The header
-- only updates while it's visible (ShowToUpdate).
local function Update(header)
  header:SetAttribute("slopUpdate", (header:GetAttribute("slopUpdate") or 0) + 1)
end

-- Shows the layout so its headers update, out of combat. ShowLayouts
-- hides it again afterwards, in the same frame, so nothing draws in
-- between.
local function ShowToUpdate(group)
  group.container:Show()
end

-- Makes the header's first count cells, if it hasn't yet. The layout must
-- be showing.
local function Precreate(header, count)
  if header[count] then return end
  header:SetAttribute("startingIndex", 1 - count)
  Update(header)
  header:SetAttribute("startingIndex", 1)
  Update(header)
end

local function SpawnHeader(group, name, template, isPet, attributes)
  local header = oUF:SpawnHeader(name, template, attributes)
  header.key = group.key
  header.isPet = isPet
  header:SetParent(group.container)
  header:Show()
  return header
end

-- Picking the layout --------------------------------------------------------------

-- Restricted code run on the switch (self): shows the container (frame refs
-- party, raid, largeRaid) that fits the group and hides the others. A macro
-- conditional sets state-layout to party or raid, but none tells which raid
-- groups have members, and the restricted environment has no
-- GetRaidRosterInfo. So a hidden group header lists groups 5 to 8, and its
-- first cell (frame ref spill) has a unit whenever anyone is in them
-- (SecureGroupHeaders.lua, configureChildren). Runs when state-layout
-- changes and from a unit watch on that cell. In test mode the test picks
-- the layout instead.
-- Solo, Party stays shown: its headers list nobody then (no showSolo), and
-- a visible header fills itself on GROUP_ROSTER_UPDATE, so a party joined in
-- combat shows without waiting on the switch.
local SWITCH = [[
  if self:GetAttribute("slopTesting") then return end
  local layout = self:GetAttribute("state-layout")
  local spill = self:GetFrameRef("spill")
  if layout == "raid" and spill and spill:GetAttribute("unit") then
    layout = "largeRaid"
  elseif layout == "none" then
    layout = "party"
  end
  local party, raid, largeRaid = self:GetFrameRef("party"), self:GetFrameRef("raid"), self:GetFrameRef("largeRaid")
  if party then
    if layout == "party" then party:Show() else party:Hide() end
  end
  if raid then
    if layout == "raid" then raid:Show() else raid:Hide() end
  end
  if largeRaid then
    if layout == "largeRaid" then largeRaid:Show() else largeRaid:Hide() end
  end
]]

local switch

-- Makes the switch and its header for groups 5 to 8. The header only
-- updates while visible, so it lives on the switch, shown on UIParent, and
-- its cells are plain frames.
local function CreateSwitch()
  switch = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
  switch:SetAttribute("slopSwitch", SWITCH)
  switch:SetAttribute("_onstate-layout", [[ self:RunAttribute("slopSwitch") ]])
  local spill = CreateFrame("Frame", nil, switch, "SecureGroupHeaderTemplate")
  spill:SetAttribute("showRaid", true)
  spill:SetAttribute("groupFilter", "5,6,7,8")
  spill:SetAttribute("templateType", "Frame")
  spill:SetAttribute("template", "SecureHandlerStateTemplate")
  spill:Show()
  -- A header always makes its first cell.
  Update(spill)
  local cell = spill[1]
  cell:SetFrameRef("switch", switch)
  cell:SetAttribute("_onstate-unitexists", [[ self:GetFrameRef("switch"):RunAttribute("slopSwitch") ]])
  RegisterUnitWatch(cell, true)
  switch:SetFrameRef("spill", cell)
  RegisterStateDriver(switch, "layout", "[group:raid] raid; [group] party; none")
end

-- Shows the layout that fits the group, or in test mode the layout under
-- test. Out of combat.
local function ShowLayouts()
  switch:SetAttribute("slopTesting", testing)
  if testing then
    for key, group in pairs(groups) do
      group.container:SetShown(key == testing)
    end
  else
    switch:Execute(SWITCH)
  end
end

-- Test mode -----------------------------------------------------------------------

-- The pets inside the header's cells show their owner's pet again.
local function RestorePets(header)
  for _, cell in ipairs(header) do
    if cell.ownerPet then
      cell.ownerPet:SetAttribute("unitsuffix", "pet")
    end
  end
end

-- Shows n slots on the header: its own units first counted, then the player
-- in the empty slots before them (FillEmpty).
local function Fill(header, n)
  RestorePets(header)
  counting = true
  header:SetAttribute("startingIndex", 1)
  Update(header)
  counting = false
  -- By unit, not shown state: a cell given a unit shows on the unit watch's
  -- next pass (FillEmpty).
  local own = 0
  for _, cell in ipairs(header) do
    if cell:GetAttribute("unit") then
      own = own + 1
    end
  end
  header:SetAttribute("startingIndex", 1 - math.max(n - own, 0))
  Update(header)
end

-- A test fills every group the layout shows: a party (without you when the
-- layout leaves you out), groups 1 to 4 or a full raid. The pet column gets
-- no more pets than that.
local function FillGroup(group)
  local settings = ns.settings[group.key]
  local size = MAX_PLAYERS
  if group.key == "party" then
    size = settings.showPlayer and PER_GROUP or PER_GROUP - 1
  end
  for _, header in ipairs(group.headers) do
    Fill(header, math.min(math.max(size - PER_GROUP * (header.raidGroup - 1), 0), PER_GROUP))
  end
  if settings.petMode == "column" then
    Fill(group.pets, math.min(settings.petCount, size))
  end
end

-- After every header update: the slots it placed without a unit are test
-- slots and show the player. oUF puts a unit watch on every cell
-- (RegisterUnitWatch in its header setup), which hides a cell without a unit
-- and marks it statehidden, and the header doesn't show a statehidden cell
-- (SecureGroupHeaders.lua, configureChildren). So a placed slot is one with
-- points (the header clears the rest), and it's shown here. Changing a
-- cell's unit is protected; test mode ends when combat starts. The pet
-- inside a test cell drops its "pet" suffix, so it shows the player too;
-- set before the unit, whose change makes oUF update the pet.
local function FillEmpty(header)
  if not testing or counting or header.key ~= testing or InCombatLockdown() then return end
  for _, cell in ipairs(header) do
    if cell:GetNumPoints() > 0 and not cell:GetAttribute("unit") then
      if cell.ownerPet then
        cell.ownerPet:SetAttribute("unitsuffix", nil)
      end
      cell:SetAttribute("unit", "player")
      cell:Show()
    end
  end
end
hooksecurefunc("SecureGroupHeader_Update", FillEmpty)
hooksecurefunc("SecureGroupPetHeader_Update", FillEmpty)

-- You first in your group --------------------------------------------------------

local afterCombat = CreateFrame("Frame")

-- In a raid a header lists its group by raid index (SecureGroupHeaders.lua,
-- SecureGroupHeader_Update), so you sit wherever your index falls. After
-- each update the first cell takes your unit and each cell down to yours
-- takes the unit of the one above it. Changing a cell's unit is protected, and restricted code
-- can't tell which raid unit is you (RestrictedEnvironment.lua has no
-- UnitIsUnit or roster info), so an update in combat keeps the header's
-- order until combat ends.
local function PlayerFirst(header)
  if not header.raidGroup or testing == header.key or not IsInRaid() then return end
  if InCombatLockdown() then
    afterCombat:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  local index = UnitInRaid("player")
  if issecretvalue(index) or not index then return end
  local me = "raid" .. index
  local position
  for i, cell in ipairs(header) do
    if cell:GetAttribute("unit") == me then
      position = i
      break
    end
  end
  if not position then return end
  for i = position, 2, -1 do
    header[i]:SetAttribute("unit", header[i - 1]:GetAttribute("unit"))
  end
  header[1]:SetAttribute("unit", me)
end
hooksecurefunc("SecureGroupHeader_Update", PlayerFirst)

afterCombat:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  for _, group in pairs(groups) do
    for _, header in ipairs(group.headers) do
      PlayerFirst(header)
    end
  end
end)

function ns.GetTest()
  return testing
end

-- Starts a test of the layout key, or ends the test with nil. Out of combat
-- only.
function ns.SetTest(key)
  if key == testing or InCombatLockdown() or not groups.party then return end
  local old = groups[testing]
  testing = key
  if old then
    for _, header in ipairs(old.headers) do
      RestorePets(header)
      header:SetAttribute("startingIndex", 1)
      Update(header)
    end
    old.pets:SetAttribute("startingIndex", 1)
    Update(old.pets)
  end
  ShowLayouts()
  if key then
    FillGroup(groups[key])
  end
  ns.ShowGroupOverlays()
  ns.Refresh()
end

-- Unlock mode -----------------------------------------------------------------------

-- The area the layout's shown cells cover: its offset from the container's
-- top left, and its size. A layout that grows up has its cells above the
-- container, one that grows down below it.
local function CellArea(group)
  local originLeft, originTop = group.container:GetLeft(), group.container:GetTop()
  if not originLeft then return end
  local left, right, top, bottom
  local function AddCell(cell)
    if cell:IsShown() and cell:GetRight() then
      left = math.min(left or cell:GetLeft(), cell:GetLeft())
      right = math.max(right or cell:GetRight(), cell:GetRight())
      top = math.max(top or cell:GetTop(), cell:GetTop())
      bottom = math.min(bottom or cell:GetBottom(), cell:GetBottom())
    end
  end
  local function Add(header)
    if not header:IsShown() then return end
    for _, cell in ipairs(header) do
      if cell:GetAttribute("unit") then
        AddCell(cell)
        if cell.ownerPet then
          AddCell(cell.ownerPet)
        end
      end
    end
  end
  for _, header in ipairs(group.headers) do
    Add(header)
  end
  Add(group.pets)
  if right then
    return left - originLeft, top - originTop, right - left, top - bottom
  end
end

-- In unlock mode, every layout that shows gets an overlay over its cells.
function ns.ShowGroupOverlays()
  for _, group in pairs(groups) do
    local overlay = group.overlay
    local x, y, width, height
    if ns.IsUnlocked() and group.container:IsVisible() then
      x, y, width, height = CellArea(group)
    end
    if width then
      overlay:ClearAllPoints()
      overlay:SetPoint("TOPLEFT", x, y)
      overlay:SetSize(width, height)
      overlay:Show()
    else
      overlay:Hide()
    end
  end
end

-- Columns -------------------------------------------------------------------------

-- Restricted code run on the container (self): chains the columns that have
-- members, cellSpacing (slopGap) apart, and stretches the player cells' box
-- over them, so empty raid groups take no room. The layout is pinned at a
-- corner of the container, its anchor point: slopUp (a bottom corner) makes
-- columns stand on their bottom group and grow up, slopRight (a right
-- corner) chains the columns from the right. Order stays either way: groups
-- top to bottom in a column, columns left to right, cells top to bottom in
-- a header (point "TOP"; a header sizes itself to its cells, so pinned by
-- its bottom it fills upwards). Within a column a group with members holds a
-- full group's height (slopHold) however few it has, so the next group sits
-- slopHold plus slopGap from its pinned edge; a group takes the place of an
-- empty one before it. Empty columns sit on the chain with no
-- gap, and nothing attaches to them. A header gives its first cell (child1)
-- a unit whenever it shows anyone and clears it otherwise
-- (SecureGroupHeaders.lua, configureChildren). Frame refs: column<c>_<i> is
-- column c's header i, top to bottom. The box runs from the first chained
-- column with members at the pinned corner to the last one's far side; its
-- far edge is the first such column's.
local CHAIN = [[
  local gap = self:GetAttribute("slopGap") or 0
  local hold = self:GetAttribute("slopHold") or 0
  local up, right = self:GetAttribute("slopUp"), self:GetAttribute("slopRight")
  local near = up and "BOTTOM" or "TOP"
  local far = up and "TOP" or "BOTTOM"
  local side = right and "RIGHT" or "LEFT"
  local otherSide = right and "LEFT" or "RIGHT"
  local dx = right and -gap or gap
  local count = 0
  while self:GetFrameRef("column" .. (count + 1) .. "_1") do
    count = count + 1
  end
  local previous, first, firstColumn
  for step = 1, count do
    local c = right and count - step + 1 or step
    local n = 1
    while self:GetFrameRef("column" .. c .. "_" .. (n + 1)) do
      n = n + 1
    end
    local filled, base, furthest = false, nil, nil
    local before, beforeFilled = nil, false
    for k = 1, n do
      local header = self:GetFrameRef("column" .. c .. "_" .. (up and n - k + 1 or k))
      if before then
        header:ClearAllPoints()
        if beforeFilled then
          header:SetPoint(near .. side, before, near .. side, 0, up and hold + gap or -hold - gap)
        else
          header:SetPoint(near .. side, before, near .. side, 0, 0)
        end
      else
        base = header
      end
      local cell = header:GetFrameRef("child1")
      local has = cell and cell:GetAttribute("unit") and true or false
      if has then
        filled, furthest = true, header
      end
      before, beforeFilled = header, has
    end
    firstColumn = firstColumn or base
    base:ClearAllPoints()
    if previous then
      base:SetPoint(near .. side, previous, near .. otherSide, filled and dx or 0, 0)
    else
      base:SetPoint(near .. side, self, near .. side, 0, 0)
    end
    if filled then
      previous = base
      first = first or furthest
    end
  end
  local players = self:GetFrameRef("players")
  players:ClearAllPoints()
  players:SetPoint(near .. otherSide, previous or firstColumn, near .. otherSide, 0, 0)
  players:SetPoint(far .. side, first or firstColumn, far .. side, 0, 0)
]]

-- Each column's first cell gets a watcher: a frame reading the cell's unit
-- (useparent-unit) with a unit watch that sets state-unitexists, so the
-- column chain reruns in combat when a column gains its first member or
-- loses its last. Made after oUF has styled the cell, which only styles the
-- children a cell is made with. Wrapping the cell's own scripts would
-- replace the handler oUF hooks.
local function WatchColumn(container, cell)
  local watcher = CreateFrame("Frame", nil, cell, "SecureHandlerStateTemplate")
  watcher:SetAttribute("useparent-unit", true)
  watcher:SetFrameRef("container", container)
  watcher:SetAttribute("_onstate-unitexists", [[ self:GetFrameRef("container"):RunAttribute("slopChain") ]])
  RegisterUnitWatch(watcher, true)
end

-- Applying settings ---------------------------------------------------------------

function ns.ApplyGroup(key)
  local group = groups[key]
  if not group then return end
  local settings = ns.settings[key]
  -- In whole screen pixels, as the cells are (Layout).
  local gap = PixelUtil.GetNearestPixelSize(settings.cellSpacing, group.container:GetEffectiveScale())
  ShowToUpdate(group)
  -- CHAIN places the columns and the groups within them, from the anchor's
  -- corner.
  local point = settings.anchor[1]
  group.container:SetAttribute("slopGap", gap)
  group.container:SetAttribute("slopUp", point:find("BOTTOM") ~= nil)
  group.container:SetAttribute("slopRight", point:find("RIGHT") ~= nil)
  for _, header in ipairs(group.headers) do
    header:SetAttribute("yOffset", -gap)
  end

  local pets = group.pets
  local petPoint, relativePoint, x, y = unpack(settings.petAnchor, 1, 4)
  pets:SetAttribute("yOffset", -gap)
  pets:SetAttribute("unitsPerColumn", settings.petCount)
  pets:ClearAllPoints()
  pets:SetPoint(petPoint, group.players, relativePoint, x, y)
  pets:SetShown(settings.showPets and settings.petMode == "column")
  Precreate(pets, settings.petCount)

  for _, header in ipairs(group.headers) do
    for _, cell in ipairs(header) do
      ns.Layout(cell)
      ns.Layout(cell.ownerPet)
    end
  end
  for _, cell in ipairs(pets) do
    ns.Layout(cell)
  end
  -- The headers measured their size from the cells' old size. showPlayer
  -- only counts outside a raid (SecureGroupHeaders.lua), and only the Party
  -- layout shows a party.
  local showPlayer = key == "party" and settings.showPlayer
  for _, header in ipairs(group.headers) do
    header:SetAttribute("showPlayer", showPlayer)
    Update(header)
  end
  pets:SetAttribute("showPlayer", showPlayer)
  Update(pets)
  -- A full group's height, from the cells' laid-out height.
  group.container:SetAttribute("slopHold", PER_GROUP * group.headers[1][1]:GetHeight() + (PER_GROUP - 1) * gap)
  group.container:Execute(CHAIN)

  ShowLayouts()
  ns.Place(key)
  if testing == key then
    FillGroup(group)
  end
  ns.ShowGroupOverlays()
end

-- Spawning ------------------------------------------------------------------------

-- oUF hides Blizzard's party frames once a header shows the party
-- (blizzard.lua), but not the raid frames. These get the same treatment:
-- no events, and the alwaysBlocked roleset, which keeps the UI mode system
-- from showing them. SetRolesets is protected.
local function HideBlizzardRaid()
  if InCombatLockdown() then return end
  for _, name in ipairs({ "CompactRaidFrameManager", "CompactRaidFrameContainer" }) do
    local frame = _G[name]
    if frame then
      frame:UnregisterAllEvents()
      frame:SetRolesets("alwaysBlocked")
    end
  end
end

-- oUF's cell templates (ouf.lua, SpawnHeader) plus the pet inside every
-- player cell.
local CELL_TEMPLATE = "SecureUnitButtonTemplate, SecureHandlerStateTemplate, SecureHandlerEnterLeaveTemplate, PingableUnitFrameTemplate, SlopFramesOwnerPetTemplate"

-- Header attributes (SecureGroupHeaders.lua lists them). Only the Party
-- layout shows a party. An empty header is 0.1 tall and as wide as a cell.
local function HeaderAttributes(key)
  return {
    showRaid = true,
    showParty = key == "party",
    showPlayer = key == "party",
    point = "TOP",
    maxColumns = 1,
    minHeight = 0.1,
  }
end

local events = CreateFrame("Frame")

-- Spawns the three layouts, out of combat (Precreate).
function ns.SpawnGroups()
  if InCombatLockdown() then
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  events:UnregisterEvent("PLAYER_REGEN_ENABLED")
  EventUtil.ContinueOnAddOnLoaded("Blizzard_CompactRaidFrames", HideBlizzardRaid)
  CreateSwitch()
  for _, key in ipairs(ns.GROUPS) do
    -- Secure, so the switch can show and hide it in combat.
    local container = CreateFrame("Frame", CONTAINER_NAMES[key], UIParent, "SecureHandlerStateTemplate")
    container:SetSize(1, 1)
    container:SetMovable(true)
    switch:SetFrameRef(key, container)
    local group = { key = key, container = container, columns = {}, headers = {} }
    groups[key] = group
    ns.frames[key] = container
    group.petSettings = PetSettings(key)
    for c, column in ipairs(COLUMNS[key]) do
      group.columns[c] = {}
      for i, raidGroup in ipairs(column) do
        local attributes = HeaderAttributes(key)
        attributes.groupFilter = tostring(raidGroup)
        attributes.template = CELL_TEMPLATE
        attributes.unitsPerColumn = PER_GROUP
        local header = SpawnHeader(group, HEADER_NAMES[key] .. raidGroup, nil, false, attributes)
        header.raidGroup = raidGroup
        container:SetFrameRef(("column%d_%d"):format(c, i), header)
        table.insert(group.columns[c], header)
        table.insert(group.headers, header)
      end
    end
    -- The player cells' box, which the pet column attaches to (CHAIN).
    -- Protected, so restricted code can move it.
    group.players = CreateFrame("Frame", nil, container, "SecureFrameTemplate")
    container:SetFrameRef("players", group.players)
    container:SetAttribute("slopChain", CHAIN)
    local attributes = HeaderAttributes(key)
    attributes.minWidth = 0.1
    group.pets = SpawnHeader(group, HEADER_NAMES[key] .. "Pets", "SecureGroupPetHeaderTemplate", true, attributes)
    group.overlay = ns.CreateOverlay(container, key)
    for _, header in ipairs(group.headers) do
      Precreate(header, PER_GROUP)
    end
    for _, column in ipairs(group.columns) do
      for _, header in ipairs(column) do
        WatchColumn(container, header[1])
      end
    end
    ns.ApplyGroup(key)
  end
end

events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_ENABLED" then
    ns.SpawnGroups()
    return
  end
  -- Members joined or left: refill the test, and wait a frame for the
  -- headers' own updates before measuring the overlays.
  if testing and not InCombatLockdown() then
    FillGroup(groups[testing])
  end
  if ns.IsUnlocked() then
    C_Timer.After(0, ns.ShowGroupOverlays)
  end
end)
