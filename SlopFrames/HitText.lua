-- Hit text: the damage a frame's unit takes and the heals it receives, as a
-- number that fades in, holds and fades out, the way Blizzard's player frame
-- shows them over the portrait (Blizzard_FrameXML CombatFeedback.lua). One
-- font string per single frame, placed like an indicator group: a point on
-- the health bar, power bar, frame or portrait. A new hit replaces the
-- number and restarts the fade.

local _, ns = ...
local oUF = ns.oUF
local LSM = LibStub("LibSharedMedia-3.0")

-- Fade in, hold and fade out, in seconds (Blizzard's COMBATFEEDBACK_* times).
local FADE_IN, HOLD, FADE_OUT = 0.2, 0.7, 0.3

-- The UNIT_COMBAT kinds that show a number, and the global colour each takes.
-- Misses, dodges and the like show nothing.
local COLORS = { WOUND = "hitDamageColor", HEAL = "hitHealColor" }
-- Font size multipliers by UNIT_COMBAT's flag text (Blizzard's).
local SCALES = { CRITICAL = 1.5, CRUSHING = 1.5, GLANCING = 0.75 }

local PARTS = { health = "Health", power = "Power", portrait = "Portrait" }

local function Hide(element)
  element.fade:Stop()
  element.text:Hide()
end

-- UNIT_COMBAT: unit, kind, flag text, amount, school mask. The amount is a
-- secret value, so Lua can't compare it. A hit that did nothing (a full
-- absorb, a miss) comes as WOUND with amount 0; TruncateWhenZero takes a
-- secret and prints an integer, or nothing for 0. SetText takes its result.
-- The flag text isn't secret.
local function OnCombat(self, _, unit, kind, flagText, amount)
  if unit ~= self.__unit then return end
  local colorKey = COLORS[kind]
  if not colorKey then return end
  local element = self.SlopHitText
  local text = element.text
  text:SetFont(element.font, element.size * (SCALES[flagText] or 1), element.outline)
  text:SetTextColor(unpack(ns.shared[colorKey]))
  text:SetText(C_StringUtil.TruncateWhenZero(amount))
  element.fade:Stop()
  text:Show()
  element.fade:Play()
end

-- The element's update: a new unit's frame shows nothing from the old one.
local function Update(self, _, unit)
  if unit and unit ~= self.__unit then return end
  Hide(self.SlopHitText)
end

local function ForceUpdate(element)
  return Update(element.__owner)
end

local function Enable(self)
  local element = self.SlopHitText
  if element then
    element.__owner = self
    element.ForceUpdate = ForceUpdate
    self:RegisterEvent("UNIT_COMBAT", OnCombat)
    return true
  end
end

local function Disable(self)
  self:UnregisterEvent("UNIT_COMBAT", OnCombat)
  Hide(self.SlopHitText)
end

oUF:AddElement("SlopHitText", Update, Enable, Disable)

local function Alpha(fade, order, from, to, duration)
  local alpha = fade:CreateAnimation("Alpha")
  alpha:SetOrder(order)
  alpha:SetFromAlpha(from)
  alpha:SetToAlpha(to)
  alpha:SetDuration(duration)
end

-- Style's part: the holder (a part, so it's pixel-rounded), over the texts
-- and indicator groups, its font string and the fade. Layout turns it on
-- with showHitText.
function ns.CreateHitText(self)
  local element = ns.CreatePart("Frame", self.textLayer)
  element:SetAllPoints()
  element:SetFrameLevel(self.textLayer:GetFrameLevel() + 3)
  local text = element:CreateFontString(nil, "OVERLAY")
  text:SetShadowColor(0, 0, 0, 1)
  text:Hide()
  element.text = text
  local fade = text:CreateAnimationGroup()
  Alpha(fade, 1, 0, 1, FADE_IN)
  Alpha(fade, 2, 1, 1, HOLD)
  Alpha(fade, 3, 1, 0, FADE_OUT)
  fade:SetScript("OnFinished", function() text:Hide() end)
  element.fade = fade
  self.SlopHitText = element
end

-- Layout's part: the anchor, the frame's font at hitTextSize, and on or off
-- from showHitText. The text hides with the power bar or portrait it's on.
function ns.LayoutHitText(self)
  local element = self.SlopHitText
  if not element then return end
  local settings = self.settings
  local point, part, relativePoint, x, y = unpack(settings.hitTextAnchor, 1, 5)
  local region = PARTS[part] and self[PARTS[part]]
  local text = element.text
  text:ClearAllPoints()
  text:SetPoint(point, region or self, relativePoint, x, y)
  element.font = LSM:Fetch("font", settings.font)
  element.size = settings.hitTextSize
  element.outline = settings.fontOutline ~= "NONE" and settings.fontOutline or ""
  text:SetFont(element.font, element.size, element.outline)
  text:SetShadowOffset(settings.fontShadow and 1 or 0, settings.fontShadow and -1 or 0)
  local partShown = region == nil or region:IsShown()
  ns.SetElement(self, "SlopHitText", settings.showHitText and partShown)
end
