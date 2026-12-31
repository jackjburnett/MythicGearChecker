-- Run with Lua 5.1 from the project root. Exercise the real settings panel
-- and its callbacks, including visibility inherited from section frames.
local function noop() end
local panel, input, spec = nil, nil, 1
local widgets, options, ui = {}, {}, {}
GameFontNormal = "GameFontNormal"
GameFontNormalSmall = "GameFontNormalSmall"
function CreateFrame(kind, _, parent)
    local w = setmetatable({kind = kind, parent = parent, shown = true}, {__index = ui})
    widgets[#widgets + 1] = w
    if kind == "CheckButton" then w.Text = w end
    if kind == "ScrollFrame" then w.ScrollBar = w end
    if kind == "EditBox" then input = w end
    return w
end
for name in ("RegisterEvent RegisterUnitEvent UnregisterEvent SetHideIfUnscrollable SetScrollChild " ..
    "SetHitRectInsets SetJustifyH SetWordWrap SetAutoFocus SetMaxLetters HighlightText SetItem " ..
    "SetDefaultText SetColorTexture SetAtlas SetVertexColor SetTexture SetTextColor SetJustifyV"):gmatch("%w+") do
    ui[name] = noop
end
function ui:CreateFontString() return CreateFrame("FontString", nil, self) end
ui.CreateTexture = ui.CreateFontString
function ui:SetText(text) self.text = text end
function ui:SetFontObject(font) self.font = font end
function ui:GetText() return self.text end
function ui:GetStringWidth() return #(self.text or "") * (self.font == GameFontNormalSmall and 6 or 7) end
function ui:SetSize(w, h) self.width, self.height = w, h end
function ui:SetWidth(w) self.width = w end
function ui:SetHeight(h) self.height = h end
function ui:GetWidth() return self.width or 620 end
function ui:GetHeight() return self.height or 14 end
function ui:SetChecked(value) self.checked = value end
function ui:SetEnabled(value) self.enabled = value end
function ui:SetSelectionText(fn) self.selectionText = fn end
function ui:GetChecked() return self.checked end
function ui:SetScript(key, fn) self[key] = fn end
function ui:SetShown(shown) self.shown = shown end
function ui:IsShown() return self.shown end
function ui:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function ui:Hide() self.shown = false if self.OnHide then self:OnHide() end end
function ui:Show() self.shown = true if self.OnShow then self:OnShow() end end
function ui:ClearAllPoints() self.anchor = nil end
function ui:SetPoint(point, relative, anchor, x, y)
    if type(relative) == "number" then relative, anchor, x, y = self.parent, point, relative, anchor end
    if not self.anchor or point == self.anchor then
        self.anchor, self.relative, self.to = point, relative or self.parent, anchor or point
        self.x, self.y = x or 0, y or 0
    end
end
-- Resolve offsets through nested frames rather than pinning tests to pixels.
local function position(w, horizontal)
    if not w.anchor then return 0 end
    local parent, to = w.relative, w.to
    local offset = horizontal and w.x or -w.y
    if horizontal and to:find("RIGHT") then offset = offset + (parent.width or parent:GetStringWidth()) end
    if not horizontal and to:find("BOTTOM") then offset = offset + parent:GetHeight() end
    return position(parent, horizontal) + offset
end
function ui:SetupMenu(fn) self.menu = fn end
function ui:GenerateMenu()
    self.choices, self.selected = {}, nil
    self.menu(self, {CreateCheckbox = function(_, title, _, choose, value)
        self.choices[title] = function() choose(value) end
    end, CreateRadio = function(_, title, selected, choose, value)
        if selected(value) then self.selected = title end
        self.choices[title] = function() choose(value) end
        options[title] = self.choices[title]
    end})
end
local function find(text, kind)
    for _, w in ipairs(widgets) do
        if w.text == text and (not kind or w.kind == kind) and w:IsVisible() then return w end
    end
end
local function visible(text, kind)
    local control = find(text, kind)
    assert(control, "Missing control: " .. text)
    return control
end
local function tick(name, value)
    local box = visible(name, "CheckButton")
    assert(box.enabled ~= false, "Disabled checkbox: " .. name)
    box:SetChecked(value)
    box:OnClick()
end

local focus, shift, opened
function ui:ClearFocus()
    if focus ~= self then return end
    focus = nil
    if self.OnEditFocusLost then self:OnEditFocusLost() end
end
function ui:SetFocus()
    assert(self:IsVisible() and self.enabled ~= false)
    if focus then focus:ClearFocus() end
    focus = self
    if self.OnEditFocusGained then self:OnEditFocusGained() end
end
function IsShiftKeyDown() return shift end
Settings = {
    RegisterCanvasLayoutCategory = function(frame, name)
        assert(name == "Mythic Gear Checker")
        panel = frame
        return {GetID = function() return 101 end}
    end,
    RegisterAddOnCategory = noop,
    OpenToCategory = function(id) opened = id panel:Show() end,
}
C_AddOns = {GetAddOnMetadata = function(name, key)
    assert(name == "MythicGearChecker" and key == "Version")
    return "9.8.7"
end}
Enum = {BankType = {Character = 0}}
SlashCmdList, hooksecurefunc = {}, noop
C_SpecializationInfo = {
    GetSpecialization = function() return spec end,
    GetSpecializationInfo = function(i)
        if i == 3 then return 71, "Arms", nil, nil, nil, 1 end
        return 61 + i, i == 1 and "Arcane" or "Fire", nil, nil, nil, 4
    end,
}
C_Item = {DoesItemExistByID = function() return false end}
NORMAL_FONT_COLOR = {WrapTextInColorCode = function(_, text) return text end}
GameTooltip = {SetOwner = noop, SetText = ui.SetText, Show = ui.Show, Hide = ui.Hide}
function GameTooltip_AddNormalLine(tip, text) tip.hint = text end
local function tooltip(name, pattern)
    local box = visible(name, "CheckButton")
    GameTooltip.hint = nil
    box:OnEnter()
    assert(GameTooltip.shown and GameTooltip.hint:find(pattern), name)
    box:OnLeave()
    assert(not GameTooltip.shown)
end
local ns = {Changed = noop, UpdateMinimap = noop}
local skin, transfer
function ns.OpenSkinPicker() skin = true end
function ns.OpenWeightTransfer(parent) transfer = parent end
for _, name in ipairs({"Core", "Stats", "PawnWeights", "Weapons", "Environments", "Settings"}) do
    assert(loadfile(name .. ".lua"))("MythicGearChecker", ns)
end

SlashCmdList.MYTHICGEARCHECKER("options")
assert(opened == 101 and panel:IsShown())
panel:Hide()
opened = nil
ns.OpenSettings()
assert(opened == 101 and panel:IsShown())
local title, byline = visible("Mythic Gear Checker"), visible("by Karvel")
local version, minimap = visible("· v9.8.7"), visible("Show Minimap Button")
assert(position(title, true) < position(byline, true) and position(byline, true) < position(version, true))
assert(position(version, true) + version:GetStringWidth() < position(minimap, true) - minimap:GetWidth())
local statToggle, slotToggle = "Use Stat Priority", "Ignore Specific Slots"
local last = -1
for _, name in ipairs({"Pop-up Options", "Checks", "Check for PvE upgrades in:", "Additional Checks",
    "Upgrade Options", "Arcane Settings", statToggle, "Weapon Types", "Ignored Gear", slotToggle, "Ignored Items"}) do
    local top = position(visible(name))
    assert(top > last, "Incorrect section order at " .. name)
    last = top
end

local profile = ns.GetProfile()
assert(not find("Per spec") and not minimap:GetChecked())
-- Look up each checkbox by row as well as label. Normal and Heroic
-- appear in both Dungeons and Raids, with different saved settings.
local function switch(box, field, key)
    local value = field[key] ~= false
    assert(box:GetChecked() == value, "Incorrect default for " .. key)
    box:SetChecked(not value)
    box:OnClick()
    panel:OnRefresh()
    assert(field[key] == not value and box:GetChecked() == not value, "Wrong binding for " .. key)
    box:SetChecked(value)
    box:OnClick()
end
local columns, bottom = {}, position(visible("Check for PvE upgrades in:")) + 14
for _, row in ipairs({
    {"Dungeons", {"Normal", "Heroic", "Mythic(+)", "Timewalking"}, {"normalDungeon", "heroicDungeon", "mythicDungeon", "timewalking"}},
    {"Raids", {"LFR", "Normal", "Heroic", "Mythic"}, {"raidFinder", "normalRaid", "heroicRaid", "mythicRaid"}},
    {"Misc PvE", {"Delves", "Follower Dungeons", "Scenarios", "Open World"}, {"delve", "follower", "scenario", "world"}},
    {"Other", {"New Loot", "Level Up", "Spec Change", "Ready Check"}, {"loot", "level", "spec", "ready"}},
}) do
    local heading = visible(row[1], "FontString")
    local y, right = nil, position(heading, true) + heading:GetStringWidth()
    for i, name in ipairs(row[2]) do
        local box
        for _, w in ipairs(widgets) do
            if w.kind == "CheckButton" and w:IsVisible() and w.text == name and math.abs(position(w) - position(heading)) < 12 then
                assert(not box, "Duplicate " .. name .. " in " .. row[1])
                box = w
            end
        end
        assert(box, "Missing " .. name .. " in " .. row[1])
        local x = position(box, true)
        y, columns[i] = y or position(box), columns[i] or x
        assert(position(box) == y and y >= bottom and x == columns[i] and x >= right + 8, name)
        right = x + box:GetWidth() + box:GetStringWidth()
        assert(right <= box.parent:GetWidth() - 8, name)
        switch(box, row[1] == "Other" and profile.triggers or profile.environments, row[3][i])
    end
    bottom = y + 24
end
assert(bottom <= position(visible("Additional Checks")))
local upgradeHeading = position(visible("Upgrade Options"))
local tierRow = position(visible("Preserve 2-set/4-set"))
local trinketRow = position(visible("Filter Trinkets by Spec"))
assert(position(visible("Catalyst Conversions")) + 24 <= upgradeHeading and upgradeHeading < tierRow)
assert(not find("Show Tier Completion") and tierRow == trinketRow)
assert(trinketRow == position(visible("Proc Warnings")) and trinketRow + 24 <= position(visible("Arcane Settings")))
local function switches(field, names)
    for name, key in pairs(names) do switch(visible(name, "CheckButton"), field, key) end
end
switches(profile.checks, {
    ["Missing Enchants"] = "enchants", ["Missing Gems"] = "gems", ["Missing Sockets"] = "sockets",
    ["Catalyst Conversions"] = "tier",
    ["Filter Trinkets by Spec"] = "trinketSpec", ["Proc Warnings"] = "effects", ["Ignore Levelling Gear"] = "ignoreLevelling",
})
tick("Preserve 2-set/4-set", false)
assert(not profile.preserveTier)
tick("Preserve 2-set/4-set", true)
tooltip("New Loot", "purchases")
tooltip("Missing Gems", "empty sockets")
tooltip("Missing Sockets", "socket added")
tooltip(statToggle, "optional third")

-- The shared best-only toggle stays in place when switching alert modes.
local best, cog = "Show Best Upgrades Only", "Show Settings Button"
assert(visible(best):GetChecked() and visible(cog):GetChecked() and not visible("Show Ignore Button"):GetChecked())
visible("Skin"):OnClick()
assert(skin and not find("Compact Chat Messages"))
tick(cog, nil)
tick("Show Ignore Button", true)
tick(best, false)
options.Chat()
assert(profile.mode == "chat" and not find("Skin") and not find(cog) and not find("Show Ignore Button"))
assert(visible("Chat Options") and not visible(best):GetChecked() and not visible("Compact Chat Messages"):GetChecked())
tick("Compact Chat Messages", true)
tick(best, true)
options["Pop-up"]()
panel:OnRefresh()
assert(profile.mode == "popup" and profile.simplifyOutputs and profile.onlyBest and not profile.showSettingsButton)
assert(not visible(cog):GetChecked() and visible("Show Ignore Button"):GetChecked() and not find("Compact Chat Messages"))

-- Hidden slots retain their choices without filtering the current results.
local collapsed = position(visible("Ignored Items"))
assert(not visible(slotToggle):GetChecked() and not find("Head", "CheckButton"))
tick(slotToggle, true)
assert(position(visible("Ignored Items")) > collapsed)
tick("Head", true)
assert(ns.ActiveIgnoredSlots(profile)[1])
tick(slotToggle, false)
assert(not ns.ActiveIgnoredSlots(profile)[1] and profile.ignoredSlots[1] and position(visible("Ignored Items")) == collapsed)
input:SetText("271503")
visible("Ignore"):OnClick()
tick(slotToggle, true)
assert(visible("Head", "CheckButton"):GetChecked() and profile.ignoredItems[271503])
visible("Remove"):OnClick()
assert(not profile.ignoredItems[271503])

local hands = {}
for _, w in ipairs(widgets) do
    if w.selectionText then hands[#hands + 1] = w end
end
local main, off = hands[1], hands[2]
assert(not main.enabled and not off.enabled and visible("Use Spec Defaults"):GetChecked())
tick("Custom Weapon Types", true)
main.choices.Daggers()
assert(main.selectionText() == "Daggers" and off.selectionText() == "Auto (Held off-hand)")
tick("Use Spec Defaults", false)
assert(not ns.WeaponSettings(62).auto and main.selectionText() == "Daggers")
tick("Custom Weapon Types", false)
assert(not main.enabled and not off.enabled and main.selectionText() == "Any eligible type")
tick("Custom Weapon Types", true)

-- Each mode expands just its own controls. Edits are retained per spec.
local weapons = visible("Weapon Types")
local closed = position(weapons)
assert(not visible(statToggle):GetChecked() and not find("First"))
tick(statToggle, true)
local simple = position(weapons)
assert(simple > closed and visible("Prioritise Tier Bonuses"):GetChecked())
local first, second, third = visible("First").relative, visible("Second").relative, visible("Third").relative
assert(not first.choices.None and not second.choices.None and third.selected == "None")
first.choices.Haste()
second.choices.Versatility()
tick("Prioritise Tier Bonuses", false)
local arcane = ns.StatSettings()
assert(arcane.priority[1] == "haste" and arcane.priority[2] == "versatility" and not arcane.tierIgnoresPriority)
options["Stat Weighting"]()
assert(not find("First") and not find("Prioritise Tier Bonuses") and not find("Speed"))
local weighted = position(weapons)
assert(weighted > simple and visible("Tertiary Stats") and arcane.statMode == "weighted")
local primary = visible("Primary Stat").relative
primary:SetFocus()
primary:SetText("0.75")
shift = true
primary:OnTabPressed()
assert(arcane.weights.primary == 0.75 and focus == visible("Weapon DPS").relative)
tick("Tertiary Stats", true)
tick("Show Stat Weight Breakdown", true)
assert(position(weapons) > weighted and arcane.useTertiary and arcane.breakdown)
for _, stat in ipairs(ns.stats) do assert(visible(stat[2]).relative:IsVisible()) end
local speed = visible("Speed").relative
speed:SetFocus()
speed:SetText("0.25")
speed:ClearFocus()
visible("Import / Export"):OnClick()
assert(transfer == panel and arcane.weights.speed == 0.25)
assert(not options.Pawn)
function PawnIsReady() return true end
function PawnGetAllScalesEx() return {{Name = "Mage", IsVisible = true}} end
function PawnGetAllStatValues() return {Intellect = 2} end
panel:OnRefresh()
options.Pawn()
assert(visible("Pawn Scale") and not find("Import / Export") and not find("Primary Stat"))
options.Mage()
assert(arcane.pawnScale == "Mage" and arcane.statMode == "pawn" and arcane.weights.primary == 0.75)

local function change(index)
    spec = index
    panel:OnEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
end
change(2)
assert(visible("Fire Settings") and position(weapons) == closed and not visible(statToggle):GetChecked())
assert(not visible("Custom Weapon Types"):GetChecked() and visible("Use Spec Defaults"):GetChecked())
assert(not ns.StatSettings().weights.primary and ns.StatSettings().tierIgnoresPriority)
assert(not visible(cog):GetChecked() and visible("Head", "CheckButton"):GetChecked())
-- A scale menu left open through the switch may no longer edit either spec.
options.Automatic()
assert(arcane.pawnScale == "Mage" and ns.StatSettings().pawnScale == nil)
change(1)
assert(visible("Arcane Settings") and visible("Pawn Scale") and main.selectionText() == "Daggers")
options["Stat Weighting"]()
assert(primary:GetText() == "0.75" and speed:GetText() == "0.25" and visible("Show Stat Weight Breakdown"):GetChecked())
options.Simple()
assert(first.selected == "Haste" and not visible("Prioritise Tier Bonuses"):GetChecked())
tick(statToggle, false)
assert(position(weapons) == closed and not find("First"))
change(3)
assert(main.selectionText() == "Auto (Two-handed)" and off.selectionText() == "Not Applicable")
tick("Custom Weapon Types", true)
off.choices.Shields()
assert(off.selectionText() == "Shields")
change(0)
assert(visible("Specialization Settings") and not main.enabled and not visible(statToggle).enabled)
print("Settings, alert modes, collapsed controls, per-spec weapons and stat modes passed.")
