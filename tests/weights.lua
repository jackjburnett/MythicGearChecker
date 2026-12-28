-- Run from the project root with Lua 5.1. Exercise the actual copy/paste
-- buttons through a minimal set of WoW frame stubs.
local ns, buttons, input, dialog, status = {}, {}
local profile = { weights = {}, useTertiary = false, statMode = "weighted", usePriority = true }
local changed, refreshed = 0, 0
function ns.GetProfile() return profile end
function ns.GetDB() return { perSpec = false } end
function ns.Changed() changed = changed + 1 end
function ns.RefreshSettings() refreshed = refreshed + 1 end
local function noop() end
local widget = {}
function widget:SetScript(event, fn) self[event] = fn end
function widget:SetText(text)
    self.text = text
    if self.kind == "Button" then buttons[text] = self end
    if self.OnTextChanged then self:OnTextChanged() end
end
function widget:GetText() return self.text end
function widget:Show() self.shown = true end
function widget:IsShown() return self.shown end
function widget:Hide()
    if not self.shown then return end
    self.shown = false
    if self.OnHide then self:OnHide() end
end
function widget:CreateFontString()
    status = CreateFrame("FontString")
    return status
end
function widget:CreateTexture() return CreateFrame("Texture") end
for _, name in ipairs({"SetWidth", "SetSize", "SetTextInsets", "SetFontObject", "SetMultiLine",
    "SetAutoFocus", "SetMaxLetters", "SetJustifyH", "EnableMouse", "SetFrameStrata", "SetPoint",
    "SetAllPoints", "SetColorTexture", "SetScrollChild", "SetHideIfUnscrollable", "SetCursorPosition",
    "SetFocus", "HighlightText", "ClearFocus", "Raise", "RegisterUnitEvent", "UnregisterEvent"}) do
    widget[name] = noop
end
function CreateFrame(kind)
    local frame = setmetatable({kind = kind}, {__index = widget})
    if kind == "Frame" then
        dialog, frame.TitleText, frame.CloseButton = frame, CreateFrame("FontString"), CreateFrame("Button")
    end
    if kind == "ScrollFrame" then frame.ScrollBar = CreateFrame("ScrollBar") end
    if kind == "EditBox" then input = frame end
    return frame
end
RED_FONT_COLOR = { WrapTextInColorCode = function(_, text) return "Error " .. text end }
assert(loadfile("Stats.lua"))("MythicGearChecker", ns)
assert(loadfile("WeightTransfer.lua"))("MythicGearChecker", ns)

local function import(text)
    local before = changed
    ns.OpenWeightTransfer()
    input:SetText(text)
    buttons.Import:OnClick()
    assert(not dialog.shown, status.text)
    assert(changed == before + 1 and changed == refreshed)
    assert(profile.statMode == "weighted" and profile.usePriority)
    return profile.weights
end

-- Round-trip all stats including the disabled tertiary fields.
for i, stat in ipairs(ns.stats) do profile.weights[stat[1]] = i * 0.25 end
profile.weights.primary = 0.000001
profile.weights.armor = 9999999999
local expected = profile.weights
for _, tertiary in ipairs({false, true}) do
    profile.useTertiary = tertiary
    ns.OpenWeightTransfer()
    local export = input:GetText()
    assert(export:match("^MGC1:") and #export < 255)
    input:SetText("replaced")
    buttons.Export:OnClick()
    assert(input:GetText() == export)
    buttons.Cancel:OnClick()
    profile.weights, profile.useTertiary = {}, not tertiary
    local weights = import(export)
    for _, stat in ipairs(ns.stats) do assert(weights[stat[1]] == expected[stat[1]]) end
    assert(profile.useTertiary == tertiary)
end

local weights = import('( Pawn: v1: "Test-Feral": Class=Druid, Spec=Feral, Agility=4.5, CritRating=2, '
    .. 'HasteRating=1.85, MasteryRating=0.3, Versatility=1.5, Dps=25.53 )')
assert(weights.primary == 4.5 and weights.crit == 2 and weights.haste == 1.85 and weights.mastery == 0.3)
assert(weights.versatility == 1.5 and weights.dps == 25.53 and not weights.speed and not profile.useTertiary)
weights = import('( Pawn: v1: "Example": Class=Death Knight, Spec=Frost, Strength=1, CritRating=0.85 )')
assert(weights.primary == 1 and weights.crit == 0.85)
weights = import('( Pawn: v1: "Speed": MovementSpeed=0.23, HasteRating=1 )')
assert(weights.speed == 0.23 and profile.useTertiary)
weights = import(" Scale Factors:\n  Int=1.23(0.01)   Crit=.5  Haste=1.5  Mastery=3  Vers=0.50  Wdps=2\n")
assert(weights.primary == 1.23 and weights.crit == 0.5 and weights.versatility == 0.5 and weights.dps == 2)
weights = import("Strength: 1; Critical Strike=0.5\nWeapon DPS=0.75, Speed=0.3 Leech=0.25 Indestructible=2")
assert(weights.primary == 1 and weights.crit == 0.5 and weights.dps == 0.75)
assert(profile.useTertiary and weights.speed == 0.3 and weights.leech == 0.25 and weights.sturdiness == 2)

-- An invalid paste must not partially change the profile.
local count = changed
ns.OpenWeightTransfer()
local export = input:GetText()
for _, text in ipairs({"", " ", "crit=", "crit=1,,haste=2", "crit=2,", "crit=2, haste=-1",
    "Crit=2 critRating=3", "Agi=1 INT=2", "Crit=invalid", "Crit=0.0000001", "Crit=10000000000",
    "crit=1234.123456", "Crit=1e999", "Crit=0x41", "Crit=0.2.3", "Crit=NaN", "Crit=1 Nope=2",
    "Crit=1 print(7)", "Haste=.5" .. string.rep(" ", 2050), "MGC1:haste=0.5",
    "MGC2:crit=1", export:gsub(",sturdiness=%d+", ""), export:gsub("tertiary=1", "tertiary=4"),
    '( Pawn: v1: "A": Speed=3 )', '( Pawn: v1: "A": Class=Mage )', '( Pawn: v1: "A": Intellect=1', '( Pawn: v1: "A": Dps=1, OffHandDps=2 )'}) do
    input:SetText(text)
    buttons.Import:OnClick()
    assert(dialog.shown and status.text:match("^Error "), "expected error for " .. text)
    assert(profile.weights == weights and profile.useTertiary and count == changed and count == refreshed)
end

input:SetText("Haste=42")
local old = profile
profile = { weights = {} }
buttons.Import:OnClick()
assert(not dialog.shown and not next(profile.weights) and old.weights == weights and count == changed)
ns.OpenWeightTransfer()
dialog:OnEvent("PLAYER_SPECIALIZATION_CHANGED")
assert(not dialog.shown and count == changed)
print("Weight transfer tests passed.")
