-- Share: settings as text, for import and export.
--
-- A string is "SlopFrames:<format>:<addon version>:<kind>:<payload>". The
-- only kind is "config": every setting, imported in place of the current ones.
-- The addon version is the copy that exported it, so an older copy can name
-- the version to update to. In format 1 the payload is the JSON itself; from 2
-- on it is the JSON compressed (zlib) and Base64-encoded, a fraction of the
-- length, because pasting a long string into the game's edit box lags. Both
-- import. The JSON is the saved table (SlopFramesDB:
-- shared, nameplates, frames) with each anchor as named fields: a frame's
-- anchor has a hole where it attaches to the screen, which a JSON list can't
-- hold. Parsing uses C_EncodingUtil, so nothing pasted runs as code.
--
-- Import is strict: any unknown key or bad value rejects the whole string and
-- names the problem. Nothing is changed until a string has passed.

local addonName, ns = ...

local Share = {}
ns.Share = Share

local VERSION = 2
local ADDON_VERSION = C_AddOns.GetAddOnMetadata(addonName, "Version")

-- Validation ------------------------------------------------------------------
-- Each check takes the JSON value and its path ("frames.player.height") and
-- returns the value to save, or raises a problem with Fail.

local function Fail(path, message)
  error({ problem = path .. ": " .. message }, 0)
end

local function IsList(value)
  if type(value) ~= "table" then
    return false
  end
  local count = 0
  for _ in pairs(value) do
    count = count + 1
  end
  return count == #value
end

-- A JSON object. An empty one may come back as an empty list.
local function IsObject(value)
  return type(value) == "table" and not (IsList(value) and next(value))
end

local function Number(min, max)
  return function(value, path)
    if type(value) ~= "number" or value ~= value then
      Fail(path, "should be a number")
    end
    if value < min or value > max then
      Fail(path, ("should be between %s and %s"):format(min, max))
    end
    return value
  end
end

local function Boolean(value, path)
  if type(value) ~= "boolean" then
    Fail(path, "should be true or false")
  end
  return value
end

local function Set(...)
  local set = {}
  for _, value in ipairs({ ... }) do
    set[value] = true
  end
  return set
end

-- `values`: a set of the allowed strings.
local function OneOf(values)
  return function(value, path)
    if type(value) ~= "string" or not values[value] then
      Fail(path, ("%q isn't one of the allowed values"):format(tostring(value)))
    end
    return value
  end
end

-- The panel saves an opacity on every colour, so a 4th value is allowed
-- everywhere.
local function Color(value, path)
  if not IsList(value) or (#value ~= 3 and #value ~= 4) then
    Fail(path, "should be a color: [red, green, blue] or [red, green, blue, opacity], each 0 to 1")
  end
  local check = Number(0, 1)
  local color = {}
  for i, part in ipairs(value) do
    color[i] = check(part, ("%s[%d]"):format(path, i))
  end
  return color
end

-- A LibSharedMedia name. The importer may not have it: LSM:Fetch then falls
-- back to its default.
local function MediaName(value, path)
  if type(value) ~= "string" or value == "" then
    Fail(path, "should be a SharedMedia name")
  end
  return value
end

local function AbbreviateFrom(value, path)
  if value ~= 0 and value ~= 1000 and value ~= 10000 and value ~= 1000000 then
    Fail(path, "should be 0, 1000, 10000 or 1000000")
  end
  return value
end

-- A layout is anchored by a corner.
local CORNERS = Set("TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT")
local POINTS = Set("TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT")
local UNITS = Set(unpack(ns.UNITS))
local GROUPS = Set(unpack(ns.GROUPS))
local PLATES = ns.IS_PLATE

-- Saved: { point, second, relativePoint, x, y }. Shared: named fields, the
-- second called `second` and checked by `checkSecond`. `limit` bounds the
-- offsets, as the panel's sliders do.
local function Anchor(second, checkSecond, limit, shape)
  local point, offset = OneOf(POINTS), Number(-limit, limit)
  return function(value, path)
    if not IsObject(value) then
      Fail(path, "should be " .. shape)
    end
    for key in pairs(value) do
      if key ~= "point" and key ~= second and key ~= "relativePoint" and key ~= "x" and key ~= "y" then
        Fail(path, ("has a key SlopFrames doesn't know: %q"):format(tostring(key)))
      end
    end
    return {
      point(value.point, path .. ".point"),
      checkSecond(value[second], path .. "." .. second),
      point(value.relativePoint, path .. ".relativePoint"),
      offset(value.x, path .. ".x"),
      offset(value.y, path .. ".y"),
    }
  end
end

-- An indicator group's or the hit text's anchor: a point on a part of the
-- frame.
local PART_ANCHOR = Anchor("part", OneOf(Set("health", "power", "frame", "portrait")), 300,
  "{ point, part, relativePoint, x, y }")

-- Absent attaches the frame to the screen.
local function AttachTo(value, path)
  if value ~= nil then
    OneOf(UNITS)(value, path)
  end
  return value
end

-- Keys a text holds or takes from its frame, and the frame from All frames.
local TEXT_STYLE = {
  font = MediaName,
  fontSize = Number(6, 32),
  fontOutline = OneOf(Set("NONE", "OUTLINE", "THICKOUTLINE")),
  fontShadow = Boolean,
  abbreviateFrom = AbbreviateFrom,
  showSurnames = Boolean,
}

-- The rest of All frames' keys, which a frame can also hold.
local BAR_STYLE = {
  texture = MediaName,
  background = Color,
  healthColorBy = OneOf(Set("unit", "custom")),
  healthColor = Color,
  powerColorBy = OneOf(Set("power", "custom")),
  powerColor = Color,
  backdropColor = Color,
  borderSize = Number(0, 10),
  spacing = Number(0, 10),
}

-- All frames' keys for party and raid cells, which a layout can also hold.
local CELL_STYLE = {
  targetColor = Color,
  outOfRangeAlpha = Number(0, 1),
  offlineAlpha = Number(0, 1),
  mouseoverColor = Color,
}

-- All frames only: the global colours, and where the Raid and Large raid
-- layouts start (ValidateConfig checks they don't overlap).
local SHARED_ONLY = {
  tappedColor = Color,
  offlineColor = Color,
  feignColor = Color,
  hostileColor = Color,
  threatColor1 = Color,
  threatColor2 = Color,
  threatColor3 = Color,
  healColor = Color,
  shieldColor = Color,
  shieldOverflowColor = Color,
  otherHealColor = Color,
  overhealColor = Color,
  overhealLimit = Number(0.05, 1),
  fontColor = Color,
  levelColor = Color,
  eliteColor = Color,
  rareColor = Color,
  theyFlaggedColor = Color,
  unflaggedColor = Color,
  eliteBorderColor = Color,
  outOfCombatColor = Color,
  aggroBorderColor = Color,
  hitDamageColor = Color,
  hitHealColor = Color,
}
for _, entry in ipairs(ns.POWER) do
  SHARED_ONLY[entry.key] = Color
end

-- Checks every key of `value` against the spec tables; returns the saved form.
local function ValidateTable(value, path, ...)
  if not IsObject(value) then
    Fail(path, "should be a table of settings")
  end
  local specs = { ... }
  local result = {}
  for key, item in pairs(value) do
    local check
    for _, spec in ipairs(specs) do
      check = check or spec[key]
    end
    if not check then
      Fail(path, ("has a key SlopFrames doesn't know: %q"):format(tostring(key)))
    end
    result[key] = check(item, path .. "." .. key)
  end
  return result
end

local TEXT_ONLY = {
  codes = function(value, path)
    if type(value) ~= "string" then
      Fail(path, "should be a line of codes")
    end
    return value
  end,
  anchor = Anchor("bar", OneOf(Set("health", "power", "frame")), 300, "{ point, bar, relativePoint, x, y }"),
  justify = OneOf(Set("LEFT", "CENTER", "RIGHT")),
  width = Number(0, 600),
  -- Unit color, or Custom with the text's own colour.
  unitColor = Boolean,
  fontColor = Color,
  alpha = Number(0, 1),
}
-- A text has no fallback for these.
local TEXT_REQUIRED = { "codes", "anchor", "justify", "width" }

local function ValidateText(value, path)
  local text = ValidateTable(value, path, TEXT_ONLY, TEXT_STYLE)
  for _, key in ipairs(TEXT_REQUIRED) do
    if text[key] == nil then
      Fail(path, "needs " .. key)
    end
  end
  return text
end

-- An indicator group's icons: { combat = true, ... } (Indicators.lua KINDS).
local KIND_KEYS = {}
for _, kind in ipairs(ns.INDICATOR_KINDS) do
  KIND_KEYS[kind.key] = true
end

local function IconOrder(value, path)
  if not IsList(value) then
    Fail(path, "should be a list of icons, such as [\"leader\", \"combat\"]")
  end
  for i, key in ipairs(value) do
    if not KIND_KEYS[key] then
      Fail(("%s[%d]"):format(path, i), ("is an icon SlopFrames doesn't know: %q"):format(tostring(key)))
    end
  end
  return CopyTable(value)
end

local function IconSet(value, path)
  if not IsObject(value) then
    Fail(path, "should be a set of icons, such as { \"combat\": true }")
  end
  local icons = {}
  for key, on in pairs(value) do
    if not KIND_KEYS[key] then
      Fail(path, ("has an icon SlopFrames doesn't know: %q"):format(tostring(key)))
    end
    icons[key] = Boolean(on, path .. "." .. key) or nil
  end
  return icons
end

-- Keys left out take the group defaults.
local INDICATOR = {
  icons = IconSet,
  order = IconOrder,
  arrangement = OneOf(Set("row", "one")),
  growth = OneOf(Set("RIGHT", "LEFT", "UP", "DOWN", "CENTER", "CENTER_VERTICAL")),
  size = Number(6, 64),
  spacing = Number(0, 20),
  zoom = Number(0, 1),
  anchor = PART_ANCHOR,
  background = Boolean,
  backgroundColor = Color,
  backgroundSize = Number(6, 100),
}

local function Indicators(value, path)
  if not IsList(value) then
    Fail(path, "should be a list of indicator groups")
  end
  local list = {}
  for i, group in ipairs(value) do
    list[i] = ValidateTable(group, ("%s[%d]"):format(path, i), INDICATOR)
  end
  return list
end

local FRAME_ANCHOR = Anchor("attachTo", AttachTo, 2000, "{ point, relativePoint, x, y } with an optional attachTo")

-- A layout's pet column or per-owner pets. Saved: { point, relativePoint,
-- x, y }, the second a point on the player cells or the owner's cell.
-- Shared: named fields.
local function PetAnchor(value, path)
  local point, offset = OneOf(POINTS), Number(-600, 600)
  if not IsObject(value) then
    Fail(path, "should be { point, relativePoint, x, y }")
  end
  for key in pairs(value) do
    if key ~= "point" and key ~= "relativePoint" and key ~= "x" and key ~= "y" then
      Fail(path, ("has a key SlopFrames doesn't know: %q"):format(tostring(key)))
    end
  end
  return {
    point(value.point, path .. ".point"),
    point(value.relativePoint, path .. ".relativePoint"),
    offset(value.x, path .. ".x"),
    offset(value.y, path .. ".y"),
  }
end

local function Texts(value, path)
  if not IsList(value) then
    Fail(path, "should be a list of texts")
  end
  local texts = {}
  for i, text in ipairs(value) do
    texts[i] = ValidateText(text, ("%s[%d]"):format(path, i))
  end
  return texts
end

local FRAME_ONLY = {
  anchor = FRAME_ANCHOR,
  height = Number(8, 200),
  barWidth = Number(20, 600),
  powerHeight = Number(1, 100),
  showPower = Boolean,
  portrait = Boolean,
  classIcon = Boolean,
  portraitSide = OneOf(Set("LEFT", "RIGHT")),
  showThreat = Boolean,
  showDispel = Boolean,
  dispelGradient = Boolean,
  dispelGradientHeight = Number(4, 64),
  dispelGradientMidpoint = Number(0.1, 0.9),
  showElite = Boolean,
  showHitText = Boolean,
  hitTextSize = Number(6, 64),
  hitTextAnchor = PART_ANCHOR,
  indicators = Indicators,
  texts = Texts,
}

-- A party or raid layout's own keys. Its anchor's point is always TOPLEFT.
local GROUP_ONLY = {
  anchor = FRAME_ANCHOR,
  height = Number(8, 200),
  barWidth = Number(20, 600),
  powerHeight = Number(1, 100),
  showPower = Boolean,
  cellSpacing = Number(0, 20),
  showPlayer = Boolean,
  showPets = Boolean,
  petWidth = Number(10, 600),
  petHeight = Number(4, 200),
  petCount = Number(1, 40),
  petAnchor = PetAnchor,
  petVertical = Boolean,
  petMode = OneOf(Set("column", "owner")),
  ownerPetAnchor = PetAnchor,
  dispelGradient = Boolean,
  dispelGradientHeight = Number(4, 64),
  dispelGradientMidpoint = Number(0.1, 0.9),
  indicators = Indicators,
  texts = Texts,
}

-- Nameplates' keys beyond the style, which a type can also hold.
local PLATE_STYLE = {
  mouseoverColor = Color,
  targetColor = Color,
  plateY = Number(-100, 100),
  stackAbove = Number(0, 100),
  stackBelow = Number(0, 100),
}

-- Nameplates only: the font of Blizzard's friendly plates in
-- instances. Absent keeps Blizzard's.
local NAMEPLATES_ONLY = {
  instanceFont = MediaName,
  instanceFontOutline = OneOf(Set("NONE", "OUTLINE", "THICKOUTLINE")),
}

-- A nameplate type's own keys.
local PLATE_ONLY = {
  height = Number(4, 200),
  barWidth = Number(20, 600),
  powerHeight = Number(1, 100),
  showPower = Boolean,
  showHealth = Boolean,
  portrait = Boolean,
  classIcon = Boolean,
  portraitSide = OneOf(Set("LEFT", "RIGHT")),
  clickThrough = Boolean,
  showElite = Boolean,
  showOutOfCombat = Boolean,
  showAggro = Boolean,
  indicators = Indicators,
  texts = Texts,
}

-- Returns { shared = { ... }, nameplates = { ... }, frames = { [unit] =
-- { ... } } }, every frame present. A table left out is empty: all
-- defaults.
local function ValidateConfig(value)
  if not IsObject(value) then
    Fail("config", "should be a table with shared and frames")
  end
  for key in pairs(value) do
    if key ~= "shared" and key ~= "nameplates" and key ~= "frames" then
      Fail("config", ("has a key SlopFrames doesn't know: %q"):format(tostring(key)))
    end
  end
  local config = { shared = {}, nameplates = {}, frames = {} }
  if value.shared ~= nil then
    config.shared = ValidateTable(value.shared, "shared", BAR_STYLE, TEXT_STYLE, CELL_STYLE, SHARED_ONLY)
  end
  if value.nameplates ~= nil then
    config.nameplates = ValidateTable(value.nameplates, "nameplates", BAR_STYLE, TEXT_STYLE, PLATE_STYLE, NAMEPLATES_ONLY)
  end
  local frames = value.frames or {}
  if not IsObject(frames) then
    Fail("frames", "should be a table of frames by unit")
  end
  for unit, frame in pairs(frames) do
    local path = "frames." .. unit
    if UNITS[unit] then
      config.frames[unit] = ValidateTable(frame, path, FRAME_ONLY, BAR_STYLE, TEXT_STYLE)
    elseif GROUPS[unit] then
      config.frames[unit] = ValidateTable(frame, path, GROUP_ONLY, BAR_STYLE, TEXT_STYLE, CELL_STYLE)
      local anchor = config.frames[unit].anchor
      if anchor and not CORNERS[anchor[1]] then
        Fail(path .. ".anchor.point", "should be a corner: TOPLEFT, TOPRIGHT, BOTTOMLEFT or BOTTOMRIGHT")
      end
    elseif PLATES[unit] then
      config.frames[unit] = ValidateTable(frame, path, PLATE_ONLY, BAR_STYLE, TEXT_STYLE, PLATE_STYLE)
    else
      Fail("frames", ("has a frame SlopFrames doesn't know: %q"):format(tostring(unit)))
    end
  end
  for _, unit in ipairs(ns.KEYS) do
    config.frames[unit] = config.frames[unit] or {}
  end
  return config
end

-- Export ------------------------------------------------------------------------
-- The saved form turned into the shared form: copies, so nothing saved changes.

-- The saved keys the spec tables know (pairs reads raw keys, not the
-- metatable's fallbacks). A key import wouldn't take stays out, so every
-- export imports.
local function Copy(saved, ...)
  local result = {}
  for key, value in pairs(saved) do
    for _, spec in ipairs({ ... }) do
      if spec[key] then
        result[key] = type(value) == "table" and CopyTable(value) or value
        break
      end
    end
  end
  return result
end

local function NamedAnchor(anchor, second)
  local point, other, relativePoint, x, y = unpack(anchor, 1, 5)
  return { point = point, [second] = other, relativePoint = relativePoint, x = x, y = y }
end

local function ExportFrame(unit, saved)
  local frame
  if PLATES[unit] then
    frame = Copy(saved, PLATE_ONLY, BAR_STYLE, TEXT_STYLE, PLATE_STYLE)
  elseif GROUPS[unit] then
    frame = Copy(saved, GROUP_ONLY, BAR_STYLE, TEXT_STYLE, CELL_STYLE)
    for _, key in ipairs({ "petAnchor", "ownerPetAnchor" }) do
      if frame[key] then
        local point, relativePoint, x, y = unpack(frame[key], 1, 4)
        frame[key] = { point = point, relativePoint = relativePoint, x = x, y = y }
      end
    end
  else
    frame = Copy(saved, FRAME_ONLY, BAR_STYLE, TEXT_STYLE)
  end
  if frame.anchor then
    frame.anchor = NamedAnchor(frame.anchor, "attachTo")
  end
  if frame.hitTextAnchor then
    frame.hitTextAnchor = NamedAnchor(frame.hitTextAnchor, "part")
  end
  if frame.indicators then
    frame.indicators = {}
    for i, group in ipairs(saved.indicators) do
      local copy = Copy(group, INDICATOR)
      if copy.anchor then
        copy.anchor = NamedAnchor(copy.anchor, "part")
      end
      frame.indicators[i] = copy
    end
  end
  if frame.texts then
    frame.texts = {}
    for i, text in ipairs(saved.texts) do
      local copy = Copy(text, TEXT_ONLY, TEXT_STYLE)
      if copy.anchor then
        copy.anchor = NamedAnchor(copy.anchor, "bar")
      end
      frame.texts[i] = copy
    end
  end
  return frame
end

-- Frames with nothing changed are left out, and so is Nameplates.
function Share.Export()
  local frames = {}
  for _, unit in ipairs(ns.KEYS) do
    local frame = ExportFrame(unit, ns.settings[unit])
    if next(frame) then
      frames[unit] = frame
    end
  end
  local config = { shared = Copy(ns.shared, BAR_STYLE, TEXT_STYLE, CELL_STYLE, SHARED_ONLY), frames = frames }
  local nameplates = Copy(ns.nameplates, BAR_STYLE, TEXT_STYLE, PLATE_STYLE, NAMEPLATES_ONLY)
  if next(nameplates) then
    config.nameplates = nameplates
  end
  -- The zlib wrapper's checksum lets import tell a cut-off paste from a whole one.
  local json = C_EncodingUtil.SerializeJSON(config)
  local packed = C_EncodingUtil.EncodeBase64(C_EncodingUtil.CompressString(json, Enum.CompressionMethod.Zlib))
  return ("SlopFrames:%d:%s:config:%s"):format(VERSION, ADDON_VERSION, packed)
end

-- Import ------------------------------------------------------------------------

local function Unpack(payload)
  return C_EncodingUtil.DecompressString(C_EncodingUtil.DecodeBase64((payload:gsub("%s", ""))),
    Enum.CompressionMethod.Zlib)
end

-- Returns a string's format, addon version (nil when it's not a plain
-- version, since it's shown to the player), kind and payload. Kind and
-- payload are nil for a format this copy doesn't know.
local function Parse(text)
  local format, rest = text:match("^SlopFrames:(%d+):(.*)$")
  format = tonumber(format)
  if not format then
    return nil
  end
  local version = rest:match("^([%w%.%-]+):")
  rest = rest:match("^[^:]*:(.*)$") or ""
  if format > VERSION then
    return format, version
  end
  local kind, json = rest:match("^(%a+):(.*)$")
  return format, version, kind, json
end

-- Whether dotted version `a` is later than `b`.
local function IsLater(a, b)
  local parts = {}
  for number in b:gmatch("%d+") do
    parts[#parts + 1] = tonumber(number)
  end
  local i = 0
  for number in a:gmatch("%d+") do
    i = i + 1
    local mine = parts[i] or 0
    if tonumber(number) ~= mine then
      return tonumber(number) > mine
    end
  end
  return false
end

-- `message`, plus a suggestion to update when the string is from a later
-- SlopFrames than this one.
local function WithVersion(message, version)
  if not (version and IsLater(version, ADDON_VERSION)) then
    return message
  end
  local hint = "%s. This import is from SlopFrames %s and you have %s. Updating may fix it."
  return hint:format(message, version, ADDON_VERSION)
end

-- Returns the saved form of a config string (ValidateConfig), or nil and a
-- message.
function Share.Import(text)
  text = strtrim(text or "")
  if text == "" then
    return nil, "Nothing pasted"
  end
  local format, version, kind, json = Parse(text)
  if format and format > VERSION then
    if version then
      local newer = "This import is from SlopFrames %s and you have %s. Update SlopFrames to import it."
      return nil, newer:format(version, ADDON_VERSION)
    end
    return nil, "This import is from a newer version of SlopFrames. Update SlopFrames to import it."
  end
  if not kind then
    return nil, "This isn't a SlopFrames import. It should start with \"SlopFrames:\"."
  end
  if kind ~= "config" then
    return nil, WithVersion(("Unknown kind of import: %q"):format(kind), version)
  end
  if format >= 2 then
    local unpacked, unpackedJSON = pcall(Unpack, json)
    if not unpacked or not unpackedJSON then
      return nil, "This import is cut off or changed. Copy it again in full."
    end
    json = unpackedJSON
  end
  local parsed, value = pcall(C_EncodingUtil.DeserializeJSON, json)
  if not parsed or value == nil then
    return nil, "The part after the prefix isn't valid JSON"
  end
  local ok, result = pcall(ValidateConfig, value)
  if not ok then
    if type(result) == "table" and result.problem then
      return nil, "Not imported. " .. WithVersion(result.problem, version)
    end
    error(result, 0)
  end
  return result
end
