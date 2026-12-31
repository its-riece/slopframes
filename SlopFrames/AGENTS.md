# How SlopFrames works

For agents: how SlopFrames works, and the game rules behind it. Changing its code also
follows the rules in `AGENTS.md` at the root of the repo, which isn't part of a release.

SlopFrames is a unit frame addon for World of Warcraft: Forever, a Classic-based client
(game type `camelot`) with Midnight-style secret values. It draws frames for the player,
target, target of target, focus, target of focus and pet with oUF, party and raid frames in three
layouts, and nameplates. It draws no aura icons; SlopAuras places aura rows on its frames.
Its one use of auras is the dispel ring and gradient (see "Dispel ring").

## Files

Load order is the `.toc` order.

| File | What it does |
|---|---|
| `Libs/` | LibStub, CallbackHandler, LibSharedMedia-3.0 (fonts and bar textures, LGPL v2.1), AceGUI-3.0 and AceConfig-3.0 (settings panel), oUF 14.2.0 (MIT). |
| `Media/` | `glowv.tga`, Grid2's vertical glow (zlib, `Media/Grid2-LICENSE.txt`), for the shield overflow line. `stripes.tga`, white, 4 x 1024: four fades stacked top to bottom, each opaque along its top edge and clear along its bottom, easing out of the one and into the other (1 - smoothstep), the nth in the nth column only, for the dispel gradient. `FiraSansCondensed-Medium.ttf`, `FiraSansCondensed-Regular.ttf` and `FiraSans-Regular.ttf` (SIL OFL 1.1, `Media/Fira-LICENSE.txt`), and `Statusbar_Clean.blp`, WeakAuras' bar texture (GPL v2, `Media/WeakAuras-LICENSE.txt`), registered with LibSharedMedia as the fonts "Fira Sans Condensed Medium", "Fira Sans Condensed Regular" and "Fira Sans Regular" and the statusbar "Clean" when SlopFrames.lua loads, so every addon's font and texture lists have them. |
| `Templates.xml` | `SlopFramesOwnerPetTemplate`, the pet button inside every party and raid cell (per-owner pets). |
| `Indicators.lua` | Indicator groups: the icons (`KINDS`), the group defaults, the `SlopIndicators` oUF element and `ns.LayoutIndicators`. Loads before SlopFrames.lua, whose `FRAME_DEFAULTS` build groups with `ns.Indicators`. |
| `SlopFrames.lua` | Saved settings (`DEFAULTS`, `FRAME_DEFAULTS`, `LoadSettings`), the oUF style (`Style`, registered as `"SlopFrames"`), `Layout` (applies `frame.settings` to a frame's size, parts and style), `Place` (positions a frame), unlock mode, `ns.Apply` (applies settings, or queues them in combat) and the spawns. Frames are named by oUF's default, `oUF_SlopFrames<Unit>`. |
| `Groups.lua` | The party and raid layouts: containers, group headers, cell parts (`StyleCell`, `LayoutCell`), test mode (`ns.SetTest`) and applying a layout (`ns.ApplyGroup`). |
| `Plates.lua` | Nameplates: oUF's nameplate driver, plate types (`ns.PlateType`), the plate part of the style (`ns.StylePlate`), click area, engine plate size and applying plate settings (`ns.ApplyPlates`). |
| `Texts.lua` | Text codes (`CODES`), compiling a code line (`Compile`), filling texts (`ns.UpdateTexts`) and building a frame's font strings (`ns.LayoutTexts`). |
| `HitText.lua` | Hit text: the `SlopHitText` oUF element, `ns.CreateHitText` and `ns.LayoutHitText`. |
| `BgEnemies.lua` | Battleground enemies: a list of the enemy team in 10 and 15 player battlegrounds. Stands alone (see "Battleground enemies"). |
| `FlagCarriers.lua` | Flag carriers: a frame per flag carrier in a battleground. Stands alone (see "Flag carriers"). |
| `Share.lua` | Import/export strings: validation, export, import. |
| `Options.lua` | The settings panel (`/slopframes` or `/slopf`): an AceConfigDialog window with an "All frames" page, a page per frame and per layout, and a page per text under its frame. |

oUF is embedded through `Libs/oUF/oUF.xml` and sets no global: SlopFrames' files reach it as
`ns.oUF` from the addon namespace (`local _, ns = ...`). Its own files are unchanged from
the 14.2.0 release, minus the packaging files and `oUF.toc`.

## Saved settings

`SlopFramesDB = { shared = { ... }, nameplates = { ... }, frames = { [key] = { ... } } }`,
account-wide, no profiles. A key is a single frame's unit (`ns.UNITS`), a layout (`ns.GROUPS`:
`party`, `raid`, `largeRaid`) or a nameplate type (`ns.PLATES`: `friendlyPlayer`, `friendlyNpc`,
`friendlyMinion`, `enemyPlayer`, `enemyNpc`, `enemyMinion`; `ns.IS_PLATE`); `ns.KEYS` lists all three. `LoadSettings` runs inside
`oUF:Factory` (at `PLAYER_LOGIN`), before the spawns. Each saved table holds only changed keys.

Lookups go through metatables: `ns.settings[unit]` (the saved frame table, also
`frame.settings`) → `FRAME_DEFAULTS[unit]` → `ns.shared` (the saved shared table) →
`DEFAULTS`. A nameplate type's `FRAME_DEFAULTS` falls back to `ns.nameplates`
("Nameplates") instead, which falls back to `ns.shared`. `DEFAULTS` is the shared style ("All frames"); any frame can override any of
it, and setting the frame's key to nil returns to the shared value. `FRAME_DEFAULTS`
holds what only a frame or layout has (anchor, sizes, portrait, `showThreat`, `showDispel`, the dispel gradient's `dispelGradient`, `dispelGradientHeight` and `dispelGradientMidpoint`, `showElite`, indicators, the
hit text's `showHitText`, `hitTextSize` and `hitTextAnchor`; a layout's pets).
`DEFAULTS` also holds the cell look (`targetColor`, `outOfRangeAlpha`, `offlineAlpha`,
`mouseoverColor`), which only cells read, and the global keys, read from `ns.shared` only and
set on the Colors page: `tappedColor`, `offlineColor`,
`feignColor`, `hostileColor`, `threatColor1` to `3`, the power colours, `healColor`, `otherHealColor`, `shieldColor`,
`shieldOverflowColor`, `overhealColor`, `overhealLimit`, `fontColor` (the Default text colour), the code colours (`levelColor`,
`eliteColor`, `rareColor`), the plates' PvP border colours (`theyFlaggedColor`, `unflaggedColor`),
`eliteBorderColor`, `outOfCombatColor`, `aggroBorderColor` and the hit text's `hitDamageColor` and `hitHealColor`. Their readers index `ns.shared`, not
`frame.settings`; import takes them only in `shared`.

Table values (`anchor`, colours) are replaced whole. Editing one in place would write
into whichever table it was inherited from. `texture` is a LibSharedMedia statusbar
name, fetched in `Layout`. Power colours are flat keys (`powerMana` and so on, listed in
`ns.POWER`). `Layout` builds a `frame.colors` table from them, plus `tapped` and
`disconnected` from `tappedColor` and `offlineColor`, and `health` from `healthColor` when
the bar is Custom, that falls back to `oUF.colors`. oUF reads `self.colors.power[token]` for
power and the rest for health.

What a bar follows is a frame setting: `healthColorBy` "unit" turns on oUF's
`colorDisconnected`, `colorTapping`, `colorClass` and `colorReaction` (checked in that order,
before `colorHealth`), "custom" turns them off so `colorHealth` uses `healthColor`.
On Unit color a player feigning death takes `feignColor`: `ns.FeignColor` is the health bar's
`PostUpdateColor` (cells call it first from theirs), so offline still comes first. The game
reports `UnitIsFeignDeath` (not secret) for you and your group only. oUF's health colour doesn't
listen to `UNIT_FLAGS` without `colorSelection`, so every frame registers it (`FlagsChanged`)
and forces a health update when the state differs from `frame.feigning`.

A dead unit or a ghost shows empty health and power bars: a ghost has 1 health and both keep
their power, which would draw a sliver of each. `IsDead` is `UnitIsConnected`,
`UnitIsDeadOrGhost` and not `UnitIsFeignDeath` (none secret), so offline members keep oUF's
full bars and a feigning hunter in your group its health. The bars' `PostUpdate`s
(`HealthUpdated`, `PowerUpdated`), which run after oUF has filled the bar, set the value to 0
while it holds; the texts still print the game's numbers. `HealthUpdated` keeps the state in
`frame.dead` and forces a power update when it changes, since dying and coming back don't
always send a power event, and `FlagsChanged` forces a health update when the state differs
from `frame.dead`.
`powerColorBy` "power" turns on `colorPower`; "custom" turns it off and `Layout` sets
`powerColor` on the bar, which oUF then leaves alone. Cells' hostile colour still applies over
a Custom health bar.

## Frame layout

`[portrait][health over power]`, portrait on either side (`portraitSide`). `height`,
`barWidth` and `powerHeight` size it, and `spacing` separates the parts: health is
`height - powerHeight - spacing` tall (the full `height` with `showPower` off), the portrait is `height` square, and the frame is
`barWidth` wide plus `height + spacing` when the portrait shows. `frame.backdrop`, a
texture on the frame's lowest layer, fills the frame and reaches `borderSize` past its
edges in `backdropColor`, so it shows as a border and in the gaps. The border is outside
the frame's size and hit area.

Party and raid cells are the same frame without a portrait (they create no `Portrait`), so they're
`barWidth` wide. The portrait and power bar are oUF elements on every single frame. oUF enables them at spawn;
`Layout` turns each on or off from `portrait` and `showPower` (`SetElement`, which also
fills an element that's on). `UpdatePortrait` is its `Override`: a class
atlas for players whose class isn't secret when the frame's `classIcon` is on,
`SetPortraitTexture` (unmasked) for everything else. oUF's own update isn't used: with `showClass` it gives NPCs class
icons, it builds the atlas name from a possibly secret class, and it skips redraws on
eventless units when the GUID is secret.

## Pinging the player frame

The player's frame can be pinged, as Blizzard's is. A ping asks the client for the frame
under the cursor that has the `ping-receiver` attribute (`C_PingSecure.GetTargetPingReceiver`)
and calls `GetIsPingable`, `GetAllowRadialWheel` and `GetTargetInfo` on it
(`GetTargetPingReceiverInfo_Insecure` in `Blizzard_PingUI/Blizzard_PingManager.lua`), through
`securecallfunction`, so an addon's methods are fine there. `Style` sets the attribute on the
player's frame and mixes in `PLAYER_PING` (SlopFrames.lua), which answers as
`PingableType_PlayerUnitFrameMixin` does (`Blizzard_SharedXML/PingableType.lua`): the target is
`{ guid = UnitGUID("player"), isPlayerResource = <not over the portrait> }`, which `SendPing`
passes to `C_PingSecure.SendUnitPing`. Over a shown portrait the ping is on the player as a
unit and the wheel is allowed; anywhere else it is a ping of the player's health and power,
with no wheel. The GUID is only passed on, never read. The attribute is protected on the unit
button and set once, when the frame is made at login. No other frame, cell or plate has it.

## Threat ring

`SlopThreat` (Groups.lua) is an oUF element whose element is a ring from `ns.CreateRing`,
`borderSize` wide, at frame level +3, under the dispel ring. On a single frame it lies inside
along the frame's edge (`LayoutRing`'s `inside`), over the bars, their heal and shield bars and
the portrait. On a cell it covers the backdrop's border, just outside the cell, so the cell's
inside stays clear for aura icons. Its colour is
`threatColor<status>` for `UnitThreatSituation(unit)` 1 to 3 (no mob argument: the unit's highest
state on any mob), on `UNIT_THREAT_SITUATION_UPDATE`, only while `IsInGroup()` (not secret;
`GROUP_ROSTER_UPDATE` redraws it). A secret status
(`SecretWhenUnitThreatStateRestricted`) shows no ring. Cells always have it (`LayoutCell`). Single
frames create it in `Style`; `Layout` lays it out and turns it on or off from `showThreat`
(`SetElement`). Plates have none.

## Dispel ring

`SlopDispel` (Groups.lua) is an oUF element whose element is an aura container
(`CustomAuraContainerTemplate`) from `ns.CreateDispel`. It shows a ring in the threat ring's
place, at frame levels +4 to +7, so it covers the threat ring, in the dispel type's colour while the
unit has a Magic, Curse, Disease or Poison debuff, whether or not the player can dispel it.
With several types on the unit it shows Magic, then Disease, then Poison, then Curse.
Addon code can't read an aura's dispel type while auras
are secret (`C_UnitAuras.GetAuraDispelTypeColor` is `RequiresUnitAuraAccess`), so the game does
it: the container has one aura slot per type (`AddAuraSlot`, one button each) with the filter
`HARMFUL` and the candidate filter `includeDispelTypes` for that type, and each button's four edge
textures are registered with `AddDispelTypeTexture` in the `PreserveAsset` style, which shows
them tinted Blizzard's colour for the type while the slot holds an aura. Disease is the
exception: the options' `customDispelColorMap` (`DISPEL_COLORS`) makes it 0.45 / 0.15 / 0, on
ring and gradient, because Blizzard's brown (0.6 / 0.4 / 0) is hard to tell from a druid's
health bar and the threat ring's orange. A slot's sort methods
can't rank by type, so the order is drawn: every slot's edges lie on the same ring and the
buttons are one frame level apart in `DISPEL_ORDER` (Curse lowest, Magic highest), so the
highest slot holding a debuff covers the rest. A button can only be
set up in its `initializeFrame`, so the edges are anchored there to `container.guide`, a ring
from `CreateRing` that draws nothing; `LayoutRing` on the guide resizes them (`borderSize` wide)
without touching the button. The element's update gives the container the frame's unit
(`SetUnit`), or, when it already has that token, tells it to read the auras again
(`UpdateAllAuras`, which only marks it dirty): the container listens to `UNIT_AURA` for its token,
and none is sent when someone else takes the token (a new target, a new flag carrier on `arena1`),
as Blizzard's TargetFrame.lua `UpdateAuras` allows for. It shows the container only while `UnitIsConnected(unit)` (not secret), on every oUF update and
on `UNIT_CONNECTION`: an offline member keeps the debuffs it left with, and shows neither ring nor
gradient. Disabling hides the container, and a hidden container does no work. Its Edit Mode preview is off (`SetEditModePreviewEnabled(false)`), so placeholder auras
never light it. Cells always have it (`StyleCell`, `LayoutCell`). Single frames create it in
`Style`; `Layout` turns it on or off from `showDispel` (on for the player by default). Plates
have none.

The dispel gradient is on the same buttons, so it shows exactly when the ring does: the type's
colour across the top of the health bar, opaque at the top and clear `dispelGradientHeight`
(default 16; the bar's height if that's less) down, with `dispelGradient` on (the default on
every single frame and layout). One type on the unit shows as a plain gradient. Several show as
stripes `STRIPE` (7, rounded to whole pixels) wide slanting at 45 degrees, shared equally: two
types get double stripes each, three get one double and two single, four get one each.

Addon code can't read which types the unit has, so the stripes come from fixed places and frame
levels. `STRIPE_ORDERS` is four orders of the types, lowest first, in which every type is highest
once and of any two types each is above the other twice; the first is `DISPEL_ORDER`. Stripe `n`
across the bar uses order `n` mod 4. Every type the unit has draws its fade in every stripe, and
the stripe's order says which is in front: that type is the stripe's colour where the fade is
strong, and the types behind show through as it thins, so the stripes are clear at the top of
the gradient and blend toward its bottom. A dispel
type texture can be on any frame under its button (Blizzard_AuraContainerUtil.lua
`ValidateInboundScriptObjectInternal`), so each button has a frame that clips its children
(`SetClipsChildren`) and, under that, one frame per order at the level the order gives the
button's type (+4 to +7 again). Each of those frames has `FADE_SLICES` (8) dispel type textures
showing that order's column of `Media/stripes.tga`: the file is 4 pixels wide and holds four
fades stacked top to bottom, the nth in the nth column only, loaded with `"REPEAT"` across and
`"NEAREST"`, so the order's fade is every fourth stripe, and the tex coords pick the fade (v) and
repeat the file `STRIPE_REPEATS` (28) times (u). Every order's textures have the same place and
the same u, so each pixel is opaque in exactly one of them and one type's four sets add up to a
plain gradient; an overlap or a gap would show as a line, because the gradient is see-through.
The game tints a `PreserveAsset` texture with `SetVertexColor` (AuraUtil.lua
`SetAuraBorderColor`), which would replace a `SetGradient`, and registering a texture makes its
alpha, vertex colour, tex coords and shown state secret aspects (Blizzard_CustomAuraButton.lua
`AddDispelTypeTexture`), so the fade is in the file and the tex coords are set before
registering.

The slices follow `guide.fade`, undrawn textures on the guide that `ns.LayoutDispelFade` (from
`LayoutCell` and `Layout`) places from the health bar's top: slice `i` ends
`(i / FADE_SLICES) ^ power` of the height down, rounded to whole pixels, with `power` =
log(`dispelGradientMidpoint`) / log(0.5) (midpoint 0.1 to 0.9, default 0.5, which makes the
slices equal). A fade is at half strength half way down, so the gradient is at half strength the
midpoint of the way down, and the eased curve stretches smoothly on either side of it.

The stripes in the file are upright. The slant is `SetVertexOffset` on each slice texture: its
bottom corners sit left of its top ones by the slice's height, and each slice starts as far left
of the bar as it starts below the bar's top, so the slices' edges make one straight line. Every
corner also moves left half a pixel: slanted, the middle of a pixel would fall exactly on the
line between two stripes, where `"NEAREST"` can pick either. The textures have
`SetSnapToPixelGrid(false)` and `SetTexelSnappingBias(0)`, since everything is already in whole
pixels and snapping would move the corners back.

`SetVertexOffset` is a call on the button's own textures, and the lock on an aura button refuses
addon calls while auras are secret (`DenyTaintedAccessWhenAurasAreSecret`; moving the guide's
pieces is always allowed). So `guide.slices` keeps the textures by slice, and `guide.shape` is
the shape they slant for: where each slice ends, plus the half pixel. `LayoutDispelFade` works
out the shape from the settings, the bar's height and the scale. When it differs from
`guide.shape` and `C_Secrets.ShouldAurasBeSecret()` is false, it moves the corners and stores
it. When auras are secret, the frame keeps drawing the shape it has and goes in `slantWaiting`,
and `ADDON_RESTRICTION_STATE_CHANGED` lays those frames out again once auras aren't secret. A
frame with no shape yet (created while auras are secret) draws the new one with upright stripes
until then. Dead and `dispelGradient` are not part of the shape: they only take the pieces'
height away, so a unit that comes back to life in a fight needs no call on the textures.

A slice is `STRIPE_REPEATS` repeats of the file wide, four stripes each: enough for the widest
bar (600) plus the tallest gradient (64) after rounding. The clipping frame cuts it to
`guide.window`, an undrawn texture `LayoutDispelFade` places over the gradient. On a cell that
is the bar's width. On a single
frame the ring lies over the bar's edges, and one type's stripes are at the frame level of
another type's ring, so `Layout` passes insets that keep the window inside the ring: the top,
the side away from the portrait, and both sides without a portrait. The game shows the
textures itself, so with `dispelGradient` off, or while the unit is dead or a ghost
(`frame.dead`; `HealthUpdated` lays the pieces out again when it changes), the pieces and the
window have no height. The ring still shows on a dead unit. Frame levels +4 to +7 are under the
text layer (+8), so texts, the cell highlight, indicator groups and other addons' aura rows draw
over the gradient.

The game finds an addon's files when it starts: a `/reload` loads changed Lua, but a file added
to `Media/` while the game runs draws as nothing until the game is restarted.

## Elite border

`SlopElite` (SlopFrames.lua) is an oUF element whose element is a ring from `ns.CreateRing`, on
single frames and plates (`Style` creates it; cells have none). It covers the backdrop's border,
just outside the frame's edge, `borderSize` wide, in the global `eliteBorderColor`, at frame level
+2. It shows while `UnitClassification(unit)` is `elite`, `rareelite` or `worldboss` (`ELITE`),
the three Blizzard's nameplates count as elite (Blizzard_NamePlateClassificationFrame.lua).
`UnitClassification` has no secret tag. It updates when the frame's unit changes (oUF updates
every element) and on `UNIT_CLASSIFICATION_CHANGED`. `Layout` lays it out and turns it on or off
from `showElite` (`SetElement`), off on a name-only plate. `showElite` is on by default for the
target and focus frames and the `friendlyNpc` and `enemyNpc` plate types. On a plate
`LayoutBorders` sizes it in screen pixels with the other rings, and the target ring (+3) and the
aggro ring (+4) draw over it.

## Indicators (Indicators.lua)

A frame's `indicators` is a list of groups, on every frame, layout and nameplate type (not on pet
cells). Like `texts`, a frame reads `FRAME_DEFAULTS[unit].indicators` until a group changes;
`ns.OwnIndicators` then copies the list into the saved frame table, edited in place from then on
(`ns.AddIndicators`, removing by index). `ns.PrepareIndicators` (at load and import) gives each
group a metatable onto `GROUP_DEFAULTS`, so any key may be left out. A group is
`{ icons, order, arrangement, growth, size, spacing, zoom, anchor, background, backgroundColor, backgroundSize }`:
- `icons` is a set of `KINDS` keys (`{ combat = true }`). `KINDS` lists the icons in group order,
  each with a `State(unit)` that returns whether it shows (never a secret) and a value for an
  optional `Draw(icon, value, config)`: combat (players only, `UnitIsPlayer` and `UnitAffectingCombat`,
  neither secret), resting (unit `"player"` and `IsResting`), leader (as oUF's leader element; a
  secret answer counts as not leader), tank (`IsTank`: either of the game's two marks. The group role, `UnitGroupRolesAssignedEnum` is `Enum.LFGRole.Tank`, as
  oUF's group role element; `SecretWhenUnitIdentityRestricted`, and a secret role counts as not
  tank. Or the raid's Main Tank assignment, `GetPartyAssignment("MAINTANK", unit)`, which isn't in
  the API documentation, so a secret answer counts as not a Main Tank. Both draw the same
  picture), ready check, resurrection, PvP, the raid marker and quest. Ready check (`ready`, `Ready`) draws the raid
  frames' mark for `GetReadyCheckStatus(unit)` ("ready", "notready", "waiting"; nil outside a
  check; not in the API documentation, so a secret answer shows nothing; `READY` lists the
  atlases, Mainline ReadyCheck.lua). The game drops the answers when the
  check ends, so `answers` keeps the last one read per unit token for `player`, `party<n>` and
  `raid<n>` (`KeepsAnswer`), and those show until `lingerUntil`, `READY_LINGER` (10) seconds
  after the check ended, with "waiting" turned into "notready"
  (CompactUnitFrame.lua `CompactUnitFrame_FinishReadyCheck`). Other tokens (target, nameplates)
  can change unit meanwhile, so they show an answer only during the check. Resurrection (`res`,
  `Res`) shows the raid frames' `RaidFrame-Icon-Rez` (CompactUnitFrame.lua
  `centerStatusSetupData`) while `UnitHasIncomingResurrection(unit)` is true, which is only while
  a resurrection is being cast on the unit (not in the API documentation, so a secret answer
  shows nothing). Nothing reports that another unit has a resurrection to accept, so a cast that
  ends on a unit that's still a corpse (`IsCorpse`: `UnitIsDeadOrGhost` and not `UnitIsGhost`,
  neither secret) counts as waiting: `resCasts` holds the `KeepsAnswer` tokens with a cast on
  them and `resWaits` when each one's wait ends, `RES_WAIT` (60) seconds on, as long as the
  accept dialog stays up (GameDialogDefs.lua `RESURRECT`). A waiting unit shows the picture
  tinted `RES_WAITING` (its `Draw`) until the wait ends or it stops being a corpse. A cancelled
  cast ends the same way and so shows as waiting too. Other tokens show only the cast. PvP follows Blizzard's target frame
  (Camelot TargetFrame.lua `CheckFaction`): `UnitIsPVPFreeForAll` (not secret) shows
  `UI-HUD-UnitFrame-Player-PVP-FFAIcon`, else `UnitIsPVP` (`SecretWhenUnitIdentityRestricted`; a
  secret flag counts as not flagged) shows the `UnitFactionGroup` badge
  (`UI-HUD-UnitFrame-SmallCircle-Horde` / `-Alliance`, `PVP_FACTIONS`); `Draw` sets the badge, zoomed
  like a picture. `GetRaidTargetIndex` is `SecretReturns`, but an unmarked unit
  returns a plain nil, so the marker shows on `issecretvalue(index) or index ~= nil` and `Draw`
  passes the index to `SetSpriteSheetCell` (4 x 4 cells of `UI-RaidTargetingIcons`), which takes a
  secret cell. Quest shows on a non-player unit for which `C_QuestLog.UnitIsRelatedToActiveQuest`
  (not secret) is true while `HasUnfinishedObjective` finds an objective line on its tooltip
  (`C_TooltipInfo.GetUnit`) without `completed`. Tooltip lines aren't in the API documentation: a
  secret line type or `completed`, a missing tooltip, or no objective lines all count as
  unfinished, so the icon shows.
- `order` lists icon keys in priority order; `ns.OrderedIndicators` gives the ticked icons in that
  order, then the rest in `KINDS` order. It sets the row order and which icon One at a time shows.
- `arrangement` "row" puts the shown icons side by side towards `growth` (RIGHT, LEFT, UP, DOWN,
  CENTER, CENTER_VERTICAL), `spacing` apart; "one" stacks them on one spot and shows the first shown.
- `anchor` is `{ point, part, relativePoint, x, y }`, part "health", "power", "frame" or
  "portrait"; `point` is on the group's origin, a frame the size of one icon where the first icon
  sits (a centred row centres on it). A group on a hidden power bar or portrait hides
  (`PartShown`), so a frame without a portrait shows none of its portrait groups.
- `background` shows `box`, a texture in `backgroundColor` reaching `(backgroundSize - size) / 2` past the
  shown icons on every side (so `backgroundSize` across a row, the whole box for One at a time),
  while any icon shows.
- Each icon's picture is fixed, an atlas on its `KINDS` entry (`picture`, drawn by `ns.SetPicture`):
  Blizzard's player frame combat swords (`UI-HUD-UnitFrame-Player-CombatIcon`), one cell of its
  resting flipbook sheet (`UI-HUD-UnitFrame-Player-Rest-Flipbook`; `STILLS` lists sheet atlases and
  the cell each shows), the leader crown, the party frame's tank role icon (`roleicon-tiny-tank`,
  Mainline PartyMemberFrame.lua), the raid frames' resurrection icon and the target frame's quest badge
  (`UI-HUD-UnitFrame-Target-PortraitOn-Boss-Quest`, Mainline TargetFrame.xml). `zoom` crops as SlopAuras' does: the middle
  `1 - zoom / 2` shows. After `SetAtlas`, tex coords run 0 to 1 across the atlas, so zoom crops atlases
  and textures alike. The marker isn't zoomed.

Rows close up without Lua placing the icons. Each icon has a slot, an invisible StatusBar one icon
plus `spacing` long, and the next slot anchors to the far end of this slot's fill texture. The
slot's value is `C_CurveUtil.EvaluateColorValueFromBoolean(shown, 1, 0)` (`AllowedWhenTainted`, and
so is `SetValue`): full for a shown icon, empty for a hidden one, so the game moves the icons after
it. A secret `shown` would pack the same way, though no icon has one yet. Left and down rows use
reverse fill, up and down vertical bars. A centred row starts where a chain of half-length shadow
slots, given the same values and run backwards from the origin's centre, ends; the shadows start half
a spacing on, since the last icon's spacing trails. The box runs from the first slot to the end of
the last slot's fill, less the trailing spacing. `SetWidth` takes no secrets and is protected, so
sizing by slots is the route.

`LayoutIndicators` (from `Layout`, after the parts and texts) makes a group's frames on first use
and keeps them: the origin, on `textLayer` 2 levels up (over the texts), the box, and per icon a
texture, a slot and a shadow; groups past the list hide. The `SlopIndicators` element (`Update`)
reads the state of every icon some group on the frame shows (`element.used`, set by
`LayoutIndicators`) once, and sets each group's icons, slot values and box. Its events:
`UNIT_FLAGS` (combat), `UNIT_FACTION` (PvP), `PLAYER_UPDATE_RESTING`, `PARTY_LEADER_CHANGED`, `GROUP_ROSTER_UPDATE` (other members' roles and Main Tank assignments too),
`PLAYER_ROLES_ASSIGNED` (your role) and `RAID_TARGET_UPDATE`; oUF's polled frames (target of target) update it on each poll. Quest progress
fires no event for the unit, and the player's `UNIT_QUEST_LOG_CHANGED` wouldn't reach an element
registered for its own unit, so `questLog` (a plain frame) updates every frame with a quest icon on
`QUEST_LOG_UPDATE` and that event (`Redraw("quest")`). The ready check has one plain frame too,
`readyCheck`, so the kept answers change before any frame redraws: `READY_CHECK` clears them,
`READY_CHECK_FINISHED` starts the linger and a timer for its end, `GROUP_ROSTER_UPDATE` clears
them (a unit token can name another member), and each of those and `READY_CHECK_CONFIRM` ends
with `Redraw("ready")`. Resurrections have `resWatch`: `INCOMING_RESURRECT_CHANGED` (every
unit token) moves a token between `resCasts` and `resWaits`, `GROUP_ROSTER_UPDATE` clears both,
and `UNIT_HEALTH`, registered only while `resWaits` holds a token (`ResChanged`), ends the wait
of a unit that's no longer a corpse. A timer (`ExpireWaits`) drops waits that ran out. Each ends
with `Redraw("res")`, so no unit frame registers the event itself.

Defaults: single frames have one "one" group of combat (plus resting on the player) at the
portrait's centre, size 22, with a box; layouts a row of combat and leader at the health bar's top
left, size 12, and a "one" group of ready check and resurrection at the health bar's centre, size
16; nameplates none.

`SetElement` skips `ForceUpdate` when an element's Enable refused the frame's current
unit.

## Hit text (HitText.lua)

`SlopHitText` is an oUF element on single frames (`Style` calls `ns.CreateHitText`; cells and
plates have none): a holder frame (a part, on `textLayer` 3 levels up, over the indicator groups)
with one font string, which shows the damage the frame's unit takes and the heals it receives as a
number that fades in (0.2s), holds (0.7s) and fades out (0.3s), Blizzard's player frame hit
indicator (Blizzard_FrameXML CombatFeedback.lua) with its timings. The fade is an animation group
of three Alpha animations on the font string; `OnFinished` hides it, and a new hit stops and
replays it, so one number shows at a time.

`UNIT_COMBAT` carries the unit, an event kind (`WOUND`, `HEAL`, `MISS`, `DODGE`...), a flag text
(`CRITICAL`, `CRUSHING`, `GLANCING`, `ABSORB`...), the amount and a school mask
(UnitDocumentation.lua `UnitCombat`). Only `WOUND` (in the global `hitDamageColor`) and `HEAL`
(`hitHealColor`) show; the rest show nothing. The amount is tagged `SecretValue`, so it is never
compared or formatted in Lua: it goes through `C_StringUtil.TruncateWhenZero`, which takes a secret
and returns the integer as a string, or "" for 0, into `SetText` (both `AllowedWhenTainted`). A hit
that did nothing (a full absorb, a miss) comes as `WOUND` with amount 0 and so shows nothing;
Blizzard's handler prints ABSORB or MISS there, which needs a comparison its untainted code may
make. No thousands separators: `BreakUpLargeNumbers` would print "0". The font size is
`hitTextSize` times `SCALES[flagText]` (1.5 for crits and crushing blows, 0.75 for glancing,
Blizzard's multipliers), set with `SetFont` on each hit. The flag text isn't secret.

`ns.LayoutHitText` (from `Layout`, after the indicators) anchors the font string by
`hitTextAnchor`, `{ point, part, relativePoint, x, y }` with part "health", "power", "frame" or
"portrait" as an indicator group's, gives it the frame's `font`, `fontOutline` and `fontShadow` at
`hitTextSize`, and turns the element on or off from `showHitText` (`SetElement`), off while the
power bar or portrait it's on is hidden. The element's `Update` (a unit change, `ForceUpdate`)
hides the number, so a new unit never shows the old one's. Default: on for the player only, size
20, centred on the health bar.

## Party and raid layouts (Groups.lua)

Three fixed layouts: `party` in a party, `raid` in a raid with everyone in groups 1 to 4 (its only
columns), `largeRaid` in any other raid. Each is a container
(`SlopFrames<Name>Layout`, a `SecureHandlerStateTemplate` frame, 1x1) holding a secure group header
per raid group and one pet header (`SecureGroupPetHeaderTemplate`). A switch (`CreateSwitch`, a
`SecureHandlerStateTemplate` frame on UIParent) shows the container that fits and hides the others,
so the change happens in combat too. Its state driver sets `state-layout` from `[group:raid]` and
`[group]`; no macro conditional tells which raid groups have members, and the restricted environment
has no `GetRaidRosterInfo`. So an unnamed `SecureGroupHeaderTemplate` header on the switch lists
groups 5 to 8 with plain `SecureHandlerStateTemplate` frames as cells, and its first cell (frame ref
`spill`; a header always makes one) has a unit whenever anyone is in them. `SWITCH`, restricted code
stored as `slopSwitch`, picks Large raid over Raid while `spill` has a unit, and shows Party when
you're solo too: its headers list nobody then (no `showSolo`), and a header that's already visible
fills itself on `GROUP_ROSTER_UPDATE` (SecureGroupHeaders.lua `SecureGroupHeader_OnEvent`), so a
party joined in combat shows at once instead of after combat. It runs on
`_onstate-layout` and from a unit watch on `spill` (`state-unitexists`). The switch is shown so the
header updates; unit watches run on hidden frames too (SecureStateDriver.lua). The containers are
frame refs `party`, `raid` and `largeRaid` on it. Only the Party layout's headers set `showParty`; oUF hides Blizzard's
party frames for a header with `showParty`. `ApplyGroup` sets every header's `showPlayer`, the pet
header's included, from the Party layout's `showPlayer` (false on the raid layouts): it leaves out your
cell and your pet in a party, and the header ignores it in a raid (SecureGroupHeaders.lua
`GetGroupHeaderType`). `HideBlizzardRaid` unregisters
`CompactRaidFrameManager` and `CompactRaidFrameContainer` and gives them the `alwaysBlocked`
roleset, as oUF does for party frames.

`COLUMNS` lists each layout's raid groups per column: Party and Raid one group per column, Large raid
groups 1/5, 2/6, 3/7, 4/8. In a column a group with members holds a full group's height however few it has, so the next group starts a full group plus `cellSpacing` from its pinned edge and a short group 1 doesn't pull group 5 up; a group takes the place of an empty one before it (`CHAIN`), so an empty group 2 doesn't push group 6 down. Headers are named
`oUF_SlopFrames<Party|Raid|LargeRaid><group>` and `...Pets`, so their cells match LibGetFrame's
`^oUF_.-Party` and `^oUF_.-Raid` lists.

A layout is pinned at a corner, its anchor point (`TOPLEFT`, `TOPRIGHT`, `BOTTOMLEFT` or
`BOTTOMRIGHT`), and grows away from it: a bottom corner grows up, a right corner grows left. Order
never changes: groups top to bottom in a column, columns left to right, cells top to bottom in a
header (`point` "TOP"; a header sizes itself to its cells, so pinned by its bottom edge it fills upwards
with (you), party1 to party4 from the top). In a raid a header lists its group by raid index;
`PlayerFirst`, hooked on `SecureGroupHeader_Update`, then moves the cell showing you (`"raid" ..
UnitInRaid("player")`) to the first slot and shifts the cells above it down one, out of combat and
outside a test of that layout. Restricted code can't tell which raid unit is you, so an update in
combat keeps the raid-index order and `afterCombat` reorders every group header on
`PLAYER_REGEN_ENABLED`. Columns with members chain from the corner, `cellSpacing`
apart, and empty columns take no room. `CHAIN`, restricted code stored on the container as
`slopChain`, places them from the container's `slopGap`, `slopHold` (a full group's height: five
cells and the spacing between them), `slopUp` and `slopRight` attributes (set by
`ApplyGroup` from the anchor point and the cells' laid-out height): a column has members when one of its headers' first cell (frame
ref `child1`) has a unit, since a header sets the unit of every cell it shows and clears the rest
(SecureGroupHeaders.lua `configureChildren`). Each column stands on its group at the pinned edge, and
each further group sits `slopHold` plus `slopGap` from the pinned edge of the one before it when that
one has members, or in its place when it's empty. A short group's cells stay at its pinned edge, so
the room it holds is on the far side: below its cells growing down, above them growing up. The first column from the pinned side sits at the container's corner and each later
one beside the previous column with members; empty columns sit on the chain with no gap and nothing
attaches to them. The container holds frame refs `column<c>_<i>` (column c's header i, top to bottom)
and `players`. `CHAIN` runs at the end of `ApplyGroup` (`container:Execute`) and, in combat too, from
a watcher on each header's first cell (`WatchColumn`): a `SecureHandlerStateTemplate` frame with
`useparent-unit` and `RegisterUnitWatch(watcher, true)`, whose `_onstate-unitexists` runs `slopChain`
when the cell gains or loses a unit. Watchers are made after oUF styles the cell; oUF styles only the
children a cell is made with. `CHAIN` doesn't wrap the cells' own scripts, which would replace the
handler oUF hooks. The unlock overlay covers the shown cells wherever they sit around the container
(`CellArea` returns its offset from the container's top left).

The pet header is one column of `petCount` slots, attached by `petAnchor` (`{ point, relativePoint,
x, y }`) to `group.players`, a protected frame (`SecureFrameTemplate`) that `CHAIN` stretches over the
columns with members: from the pinned corner of the first one from the pinned side to the far side of
the last, its far edge (bottom, or top when growing up) that of the furthest group with members in the
first. In a raid whose first column is shorter than another, that's where the box ends.

That pet column is `petMode` "column". With "owner" the pet header hides and each pet sits by its
owner instead. The group headers' cell template (`CELL_TEMPLATE`: oUF's list plus
`SlopFramesOwnerPetTemplate`) gives every player cell a child button, `cell.ownerPet`, with
`unitsuffix` "pet" and `useparent-unit`: `SecureButton_GetUnit` makes its unit the cell's plus
"pet" (`party2pet` → `partypet2`, `playerpet`, which the restricted environment also builds,
RestrictedEnvironment.lua `UnitHasVehicleUI`), so it follows its owner's unit in combat. oUF's
sub-object handling (`isChild`, `iterateChildren` in ouf.lua) updates it when the owner's unit changes,
and the unit watch oUF's header setup puts on it hides it while there's no pet. `LayoutCell` attaches it
by `ownerPetAnchor` (`{ point, relativePoint, x, y }`, a point on the owner's cell) and, in the column
placement or with `showPets` off, removes the unit watch and hides it. Nothing makes room for it: the
header steps cells by their own height, so a pet can cover the cells around it. It sits 9 frame levels
above its owner, over the owner's text layer and its neighbours', and ignores its owner's alpha, so it
doesn't fade with an out-of-range owner.

Sizing a cell and `RegisterForClicks` are protected, and a header makes a cell when a slot first needs
one, which can be in combat. So `Precreate` makes every cell out of combat at spawn (and when
`petCount` grows): a negative `startingIndex` makes the header lay out that many empty slots, then
`startingIndex` 1 restores it (SecureGroupHeaders.lua `configureChildren`). Addon code can't call
`SecureGroupHeader_Update` itself: the update runs restricted snippets, and `CallRestrictedClosure`
refuses insecure callers (RestrictedExecution.lua). `Update` changes an attribute instead, so the
header's `OnAttributeChanged`, which the game starts securely, runs it. A header only updates while
visible, so `ApplyGroup` shows the container first (`ShowToUpdate`) and `ShowLayouts` runs `SWITCH`
at the end. A layout logged into
in combat spawns on `PLAYER_REGEN_ENABLED`.

oUF's style runs before oUF has set up a frame's elements, so `EnableElement` can't run in it: `Style`
calls `PrepareCell` and `StyleCell`, and an `oUF:RegisterInitCallback` runs `Layout` on cells.
`frame.settings` is the layout's settings; pet cells get `group.petSettings`, a proxy with
`petHeight`/`petWidth` as height and width, `petVertical` as `vertical`, no power bar and no texts. `PrepareCell` tells a cell's
`ownerPet` by its parent, which is a cell rather than a header (`frame.owner`), and treats it as a pet
cell. An empty cell's `__unit` is
the header's guess (`"party"`, `"raid"`), which isn't a unit, so `SetElement` and `Layout` skip
forced updates without one. Cell parts:
- `SlopBorders`, an oUF element of its own: the target ring (four edge textures), `borderSize` wide,
  around the backdrop's border (`LayoutRing`'s `gap`). With `cellSpacing` twice `borderSize` that
  is where the next cell's border, threat ring and dispel ring are, so it sits at frame level +8,
  above every cell's rings, and covers them. It takes its alpha from
  `UnitIsUnit(unit, "target")` (`SetAlphaFromBoolean`) and ignores the cell's alpha
  (`SetIgnoreParentAlpha`), so it stays opaque on a cell faded by `Range`.
- `SlopThreat`, the threat ring (see "Threat ring"), over the backdrop's border. Both rings can
  show at once.
- `SlopDispel`, the dispel ring (see "Dispel ring"), which covers the threat ring.
- `Range` with an `Override`: `offlineAlpha` offline, `SetAlphaFromBoolean(UnitInRange(unit), 1,
  outOfRangeAlpha)` for group members and their pets (`UnitInParty`, which is false for pets,
  `UnitPlayerOrPetInParty` or `UnitPlayerOrPetInRaid`) other than unit `"player"`, else 1.
  oUF runs it on `UNIT_IN_RANGE_UPDATE`. Pet cells (`petCells`, both placements) are also asked
  every `PET_INTERVAL` (0.5) seconds by a ticker while they're visible with a unit: pets
  were seen at full opacity out of range, so the event isn't relied on for them. The same
  ticker forces the pet cell's health update, since a living pet was seen with an empty bar:
  the health events aren't relied on for pets either.
- `Health.PostUpdateColor`: feign death first (`ns.FeignColor`), then `hostileColor` while
  `UnitCanAttack(unit, "player")` and connected (`IsHostile`, kept in `frame.hostile`). oUF
  recolours on the unit's `UNIT_FACTION` only on Unit color and never on `UNIT_FLAGS`, so each
  cell registers both (`HostileEvent`) and forces a health update when `IsHostile` differs from
  `frame.hostile`. Mind control on you flips it for every member with events for you alone, so
  `charmWatch` (a plain frame) runs the same check on every cell on the player's `UNIT_FLAGS`
  and `UNIT_FACTION`. A pet
  cell showing a player (a test slot) on Unit color takes the friendly reaction colour
  (`colors.reaction[5]`), which real pets get from oUF's reaction step.
- `highlight`, `mouseoverColor` over the cell, from `OnEnter`/`OnLeave` hooks (hooked: the cell
  template's secure enter/leave handlers stay).
- Indicator groups (not on pets), as on every frame (see "Indicators").

`ns.ApplyGroup(key)` positions the headers, sets spacing and pet attributes, lays out every cell,
re-runs the headers (they measure their size from the cells), sets the visibility driver and places
the container.

Test mode (`ns.SetTest(key)`, `nil` ends it; out of combat, `PLAYER_REGEN_DISABLED` ends it): the
layout under test shows and the others hide (`ShowLayouts` sets the switch's `slopTesting`, which
stops `SWITCH`). `Fill` counts each header's own units with
`startingIndex` 1, then sets a `startingIndex` that adds empty slots before them up to the test size
(Party 5, or 4 with `showPlayer` off; Raid groups 1 to 4, Large raid 40; pets `petCount`, at
most the layout's test size). `FillEmpty`, hooked
on both header update globals, gives every placed slot without a unit the unit `"player"` and shows
it. oUF's header setup puts a unit watch on every cell, which hides a cell without a unit and sets
`statehidden`, and the header won't show a `statehidden` cell; so a placed slot is told by its points
(the header clears the others'), and `Fill` counts a header's units by the `unit` attribute, not by
shown state. Roster changes refill. With per-owner pets the pet header isn't filled: `FillEmpty`
clears a test cell's `ownerPet` `unitsuffix` before giving the cell "player", so the pet shows the
player too, and `RestorePets` sets it back to "pet" before every fill and when the test ends.

## Heals and shields

oUF's health sub-widgets, each anchored to the end of the one before: `HealingOther` (other
players' incoming heals, `otherHealColor`) on the health fill, `HealingPlayer` (yours,
`healColor`), then `DamageAbsorb` (shields). `OverDamageAbsorbIndicator` is a
4px glow filling the health bar's last 4px (`Media/glowv.tga`, additive blend), on the
shields bar so it draws above them. oUF reads the values through the game's heal prediction calculator
(`CreateUnitHealPredictionCalculator`) and shows the glow with `SetAlphaFromBoolean` on the
calculator's "clamped" flag: nothing here reads a secret. The default shield clamp keeps
shields inside the missing health. Heals use `incomingHealClampMode` `MaximumHealth`, which
leaves them their size up to a whole bar: cut to the missing health, the game counts your
heal first and gives the others' what is left, so their bar would vanish once yours fills
the gap. Others' heals come first for the same reason, since the bar's edge cuts off
whatever is last. Each sub-bar is a whole bar long
from where it starts, so it reaches past the health bar's far edge; the health bar clips its
children (`SetClipsChildren`), which is what keeps heals inside it, and on a frame's first
show the shields bar's fill drew out there and drained back in, which looked like the frame
sliding in from the right. `Layout` anchors the sub-bars because a fill texture
exists only after `SetStatusBarTexture`.

The overheal glow (`health.overhealLine`) fills the same 4px in `overhealColor`, drawn as a
normal overlay so it keeps its colour on a light fill. Its art is `Media/glowv-white.tga`,
the shield glow's shape and fade in white: the shield glow's art is blue with a white core,
which a vertex colour can't turn into another colour. Each glow sits on a frame of its own
(`health.overhealHolder`, `health.overflowHolder`) and `HealthUpdated` shows one or the
other, since a unit with a shield and heals past its missing health always has the shield
glow lit and oUF owns that texture's alpha. Each frame has a second calculator for it (`health.overheal`), on
the default `MissingHealth` clamp with `SetIncomingHealOverflowPercent(1 + overhealLimit)`
(set in `Layout`), so its "clamped" flag is true once incoming heals from everyone pass the
missing health by `overhealLimit` of maximum health. `HealthUpdated` fills it with
`UnitGetDetailedHealPrediction` and passes the flag to `SetAlphaFromBoolean` on both frames.

A frame whose settings give `vertical` (only pet cells, from `petVertical`) gets a `VERTICAL`
health bar, filling from the bottom. `Layout` stacks the sub-bars upwards from the fill, puts the
two glows along the bar's top 4px, turned a quarter (`TURNED` tex coords). The bar texture isn't
rotated. oUF sizes the sub-bars along the bar's
orientation (`UpdatePredictionSize` in health.lua). The power bar has no vertical layout.

## Nameplates (Plates.lua)

`oUF:SpawnNamePlates` makes a driver that gives each plate a Button in the SlopFrames style
(`isNamePlate`, styled with `isSingle` true) on its first `NAME_PLATE_UNIT_ADDED`. Plates are
reused for whichever units are near. Friendly plates in instances are forbidden to addons:
`GetNamePlateForUnit` returns nil, oUF skips them and Blizzard draws them.

oUF pauses a plate's elements for a unit that only shows widgets or is a game object
(`PauseAllElements`, ouf.lua's `NAME_PLATE_UNIT_ADDED`) and resumes them on removal; resuming runs
the health element's `Enable`, which shows the bar. `LayoutPlate` skips a plate already laid out
for its type, so `OnAdded` sets the health bar's shown state from `ShowsBars` on every unit.

A plate's type comes from its unit (`ns.PlateType`: `UnitIsPlayer`, `UnitIsMinion`, `UnitCanAttack`,
none secret). A player is a player type; otherwise a player's pet, totem or guardian
(`UnitIsMinion`, as Blizzard_NamePlateUnitFrame.lua's `IsMinion`) is `friendlyMinion` or `enemyMinion`;
the rest are NPC types. `UnitCreatureType` would tell totems apart but is
`SecretWhenUnitIdentityRestricted`. `Style` calls `ns.StylePlate` instead of setting up clicks, tooltip, icons and the unlock
overlay: it adds `highlight` (the mouseover tint, on the text layer under the texts), clears oUF's
`SetAllPoints` (`LayoutPlate` anchors the frame's `BOTTOM` to the plate's bottom centre, raised by
`Lift`), and
`UNIT_FACTION`/`UNIT_FLAGS` re-check the type (a duel or mind control changes it). The added
callback (`OnAdded`) lays the plate out for its type (`LayoutPlate`, skipped while `plateKey` and
`plateVersion` match) and sets the click area: `SetAllHitTestPoints(frame)`, or
`ClearAllHitTestPoints` with `clickThrough`. Addon code can change hit-test points in combat only
on the tick the plate gets its unit (`CanChangeHitTestPoints`); the points are anchored to the
frame, so they follow later layouts.

Frame level: the game keeps plates one frame level apart, and a frame's parts climb several
levels above it (the text layer +8, the rings +2 and +3), so parts counted from the plate's
level would draw into the plates above. `FollowLevel` puts the frame at plate level ×
`PLATE_BAND` (60), giving each plate a band of 60 levels: all of a higher plate draws over
all of a lower one. The game doesn't keep the target's plate above the rest, so the target's
frame takes `TARGET_BAND` (165), above every plate's band. Plate levels past `MAX_BANDS`
(164) share the last band under it, since frame levels stop at 10000. The game re-levels
plates as units move, which shifts the frame with its plate, so `borderWatch` checks every
plate showing a unit each frame and sets the level again when the plate's level or the
target changed; `OnAdded` sets it at once. A secret level leaves it as it was. The frame's
strata is `MEDIUM`: frames under `WorldFrame` draw under the whole UI whatever their strata,
and `SetFrameStrata("WORLD")` is ignored. Other addons' rows and bars that use the same band (SlopCB's bars at +12,
SlopAuras' rows from +18) stack with the plate they belong to.

Mouseover: `highlight` covers the frame in `mouseoverColor` and shows only with the bars. Its alpha
is `SetAlphaFromBoolean(UnitIsUnit(unit, "mouseover"))` (secret while unit comparison is
restricted), set on add and on `UPDATE_MOUSEOVER_UNIT`. That event marks the mouse reaching a
unit; while `UnitExists("mouseover")` (not secret), `mouseoverWatch` checks every frame for it to
go and then clears every plate's tint. `mouseoverColor` is the same `DEFAULTS` key cells use, so
plates fall back to All frames' cell value unless Nameplates or a type sets one.

Borders: on plates `borderSize` counts screen pixels, for the black border (the backdrop) and the rings
alike, whatever the plate's scale (`LayoutBorders`: `borderSize * PixelUtil.GetPixelToUIUnitFactor() /
scale` units). In units, the engine's per-region rounding would make a fractional pixel count round one
way for the backdrop's edge and another for a ring edge's, and the target's larger scale would round 1
unit up to 2 pixels. A plate's scale changes with distance and targeting, and no event says so:
`borderWatch`, an `OnUpdate` on a plain frame, measures every plate showing its bars each frame and
redraws when the scale changed. A hook on each plate's `OnSizeChanged` (`StylePlate`) redraws in
the frame the scale changes, so the border doesn't trail the target's plate as it grows. A secret
scale (the Scale aspect) leaves the border as it was.

Target: each plate has `targetRing` (Groups.lua's `ns.CreateRing`, the border's width, in
`targetColor`, the cells' key), shown only with the bars. It covers the backdrop's border, as a
cell's does, at frame level +3, above `pvpRing`: the plate's outline is the same size targeted or
not, so other addons' bars placed under the plate line up with every plate. `UpdateTarget` compares the plate
frame with `GetNamePlateForUnit("target")`, so no unit comparison is read, and the target's
plate shows its ring. It runs on `PLAYER_TARGET_CHANGED`, on add, on a type change and on
apply. SlopFrames never sets a plate frame's alpha: plate opacity is the engine's, on the plate
itself, which other addons' rows and bars placed on the plate follow too.

PvP: each plate has `pvpRing`, a second ring over the backdrop's border (no `gap`), shown with
the bars on a player of the other faction (`UnitIsPlayer`, `UnitFactionGroup`, neither secret).
`UpdatePvP` reads your own flag in Lua (`OwnFlagged`; a secret `UnitIsPVP("player")` counts as
flagged) and passes the unit's only to secret-safe calls. While you're flagged the ring is
`unflaggedColor` with alpha `SetAlphaFromBoolean(UnitIsPVP(unit), 0, 1)`, so a flagged unit keeps
the black border. While you aren't, its colour is `C_CurveUtil.EvaluateColorFromBoolean(UnitIsPVP(unit),
theyFlaggedColor, unflaggedColor)`, given to `SetColorTexture` (both take secrets). It runs on
add, on a type change (the plate's `UNIT_FACTION`), on apply and, for every plate, on the
player's own `UNIT_FACTION`.

Aggro: each plate has `aggroRing`, a ring over the backdrop's border at frame level +4, above the
target ring, in the global `aggroBorderColor`. `UpdateAggro` shows it on an `enemyNpc` plate with
`showAggro` (on by default) and its bars, only while `IsInGroup()` (not secret; solo, every mob
in the fight is on you), with alpha from `UnitIsUnit(unit .. "target", "player")`:
a secret answer (`SecretWhenUnitComparisonRestricted`) goes to `SetAlphaFromBoolean`, a plain one
sets the alpha, and a unit with no target gives false or nothing. So the border is the aggro
colour while the NPC's target is you, on your target's plate too. It runs on add, on a type
change, on apply, on the plate's `UNIT_TARGET` and on `GROUP_ROSTER_UPDATE`. Threat isn't read: `UnitThreatSituation` with a
mob is `SecretWhenUnitThreatStateRestricted`, and no call takes a secret status and picks a colour.

Out of combat: a plate's health `PostUpdateColor` is `PlateColor`, which runs `ns.FeignColor` and
then, when `IsOutOfCombat` holds, sets the global `outOfCombatColor`. `IsOutOfCombat` is true on
an `enemyNpc` plate with `showOutOfCombat` (on by default) and a health bar on Unit color while
you're in combat (`fighting`, set by `PLAYER_REGEN_DISABLED` and `PLAYER_REGEN_ENABLED`) and the
unit has `UnitReaction(unit, "player")` below 4, isn't `UnitAffectingCombat` and isn't
`UnitIsTapDenied` (none secret). So neutral mobs keep their reaction colour and tapped mobs
theirs. oUF recolours health on every `UNIT_HEALTH` but on neither a unit's `UNIT_FLAGS` nor
your combat events, so `CheckOutOfCombat` forces a health update when the answer differs from
`frame.outOfCombat`: for one plate from `OnUnitChanged` and on its `UNIT_THREAT_LIST_UPDATE`
(a mob joining or leaving a fight changes its threat list; Blizzard's plates recolour on it,
CompactUnitFrame.lua), for every plate on the two REGEN events.

Blizzard's fonts: friendly plates in instances are Blizzard's, and their names inherit
`SystemFont_NamePlate` / `SystemFont_NamePlate_Outlined` (Blizzard_NamePlateUnitFrame.lua).
`SetBlizzardFonts` (at spawn and on apply) gives both Nameplates' `instanceFont` and
`instanceFontOutline`, which nothing else reads. Unset keeps Blizzard's own font and outline, read
from the font objects when Plates.lua loads. The size is never changed: Blizzard sets the text
height from `nameplateSize`. Every `SetFont` there carries the `SLUG` flag (`SlugFlags`): Blizzard
defines both objects with `slug="true"` (GameFonts.xml), and `SetTextHeight` scales the names up
from the object's 9pt, which pixelates a font set without the flag.

A type's keys are a frame's size and parts plus `showHealth` and `clickThrough`, no anchor and no
icons. The NPC types also have `showElite` (see "Elite border"), and `enemyNpc` `showOutOfCombat` and `showAggro`. `plateY` (a `DEFAULTS` key, so Nameplates and each type can set it) moves the frame
up from the plate's bottom; the game places the plate itself, and no CVar sets its distance from
the unit. The click area follows the frame. The game stacks plates so their boxes (the engine
plate size, `PlateSize`) don't overlap, as it does for Blizzard's plates, whose box holds the aura
row and cast bar (`GetNamePlateHeight`, Blizzard_NamePlates.lua). It knows nothing of rows and bars
other addons put on a plate, so `stackAbove` and `stackBelow` (`DEFAULTS` keys like `plateY`, 0 to
100, default 0) are room for them inside the box: `stackAbove` is added over the frame's top, and
the frame sits `Lift` above the box's bottom, which is `plateY` or `stackBelow` where that's more.
`SetStackingBoundsFrame` isn't used: the game ignores a box smaller than the plate and stops
stacking plates given one that reaches past it. Other addons' rows and bars anchored to the plate's
box don't follow the frame; those anchored to `plate.unitFrame` do (SlopCB's bars, SlopAuras' rows). `showHealth` off (`ns.ShowsBars`) makes a name-only plate: `Layout` hides the health bar
(its element stays on, so its updates still redraw texts), the backdrop, power and portrait.
The hidden health bar keeps its place (the frame's full height, power being off), so texts on it
still show where they were; texts on the power bar hide with it. The frame keeps its `barWidth` × `height` box, which is
then the click area.

Plate frames aren't secure, so `Layout` runs on them in combat. Two things wait for combat to
end: `SetRoundLayoutToNearestPixel` (protected; `Layout` marks the plate `unrounded`) and
`C_NamePlate.SetNamePlateSize` (restricted). The engine plate size (`PlateSize`) fits the
largest type. Its height is the tallest of each type's `height` plus its `Lift` (when positive)
plus its `stackAbove`: the
game clamps a plate's click area to the plate's box (`SetNamePlateHitTestInsets` doc,
NamePlateManagerDocumentation.lua), so a frame raised past the plate's top can't be clicked
there. A negative `plateY` puts part of the frame below the plate, where it can't be clicked. Blizzard's nameplate driver still runs and sets its own size on `VARIABLES_LOADED`,
`DISPLAY_SIZE_CHANGED` and nameplate CVar changes, so `SetPlateSize` is hooked onto its
`UpdateNamePlateSize`. `ns.ApplyPlates` bumps `version` and lays out every plate showing a unit;
`ns.Apply("nameplates")` or any type key calls it. A login in combat spawns the plates when
combat ends; plates already showing at spawn are added straight away.

## Battleground enemies (BgEnemies.lua)

A column of up to 15 rows, one per enemy player, shown in a battleground (`GetInstanceInfo`'s
kind `"pvp"`) while the enemy team has 1 to 15 players; more is a 40 player battleground and
shows nothing. A row is a class-coloured health bar with the enemy's name; a click targets
that enemy and a right click sets the focus to them. The rows aren't oUF frames: an enemy has
no unit token of its own.

The file stands alone. Nothing else calls into it, and removing its `.toc` line removes the
feature. It reads the style through the settings chain, uses `ns.CreatePart`, `ns.RoundParts`,
`ns.IsUnlocked` and `ns.Refresh`, hooks `ns.Apply` and `ns.SetUnlocked` (`hooksecurefunc`), and
registers its start with `oUF:Factory` after SlopFrames.lua's, so the saved settings are loaded.
Options.lua adds `ns.BgEnemiesPage` to the tree when it exists. Its settings are
`SlopFramesDB.bgEnemies`, falling back to the file's `DEFAULTS` (`enabled`, `anchor`, `height`),
then the Raid layout's settings, then All frames: `barWidth`, `cellSpacing`, `borderSize`,
`backdropColor`, `texture`, `background`, `font`, `fontSize`, `fontOutline`, `fontShadow`,
`showSurnames` and `mouseoverColor` are read that way, and the global `fontColor` from
`ns.shared`. `anchor` is `{ point, x, y }`, a corner of the list and its offset from the middle
of the screen. Import and export leave `bgEnemies` out, and an import doesn't change it.

- The team: `Scan`, on `UPDATE_BATTLEFIELD_SCORE`, reads `C_PvP.GetScoreInfo` for every
  scoreboard row whose `faction` isn't `GetBattlefieldArenaFaction()`. The function is
  `SecretInActivePvPMatch`, but `name`, `faction` and `classToken` are `NeverSecret`
  (`PVPScoreInfo`), and those are the only fields read. The scoreboard only answers
  `RequestBattlefieldScoreData()`, sent on entering and every 5 seconds. Enemies sort by class
  token, then name. A record is kept by name between reads (`known`), so it keeps its health.
- Health: `UnitName` is `SecretWhenUnitNameIdentityRestricted`, which exempts players in PvP, so
  `Find` matches a unit's name (name, separator, surname; or the name alone) against the
  scoreboard names (`lookup`), and only for a player you can attack (`UnitIsPlayer`,
  `UnitCanAttack`, neither secret): a teammate or a pet can carry an enemy's name. `target`, `focus` and `nameplate1` to `40` are bound to their enemy
  (`bound`) on their events and after each scoreboard read, and `UNIT_HEALTH` / `UNIT_MAXHEALTH`
  for a bound token pass `UnitHealth` and `UnitHealthMax` to the row's StatusBar, never read.
  Teammates' targets (`raid<n>target`) send no health events, so a 1 second ticker reads those
  that match an enemy and are `UnitIsVisible`. An enemy no token shows keeps its last health and
  draws `UNSEEN` (0.45) as bright.
- Rows are `SecureActionButtonTemplate` buttons with `type` "macro", registered for both
  click halves (`SecureActionButton_OnClick` runs the action on one of them by
  `ActionButtonUseKeyDown`). A right click runs `macrotext2`, `/focus <scoreboard name>`;
  every other button falls back to `macrotext`, `/targetexact <scoreboard name>`
  (`SecureButton_GetModifiedAttribute`, SecureTemplates.lua, tries the name with the
  button's number before the name alone). `/focus` passes the name to `FocusUnit`, which
  takes a name (TargetScriptDocumentation.lua) but, unlike `TargetUnit`, has no exact-match
  argument.
  Which enemy a row shows, its size and the list's shown state change out of combat only
  (`Refresh`, `Apply`); in combat they wait for `PLAYER_REGEN_ENABLED`, and health and colour keep
  updating on the rows as they are.
- Test layout and unlock mode show ten made-up enemies (`FAKE`) with no macro; unlock mode adds a
  drag overlay. Both end when combat starts.
- `Guard` wraps the event handler, the ticker and the hooks in `pcall`: the first error
  unregisters every event, stops the ticker and prints the error, until the next reload.

## Flag carriers (FlagCarriers.lua)

Two frames in a battleground (`GetInstanceInfo`'s kind `"pvp"`): your team's flag carrier and the
enemy's, the Alliance carrier's on top, as the battleground's score lists the teams. There the
game gives the carriers the arena unit tokens `arena1` and `arena2` (Blizzard_Deprecated_ArenaUI.lua
`UpdatePlayer`: "these are really flag carriers, not arena opponents"). Each frame is an oUF frame
in the SlopFrames style, spawned as a single frame (`oUF:Spawn`, named `oUF_SlopFramesArena<n>`),
so it has a single frame's parts: heals, shields and the overheal glow, the dispel border and
gradient, target on left click, the tooltip. A right click sets the focus to the carrier: `Create`
sets `*type2` to "focus" (`SECURE_ACTIONS.focus`, SecureTemplates.lua, calls `FocusUnit` with the
frame's unit) over oUF's "togglemenu". They aren't in `ns.UNITS`,
`ns.frames` or `ns.settings`: no page per frame, no attaching, no unlock overlay of their own, and
`ns.Apply` doesn't reach them.

The file stands alone as BgEnemies.lua does: it hooks `ns.Apply` and `ns.SetUnlocked`, and
Options.lua adds `ns.FlagCarriersPage` to the tree when it exists. Both frames read one settings
table, `SlopFramesDB.flagCarriers`, then the file's `DEFAULTS`, then the Raid layout's settings,
then All frames. `Style` takes a single frame's settings from `ns.settings[unit]`, so `Create`
puts the table there for the length of each spawn. `DEFAULTS` holds `enabled`, `anchor`
(`{ point, x, y }`), `height`, and what a single frame's `Layout` reads that a layout doesn't
have or has otherwise: no power bar, portrait, threat border, elite border or hit text
(`portraitSide`, `hitTextAnchor` and `hitTextSize` are there because `Layout` reads them
regardless), `showDispel` on, one text (`[name]` at the health bar's left, falling back to the
table for its font keys) and no indicator groups. Import and export leave `flagCarriers` out.

- Which token a frame shows: a frame has a side (`frame.carrierSide`, "friendly" or "enemy"), and
  which token holds that side's carrier changes in combat, where addon code can't set a frame's
  `unit`. `driver`, a `SecureHandlerStateTemplate` frame, has a state per side (`DRIVERS`) from
  macro conditionals: the token you can assist (`[@arena1,help]`) or attack (`harm`), and for the
  enemy's the other token once one is known to be yours. Its `_onstate-` snippets set the frame's
  `unit` (frame refs `friendly` and `enemy`); "keep", when no condition holds, leaves it. oUF
  follows the attribute. Out of combat `Assign` also sets it from `carriers`, which covers a
  carrier out of sight that meets no conditional.
- Shown state: a carrier too far away stops existing as a unit (`UnitExists` false), and a unit
  watch would hide its frame, so oUF's is taken off (`frame:Disable()`). The frames stay shown
  all battleground and `Paint` sets their alpha, which isn't protected: 0 without a carrier of the
  frame's side on its token, 1 while that unit exists, the cells' `outOfRangeAlpha` while it
  doesn't. An invisible frame still takes the mouse. oUF takes a frame's new token only if its
  unit exists when the attribute changes (ouf.lua `updateActiveUnit` returns before
  `UpdateUnits` otherwise), and isn't told when the unit comes into sight. Until then
  `frame.__unit` is the token the frame had before, its unit events are that token's, and
  `UpdateAllElements` would draw that token, which can be the other side's carrier. So when
  `Paint` finds the unit existing on a token the frame hasn't drawn (`frame.drawn`), it runs the
  frame's `OnShow` script, oUF's `evalUnitAndUpdate`, which reads the attribute again, moves
  `__unit` and the unit events to it and updates every element, then marks it; until then the
  frame stays at 0 and never shows another carrier's name and health as this one's. "cleared" on a token unmarks the
  frames drawn on it, since its next carrier is someone else.
- `carriers[token]` is `{ held, side }`, kept by `Read` on `ARENA_OPPONENT_UPDATE` (the token,
  then "seen", "unseen", "destroyed" or "cleared"): "cleared" empties it, anything else means
  held. `Side` is `UnitCanAttack("player", unit)` while the unit exists, else its
  `UnitFactionGroup` against yours (neither secret); with one token's side known the other's is
  the opposite. `Refresh` reads both tokens without a reason, where a unit that exists or has a
  class counts as held. A kept side can be the last carrier's, so `Resolve`, at the start of
  `Assign` and `Paint`, reads the side again for every held token whose unit exists.
- Outside a battleground `Refresh` hides the frames and unregisters the state drivers, since in an
  arena the same tokens are the opponents; `oUF-enableArenaPrep` is off, so oUF never shows them
  with made-up bars for an arena's prep. `Refresh` runs out of combat only; in combat it waits for
  `PLAYER_REGEN_ENABLED`.
- Updates are oUF's: it redraws every element of an arena frame on `ARENA_OPPONENT_UPDATE`
  (units.lua), and the elements follow their own unit events.
- Placement: `container`, a plain frame, with frame `n` at its top left, `height`
  plus `cellSpacing` below the one before; the first is the friendly frame unless you're Horde.
  `Apply` runs `ns.Layout` on both frames; `Refresh` places the container (`Place`). Sizes aren't
  rounded to whole pixels as cells' are.
- An anchor's point is any of the nine (`POINTS`), not only a corner as a layout's is: with
  Top, Center or Bottom an X of 0 centres the list on the screen.
- Two anchors: `anchor` in a battleground with two flags, `soloAnchor` in one with a single flag,
  where the score is laid out differently. Nothing in the game says how many flags a battleground
  has, so `TWO_FLAGS` lists the ones with two by `GetInstanceInfo`'s instance ID (489 Warsong
  Gulch, 726 Twin Peaks) and every other battleground counts as having one (`solo`, set by
  `UpdateZone`). `AnchorKey` picks the anchor: the battleground's, or in the test and unlock mode
  `editing`, the one the panel's "Battlegrounds with" dropdown is on (not saved; entering a
  battleground sets it to that battleground's). The panel's anchor controls and a drag write
  that key.
- One flag, one frame: while the anchor in use is `soloAnchor` (`Single`), `Refresh` shows only
  the first frame and `Place` sizes the container for one. In such a battleground that frame
  shows the carrier whichever side it's on: its state driver is `SOLO_DRIVER` (the token whose
  unit exists), `Assign` puts it on the held token, and `Paint` skips the side check. The second
  frame is hidden with its state driver unregistered.
- Test layout and unlock mode give both frames the unit `"player"` at full alpha; unlock mode
  adds a drag overlay on the container. Both end when combat starts.
- `Guard` wraps the event handler and the hooks in `pcall`: the first error unregisters the file's
  events and prints the error, until the next reload. The frames keep running as oUF frames.

## Game settings (Options.lua)

The "Game settings" page under Nameplates (`GameSettingsPage`) holds controls for Blizzard's
nameplate CVars: which plates show, friendly plates in instances, size and scale, stacking and
distance. Each control reads the live value (`C_CVar.GetCVar`, `GetCVarBool`, `GetCVarBitfield`
with the enum value as the bit index, as `Settings.GetCVarMask` does) and sets it. SlopFrames
saves none of them, never sets them on its own, and leaves them out of exports. A CVar the client
lacks, or keeps from addons (`C_CVar.GetCVarInfo`'s `isSecure` or `isReadOnly`; `SetCVar` does
nothing on those), gets no control. The controls are off in combat. `CVAR_UPDATE` redraws the
panel while it's open.

The one exception: the "Friendly plates in instances" group starts with Font and Outline
(`InstanceFont`), SlopFrames settings saved on Nameplates (`instanceFont`,
`instanceFontOutline`; first choice "Blizzard's" leaves the key unset) and exported with it.

## Placement

A frame's `anchor` is `{ point, attachTo, relativePoint, x, y }`, the `SetPoint` order.
`attachTo` is a single frame's unit key, or nil for the screen (`UIParent`). A layout's anchor
places its container, and its point is a corner, which stays put while the layout grows away from
it. Single
frames can't attach to a layout. That nil is a
hole, so read the anchor by index (`unpack(anchor, 1, 5)`), never by length. `Place`
runs after every frame is spawned. A frame whose attachment would close a loop
(`WouldLoop`) goes to the screen with the same points and offset.

## Texts

A frame's `texts` is a list of `{ codes, anchor, justify, width }` plus any font keys of
its own, `unitColor`, `fontColor` and `alpha`. `anchor` is `{ point, bar, relativePoint, x, y }` with bar "health", "power" or
"frame". A text on a bar is never wider than the bar minus its X offset, so a smaller
bar cuts it with "..."; `width` only narrows it, and 0 means up to the bar's edge. On the
frame, `width` 0 means as wide as the text. A text on the power bar hides while the bar
is hidden; one on a name-only plate's hidden health bar shows.

Each text's metatable falls back to its frame's settings, so font keys (`font`,
`fontSize`, `fontOutline`, `fontShadow`), `abbreviateFrom` and `showSurnames` go text → frame →
All frames. A text's colour is one of three, kept in two `TEXT_ONLY` keys: Default (neither;
`fontColor` falls through to the global one), Unit color (`unitColor` true) or Custom (its own
`fontColor`). The text page's Color dropdown reads the mode with `rawget` and keeps the keys
exclusive. The code colours are global, read from `ns.shared` into `text.colors`.
With `unitColor`, `UpdateTexts` colours the font string by unit colour, whatever the health
bar follows (`UnitColor`: offline, tapped, class for players, reaction for the rest, from
`frame.colors`; a secret class through `C_ClassColor.GetClassColor`) with `SetTextColor`, which
takes secrets, keeping `fontColor`'s alpha. Colour escapes in the line still win for their span.
`alpha` is a text's own too (absent means 1): `LayoutTexts` gives it to the font string's
`SetAlpha`, which fades the shadow and colour escapes as well; a colour's alpha fades neither. A frame reads
`FRAME_DEFAULTS[unit].texts` until a text changes; `ns.OwnTexts` then copies the list into
the frame's saved table, and from then on the list is edited in place (`ns.AddText`,
removing by index).

A code line such as `[health]/[maxHealth]` compiles to one format string with a placeholder
per code (`%s`, or `%d` for the percent codes), cached by line. `ns.UpdateTexts` reads
each code's value and calls `FontString:SetFormattedText(format, ...)`, which accepts
secret values. That call is the only place values are combined: no code joins, compares
or formats a value that can be secret. Literal text and colour escapes live in the
format string. A code may carry text in parentheses before or after its name, `[( )shortClassification]` or `[level( )]`. On a
code marked `plain` (one placeholder whose value is a Lua string, never secret: level, the
classifications, group, party, status) `Affixed` wraps its getter so the text prints only when the value
isn't ""; on the rest it goes into the format string and always prints. The level code builds its colour escape itself because levels and the
difficulty colour aren't secret: the difficulty colour on units the player can attack
(`UnitCanAttack`, true for a duel opponent), the text's `levelColor` on the rest. An unknown code shows as `[code?]`. Number codes get the
text's `ABBREVIATIONS` entry (from `abbreviateFrom`: 0, 1000, 10000 or 1000000) and go
through `AbbreviateNumbers` with documented `breakpointData`, which picks the breakpoint
itself and so works on secret numbers; 0 passes the number through whole. The
classification codes wrap the word in the text's `eliteColor` or `rareColor` (rare elites
use rare); bosses have no classification text, their level shows "??" in
`QuestDifficultyColors.impossible` red. `[status]` prints
the first of OFFLINE, FD, DEAD, GHOST, CHARM, AFK, DND and PHASE that applies, in
the text's font colour, with no brackets, or nothing. PHASE is any `UnitPhaseReason`
(`SecretWhenUnitIdentityRestricted`). A secret phase reason, charmed, AFK or DND flag
counts as not set. PvP and quest are indicator icons, not codes (see "Indicators"). `[group]` prints the
unit's raid group in parentheses, "(2)", while `IsInRaid()`: `UnitInRaid` gives the raid index
(`SecretWhenUnitIdentityRestricted`) and `GetRaidRosterInfo`'s third return the subgroup (not in the
API documentation); a secret index or subgroup prints nothing. A move between groups keeps a target
or focus frame's unit, so `GROUP_ROSTER_UPDATE` redraws frames with `showsGroup` (from the compiled
lines' `group`). `[party]` prints the party number of a frame whose unit token is `party1` to
`party4`, "(1)", and nothing on any other unit: a string match on the token, with no API read, so it
shows on party cells only (your own cell's unit is `player`) and never goes secret. `[statusOrMissing]` prints the status, or "-" and the missing health; its "-" is
a placeholder of its own, so the number isn't joined to it. A line with it fades out at full health:
`UpdateTexts` passes `UnitHealthPercent(unit, true, FadeCurve(text.alpha))` (a step curve, the
text's `alpha` below full health, 0 at it; one curve per opacity, since the secret result can't be
multiplied) to the font string's `SetAlpha`, which takes secrets. That fades the whole
font string, so the code wants a text of its own; with a status showing the alpha is the text's
`alpha` (status flags aren't secret). `LayoutTexts` resets every text's alpha to its `alpha`. A code entry's `hidesAtFull` marks it. `[name]` has
two placeholders: `UnitName`'s name, and with `showSurnames` its second return (the
surname on Forever, Camelot `NameUtil.lua`) after `CHARACTERNAME_SURNAME_SEPARATOR`.
Only the surname passes one `issecretvalue` check and is joined to the separator; a
secret surname prints nothing. A code's entry lists one getter per placeholder.
`LayoutTexts` puts the abbreviation, the surname setting and colour escapes on the font
string, and codes read them there.

Texts redraw from the health and power elements' `PostUpdate` (which also run when the
unit changes) and on `TEXT_EVENTS` (name, level, classification, faction, connection, phase, unit flags for feign death and charm, AFK/DND flags).
oUF polls the target of target and skips its events; polling runs the `PostUpdate`s.
Font strings live on `frame.textLayer`, above the bars and below the unlock overlay. A layout's texts
work the same way on its cells; pet cells have none.

## Applying changes and combat

`ns.Apply(key)` runs `Layout` and `Place` for one frame (`ns.ApplyGroup` for a layout,
`ns.ApplyPlates` for a nameplate type or `"nameplates"`), or for every frame, layout and plate
without a key. Test mode, like unlock mode, ends when combat starts. In combat lockdown it sets a pending flag instead, and `PLAYER_REGEN_ENABLED`
applies every frame. The panel shows "Changes apply after combat" while it's pending.
The panel itself locks in combat (`ns.EditLocked`: the REGEN events, or `InCombatLockdown()`
after a /reload mid-fight): `/slopf` doesn't open and prints why, and an open panel disables
every control (`LockInCombat` wraps each option's `disabled` when the table is built, since an
option's own value wins over an inherited one), says so in its status line and ignores
right-click resets.
`ns.Refresh` redraws the panel; it does nothing until `ns.InitOptions` runs at the end of
the spawn.

## Unlock mode

`ns.SetUnlocked` sets every frame's `unit` attribute to "player" and shows its `overlay`
(label and tint; takes the mouse and drags the frame). Locking restores each unit: oUF
follows the attribute (`onAttributeChanged`), a missing unit hides the frame, and oUF's
`OnShow` picks the unit up when it shows again. `PLAYER_REGEN_DISABLED` locks. Layouts keep their units: each container has an overlay
(`ns.ShowGroupOverlays`) sized to its shown cells while the layout shows, and dragging it moves the
container. A drag
keeps the frame's points and attachment and saves the offset, measured with `GetRect`
(`PointXY`), then `Place`s the frame. `SetUserPlaced(false)` keeps it out of the game's
layout cache.

## Panel

Colors (first in the tree, `colors`): the global colours, which no page overrides: Unit color
(tapped, offline, feign death), Power colors, Heals and shields, Party and raid cells (hostile), Threat border,
Text colors (default, level, elite, rare), PvP border on enemy players (they're flagged and
you aren't, they aren't flagged), Elite border (`eliteBorderColor`), Enemy NPC nameplates (`outOfCombatColor`, `aggroBorderColor`), Hit text (damage, heals). All frames: Bars (texture, health color and
power color with their custom colours, shown only with Custom, background), Backdrop (border size,
spacing, color), Font (font, size, outline, shadow), Codes (shorten numbers, show surnames). Frame
pages: Anchor (anchor to, both points, X, Y), Size, Portrait, then the same four groups (Backdrop adds
Threat border, `showThreat`, Elite border, `showElite`, then a row of Dispel border, `showDispel`, and Dispel gradient, `dispelGradient`, and a row of Gradient height and Gradient midpoint (`DispelGradientArgs`; the gradient's controls are disabled with the border off)), Hit text between Backdrop and Font (`HitTextGroup`:
show, size, anchor to, both points, X, Y, the rest disabled while off), and an "Add text" button. Layout pages (`GroupPage`): Test layout / Stop test, When shown (a line saying when the layout
shows), Anchor (anchor
to, layout's point (a corner), the point it attaches to, X, Y), Cells (height, width, power height, cell spacing, show power,
and on Party show yourself),
Pets (show pets, vertical bars; placement, width, height; then for the column, pets shown and its anchor, or for
per owner, `ownerPetAnchor`'s controls, the other placement's hidden), Party and raid cells, then the four style groups (Backdrop adds Dispel gradient and, on the next row, Gradient height and Gradient midpoint), "Add text", "Add indicator group", text pages and indicator pages. All frames also has Party
and raid cells. "Nameplates" (`PlatesPage`, tree key `nameplates`) holds the
Mouse group (mouseover colour), Target group (target border, other plates' opacity) and the four
style groups on `ns.nameplates`, with a page per nameplate type under it (`PlatePage`): Size
(height, bar width, power height, show health bar, show power bar), Portrait, Mouse
(click-through, mouseover colour), Target, the four style groups (Backdrop adds Elite border on the
NPC types and Aggro border, `showAggro`, beside it on Enemy NPCs; Bars adds "Out of combat color", `showOutOfCombat`, on Enemy NPCs), "Add text" and text pages. Without the health bar the
power bar and portrait controls are disabled. A "Game settings" page sits last under
Nameplates (see "Game settings"). "Battleground enemies" (`ns.BgEnemiesPage`, built in BgEnemies.lua, last in the tree): Show battleground enemies, Test layout / Stop test, Anchor (layout's point, X, Y), Rows (height, width, row spacing, font size); its controls have no asterisk or right-click reset. "Flag carriers" (`ns.FlagCarriersPage`, built in FlagCarriers.lua, after it) has the same controls: Show flag carriers, Test layout / Stop test, Anchor (first a row with Battlegrounds with: Two flag carriers or One flag carrier, which picks the anchor the row under it sets), Frames (height, width, spacing, font size), Dispel (a row of Dispel border, `showDispel`, and Dispel gradient, `dispelGradient`, then a row of Gradient height and Gradient midpoint; the gradient's controls are disabled with the border off). `PagePath` gives a page's tree path for
`SelectGroup` (types sit under `nameplates`). Text pages (tree children of their frame, keys `t<index>`, named "Text: " and their codes): Text (codes plus the Codes settings),
Position, Font (plus Color: Default, Unit color or Custom, Opacity (the text's `alpha`), and
Custom color, shown only with Custom), "Delete text". Indicator pages (tree children too, keys `i<index>`, named "Icons: " and their icons, on every
frame, layout and nameplate type; "Add indicator group" sits beside "Add text"): Icons (a toggle
per `KINDS` icon, two per row), Priority (with two or more ticked: a row per
icon in order with Move up and Move down, which write the whole `order`), Layout (arrangement, direction,
size, spacing, zoom), Position (anchor to, both points, X, Y; no Portrait on layouts), Background
(show, colour, size), "Delete indicator group". An icon toggle replaces `icons` whole, since an
unedited group's set is the defaults'. A frame's "Anchor to"
lists only choices that don't close a loop (`ns.WouldLoop`).

Each page is a context `{ read, write, hint, apply }` (`SharedPage`, `FramePageContext`,
`TextPageContext`, and `IndicatorPage`'s own); a text page writes through `ns.OwnTexts`, an
indicator page through `ns.OwnIndicators`. `Inherited` controls mark
the page's own values with an asterisk and clear them on right-click: `arg.reset`, called
by an `OnMouseUp` hook on the widget frames, checked against the widget's `appName`
because AceGUI pools frames across addons. The options table is built once and rebuilt
(`Invalidate`) when a text is added or removed.

Above the tree, on every page: Unlock frames; Export full config, Import full config. Export
opens a box with the string, selected on click (`arg.selectAll`, an `OnEditFocusGained`
hook). Import opens a multi-line box whose Accept checks the string; a valid one asks
before Replace all settings (`ns.ReplaceSettings`, which refills the saved tables in
place, then `ns.Apply` and `Invalidate`). The share state (open box, pasted text, message,
waiting import) is an upvalue in Options.lua, outside the options table.

## Import / export (Share.lua)

- `SlopFrames:<VERSION>:<addon version>:<kind>:<payload>`. `VERSION` is the string format
  version (`2`); the addon version is the `.toc` `## Version` of the copy that
  exported it. Export writes format `2`, whose payload is the JSON compressed with zlib
  (`C_EncodingUtil.CompressString`, `Enum.CompressionMethod.Zlib`) and then Base64
  (standard alphabet, padded), a fraction of the JSON's length, because pasting a long
  string into the game's edit box lags. In format `1` the payload is the JSON itself, so a
  string written by hand or by an agent can be `SlopFrames:1:<addon version>:config:<json>`.
  Both import. Every format keeps the addon version right after `VERSION`, so older copies can name
  it when they can't read the rest. The only kind is `config`: every setting, replacing
  the current ones. Single frames aren't shared; a new kind would add them. When a string
  fails validation and its addon version is later than this copy's, the error names both
  versions and suggests updating; a string from a later format is refused with the same
  suggestion. Bump `VERSION` only for incompatible changes; a new key doesn't need one.
- Import is strict: every key must be in the spec tables (`TEXT_STYLE`, `BAR_STYLE`, `CELL_STYLE`,
  `SHARED_ONLY`, `FRAME_ONLY`, `GROUP_ONLY`, `PLATE_STYLE`, `PLATE_ONLY`, `NAMEPLATES_ONLY`, `TEXT_ONLY`, `INDICATOR`), Share.lua checks every value and range (the panel's slider
  ranges), and nothing changes until the whole string passes. Parsing uses
  `C_EncodingUtil`, so nothing pasted runs as code. Export writes only keys the spec
  tables know, so every export imports: a new saved key goes into them too, or exports
  leave it out.
- JSON is the saved table (see "Saved settings") with these differences:
  - A config is `{ "shared": { ... }, "nameplates": { ... }, "frames": { "<unit>": { ... } } }`.
    Any of them can be left out, and so can any frame: what's missing is defaults.
    `nameplates` (Nameplates) takes the `BAR_STYLE`, `TEXT_STYLE`, `PLATE_STYLE` and
    `NAMEPLATES_ONLY` keys (the last only there).
    Nameplate types are frames under their key with `PLATE_ONLY` keys plus those three.
  - A frame's `anchor` is `{ "point", "relativePoint", "x", "y" }`, plus `"attachTo"` (a
    unit key) when it's attached to another frame. A text's `anchor` is `{ "point",
    "bar", "relativePoint", "x", "y" }`. A frame's `hitTextAnchor` is `{ "point", "part",
    "relativePoint", "x", "y" }` as an indicator group's; `hitTextSize` is 6 to 64.
  - On frames and layouts `dispelGradientHeight` is 4 to 64 and `dispelGradientMidpoint` 0.1
    to 0.9.
  - Every text needs `codes`, `anchor`, `justify` and `width`.
  - Layouts are frames under their key (`party`, `raid`, `largeRaid`) with `GROUP_ONLY` keys plus
    the style and `CELL_STYLE` keys; their anchor's point must be a corner (`TOPLEFT`, `TOPRIGHT`, `BOTTOMLEFT`, `BOTTOMRIGHT`), and
    `petAnchor` and `ownerPetAnchor` are `{ "point",
    "relativePoint", "x", "y" }` (offsets -600 to 600). `petMode` is "column" or "owner". The global keys (`SHARED_ONLY`: the global colours) go in
    `shared` only.
  - `healthColorBy` is "unit" or "custom", `powerColorBy` "power" or "custom"; a text's
    `unitColor` and own `fontColor` are its Unit color and Custom modes.
  - `indicators` (frames, layouts and nameplate types) is a list of groups (`INDICATOR`), every key
    optional: `icons` an object of icon keys (`combat`, `resting`, `leader`, `tank`, `ready`, `res`, `pvp`, `marker`, `quest`) set to true,
    `order` a list of those keys,
    `arrangement` "row" or "one", `growth` RIGHT, LEFT, UP, DOWN, CENTER or CENTER_VERTICAL, `size`
    (6 to 64), `spacing` (0 to 20), `backgroundSize` (6 to 100), `zoom` (0 to 1), `anchor` `{ "point", "part",
    "relativePoint", "x", "y" }` (part "health", "power", "frame" or "portrait", offsets -300 to
    300), `background` and `backgroundColor`. A list replaces the frame's
    default groups.
  - Colours are `[r, g, b]` or `[r, g, b, a]`, each 0 to 1. Font and texture names are
    LibSharedMedia names; one the importer lacks falls back to LibSharedMedia's default.
  - `abbreviateFrom` is 0, 1000, 10000 or 1000000.
- Writing a config for a player: start from the player's own export (Export full config)
  and change only what was asked. Its JSON is the payload Base64-decoded, then
  zlib-inflated; the string you give back can carry the JSON as format `1`. Leave out keys
  that would equal the default (`DEFAULTS`, `FRAME_DEFAULTS` in SlopFrames.lua) or the value they fall back to.
- Giving a player a string: put the whole string in your reply, in a code block, however
  long, so they can copy it.

## Tooltip

`UpdateTooltip` is Blizzard's `UnitFrame_UpdateTooltip` (UnitFrame.lua) reading
`frame.__unit`. Blizzard's handlers read `frame.unit`, which oUF never sets.

## Platform rules that shape the code

- oUF keeps a frame's current unit in `frame.__unit` (vehicle swaps change it).
  `frame.unit` is nil. Element overrides get the unit as an argument; anything else
  reads `__unit`.
- Unit frames are secure buttons. Their position, size, shown state and unit can't change
  during combat lockdown (`InCombatLockdown()`); changes wait for `PLAYER_REGEN_ENABLED`.
  `PLAYER_REGEN_DISABLED` fires before lockdown starts, so its handler can still change
  them.
- At most UI scales a UI unit isn't a whole number of screen pixels, so positions land
  between pixels and text and 1px edges blur. `Layout` ends with `ns.RoundParts(frame)`,
  `SetRoundLayoutToNearestPixel` on the frame, its regions and, recursively, its parts: the
  child frames SlopFrames makes, all through `ns.CreatePart`, which records them. A new child
  frame on a unit frame is made with `CreatePart` too, or it isn't rounded. Other addons'
  frames parented to ours are left alone: SlopAuras' aura buttons refuse every addon call
  while auras are secret, so Blizzard's `PixelUtil.SetRoundLayoutToNearestPixelRecursively`,
  which visits every child, errors on them. Rounding is per region, so it runs after
  `Layout` has created the bars' fill textures and the font strings.
  `SetRoundLayoutToNearestPixel` is protected: single frames and cells only lay out out of
  combat, and plates laid out in combat round when it ends.
- That rounding is per region, and a group header anchors each cell to the edge of the one before,
  so fractional sizes add up down a header and drift from cells placed another way: the pet column,
  or the next group (placed from the headers' exact sizes). `Layout` sizes cells (height, width,
  border) and
  `ApplyGroup` the cell spacing in whole screen pixels (`PixelUtil.GetNearestPixelSize` at the frame's
  effective scale), so two pets with their spacing match a cell when the numbers do. The cell's
  border and rings share that whole-pixel width (`LayoutCell`'s `border`): the target ring lies two
  borders out, so a fractional width would round it a pixel past the border.
  `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED` re-apply every frame.
- Unit class is `SecretWhenUnitIdentityRestricted`. Class colours go through
  `C_ClassColor.GetClassColor`, which accepts a secret class. Nothing turns a secret class
  into an icon.
- Check an API's `SecretWhen*` / `SecretReturns` tags in `Blizzard_APIDocumentationGenerated`
  (or `/api search` in game) before relying on it.
