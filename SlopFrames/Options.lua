-- The settings panel (/slopframes): an AceConfigDialog window with a
-- "Colors" page for the global colours, an "All frames" page for the shared
-- style, a page per frame and layout and,
-- under each, a page per text. "Nameplates" holds the nameplates' shared
-- style, with a page per nameplate type under it.

local addonName, ns = ...
local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")
local LSM = LibStub("LibSharedMedia-3.0")

local POINTS = {
  TOPLEFT = "Top left", TOP = "Top", TOPRIGHT = "Top right",
  LEFT = "Left", CENTER = "Center", RIGHT = "Right",
  BOTTOMLEFT = "Bottom left", BOTTOM = "Bottom", BOTTOMRIGHT = "Bottom right",
}
-- Reading order, as on the frame.
local POINT_ORDER = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
local SIDES = { LEFT = "Left", RIGHT = "Right" }
local ALIGNS = { LEFT = "Left", CENTER = "Center", RIGHT = "Right" }
local OUTLINES = { NONE = "None", OUTLINE = "Outline", THICKOUTLINE = "Thick outline" }
local BARS = { health = "Health bar", power = "Power bar", frame = "Frame" }
-- The parts an indicator group or the hit text can anchor to; cells have no
-- portrait.
local PARTS = { health = "Health bar", power = "Power bar", frame = "Frame", portrait = "Portrait" }
local PET_MODES = { column = "Column", owner = "Per owner" }

local function Break(order)
  return { type = "description", order = order, name = "", width = "full" }
end

-- LibSharedMedia names of one kind, as dropdown values and their order.
local function Media(kind)
  return {
    values = function()
      local values = {}
      for _, name in ipairs(LSM:List(kind)) do
        values[name] = name
      end
      return values
    end,
    sorting = function() return LSM:List(kind) end,
  }
end

-- Pages ------------------------------------------------------------------------
-- A page is { read, write, hint, apply }: read and write return the table the
-- page shows and the one it changes (a frame's texts are copied on their
-- first change), hint is set where values fall back to another page, and
-- apply redraws what the page changes.

local function SharedPage()
  return {
    read = function() return ns.shared end,
    write = function() return ns.shared end,
    apply = function() ns.Apply() end,
  }
end

-- Nameplates: its values fall back to All frames.
local function PlatesSharedPage()
  return {
    read = function() return ns.nameplates end,
    write = function() return ns.nameplates end,
    hint = "Right click to reset to All frames' value",
    apply = function() ns.Apply("nameplates") end,
  }
end

-- A frame, layout or nameplate type. Nameplate types fall back to
-- Nameplates.
local function FramePageContext(unit)
  return {
    read = function() return ns.settings[unit] end,
    write = function() return ns.settings[unit] end,
    hint = ns.IS_PLATE[unit] and "Right click to reset to Nameplates' value"
        or "Right click to reset to All frames' value",
    apply = function() ns.Apply(unit) end,
  }
end

-- A page's path in the tree, for AceConfigDialog:SelectGroup: nameplate
-- types sit under Nameplates.
local function PagePath(unit, ...)
  if ns.IS_PLATE[unit] then
    return "nameplates", unit, ...
  end
  return unit, ...
end

local function TextPageContext(unit, index)
  return {
    read = function() return ns.settings[unit].texts[index] end,
    write = function() return ns.OwnTexts(unit)[index] end,
    hint = "Right click to reset to the frame's value",
    apply = function() ns.Apply(unit) end,
  }
end

-- A control on one of the page's own keys.
local function Plain(option, page, key)
  option.get = option.get or function() return page.read()[key] end
  option.set = option.set or function(_, value)
    page.write()[key] = value
    page.apply()
  end
  return option
end

-- A control on a key that falls back to another page. Where it does, an
-- asterisk marks the page's own values and right-click clears them. The
-- asterisk contrasts with the label: yellow after a checkbox's or colour
-- swatch's white label, white after the yellow label above the others.
local function Inherited(option, page, key)
  local name, desc = option.name, option.desc
  local mark = (option.type == "toggle" or option.type == "color") and "|cffffd100*|r" or "|cffffffff*|r"
  local function Owns()
    return page.hint ~= nil and rawget(page.read(), key) ~= nil
  end
  option.name = function() return Owns() and name .. mark or name end
  option.desc = function()
    if Owns() then
      return desc and desc .. "\n\n" .. page.hint .. "." or page.hint
    end
    return desc
  end
  if page.hint then
    -- `arg` is the one free-form field AceConfig allows on an option;
    -- OnRightClick looks for `reset` in it.
    option.arg = {
      reset = function()
        if Owns() then
          page.write()[key] = nil
          page.apply()
          ns.Refresh()
        end
      end,
    }
  end
  return Plain(option, page, key)
end

local function Color(page, key, order, name, hasAlpha, desc)
  return Inherited({
    type = "color", order = order, width = 1.5, name = name, hasAlpha = hasAlpha, desc = desc,
    get = function() return unpack(page.read()[key]) end,
    set = function(_, r, g, b, a)
      page.write()[key] = { r, g, b, a }
      page.apply()
    end,
  }, page, key)
end

-- Groups -----------------------------------------------------------------------

-- What a bar's colour follows; its custom colour shows only with Custom.
local function BarsGroup(page, order)
  local texture = Media("statusbar")
  local function NotCustom(key)
    return function() return page.read()[key] ~= "custom" end
  end
  local healthColor = Color(page, "healthColor", 4, "Custom health color")
  healthColor.hidden = NotCustom("healthColorBy")
  local powerColor = Color(page, "powerColor", 5, "Custom power color")
  powerColor.hidden = NotCustom("powerColorBy")
  return {
    type = "group", inline = true, order = order, name = "Bars",
    args = {
      texture = Inherited({
        type = "select", order = 1, name = "Texture", values = texture.values, sorting = texture.sorting,
      }, page, "texture"),
      break1 = Break(1.9),
      healthColorBy = Inherited({
        type = "select", order = 2, name = "Health color",
        values = { unit = "Unit color", custom = "Custom" }, sorting = { "unit", "custom" },
        desc = "Colors this bar by class or reaction, or in your custom color",
      }, page, "healthColorBy"),
      powerColorBy = Inherited({
        type = "select", order = 3, name = "Power color",
        values = { power = "Power type", custom = "Custom" }, sorting = { "power", "custom" },
      }, page, "powerColorBy"),
      break2 = Break(3.9),
      healthColor = healthColor,
      powerColor = powerColor,
      break3 = Break(5.9),
      background = Color(page, "background", 6, "Background", true),
      break4 = Break(6.9),
    },
  }
end

-- Global colour groups, on the Colors page -------------------------------------

local function UnitColorGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Unit color",
    args = {
      tappedColor = Color(page, "tappedColor", 1, "Tapped", false, "Colors a mob someone else tagged"),
      offlineColor = Color(page, "offlineColor", 2, "Offline", false, "Colors an offline player"),
      break1 = Break(2.9),
      feignColor = Color(page, "feignColor", 3, "Feign death", false, "Colors a player feigning death"),
      break2 = Break(3.9),
    },
  }
end

local function HealsGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Heals and shields",
    args = {
      healColor = Color(page, "healColor", 1, "Your heals", true),
      otherHealColor = Color(page, "otherHealColor", 2, "Others' heals", true),
      break1 = Break(2.9),
      shieldColor = Color(page, "shieldColor", 3, "Shields", true),
      shieldOverflowColor = Color(page, "shieldOverflowColor", 4, "Shield overflow", true, "Colors the line at the end of the health bar when shields are larger than the missing health"),
      break2 = Break(4.9),
      overhealColor = Color(page, "overhealColor", 5, "Overheal", false, "Colors the line at the end of the health bar when incoming heals pass the overheal threshold"),
      break3 = Break(5.9),
      overhealLimit = Inherited({
        type = "range", order = 6, name = "Overheal threshold", min = 0.05, max = 1, step = 0.05, isPercent = true,
        desc = "Sets how far past full health incoming heals go before they show as an overheal",
      }, page, "overhealLimit"),
      break4 = Break(6.9),
    },
  }
end

local function BackdropGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Backdrop",
    args = {
      borderSize = Inherited({ type = "range", order = 1, name = "Border size", min = 0, max = 10, step = 1 }, page, "borderSize"),
      spacing = Inherited({
        type = "range", order = 2, name = "Spacing", min = 0, max = 10, step = 1,
        desc = "Sets the gap between the portrait, the health bar and the power bar",
      }, page, "spacing"),
      break1 = Break(2.9),
      backdropColor = Inherited({
        type = "color", order = 3, width = 1.5, name = "Color", hasAlpha = true,
        desc = "Colors the border and the gaps",
        get = function() return unpack(page.read().backdropColor) end,
        set = function(_, r, g, b, a)
          page.write().backdropColor = { r, g, b, a }
          page.apply()
        end,
      }, page, "backdropColor"),
      break2 = Break(3.9),
    },
  }
end

-- The dispel gradient's controls in a frame's or layout's Backdrop group:
-- the toggle at toggleOrder, then a row of its sliders. whose is whose
-- health bar it colours. Off, where given, says the frame's dispel border
-- is off, which hides the gradient too.
local function DispelGradientArgs(args, page, toggleOrder, whose, Off)
  local function NoGradient()
    return Off and Off() or not page.read().dispelGradient
  end
  args.dispelGradient = Plain({
    type = "toggle", order = toggleOrder, width = 1.5, name = "Dispel gradient", disabled = Off,
    desc = ("Colors the top of %s health bar by debuff type while its unit has a magic, curse, disease or poison debuff"):format(whose),
  }, page, "dispelGradient")
  args.breakGradient = Break(5.9)
  args.dispelGradientHeight = Plain({
    type = "range", order = 6, name = "Gradient height", min = 4, max = 64, step = 1, disabled = NoGradient,
    desc = "Sets how far down the health bar the dispel gradient reaches, in pixels",
  }, page, "dispelGradientHeight")
  args.dispelGradientMidpoint = Plain({
    type = "range", order = 6.1, name = "Gradient midpoint", min = 0.1, max = 0.9, step = 0.01, isPercent = true,
    disabled = NoGradient,
    desc = "Sets how far down the dispel gradient fades to half strength",
  }, page, "dispelGradientMidpoint")
  args.breakGradientSize = Break(6.9)
end

local function PowerGroup(page, order)
  local args = {}
  for i, entry in ipairs(ns.POWER) do
    args[entry.key] = Color(page, entry.key, i, entry.name)
    if i % 2 == 0 then
      args["break" .. i] = Break(i + 0.5)
    end
  end
  return { type = "group", inline = true, order = order, name = "Power colors", args = args }
end

local function FontGroup(page, order)
  local font = Media("font")
  return {
    type = "group", inline = true, order = order, name = "Font",
    args = {
      font = Inherited({
        type = "select", order = 1, name = "Font", values = font.values, sorting = font.sorting,
      }, page, "font"),
      fontSize = Inherited({ type = "range", order = 2, name = "Size", min = 6, max = 32, step = 1 }, page, "fontSize"),
      fontOutline = Inherited({
        type = "select", order = 3, name = "Outline", values = OUTLINES,
        sorting = { "NONE", "OUTLINE", "THICKOUTLINE" },
      }, page, "fontOutline"),
      break1 = Break(3.9),
      fontShadow = Inherited({ type = "toggle", order = 5, width = 1.5, name = "Shadow" }, page, "fontShadow"),
      break3 = Break(5.9),
    },
  }
end

-- Keys are strings: abbreviateFrom is a number.
local ABBREVIATE_FROM = {
  ["0"] = "Never",
  ["1000"] = "From 1,000 (1.2k)",
  ["10000"] = "From 10,000 (10.8k)",
  ["1000000"] = "From 1,000,000 (1.2m)",
}

local function AbbreviateFrom(page, order)
  return Inherited({
    type = "select", order = order, name = "Shorten numbers", values = ABBREVIATE_FROM,
    sorting = { "0", "1000", "10000", "1000000" },
    get = function() return tostring(page.read().abbreviateFrom) end,
    set = function(_, value)
      page.write().abbreviateFrom = tonumber(value)
      page.apply()
    end,
  }, page, "abbreviateFrom")
end

-- Global: the default text colour and the colours codes print in.
local function TextColorsGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Text colors",
    args = {
      fontColor = Color(page, "fontColor", 1, "Default color", false, "Colors the texts set to Default"),
      break1 = Break(1.9),
      levelColor = Color(page, "levelColor", 2, "Level color", false, "Colors the level of units you can't attack"),
      break2 = Break(2.9),
      eliteColor = Color(page, "eliteColor", 3, "Elite color"),
      rareColor = Color(page, "rareColor", 4, "Rare color", false, "Colors rare and rare elite classifications"),
      break3 = Break(4.9),
    },
  }
end

-- What codes print: number shortening and surnames. On a text page these
-- sit in its Text group.
local function CodeOptions(page, args, order)
  args.abbreviateFrom = AbbreviateFrom(page, order)
  args.breakCodes1 = Break(order + 0.1)
  args.showSurnames = Inherited({
    type = "toggle", order = order + 0.7, width = 1.5, name = "Show surnames",
    desc = "Adds the surname to [name]",
  }, page, "showSurnames")
  args.breakCodes3 = Break(order + 0.8)
  return args
end

local function CodesGroup(page, order)
  return { type = "group", inline = true, order = order, name = "Codes", args = CodeOptions(page, {}, 1) }
end

-- Party and raid cells only: on All frames and the layout pages.
local function CellsGroup(page, order)
  local function Opacity(key, sliderOrder, name)
    return Inherited({
      type = "range", order = sliderOrder, name = name, min = 0, max = 1, step = 0.01, isPercent = true,
    }, page, key)
  end
  return {
    type = "group", inline = true, order = order, name = "Party and raid cells",
    args = {
      targetColor = Color(page, "targetColor", 1, "Target border", true, "Colors the border of the member you target"),
      mouseoverColor = Color(page, "mouseoverColor", 2, "Mouseover", true, "Covers the cell under the mouse"),
      break1 = Break(2.9),
      outOfRangeAlpha = Opacity("outOfRangeAlpha", 4, "Out of range opacity"),
      offlineAlpha = Opacity("offlineAlpha", 5, "Offline opacity"),
      break3 = Break(5.9),
    },
  }
end

-- Global: the cells' hostile health and threat ring.
local function CellColorsGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Party and raid cells",
    args = {
      hostileColor = Color(page, "hostileColor", 1, "Hostile", false, "Colors the health of members you can attack"),
      break1 = Break(1.9),
    },
  }
end

local function ThreatGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Threat border",
    args = {
      threatColor1 = Color(page, "threatColor1", 1, "Higher than the tank", true),
      threatColor2 = Color(page, "threatColor2", 2, "Tanking, not top threat", true),
      break1 = Break(2.9),
      threatColor3 = Color(page, "threatColor3", 3, "Tanking", true),
      break2 = Break(3.9),
    },
  }
end

-- Global: the border of an enemy-faction player's plate while they're
-- flagged for PvP.
local function PvPGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "PvP border on enemy players",
    args = {
      theyFlaggedColor = Color(page, "theyFlaggedColor", 1, "They're flagged, you aren't"),
      unflaggedColor = Color(page, "unflaggedColor", 2, "They aren't flagged"),
      break1 = Break(2.9),
    },
  }
end

-- Global: the border of a frame or plate with showElite while its unit is
-- elite.
local function EliteGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Elite border",
    args = {
      eliteBorderColor = Color(page, "eliteBorderColor", 1, "Color"),
      break1 = Break(1.9),
    },
  }
end

-- Global: the health of a hostile NPC out of combat, on an enemy NPC plate
-- with showOutOfCombat, and the border of one targeting you, with showAggro.
local function OutOfCombatGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Enemy NPC nameplates",
    args = {
      outOfCombatColor = Color(page, "outOfCombatColor", 1, "Out of combat", false, "Colors the health of hostile NPCs that aren't in combat while you are"),
      aggroBorderColor = Color(page, "aggroBorderColor", 2, "Aggro border", false, "Colors the border of NPCs that are targeting you while you're in a group"),
      break1 = Break(2.9),
    },
  }
end

-- Global: the hit text's colours (HitText.lua).
local function HitColorsGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Hit text",
    args = {
      hitDamageColor = Color(page, "hitDamageColor", 1, "Damage"),
      hitHealColor = Color(page, "hitHealColor", 2, "Heals"),
      break1 = Break(2.9),
    },
  }
end

-- The elite border's toggle, in a frame's or an NPC plate type's Backdrop
-- group.
local function EliteToggle(page, order, thing)
  return Plain({
    type = "toggle", order = order, width = 1.5, name = "Elite border",
    desc = ("Colors this %s's border while its unit is elite"):format(thing),
  }, page, "showElite")
end

-- One slot of an anchor table on the page (key "anchor" unless given),
-- which is replaced whole.
local function AnchorField(page, slot, key)
  key = key or "anchor"
  return function()
    return page.read()[key][slot]
  end, function(_, value)
    local settings = page.write()
    local anchor = { unpack(settings[key], 1, 5) }
    anchor[slot] = value
    settings[key] = anchor
    page.apply()
  end
end

local function AnchorPoint(page, slot, order, name, desc, key)
  local get, set = AnchorField(page, slot, key)
  return {
    type = "select", order = order, name = name, desc = desc,
    values = POINTS, sorting = POINT_ORDER, get = get, set = set,
  }
end

local function AnchorRange(page, slot, order, name, desc, limit, softLimit, key)
  local get, set = AnchorField(page, slot, key)
  return {
    type = "range", order = order, name = name, desc = desc,
    min = -limit, max = limit, softMin = -softLimit, softMax = softLimit, step = 1, get = get, set = set,
  }
end

-- A frame's hit text (HitText.lua): on or off, its size and its anchor, a
-- part of the frame as an indicator group's. The anchor is hitTextAnchor.
local function HitTextGroup(page, order)
  local key = "hitTextAnchor"
  local function Part()
    return page.read()[key][2]
  end
  local function Off()
    return not page.read().showHitText
  end
  local sorting = { "health", "power", "frame", "portrait" }
  local values = {}
  for _, part in ipairs(sorting) do
    values[part] = PARTS[part]
  end
  local partGet, partSet = AnchorField(page, 2, key)
  local function Disabled(option)
    option.disabled = Off
    return option
  end
  return {
    type = "group", inline = true, order = order, name = "Hit text",
    args = {
      showHitText = Plain({
        type = "toggle", order = 1, width = 1.5, name = "Show hit text",
        desc = "Shows the damage this frame's unit takes and the heals it receives as a number that fades out",
      }, page, "showHitText"),
      break1 = Break(1.9),
      hitTextSize = Disabled(Plain({
        type = "range", order = 2, name = "Size", min = 6, max = 64, step = 1,
        desc = "Sets the font size of this hit text. Critical hits show at one and a half times this size.",
      }, page, "hitTextSize")),
      part = Disabled({
        type = "select", order = 3, name = "Anchor to", values = values, sorting = sorting, get = partGet, set = partSet,
      }),
      break2 = Break(3.9),
      point = Disabled(AnchorPoint(page, 1, 4, "Text's point", "The point on this hit text that's attached", key)),
      relativePoint = Disabled(AnchorPoint(page, 3, 5,
        function()
          local part = Part()
          return part == "frame" and "To the frame's" or part == "portrait" and "To the portrait's" or "To the bar's"
        end,
        "The point this hit text attaches to", key)),
      break3 = Break(5.9),
      x = Disabled(AnchorRange(page, 4, 6, "X", "Moves this hit text right (positive) or left (negative), in pixels", 300, 100, key)),
      y = Disabled(AnchorRange(page, 5, 7, "Y", "Moves this hit text up (positive) or down (negative), in pixels", 300, 100, key)),
      break4 = Break(7.9),
    },
  }
end

-- Text pages -------------------------------------------------------------------

local Invalidate

local function CodesHelp()
  local codes = {}
  for i, code in ipairs(ns.CODE_NAMES) do
    codes[i] = "[" .. code .. "]"
  end
  local affixes = "Text in parentheses inside a code, as in [( )shortClassification], shows only when the code shows"
  return "Codes: " .. table.concat(codes, " ") .. "\n\n" .. affixes
end

local function TextPage(unit, index)
  local page = TextPageContext(unit, index)
  local function OnFrame()
    return page.read().anchor[2] == "frame"
  end
  return {
    type = "group", order = 100 + index,
    name = function()
      local codes = page.read().codes
      return "Text: " .. (codes ~= "" and codes or "empty")
    end,
    args = {
      text = {
        type = "group", inline = true, order = 1, name = "Text",
        args = CodeOptions(page, {
          codes = Plain({ type = "input", order = 1, width = "full", name = "Codes" }, page, "codes"),
          help = { type = "description", order = 2, width = "full", name = CodesHelp() },
        }, 3),
      },
      position = {
        type = "group", inline = true, order = 2, name = "Position",
        args = {
          bar = (function()
            local get, set = AnchorField(page, 2)
            return {
              type = "select", order = 1, name = "Anchor to", values = BARS,
              sorting = { "health", "power", "frame" }, get = get, set = set,
            }
          end)(),
          break1 = Break(1.9),
          point = AnchorPoint(page, 1, 2, "Text's point", "The point on this text that's attached"),
          relativePoint = AnchorPoint(page, 3, 3,
            function() return OnFrame() and "To the frame's" or "To the bar's" end,
            function()
              return OnFrame() and "The point on the frame this text attaches to"
                  or "The point on the bar this text attaches to"
            end),
          break2 = Break(3.9),
          x = AnchorRange(page, 4, 4, "X", "Moves this text right (positive) or left (negative), in pixels", 300, 100),
          y = AnchorRange(page, 5, 5, "Y", "Moves this text up (positive) or down (negative), in pixels", 300, 100),
          break3 = Break(5.9),
          justify = Plain({
            type = "select", order = 6, name = "Alignment", values = ALIGNS, sorting = { "LEFT", "CENTER", "RIGHT" },
          }, page, "justify"),
          width = Plain({
            type = "range", order = 7, name = "Width", min = 0, max = 600, step = 1,
            desc = "Ends this text in \"...\" past this many pixels. On a bar it also stops at the bar's edge.",
          }, page, "width"),
          break4 = Break(7.9),
        },
      },
      font = (function()
        local group = FontGroup(page, 3)
        -- Default: no colour of its own, so fontColor falls back to the
        -- global one. Unit color: unitColor. Custom: its own fontColor.
        local function ColorBy()
          local text = page.read()
          if text.unitColor then
            return "unit"
          end
          return rawget(text, "fontColor") and "custom" or "default"
        end
        group.args.colorBy = {
          type = "select", order = 4, name = "Color",
          values = { default = "Default", unit = "Unit color", custom = "Custom" },
          sorting = { "default", "unit", "custom" },
          desc = "Colors this text in the default color, by class or reaction, or in your custom color",
          get = ColorBy,
          set = function(_, value)
            local text = page.write()
            -- Custom starts from the color the text shows now.
            local color = text.fontColor
            text.unitColor = value == "unit" or nil
            text.fontColor = value == "custom" and { unpack(color) } or nil
            page.apply()
          end,
        }
        group.args.alpha = Plain({
          type = "range", order = 4.1, name = "Opacity", min = 0, max = 1, step = 0.01, isPercent = true,
          get = function() return page.read().alpha or 1 end,
          set = function(_, value)
            page.write().alpha = value < 1 and value or nil
            page.apply()
          end,
        }, page, "alpha")
        group.args.break2 = Break(4.5)
        group.args.fontColor = {
          type = "color", order = 4.6, width = 1.5, name = "Custom color",
          hidden = function() return ColorBy() ~= "custom" end,
          get = function() return unpack(page.read().fontColor) end,
          set = function(_, r, g, b)
            page.write().fontColor = { r, g, b }
            page.apply()
          end,
        }
        group.args.breakColor = Break(4.9)
        return group
      end)(),
      delete = {
        type = "execute", order = 10, name = "Delete text", confirm = true, confirmText = "Delete this text?",
        func = function()
          table.remove(ns.OwnTexts(unit), index)
          Invalidate()
          ns.Apply(unit)
          AceConfigDialog:SelectGroup(addonName, PagePath(unit))
        end,
      },
    },
  }
end

-- The "Add text" button and a page per text, under the frame's page.
local function TextArgs(unit, args, order)
  args.addText = {
    type = "execute", order = order, name = "Add text",
    func = function()
      local index = ns.AddText(unit)
      Invalidate()
      ns.Apply(unit)
      AceConfigDialog:SelectGroup(addonName, PagePath(unit, "t" .. index))
    end,
  }
  for index in ipairs(ns.settings[unit].texts) do
    args["t" .. index] = TextPage(unit, index)
  end
  return args
end

-- Indicator pages ----------------------------------------------------------------

local GROWTHS = {
  RIGHT = "Right", LEFT = "Left", UP = "Up", DOWN = "Down",
  CENTER = "Centered", CENTER_VERTICAL = "Centered (vertical)",
}
local GROWTH_ORDER = { "RIGHT", "LEFT", "UP", "DOWN", "CENTER", "CENTER_VERTICAL" }
local ARRANGEMENTS = { row = "Row", one = "One at a time" }
-- The icons' names and toggle tooltips, by Indicators.lua's kind keys.
local KIND_NAMES = {
  combat = { "Combat", "Shows an icon while the unit is a player in combat" },
  resting = { "Resting", "Shows an icon on you while you're resting" },
  leader = { "Leader", "Shows an icon on the group leader" },
  tank = { "Tank", "Shows an icon on a group member whose role is tank or who is a Main Tank" },
  ready = { "Ready check", "Shows a group member's ready check answer until 10 seconds after the check ends" },
  res = { "Resurrection", "Shows an icon on a group member while someone casts a resurrection on them. The icon turns green when the cast ends and stays until they come back to life, release or 60 seconds pass." },
  pvp = { "PvP", "Shows a faction or free-for-all icon while the unit is flagged for PvP" },
  marker = { "Raid marker", "Shows the unit's raid marker" },
  quest = { "Quest", "Shows an icon on a unit you need for an unfinished quest objective" },
}
local function IndicatorPage(unit, index)
  local page = {
    read = function() return ns.settings[unit].indicators[index] end,
    write = function() return ns.OwnIndicators(unit)[index] end,
    apply = function() ns.Apply(unit) end,
  }
  local hasPortrait = not tContains(ns.GROUPS, unit)
  local function Part()
    return page.read().anchor[2]
  end
  local function NoBackground()
    return not page.read().background
  end

  local icons = { type = "group", inline = true, order = 1, name = "Icons", args = {} }
  for i, kind in ipairs(ns.INDICATOR_KINDS) do
    local key = kind.key
    local name, desc = unpack(KIND_NAMES[key])
    -- Two toggles per row.
    icons.args[key] = {
      type = "toggle", order = i, width = 1.5, name = name, desc = desc,
      get = function() return page.read().icons[key] == true end,
      set = function(_, value)
        local group = page.write()
        -- Replaced whole: an unedited group's set is the defaults'.
        local set = CopyTable(group.icons)
        set[key] = value or nil
        group.icons = set
        page.apply()
        ns.Refresh()
      end,
    }
    if i % 2 == 0 then
      icons.args["break" .. i] = Break(i + 0.5)
    end
  end

  -- A row per ticked icon, in priority order, with Move up and Move down.
  -- A move writes the whole order, so an unedited group's list stays the
  -- defaults'.
  local function Ordered()
    return ns.OrderedIndicators(page.read())
  end
  local function Move(position, step)
    local list = Ordered()
    list[position], list[position + step] = list[position + step], list[position]
    local order = {}
    for i, kind in ipairs(list) do
      order[i] = kind.key
    end
    page.write().order = order
    page.apply()
    ns.Refresh()
  end
  local priority = {
    type = "group", inline = true, order = 1.5, name = "Priority",
    hidden = function() return #Ordered() < 2 end,
    args = {},
  }
  for position = 1, #ns.INDICATOR_KINDS do
    local function Hidden()
      return position > #Ordered()
    end
    local base = position * 10
    priority.args["name" .. position] = {
      type = "description", order = base, width = 1, fontSize = "medium", hidden = Hidden,
      name = function()
        local kind = Ordered()[position]
        return kind and KIND_NAMES[kind.key][1] or ""
      end,
    }
    priority.args["up" .. position] = {
      type = "execute", order = base + 1, width = 0.7, name = "Move up", hidden = Hidden,
      disabled = function() return position == 1 end,
      func = function() Move(position, -1) end,
    }
    priority.args["down" .. position] = {
      type = "execute", order = base + 2, width = 0.7, name = "Move down", hidden = Hidden,
      disabled = function() return position == #Ordered() end,
      func = function() Move(position, 1) end,
    }
    priority.args["break" .. position] = Break(base + 3)
  end

  local layout = {
    type = "group", inline = true, order = 2, name = "Layout",
    args = {
      arrangement = Plain({
        type = "select", order = 1, name = "Arrangement", values = ARRANGEMENTS, sorting = { "row", "one" },
        desc = "Row puts the shown icons side by side. One at a time shows only the first of them, in the order of the list above.",
      }, page, "arrangement"),
      growth = Plain({
        type = "select", order = 2, name = "Direction", values = GROWTHS, sorting = GROWTH_ORDER,
        desc = "Sets which way this row grows from the group's point",
        disabled = function() return page.read().arrangement ~= "row" end,
      }, page, "growth"),
      break1 = Break(2.9),
      size = Plain({ type = "range", order = 3, name = "Size", min = 6, max = 64, step = 1 }, page, "size"),
      spacing = Plain({
        type = "range", order = 4, name = "Spacing", min = 0, max = 20, step = 1,
        desc = "Sets the gap between icons",
        disabled = function() return page.read().arrangement ~= "row" end,
      }, page, "spacing"),
      zoom = Plain({
        type = "range", order = 5, name = "Zoom", min = 0, max = 1, step = 0.01, isPercent = true,
        desc = "Crops the icons' edges. At 0% you see the whole texture, including the border drawn into it.",
      }, page, "zoom"),
      break2 = Break(5.9),
    },
  }

  local position = {
    type = "group", inline = true, order = 3, name = "Position",
    args = {
      part = (function()
        local get, set = AnchorField(page, 2)
        local sorting = { "health", "power", "frame" }
        if hasPortrait then
          sorting[#sorting + 1] = "portrait"
        end
        local values = {}
        for _, part in ipairs(sorting) do
          values[part] = PARTS[part]
        end
        return { type = "select", order = 1, name = "Anchor to", values = values, sorting = sorting, get = get, set = set }
      end)(),
      break1 = Break(1.9),
      point = AnchorPoint(page, 1, 2, "Group's point", "The point on this group's first icon that's attached"),
      relativePoint = AnchorPoint(page, 3, 3,
        function()
          local part = Part()
          return part == "frame" and "To the frame's" or part == "portrait" and "To the portrait's" or "To the bar's"
        end,
        "The point this group attaches to"),
      break2 = Break(3.9),
      x = AnchorRange(page, 4, 4, "X", "Moves this group right (positive) or left (negative), in pixels", 300, 100),
      y = AnchorRange(page, 5, 5, "Y", "Moves this group up (positive) or down (negative), in pixels", 300, 100),
      break3 = Break(5.9),
    },
  }

  local background = {
    type = "group", inline = true, order = 4, name = "Background",
    args = {
      background = Plain({
        type = "toggle", order = 1, width = 1.5, name = "Show background",
        desc = "Shows a box behind this group's shown icons",
      }, page, "background"),
      break1 = Break(1.9),
      backgroundColor = Plain({
        type = "color", order = 2, width = 1.5, name = "Background color", hasAlpha = true, disabled = NoBackground,
        get = function() return unpack(page.read().backgroundColor) end,
        set = function(_, r, g, b, a)
          page.write().backgroundColor = { r, g, b, a }
          page.apply()
        end,
      }, page, "backgroundColor"),
      break2 = Break(2.9),
      backgroundSize = Plain({
        type = "range", order = 3, name = "Background size", min = 6, max = 100, softMax = 64, step = 1,
        disabled = NoBackground,
        desc = "Sets the height of this group's box, or its width in a vertical row. Along a row the box reaches the same distance past the first and last icons.",
      }, page, "backgroundSize"),
      break3 = Break(3.9),
    },
  }

  return {
    type = "group", order = 200 + index,
    name = function()
      local names = {}
      for _, kind in ipairs(ns.OrderedIndicators(page.read())) do
        names[#names + 1] = KIND_NAMES[kind.key][1]
      end
      return "Icons: " .. (#names > 0 and table.concat(names, ", ") or "none")
    end,
    args = {
      icons = icons,
      priority = priority,
      layout = layout,
      position = position,
      background = background,
      delete = {
        type = "execute", order = 10, name = "Delete indicator group",
        confirm = true, confirmText = "Delete this indicator group?",
        func = function()
          table.remove(ns.OwnIndicators(unit), index)
          Invalidate()
          ns.Apply(unit)
          AceConfigDialog:SelectGroup(addonName, PagePath(unit))
        end,
      },
    },
  }
end

-- The "Add indicator group" button, beside "Add text", and a page per
-- group under the frame's page.
local function IndicatorArgs(unit, args, order)
  args.addIndicators = {
    type = "execute", order = order, name = "Add indicator group",
    func = function()
      local index = ns.AddIndicators(unit)
      Invalidate()
      ns.Apply(unit)
      AceConfigDialog:SelectGroup(addonName, PagePath(unit, "i" .. index))
    end,
  }
  for index in ipairs(ns.settings[unit].indicators) do
    args["i" .. index] = IndicatorPage(unit, index)
  end
  return args
end

-- Frame pages ------------------------------------------------------------------

-- "Anchor to", the points and offsets of a frame or layout. A layout's point
-- is one of its corners, which stays put while it grows away from it.
local CORNERS = { TOPLEFT = "Top left", TOPRIGHT = "Top right", BOTTOMLEFT = "Bottom left", BOTTOMRIGHT = "Bottom right" }
local CORNER_ORDER = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }

local function AnchorGroup(unit, page, isLayout)
  local thing = isLayout and "layout" or "frame"
  local function Attached()
    return page.read().anchor[2] ~= nil
  end

  -- The screen, or a single frame that wouldn't close a loop.
  local function Choices()
    local choices = { "screen" }
    for _, other in ipairs(ns.UNITS) do
      if not ns.WouldLoop(unit, other) then
        choices[#choices + 1] = other
      end
    end
    return choices
  end

  return {
    type = "group", inline = true, order = 1, name = "Anchor",
    args = {
      attachTo = {
        type = "select", order = 1, name = "Anchor to",
        values = function()
          local values = {}
          for _, choice in ipairs(Choices()) do
            values[choice] = choice == "screen" and "Screen" or ns.NAMES[choice]
          end
          return values
        end,
        sorting = Choices,
        get = function() return page.read().anchor[2] or "screen" end,
        set = function(_, value)
          local _, set = AnchorField(page, 2)
          set(nil, value ~= "screen" and value or nil)
        end,
      },
      break1 = Break(1.9),
      point = not isLayout and AnchorPoint(page, 1, 2, "Frame's point", "The point on this frame that's attached") or nil,
      corner = isLayout and (function()
        local get, set = AnchorField(page, 1)
        return {
          type = "select", order = 2, name = "Layout's point", values = CORNERS, sorting = CORNER_ORDER,
          get = get, set = set,
          desc = "The corner of this layout that's attached. The layout grows away from it and keeps its order.",
        }
      end)() or nil,
      -- Screen anchors name the screen's point.
      relativePoint = AnchorPoint(page, 3, 3,
        function() return Attached() and "To the frame's" or "To the screen's" end,
        function()
          local where = Attached() and "frame" or "screen"
          if isLayout then
            local corner = CORNERS[page.read().anchor[1]]:lower()
            return ("The point on the %s this layout's %s attaches to"):format(where, corner)
          end
          return ("The point on the %s this frame attaches to"):format(where)
        end),
      break2 = Break(3.9),
      x = AnchorRange(page, 4, 4, "X", ("Moves this %s right (positive) or left (negative), in pixels"):format(thing), 2000, 600),
      y = AnchorRange(page, 5, 5, "Y", ("Moves this %s up (positive) or down (negative), in pixels"):format(thing), 2000, 600),
      break3 = Break(5.9),
    },
  }
end

local function FramePage(unit, pageOrder)
  local page = FramePageContext(unit)
  local anchor = AnchorGroup(unit, page, false)

  local size = {
    type = "group", inline = true, order = 2, name = "Size",
    args = {
      height = Plain({
        type = "range", order = 1, name = "Height", min = 8, max = 200, step = 1,
        desc = "Sets the height of this frame and the size of its portrait",
      }, page, "height"),
      barWidth = Plain({ type = "range", order = 2, name = "Bar width", min = 20, max = 600, step = 1 }, page, "barWidth"),
      powerHeight = Plain({
        type = "range", order = 3, name = "Power height", min = 1, max = 100, step = 1,
        disabled = function() return not page.read().showPower end,
      }, page, "powerHeight"),
      break1 = Break(3.9),
      showPower = Plain({ type = "toggle", order = 4, width = 1.5, name = "Show power bar" }, page, "showPower"),
      break2 = Break(4.9),
    },
  }

  local portrait = {
    type = "group", inline = true, order = 3, name = "Portrait",
    args = {
      portrait = Plain({ type = "toggle", order = 1, width = 1.5, name = "Show portrait" }, page, "portrait"),
      classIcon = Plain({
        type = "toggle", order = 1.5, width = 1.5, name = "Class icons",
        desc = "Shows a player's class icon in place of their face",
        disabled = function() return not page.read().portrait end,
      }, page, "classIcon"),
      break1 = Break(1.9),
      portraitSide = Plain({
        type = "select", order = 2, name = "Side", values = SIDES, sorting = { "LEFT", "RIGHT" },
      }, page, "portraitSide"),
      break2 = Break(2.9),
    },
  }

  -- The threat ring is as wide as the border.
  local backdrop = BackdropGroup(page, 5)
  backdrop.args.showThreat = Plain({
    type = "toggle", order = 4, width = 1.5, name = "Threat border",
    desc = "Colors the inside of this frame's edge while its unit tanks a mob or has more threat than the tank. Set the colors on the Colors page.",
  }, page, "showThreat")
  backdrop.args.showElite = EliteToggle(page, 4.5, "frame")
  backdrop.args.break3 = Break(4.9)
  backdrop.args.showDispel = Plain({
    type = "toggle", order = 5, width = 1.5, name = "Dispel border",
    desc = "Colors the inside of this frame's edge by debuff type while its unit has a magic, curse, disease or poison debuff",
  }, page, "showDispel")
  DispelGradientArgs(backdrop.args, page, 5.5, "this frame's", function() return not page.read().showDispel end)

  local args = {
    anchor = anchor,
    size = size,
    portrait = portrait,
    bars = BarsGroup(page, 4),
    backdrop = backdrop,
    hitText = HitTextGroup(page, 6),
    font = FontGroup(page, 7),
    codes = CodesGroup(page, 8),
  }
  TextArgs(unit, args, 10)
  IndicatorArgs(unit, args, 10.1)
  return { type = "group", order = pageOrder, name = ns.NAMES[unit], args = args }
end

-- Layout pages -------------------------------------------------------------------

-- When each layout shows (Groups.lua, SWITCH).
local SHOWN_IN = {
  party = "Shows in a party",
  raid = "Shows in raids with everyone in groups 1 to 4",
  largeRaid = "Shows in raids with anyone in groups 5 to 8",
}

local function GroupSize(key)
  local args = {
    range = { type = "description", order = 1, width = "full", name = SHOWN_IN[key] },
  }
  return { type = "group", inline = true, order = 0.5, name = "When shown", args = args }
end

local function GroupPage(key, pageOrder)
  local page = FramePageContext(key)
  local function NoPets()
    return not page.read().showPets
  end
  -- Controls for one placement, hidden with the other.
  local function ForMode(mode, option)
    option.disabled = option.type ~= "description" and NoPets or nil
    option.hidden = function() return page.read().petMode ~= mode end
    return option
  end

  local cells = {
    type = "group", inline = true, order = 2, name = "Cells",
    args = {
      height = Plain({ type = "range", order = 1, name = "Height", min = 8, max = 200, step = 1 }, page, "height"),
      barWidth = Plain({ type = "range", order = 2, name = "Width", min = 20, max = 600, step = 1 }, page, "barWidth"),
      powerHeight = Plain({
        type = "range", order = 3, name = "Power height", min = 1, max = 100, step = 1,
        disabled = function() return not page.read().showPower end,
      }, page, "powerHeight"),
      break1 = Break(3.9),
      cellSpacing = Plain({
        type = "range", order = 4, name = "Cell spacing", min = 0, max = 20, step = 1,
        desc = "Sets the gap between cells",
      }, page, "cellSpacing"),
      break2 = Break(4.9),
      showPower = Plain({ type = "toggle", order = 5, width = 1.5, name = "Show power bar" }, page, "showPower"),
      showPlayer = key == "party" and Plain({
        type = "toggle", order = 5.5, width = 1.5, name = "Show yourself",
        desc = "Shows your cell and your pet in a party. In a raid this layout shows you either way.",
      }, page, "showPlayer") or nil,
      break3 = Break(5.9),
    },
  }

  local pets = {
    type = "group", inline = true, order = 3, name = "Pets",
    args = {
      showPets = Plain({ type = "toggle", order = 1, width = 1.5, name = "Show pets" }, page, "showPets"),
      petVertical = Plain({
        type = "toggle", order = 1.5, width = 1.5, name = "Vertical bars", disabled = NoPets,
        desc = "Fills this layout's pet health bars from the bottom up",
      }, page, "petVertical"),
      break1 = Break(1.9),
      petMode = Plain({
        type = "select", order = 2, name = "Placement", values = PET_MODES, sorting = { "column", "owner" },
        disabled = NoPets, desc = "Puts this layout's pets in one column or attaches each one to its owner's cell",
      }, page, "petMode"),
      petWidth = Plain({
        type = "range", order = 3, name = "Width", min = 10, max = 600, step = 1, disabled = NoPets,
      }, page, "petWidth"),
      petHeight = Plain({
        type = "range", order = 4, name = "Height", min = 4, max = 200, step = 1, disabled = NoPets,
      }, page, "petHeight"),
      break2 = Break(4.9),
      petCount = ForMode("column", Plain({
        type = "range", order = 5, name = "Pets shown", min = 1, max = 40, step = 1,
        desc = "Sets how many pets this layout shows at most",
      }, page, "petCount")),
      break3 = ForMode("column", Break(5.9)),
      point = ForMode("column", AnchorPoint(page, 1, 6, "Pets' point", "The point on this pet column that's attached", "petAnchor")),
      relativePoint = ForMode("column", AnchorPoint(page, 2, 7, "To the players'",
        "The point on the player cells this pet column attaches to", "petAnchor")),
      break4 = ForMode("column", Break(7.9)),
      x = ForMode("column", AnchorRange(page, 3, 8, "X",
        "Moves this pet column right (positive) or left (negative), in pixels", 600, 200, "petAnchor")),
      y = ForMode("column", AnchorRange(page, 4, 9, "Y",
        "Moves this pet column up (positive) or down (negative), in pixels", 600, 200, "petAnchor")),
      break5 = ForMode("column", Break(9.9)),
      ownerPoint = ForMode("owner", AnchorPoint(page, 1, 10, "Pet's point", "The point on each pet that's attached", "ownerPetAnchor")),
      ownerRelativePoint = ForMode("owner", AnchorPoint(page, 2, 11, "To the owner's",
        "The point on the owner's cell each pet attaches to", "ownerPetAnchor")),
      break6 = ForMode("owner", Break(11.9)),
      ownerX = ForMode("owner", AnchorRange(page, 3, 12, "X",
        "Moves each pet right (positive) or left (negative), in pixels", 600, 200, "ownerPetAnchor")),
      ownerY = ForMode("owner", AnchorRange(page, 4, 13, "Y",
        "Moves each pet up (positive) or down (negative), in pixels", 600, 200, "ownerPetAnchor")),
      break7 = ForMode("owner", Break(13.9)),
    },
  }

  local backdrop = BackdropGroup(page, 6)
  DispelGradientArgs(backdrop.args, page, 5, "each cell's")

  local args = {
    test = {
      type = "execute", order = 0.1,
      name = function() return ns.GetTest() == key and "Stop test" or "Test layout" end,
      desc = function()
        return ns.GetTest() ~= key and "Shows this layout and fills its empty cells with your character" or nil
      end,
      disabled = function() return InCombatLockdown() end,
      func = function() ns.SetTest(ns.GetTest() ~= key and key or nil) end,
    },
    breakTest = Break(0.2),
    size = GroupSize(key),
    anchor = AnchorGroup(key, page, true),
    cells = cells,
    pets = pets,
    look = CellsGroup(page, 4),
    bars = BarsGroup(page, 5),
    backdrop = backdrop,
    font = FontGroup(page, 8),
    codes = CodesGroup(page, 9),
  }
  TextArgs(key, args, 20)
  IndicatorArgs(key, args, 20.1)
  return { type = "group", order = pageOrder, name = ns.NAMES[key], args = args }
end

-- Nameplate pages -----------------------------------------------------------------

-- Your target's plate: on Nameplates and each type.
local function PlateTargetGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Target",
    args = {
      targetColor = Color(page, "targetColor", 1, "Target border", true, "Colors the border of your target's plate"),
      break1 = Break(1.9),
    },
  }
end

-- Where the plate sits over its unit and the room it keeps when plates
-- stack: on Nameplates and each type. which is "this plate" or "every plate".
local function PlatePositionGroup(page, order, which)
  return {
    type = "group", inline = true, order = order, name = "Position",
    args = {
      plateY = Inherited({
        type = "range", order = 1, name = "Y", min = -100, max = 100, step = 1,
        desc = "Moves " .. which .. " up (positive) or down (negative), in pixels",
      }, page, "plateY"),
      stackAbove = Inherited({
        type = "range", order = 1.1, name = "Stacking space above", min = 0, max = 100, step = 1,
        desc = "Keeps this much room above " .. which .. " when nameplates stack, in pixels",
      }, page, "stackAbove"),
      stackBelow = Inherited({
        type = "range", order = 1.2, name = "Stacking space below", min = 0, max = 100, step = 1,
        desc = "Keeps this much room below " .. which .. " when nameplates stack, in pixels",
      }, page, "stackBelow"),
      break1 = Break(1.9),
    },
  }
end

-- The mouseover tint: on Nameplates and each type, which adds its
-- click-through above it.
local function PlateMouseGroup(page, order)
  return {
    type = "group", inline = true, order = order, name = "Mouse",
    args = {
      mouseoverColor = Color(page, "mouseoverColor", 2, "Mouseover", true, "Covers the bars of the plate under the mouse"),
      break2 = Break(2.9),
    },
  }
end

-- A nameplate type: its size and parts, the mouse, then the style groups,
-- which fall back to Nameplates. Without the health bar a plate shows
-- only its texts, so the power bar and portrait controls are off.
local function PlatePage(key, pageOrder)
  local page = FramePageContext(key)
  local function NoBars()
    return not ns.ShowsBars(page.read())
  end

  local size = {
    type = "group", inline = true, order = 1, name = "Size",
    args = {
      height = Plain({
        type = "range", order = 1, name = "Height", min = 4, max = 200, step = 1,
        desc = "Sets the height of this plate and the size of its portrait",
      }, page, "height"),
      barWidth = Plain({ type = "range", order = 2, name = "Bar width", min = 20, max = 600, step = 1 }, page, "barWidth"),
      powerHeight = Plain({
        type = "range", order = 3, name = "Power height", min = 1, max = 100, step = 1,
        disabled = function() return NoBars() or not page.read().showPower end,
      }, page, "powerHeight"),
      break1 = Break(3.9),
      showHealth = Plain({
        type = "toggle", order = 4, width = 1.5, name = "Show health bar",
        desc = "Shows this plate's health bar. The power bar and the portrait show only with it.",
      }, page, "showHealth"),
      showPower = Plain({ type = "toggle", order = 5, width = 1.5, name = "Show power bar", disabled = NoBars }, page, "showPower"),
      break2 = Break(5.9),
    },
  }

  local portrait = {
    type = "group", inline = true, order = 2, name = "Portrait",
    args = {
      portrait = Plain({ type = "toggle", order = 1, width = 1.5, name = "Show portrait", disabled = NoBars }, page, "portrait"),
      classIcon = Plain({
        type = "toggle", order = 1.5, width = 1.5, name = "Class icons",
        desc = "Shows a player's class icon in place of their face",
        disabled = function() return NoBars() or not page.read().portrait end,
      }, page, "classIcon"),
      break1 = Break(1.9),
      portraitSide = Plain({
        type = "select", order = 2, name = "Side", values = SIDES, sorting = { "LEFT", "RIGHT" }, disabled = NoBars,
      }, page, "portraitSide"),
      break2 = Break(2.9),
    },
  }

  local mouse = PlateMouseGroup(page, 3)
  mouse.args.clickThrough = Plain({
    type = "toggle", order = 1, width = 1.5, name = "Click-through",
    desc = "Makes this plate ignore the mouse",
  }, page, "clickThrough")
  mouse.args.break1 = Break(1.9)

  -- Only NPCs can be elite.
  local backdrop = BackdropGroup(page, 5)
  if key == "friendlyNpc" or key == "enemyNpc" then
    backdrop.args.showElite = EliteToggle(page, 4, "plate")
    backdrop.args.showElite.disabled = NoBars
    backdrop.args.break3 = Break(4.9)
  end
  if key == "enemyNpc" then
    backdrop.args.showAggro = Plain({
      type = "toggle", order = 4.5, width = 1.5, name = "Aggro border",
      desc = "Colors this plate's border while you're in a group and its unit is targeting you",
      disabled = NoBars,
    }, page, "showAggro")
  end

  local bars = BarsGroup(page, 4)
  if key == "enemyNpc" then
    bars.args.showOutOfCombat = Plain({
      type = "toggle", order = 7, width = 1.5, name = "Out of combat color",
      desc = "Colors this plate's health while you're in combat and its unit isn't",
      disabled = function() return NoBars() or page.read().healthColorBy ~= "unit" end,
    }, page, "showOutOfCombat")
    bars.args.break5 = Break(7.9)
  end

  local args = {
    size = size,
    portrait = portrait,
    position = PlatePositionGroup(page, 2.5, "this plate"),
    mouse = mouse,
    target = PlateTargetGroup(page, 3.5),
    bars = bars,
    backdrop = backdrop,
    font = FontGroup(page, 7),
    codes = CodesGroup(page, 8),
  }
  TextArgs(key, args, 10)
  IndicatorArgs(key, args, 10.1)
  return { type = "group", order = pageOrder, name = ns.NAMES[key], args = args }
end

-- Game settings --------------------------------------------------------------------
-- Controls for Blizzard's nameplate CVars. Each reads the live value and sets
-- it; SlopFrames saves none of them and never sets them on its own, so
-- changes made elsewhere stay. A CVar the client lacks, or keeps from
-- addons (secure or read-only: SetCVar requires neither), gets no control.
-- Off in combat, where some of them are protected.

local function InCombat()
  return InCombatLockdown()
end

-- A CVar addons can set: one the client has that isn't secure or read-only
-- (C_CVar.GetCVarInfo's 6th and 7th returns).
local function HasCVar(name)
  local value, _, _, _, _, isSecure, isReadOnly = C_CVar.GetCVarInfo(name)
  return value ~= nil and not isSecure and not isReadOnly
end

local function CVarToggle(name, order, label, desc)
  if not HasCVar(name) then return nil end
  return {
    type = "toggle", order = order, width = 1.5, name = label, desc = desc, disabled = InCombat,
    get = function() return C_CVar.GetCVarBool(name) end,
    set = function(_, value) C_CVar.SetCVar(name, value and "1" or "0") end,
  }
end

-- One bit of a bitfield CVar. Bits are numbered by the enum's values
-- (Settings.GetCVarMask, Blizzard_Settings.lua).
local function CVarBit(name, index, order, label, desc)
  if not HasCVar(name) then return nil end
  return {
    type = "toggle", order = order, width = 1.5, name = label, desc = desc, disabled = InCombat,
    get = function() return C_CVar.GetCVarBitfield(name, index) end,
    set = function(_, value) C_CVar.SetCVarBitfield(name, index, value) end,
  }
end

local function CVarRange(name, order, label, min, max, step, isPercent, desc)
  if not HasCVar(name) then return nil end
  return {
    type = "range", order = order, name = label, desc = desc, disabled = InCombat,
    min = min, max = max, step = step, isPercent = isPercent,
    get = function() return tonumber(C_CVar.GetCVar(name)) end,
    set = function(_, value) C_CVar.SetCVar(name, tostring(value)) end,
  }
end

-- The font or outline of Blizzard's friendly plates in instances, saved on
-- Nameplates (not a CVar). "Blizzard's", the first choice, keeps
-- Blizzard's own (key unset). choices returns the values and their order.
local BLIZZARDS = "_blizzard"

local function InstanceFont(key, order, label, choices)
  return {
    type = "select", order = order, name = label,
    values = function()
      local values = CopyTable((choices()))
      values[BLIZZARDS] = "Blizzard's"
      return values
    end,
    sorting = function()
      local _, list = choices()
      local sorting = { BLIZZARDS }
      for _, value in ipairs(list) do
        sorting[#sorting + 1] = value
      end
      return sorting
    end,
    get = function() return ns.nameplates[key] or BLIZZARDS end,
    set = function(_, value)
      ns.nameplates[key] = value ~= BLIZZARDS and value or nil
      ns.Apply("nameplates")
    end,
  }
end

-- Blizzard's nameplate size option (Enum.NamePlateSize).
local PLATE_SIZES = { [1] = "Small", [2] = "Medium", [3] = "Large", [4] = "Extra large", [5] = "Huge" }

local function GameSettingsPage(pageOrder)
  local stack, simplified = Enum.NamePlateStackType, Enum.NamePlateSimplifiedType
  local shown = {
    type = "group", inline = true, order = 1, name = "Plates shown",
    args = {
      enemies = CVarToggle("nameplateShowEnemies", 1, "Enemies"),
      friendlyPlayers = CVarToggle("nameplateShowFriendlyPlayers", 2, "Friendly players"),
      break1 = Break(2.9),
      friendlyNpcs = CVarToggle("nameplateShowFriendlyNpcs", 3, "Friendly NPCs",
        "Shows plates on friendly NPCs, in instances too"),
      break2 = Break(4.9),
      enemyPets = CVarToggle("nameplateShowEnemyPets", 5, "Enemy pets"),
      enemyGuardians = CVarToggle("nameplateShowEnemyGuardians", 6, "Enemy guardians"),
      break3 = Break(6.9),
      enemyTotems = CVarToggle("nameplateShowEnemyTotems", 7, "Enemy totems"),
      enemyMinions = CVarToggle("nameplateShowEnemyMinions", 8, "Enemy minions"),
      break4 = Break(8.9),
      enemyMinus = CVarToggle("nameplateShowEnemyMinus", 9, "Minor enemies"),
      break5 = Break(9.9),
      friendlyPets = CVarToggle("nameplateShowFriendlyPlayerPets", 10, "Friendly pets"),
      friendlyGuardians = CVarToggle("nameplateShowFriendlyPlayerGuardians", 11, "Friendly guardians"),
      break6 = Break(11.9),
      friendlyTotems = CVarToggle("nameplateShowFriendlyPlayerTotems", 12, "Friendly totems"),
      friendlyMinions = CVarToggle("nameplateShowFriendlyPlayerMinions", 13, "Friendly minions"),
      break7 = Break(13.9),
    },
  }
  local instances = {
    type = "group", inline = true, order = 2, name = "Friendly plates in instances",
    args = {
      note = {
        type = "description", order = 0, width = "full",
        name = "Blizzard draws friendly plates in dungeons and raids. These change only those plates.",
      },
      font = InstanceFont("instanceFont", 0.1, "Font", function()
        local values = {}
        for _, name in ipairs(LSM:List("font")) do
          values[name] = name
        end
        return values, LSM:List("font")
      end),
      fontOutline = InstanceFont("instanceFontOutline", 0.2, "Outline", function()
        return OUTLINES, { "NONE", "OUTLINE", "THICKOUTLINE" }
      end),
      breakFont = Break(0.5),
      onlyName = CVarToggle("nameplateShowOnlyNameForFriendlyPlayerUnits", 1, "Names only",
        "Shows only the names of friendly players"),
      classColor = CVarToggle("nameplateUseClassColorForFriendlyPlayerUnitNames", 2, "Class-colored names"),
      break1 = Break(2.9),
      realm = CVarToggle("nameplateShowFriendlyRealmName", 3, "Realm names"),
      break2 = Break(3.9),
    },
  }
  local scale = {
    type = "group", inline = true, order = 3, name = "Size and scale",
    args = {
      selected = CVarRange("nameplateSelectedScale", 1, "Target scale", 0.5, 2, 0.05, true,
        "Sets the size of your target's plate"),
      minScale = CVarRange("nameplateMinScale", 2, "Minimum scale", 0.1, 2, 0.05, true),
      maxScale = CVarRange("nameplateMaxScale", 3, "Maximum scale", 0.1, 2, 0.05, true),
      break1 = Break(3.9),
      size = HasCVar("nameplateSize") and {
        type = "select", order = 4, name = "Blizzard plate size", values = PLATE_SIZES,
        sorting = { 1, 2, 3, 4, 5 }, disabled = InCombat,
        desc = "Sets the size of the plates Blizzard draws and of their names",
        get = function() return tonumber(C_CVar.GetCVar("nameplateSize")) end,
        set = function(_, value) C_CVar.SetCVar("nameplateSize", tostring(value)) end,
      } or nil,
      simplifiedScale = CVarRange("nameplateSimplifiedScale", 5, "Simplified scale", 0.1, 2, 0.05, true),
      break2 = Break(5.9),
      simplifiedHeader = { type = "description", order = 6, width = "full", name = "Simplified plates" },
      simplifiedMinions = CVarBit("nameplateSimplifiedTypes", simplified.Minion, 7, "Minions"),
      simplifiedMinus = CVarBit("nameplateSimplifiedTypes", simplified.MinusMob, 8, "Minor enemies"),
      break3 = Break(8.9),
      simplifiedPlayers = CVarBit("nameplateSimplifiedTypes", simplified.FriendlyPlayer, 9, "Friendly players"),
      simplifiedNpcs = CVarBit("nameplateSimplifiedTypes", simplified.FriendlyNpc, 10, "Friendly NPCs"),
      break4 = Break(10.9),
    },
  }
  local stacking = {
    type = "group", inline = true, order = 4, name = "Stacking and distance",
    args = {
      stackEnemies = CVarBit("nameplateStackingTypes", stack.Enemy, 1, "Stack enemy plates"),
      stackFriendly = CVarBit("nameplateStackingTypes", stack.Friendly, 2, "Stack friendly plates"),
      break1 = Break(2.9),
      offscreen = CVarToggle("nameplateShowOffscreen", 3, "Keep off-screen plates",
        "Keeps plates at the screen's edge while their units are off screen"),
      break2 = Break(3.9),
      minAlpha = CVarRange("nameplateMinAlpha", 4, "Minimum opacity", 0, 1, 0.01, true),
      maxAlpha = CVarRange("nameplateMaxAlpha", 5, "Maximum opacity", 0, 1, 0.01, true),
      occluded = CVarRange("nameplateOccludedAlphaMult", 6, "Opacity out of sight", 0, 1, 0.01, true,
        "Multiplies the opacity of plates whose units are out of your line of sight"),
      break3 = Break(6.9),
    },
  }
  return {
    type = "group", order = pageOrder, name = "Game settings",
    args = {
      note = {
        type = "description", order = 0, width = "full",
        name = "These are the game's own settings. SlopFrames doesn't save them, and changes made elsewhere stay.",
      },
      shown = shown,
      instances = instances,
      scale = scale,
      stacking = stacking,
    },
  }
end

-- Nameplates, with a page per type under it.
local function PlatesPage(pageOrder)
  local page = PlatesSharedPage()
  local args = {
    position = PlatePositionGroup(page, 0.3, "every plate"),
    mouse = PlateMouseGroup(page, 0.5),
    target = PlateTargetGroup(page, 0.7),
    bars = BarsGroup(page, 1),
    backdrop = BackdropGroup(page, 2),
    font = FontGroup(page, 4),
    codes = CodesGroup(page, 5),
  }
  for i, key in ipairs(ns.PLATES) do
    args[key] = PlatePage(key, 10 + i)
  end
  args.gameSettings = GameSettingsPage(20)
  return { type = "group", order = pageOrder, name = "Nameplates", args = args }
end

-- Import / export ------------------------------------------------------------
-- Share.lua turns the settings into text and back. Export opens a box filled
-- with the text to copy. Import opens an empty box to paste into, whose
-- Accept button (AceConfig's multi-line box brings one) checks the text; a
-- valid import then waits for Replace all settings. The state lives outside
-- the options table, which is rebuilt: which box is open, what was pasted,
-- the last message and the import waiting for an answer.

local share = {}

-- Red for a problem (until the box closes), white and large for the question
-- the buttons below it answer.
local function Say(message, isQuestion)
  share.message = (isQuestion and "|cffffffff" or "|cffff4040") .. message .. "|r"
  share.loud = isQuestion
end

local function ShareOptions(args, order)
  local function Open(box)
    return function()
      share.open, share.pasted, share.message, share.pending = box, nil, nil, nil
      ns.Refresh()
    end
  end
  local function Pending()
    return share.pending ~= nil
  end
  args.export = { type = "execute", order = order, name = "Export full config", func = Open("export") }
  args.import = { type = "execute", order = order + 0.1, name = "Import full config", func = Open("import") }
  args.shareBreak1 = Break(order + 0.9)
  -- Single line: the multi-line box always shows an Accept button, which has
  -- nothing to do here.
  args.exportBox = {
    type = "input", order = order + 1, width = "full", name = "Full config as text", arg = { selectAll = true },
    hidden = function() return share.open ~= "export" end,
    get = function() return ns.Share.Export() end,
    set = function() end,
  }
  args.importBox = {
    type = "input", order = order + 1.1, width = "full", multiline = 8,
    name = "Paste a full config here, then click Accept",
    hidden = function() return share.open ~= "import" end,
    get = function() return share.pasted or "" end,
    set = function(_, text)
      local config, problem = ns.Share.Import(text)
      if config then
        share.open, share.pasted, share.pending = nil, nil, config
        Say("Replace all your settings with this import? You cannot undo this.", true)
      else
        share.pasted = text
        Say(problem)
      end
      ns.Refresh()
    end,
  }
  args.shareClose = {
    type = "execute", order = order + 1.8, name = "Close",
    hidden = function() return share.open == nil end,
    func = Open(nil),
  }
  args.shareBreak2 = Break(order + 1.85)
  args.shareMessage = {
    type = "description", order = order + 1.9, width = "full",
    fontSize = function() return share.loud and "large" or "medium" end,
    name = function() return share.message or "" end,
    hidden = function() return share.message == nil end,
  }
  args.replaceAll = {
    type = "execute", order = order + 2, name = "Replace all settings", hidden = function() return not Pending() end,
    func = function()
      local config = share.pending
      share.pending, share.message = nil, nil
      ns.ReplaceSettings(config)
      Invalidate()
    end,
  }
  args.shareCancel = {
    type = "execute", order = order + 2.1, name = "Cancel", hidden = function() return not Pending() end,
    func = Open(nil),
  }
  args.shareBreak3 = Break(order + 2.9)
  return args
end

local function Options()
  local shared = SharedPage()
  local args = {
    unlock = {
      type = "execute", order = 1,
      name = function() return ns.IsUnlocked() and "Lock frames" or "Unlock frames" end,
      desc = function()
        return not ns.IsUnlocked()
            and "Shows your character in every frame outside party and raid so you can drag them. You can drag a party or raid layout while it shows."
            or nil
      end,
      disabled = function() return InCombatLockdown() end,
      func = function() ns.SetUnlocked(not ns.IsUnlocked()) end,
    },
    break1 = Break(1.9),
    pending = {
      type = "description", order = 2, width = "full", name = "Changes apply after combat",
      hidden = function() return not ns.IsPending() end,
    },
    locked = {
      type = "description", order = 2.1, width = "full", name = "You can edit again when combat ends",
      hidden = function() return not ns.EditLocked() end,
    },
    -- Global colours: no page overrides them.
    colors = {
      type = "group", order = 9, name = "Colors",
      args = {
        unit = UnitColorGroup(shared, 1),
        power = PowerGroup(shared, 2),
        heals = HealsGroup(shared, 3),
        cells = CellColorsGroup(shared, 4),
        threat = ThreatGroup(shared, 5),
        text = TextColorsGroup(shared, 6),
        pvp = PvPGroup(shared, 7),
        elite = EliteGroup(shared, 8),
        outOfCombat = OutOfCombatGroup(shared, 8.5),
        hitText = HitColorsGroup(shared, 9),
      },
    },
    shared = {
      type = "group", order = 10, name = "All frames",
      args = {
        bars = BarsGroup(shared, 1),
        backdrop = BackdropGroup(shared, 2),
        font = FontGroup(shared, 4),
        codes = CodesGroup(shared, 5),
        cells = CellsGroup(shared, 6),
      },
    },
  }
  ShareOptions(args, 3)
  for i, unit in ipairs(ns.UNITS) do
    args[unit] = FramePage(unit, 10 + i)
  end
  for i, key in ipairs(ns.GROUPS) do
    args[key] = GroupPage(key, 30 + i)
  end
  args.nameplates = PlatesPage(40)
  -- BgEnemies.lua builds its own page; without the file there is none.
  if ns.BgEnemiesPage then
    args.bgEnemies = ns.BgEnemiesPage(50)
  end
  -- As is FlagCarriers.lua's.
  if ns.FlagCarriersPage then
    args.flagCarriers = ns.FlagCarriersPage(51)
  end
  return { type = "group", name = "SlopFrames", childGroups = "tree", args = args }
end

-- In combat every control is disabled (ns.EditLocked). `disabled` is
-- inherited, but an option's own value wins over its parent's, so each
-- option's is wrapped.
local function LockInCombat(option)
  local own = option.disabled
  option.disabled = function(...)
    if ns.EditLocked() then
      return true
    elseif type(own) == "function" then
      return own(...)
    end
    return own
  end
  for _, child in pairs(option.args or {}) do
    LockInCombat(child)
  end
end

-- The options table is built once and rebuilt when texts are added or
-- removed, which changes the tree.
local cached
function Invalidate()
  cached = nil
  ns.Refresh()
end

-- Right-click reset --------------------------------------------------------------
-- AceGUI pools widget frames across addons, so the handler checks the widget
-- belongs to this panel.

local hookedFrames = {}

local function OnRightClick(frame, button)
  local widget = frame.obj
  if button ~= "RightButton" or not widget or widget:GetUserData("appName") ~= addonName or ns.EditLocked() then
    return
  end
  local option = widget:GetUserData("option")
  local arg = option and option.arg
  if type(arg) == "table" and arg.reset then
    arg.reset()
  end
end

-- The export box (arg.selectAll) selects its text when clicked into, ready to
-- copy. The click places the cursor after focus arrives, so the selection
-- waits a frame.
local hookedFocus = {}

local function OnEditFocus(editbox)
  local widget = editbox.obj
  if not widget or widget:GetUserData("appName") ~= addonName then
    return
  end
  local option = widget:GetUserData("option")
  local arg = option and option.arg
  if type(arg) == "table" and arg.selectAll then
    C_Timer.After(0, function()
      if editbox:HasFocus() then
        editbox:HighlightText()
      end
    end)
  end
end

local passThrough = {}

local function HookWidgets(container)
  for _, widget in ipairs(container.children or {}) do
    -- A slider jumps to the cursor on any mouse button. Right-clicks pass
    -- through it to the widget frame behind, which is hooked below.
    -- SetPassThroughButtons is protected, so only out of combat.
    local slider = widget.slider
    if slider and not passThrough[slider] and slider.SetPassThroughButtons and not InCombatLockdown() then
      passThrough[slider] = pcall(slider.SetPassThroughButtons, slider, "RightButton")
    end
    for _, frame in pairs({ widget.frame, widget.slider, widget.editbox, widget.button, widget.button_cover }) do
      if not hookedFrames[frame] and frame.HookScript then
        hookedFrames[frame] = true
        frame:HookScript("OnMouseUp", OnRightClick)
      end
    end
    local editbox = widget.editbox
    if editbox and not hookedFocus[editbox] and editbox.HookScript then
      hookedFocus[editbox] = true
      editbox:HookScript("OnEditFocusGained", OnEditFocus)
    end
    HookWidgets(widget)
  end
end

function ns.InitOptions()
  LibStub("AceConfig-3.0"):RegisterOptionsTable(addonName, function()
    if not cached then
      cached = Options()
      LockInCombat(cached)
    end
    return cached
  end)
  AceConfigDialog:SetDefaultSize(addonName, 820, 640)
  hooksecurefunc(AceConfigDialog, "FeedGroup", function(_, appName, _, container)
    if appName == addonName then
      HookWidgets(container)
    end
  end)
  function ns.Refresh()
    AceConfigRegistry:NotifyChange(addonName)
  end
  -- The Game settings page shows live CVar values, changed there or
  -- elsewhere.
  local cvars = CreateFrame("Frame")
  cvars:RegisterEvent("CVAR_UPDATE")
  cvars:SetScript("OnEvent", function()
    if AceConfigDialog.OpenFrames[addonName] then
      ns.Refresh()
    end
  end)
  SLASH_SLOPFRAMES1 = "/slopframes"
  SLASH_SLOPFRAMES2 = "/slopf"
  -- Doesn't open in combat, where the panel is locked (ns.EditLocked).
  SlashCmdList.SLOPFRAMES = function()
    if AceConfigDialog.OpenFrames[addonName] then
      AceConfigDialog:Close(addonName)
    elseif ns.EditLocked() then
      print(addonName .. ": You can open the settings when combat ends")
    else
      AceConfigDialog:Open(addonName)
    end
  end
end
