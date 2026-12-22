-- Texts on the frames: each is a line of codes such as "[health]/[maxHealth]".
-- A line compiles to one format string with a placeholder per code, and the
-- codes' values go to FontString:SetFormattedText, which accepts secret
-- values (SimpleFontStringAPIDocumentation.lua). No code joins or formats
-- a value that can be secret itself.

local _, ns = ...
local LSM = LibStub("LibSharedMedia-3.0")

local function Hex(r, g, b)
  return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

-- Blizzard's target frame level (TargetFrame.lua, CheckLevel): difficulty
-- colour on units you can attack, which includes a duel opponent, the text's
-- levelColor on the rest. A hidden level shows "??" in the impossible
-- difficulty red, where Blizzard's frame shows its skull. Levels aren't
-- secret.
local IMPOSSIBLE = QuestDifficultyColors.impossible
local HIDDEN_LEVEL = Hex(IMPOSSIBLE.r, IMPOSSIBLE.g, IMPOSSIBLE.b) .. "??|r"

local function Level(unit, text)
  local level = UnitEffectiveLevel(unit)
  if level <= 0 then
    return HIDDEN_LEVEL
  elseif UnitCanAttack("player", unit) then
    local color = GetDifficultyColor(C_PlayerInfo.GetContentDifficultyCreatureForPlayer(unit))
    return Hex(color.r, color.g, color.b) .. level .. "|r"
  end
  return text.colors.levelColor .. level .. "|r"
end

-- Shortening numbers, by a text's abbreviateFrom: 0 (never), 1000, 10000 or
-- 1000000. AbbreviateNumbers picks the breakpoint itself, so it works on
-- secret values. Breakpoints go largest first; each pair of divisors
-- multiplies to the named order (LocalizationShared documentation,
-- NumberAbbreviationBreakpoint).
local function Breakpoint(breakpoint, abbreviation, significandDivisor, fractionDivisor)
  return {
    breakpoint = breakpoint, abbreviation = abbreviation, abbreviationIsGlobal = false,
    significandDivisor = significandDivisor, fractionDivisor = fractionDivisor,
  }
end
local MILLIONS = Breakpoint(10000000, "m", 1000000, 1) -- 12m
local MILLION = Breakpoint(1000000, "m", 100000, 10) -- 1.2m
local HUNDRED_THOUSANDS = Breakpoint(100000, "k", 1000, 1) -- 123k
local TEN_THOUSANDS = Breakpoint(10000, "k", 100, 10) -- 10.8k
local ABBREVIATIONS = {
  [1000] = { breakpointData = { MILLIONS, MILLION, Breakpoint(10000, "k", 1000, 1), Breakpoint(1000, "k", 100, 10) } },
  [10000] = { breakpointData = { MILLIONS, MILLION, HUNDRED_THOUSANDS, TEN_THOUSANDS } },
  [1000000] = { breakpointData = { MILLIONS, MILLION } },
}

-- `abbreviation`: an ABBREVIATIONS entry, or nil for the full number.
local function Short(number, abbreviation)
  if not abbreviation then
    return number
  end
  return AbbreviateNumbers(number, abbreviation)
end

-- Bosses show "??" as their level instead. Classifications aren't secret.
local CLASSIFICATIONS = { elite = "Elite", rare = "Rare", rareelite = "Rare elite" }
local SHORT_CLASSIFICATIONS = { elite = "+", rare = "R", rareelite = "R+" }
-- Global colour settings the codes use; LayoutTexts turns each into a colour
-- escape on the font string. Rare elites take the rare colour.
local COLOR_KEYS = { elite = "eliteColor", rare = "rareColor", rareelite = "rareColor" }
local TEXT_COLORS = { "levelColor", "eliteColor", "rareColor" }

local function Classification(names)
  return function(unit, text)
    local classification = UnitClassification(unit)
    local name = names[classification]
    if not name then
      return ""
    end
    return text.colors[COLOR_KEYS[classification]] .. name .. "|r"
  end
end

-- The first that applies. An offline unit has no phase, so offline comes
-- first (PartyMemberFrame.lua:500). Feign death comes before dead because a
-- feigning hunter can also read as dead. The phase reason is secret while
-- unit identity is restricted (SecretWhenUnitIdentityRestricted), charmed
-- while unit possession is (SecretWhenUnitPossessionRestricted), AFK and DND
-- during chat lockdown (SecretInChatMessagingLockdown); each shows nothing
-- then.
local function StatusWord(unit)
  if not UnitIsConnected(unit) then
    return "OFFLINE"
  end
  if UnitIsFeignDeath(unit) then
    return "FD"
  elseif UnitIsDead(unit) then
    return "DEAD"
  elseif UnitIsGhost(unit) then
    return "GHOST"
  end
  local charmed = UnitIsCharmed(unit)
  if not issecretvalue(charmed) and charmed then
    return "CHARM"
  end
  local afk, dnd = UnitIsAFK(unit), UnitIsDND(unit)
  if not issecretvalue(afk) and not issecretvalue(dnd) then
    if afk then
      return "AFK"
    elseif dnd then
      return "DND"
    end
  end
  local phase = UnitPhaseReason(unit)
  if not issecretvalue(phase) and phase then
    return "PHASE"
  end
end

local function Status(unit)
  return StatusWord(unit) or ""
end

-- [group]: "(2)", the unit's raid group, while you're in a raid. The raid
-- index and its subgroup are read as CompactRaidFrameManager.lua does
-- (Classic, CRFFlowFilterFunc). UnitInRaid is secret while unit identity is
-- restricted (SecretWhenUnitIdentityRestricted) and GetRaidRosterInfo isn't
-- in the API documentation: a secret index or subgroup shows nothing.
local function Group(unit)
  if not IsInRaid() then
    return ""
  end
  local index = UnitInRaid(unit)
  if issecretvalue(index) or not index then
    return ""
  end
  local _, _, subgroup = GetRaidRosterInfo(index)
  if issecretvalue(subgroup) or not subgroup then
    return ""
  end
  return "(" .. subgroup .. ")"
end

-- [party]: "(1)" on a frame whose unit is party1. It reads the frame's unit
-- token, a plain string, so it prints on party cells only: your own cell's
-- unit is "player", and a target frame showing a party member has "target".
local function Party(unit)
  local index = unit:match("^party(%d)$")
  return index and "(" .. index .. ")" or ""
end

-- Moving a member to another group keeps their unit on frames such as the
-- target's, so no unit event redraws them. Only frames with a [group] text
-- redraw.
local roster = CreateFrame("Frame")
roster:RegisterEvent("GROUP_ROSTER_UPDATE")
roster:SetScript("OnEvent", function()
  for _, frame in ipairs(ns.oUF.objects) do
    if frame.showsGroup then
      ns.UpdateTexts(frame)
    end
  end
end)

-- [statusOrMissing]: the status, or "-" and the missing health. The "-"
-- has its own placeholder, so the number is never joined to it. At full
-- health the text hides: no Lua comparison can tell full health from a
-- secret value, so UnitHealthPercent through a curve gives the font
-- string's alpha (SetAlpha accepts secrets), and the code needs a text of
-- its own. The secret result can't be multiplied by the text's opacity, so
-- each opacity gets its own curve: that opacity below full health, 0 at it.
-- A step curve keeps a point's value until the next point.
local fadeCurves = {}
local function FadeCurve(alpha)
  local curve = fadeCurves[alpha]
  if not curve then
    curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0, alpha)
    curve:AddPoint(1, 0)
    fadeCurves[alpha] = curve
  end
  return curve
end

local function StatusOrDash(unit)
  return StatusWord(unit) or "-"
end

local function MissingUnlessStatus(unit, text)
  if StatusWord(unit) then
    return ""
  end
  return Short(UnitHealthMissing(unit), text.abbreviation)
end
-- UnitName returns a player's surname apart from the name (Camelot
-- NameUtil.lua). [name] gives it its own placeholder, so the name, which can
-- be secret, is never joined to it. A secret surname shows nothing.
local SURNAME_SEPARATOR = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR

local function Surname(unit, text)
  if not text.showSurnames then
    return ""
  end
  local _, surname = UnitName(unit)
  if issecretvalue(surname) or not surname or surname == "" then
    return ""
  end
  return SURNAME_SEPARATOR .. surname
end

-- Each code: its placeholders and what fills each, from the unit and the
-- font string (its abbreviation and colors, set in LayoutTexts). Health,
-- power and names can be secret: they come straight from the game or
-- through AbbreviateNumbers and the percent curves, which accept secrets.
-- hidesAtFull: the text fades out at full health. plain: one placeholder
-- whose value is a string built in Lua, never secret, so Compile can test
-- it for "".
local CODES = {
  name = { "%s%s", function(unit) return (UnitName(unit)) end, Surname },
  level = { "%s", Level, plain = true },
  classification = { "%s", Classification(CLASSIFICATIONS), plain = true },
  shortClassification = { "%s", Classification(SHORT_CLASSIFICATIONS), plain = true },
  group = { "%s", Group, plain = true, group = true },
  party = { "%s", Party, plain = true },
  status = { "%s", Status, plain = true },
  statusOrMissing = { "%s%s", StatusOrDash, MissingUnlessStatus, hidesAtFull = true },
  health = { "%s", function(unit, text) return Short(UnitHealth(unit), text.abbreviation) end },
  maxHealth = { "%s", function(unit, text) return Short(UnitHealthMax(unit), text.abbreviation) end },
  missingHealth = { "%s", function(unit, text) return Short(UnitHealthMissing(unit), text.abbreviation) end },
  healthPercent = { "%d", function(unit) return UnitHealthPercent(unit, true, CurveConstants.ScaleTo100) end },
  power = { "%s", function(unit, text) return Short(UnitPower(unit), text.abbreviation) end },
  maxPower = { "%s", function(unit, text) return Short(UnitPowerMax(unit), text.abbreviation) end },
  powerPercent = { "%d", function(unit) return UnitPowerPercent(unit, nil, false, CurveConstants.ScaleTo100) end },
}
-- The order the panel lists them in.
ns.CODE_NAMES = {
  "name", "level", "classification", "shortClassification", "group", "party", "status", "statusOrMissing",
  "health", "maxHealth", "missingHealth", "healthPercent",
  "power", "maxPower", "powerPercent",
}

local function Escape(literal)
  return (literal:gsub("%%", "%%%%"))
end

-- A plain code's getter with its affixes, which show only when the code
-- prints something.
local function Affixed(get, prefix, suffix)
  return function(unit, text)
    local value = get(unit, text)
    if value == "" then
      return ""
    end
    return prefix .. value .. suffix
  end
end

-- { format, getters }, cached by line. A code can carry text in
-- parentheses before or after its name, "[( )level]" or "[level( )]": on a
-- plain code it shows only when the code prints something, on the rest
-- always, since a secret value can't be tested. An unknown code shows as
-- "[code?]".
local compiled = {}
local function Compile(line)
  if compiled[line] then
    return compiled[line]
  end
  local format, getters, from, hidesAtFull, group = {}, {}, 1, false, false
  for start, inner, after in line:gmatch("()%[(.-)%]()") do
    format[#format + 1] = Escape(line:sub(from, start - 1))
    local prefix, code = inner:match("^(%b())(.*)$")
    code = code or inner
    local name, suffix = code:match("^(.-)(%b())$")
    code = name or code
    prefix, suffix = prefix and prefix:sub(2, -2) or "", suffix and suffix:sub(2, -2) or ""
    local entry = CODES[code]
    group = group or (entry ~= nil and entry.group == true)
    if entry and entry.plain and (prefix ~= "" or suffix ~= "") then
      format[#format + 1] = entry[1]
      getters[#getters + 1] = Affixed(entry[2], prefix, suffix)
    elseif entry then
      format[#format + 1] = Escape(prefix) .. entry[1] .. Escape(suffix)
      for i = 2, #entry do
        getters[#getters + 1] = entry[i]
      end
      hidesAtFull = hidesAtFull or entry.hidesAtFull == true
    else
      format[#format + 1] = Escape("[" .. code .. "?]")
    end
    from = after
  end
  format[#format + 1] = Escape(line:sub(from))
  compiled[line] = { format = table.concat(format), getters = getters, hidesAtFull = hidesAtFull, group = group }
  return compiled[line]
end

-- The health bar's colour order (oUF's health UpdateColor with
-- colorDisconnected, colorTapping, colorClass and colorReaction), from the
-- frame's colors: offline, tapped, class for players, reaction for the rest.
-- A secret class goes to C_ClassColor.GetClassColor, which accepts it, and
-- its colour reaches SetTextColor, which accepts secrets. Nil when none
-- applies.
local function UnitColor(frame, unit)
  local colors = frame.colors
  if not UnitIsConnected(unit) then
    return colors.disconnected
  elseif not UnitPlayerControlled(unit) and UnitIsTapDenied(unit) then
    return colors.tapped
  elseif UnitIsPlayer(unit) or UnitInPartyIsAI(unit) then
    local _, class = UnitClass(unit)
    if issecretvalue(class) then
      return C_ClassColor.GetClassColor(class)
    end
    return colors.class[class]
  end
  local reaction = UnitReaction(unit, "player")
  return reaction and colors.reaction[reaction]
end

local values = {}

-- Fills the frame's texts for its current unit.
function ns.UpdateTexts(frame)
  local unit = frame.__unit
  if not unit or not UnitExists(unit) then return end
  for i = 1, frame.textCount or 0 do
    local text = frame.textStrings[i]
    if text:IsShown() then
      local line = text.compiled
      for j, get in ipairs(line.getters) do
        values[j] = get(unit, text)
      end
      text:SetFormattedText(line.format, unpack(values, 1, #line.getters))
      -- The font colour's alpha stays.
      if text.unitColor then
        local color = UnitColor(frame, unit)
        if color then
          local r, g, b = color:GetRGB()
          text:SetTextColor(r, g, b, text.color[4] or 1)
        else
          text:SetTextColor(unpack(text.color))
        end
      end
      -- A status shows at full health too; status flags aren't secret.
      if line.hidesAtFull then
        text:SetAlpha(StatusWord(unit) and text.alpha or UnitHealthPercent(unit, true, FadeCurve(text.alpha)))
      end
    end
  end
end

local BARS = { health = "Health", power = "Power" }

-- Builds the frame's font strings from its texts settings. Font strings are
-- kept and reused when texts are removed.
function ns.LayoutTexts(frame)
  local texts = frame.settings.texts
  -- A text on the power bar hides with it. A name-only plate hides the
  -- health bar but keeps its place, so texts on it stay where they were.
  local shown = { power = ns.ShowsBars(frame.settings) and frame.settings.showPower or false }
  frame.showsGroup = false
  for i, settings in ipairs(texts) do
    local text = frame.textStrings[i] or frame.textLayer:CreateFontString(nil, "OVERLAY")
    frame.textStrings[i] = text
    local point, bar, relativePoint, x, y = unpack(settings.anchor, 1, 5)
    text:ClearAllPoints()
    text:SetPoint(point, BARS[bar] and frame[BARS[bar]] or frame, relativePoint, x, y)
    text:SetFont(LSM:Fetch("font", settings.font), settings.fontSize,
      settings.fontOutline ~= "NONE" and settings.fontOutline or "")
    text:SetTextColor(unpack(settings.fontColor))
    -- The font string's alpha, unlike the colour's, also fades the shadow
    -- and colour escapes.
    text.alpha = settings.alpha or 1
    text:SetAlpha(text.alpha)
    text.color = settings.fontColor
    text.unitColor = settings.unitColor
    text.compiled = Compile(settings.codes)
    frame.showsGroup = frame.showsGroup or text.compiled.group
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(settings.fontShadow and 1 or 0, settings.fontShadow and -1 or 0)
    text:SetJustifyH(settings.justify)
    -- With a width, a line that doesn't fit ends in "..." instead of wrapping.
    -- A text on a bar stops at its far edge whatever its width (0 included);
    -- one on the frame can sit outside it, so 0 leaves it as wide as its text.
    local width = settings.width
    if BARS[bar] then
      local room = math.max(frame.settings.barWidth - math.abs(x), 1)
      width = (width > 0 and width < room) and width or room
    end
    text:SetWordWrap(false)
    text:SetWidth(width)
    text.abbreviation = ABBREVIATIONS[settings.abbreviateFrom]
    text.showSurnames = settings.showSurnames
    text.colors = text.colors or {}
    for _, key in ipairs(TEXT_COLORS) do
      text.colors[key] = Hex(unpack(ns.shared[key]))
    end
    text:SetShown(shown[bar] ~= false)
  end
  for i = #texts + 1, #frame.textStrings do
    frame.textStrings[i]:Hide()
  end
  frame.textCount = #texts
  ns.UpdateTexts(frame)
end
