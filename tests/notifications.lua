-- Exercise paired recommendations with the real planner and mocked WoW widgets.
local ns, window, changes = {}, nil, nil
local function noop() end
local function widget()
    local frame = {}
    function frame:SetScript(name, fn) self[name] = fn end
    function frame:SetText(text) self.text = text end
    function frame:SetShown(visible) self.shown = visible end
    function frame:SetEnabled(enabled) self.enabled = enabled end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:IsShown() return self.shown end
    function frame:CreateFontString() return widget() end
    return setmetatable(frame, {__index = function(_, key)
        if key:match("^%u") then return noop end
    end})
end
function CreateFrame(_, name, _, template)
    local frame = widget()
    if template == "BasicFrameTemplateWithInset" then
        window = frame
        frame.TitleText, frame.CloseButton = widget(), widget()
        function frame:GetName() return name end
    elseif not changes then changes = frame end
    return frame
end
NORMAL_FONT_COLOR = {WrapTextInColorCode = function(_, t) return t end}
GREEN_FONT_COLOR, RED_FONT_COLOR = NORMAL_FONT_COLOR, {GetRGB = noop}
UISpecialFrames = {}
local failure, tip, tipLines
UIErrorsFrame = {AddMessage = function(_, text) failure = text end}
GameTooltip = {
    SetOwner = function() tipLines = {} end, IsOwned = function() return false end, Show = noop,
    SetInventoryItem = function(_, _, slot) tip = slot end,
    SetBagItem = function(_, _, index) tip = index end, SetText = noop, SetHyperlink = noop,
}
function GameTooltip_AddNormalLine(_, text) tipLines[#tipLines + 1] = text end
local refresh
C_Timer = {NewTimer = function(_, fn) refresh = fn return {Cancel = noop} end}
local bag, worn, cursor = {}, {}, nil
function GetInventoryItemLink(_, slot) return worn[slot] and worn[slot].link end
function GetInventoryItemID(_, slot) return worn[slot] and 1 end
local combat = false
function InCombatLockdown() return combat end
function GetCursorInfo() return cursor end
function CursorHasItem() return cursor ~= nil end
function ClearCursor() cursor = nil end
function EquipCursorItem(slot) worn[slot] = cursor end
C_Container = {
    GetContainerItemInfo = function(_, i) return bag[i] and {hyperlink = bag[i].link} end,
    GetContainerItemLink = function(_, i) return bag[i].link end,
    PickupContainerItem = function(_, i) cursor, bag[i] = bag[i], nil end,
}
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return worn[slot] end,
    CreateFromBagAndSlot = function(_, _, index) return bag[index] end,
}
C_Item = { GetItemGUID = function(location) return location.guid or location.link end }
local profile = {mode = "popup", environments = {}, ignoredSlots = {}, preserveTier = true,
    showIgnoreButton = true, checks = {}, breakdown = true}
ns.slots = {{1,"Head"}, {3,"Shoulders"}, {10,"Hands"}, {11,"Ring 1"}, {12,"Ring 2"}, {13,"Trinket 1"}, {14,"Trinket 2"}, {16,"Main hand"}, {17,"Off hand"}}
function ns.GetProfile() return profile end
for _, module in ipairs({"Stats", "Tier", "Combinations", "Effects", "Skins", "Notifications"}) do
    assert(loadfile(module .. ".lua"))("MythicGearChecker", ns)
end
local function piece(slot, link, score, tier)
    return {slots = {slot}, link = link, guid = link, level = 300, epic = true, setID = tier and 2067 or nil,
        score = score, stats = {ITEM_MOD_CRIT_RATING_SHORT = score}, rank = 0}
end
local includeTier, bankItem
function ns.Scan(_, loot)
    local candidates = {}
    for i, item in pairs(bag) do
        item.bag, item.index, item.bank = 0, i, false
        item.fresh = loot and loot[item.link]
        candidates[#candidates + 1] = item
    end
    if bankItem then
        bankItem.bank = true
        candidates[#candidates + 1] = bankItem
    end
    local rows = ns.Recommend(worn, candidates, profile, {crit = 1}, 1, loot, profile.checks.tierCompletion)
    if profile.checks.effects then ns.EffectWarnings(rows, worn) end
    if includeTier then
        rows[#rows+1] = {link = "gloves", slot = 10, missing = "Missing tier", catalyst = includeTier}
    end
    return rows, false
end
local function rescan()
    changes:OnEvent("PLAYER_EQUIPMENT_CHANGED")
    assert(refresh)()
    refresh = nil
end

worn[1], worn[3], worn[10] = piece(1,"helm",10,true), piece(3,"shoulders",10,true), piece(10,"gloves",10)
bag[1], bag[2] = piece(1,"new helm",14), piece(10,"new gloves",9,true)
ns.Check("trigger", {["new gloves"] = true})
local row = window.rows[1]
assert(row.action.text == "Equip 1/2" and row.second.shown and row.ignoreSecond.shown)
assert(row.name.text:find("new gloves") and row.second.text.text:find("new helm"))
assert(row.detail.text:find("Keep 2%-set"))
row.second:OnEnter()
assert(tip == 1 and tipLines[#tipLines]:find("Critical Strike"))
combat = true
row.action:OnClick()
assert(failure == "Leave combat before equipping." and worn[10].link == "gloves")
combat, failure, cursor = false, nil, "carried item"
row.action:OnClick()
assert(not failure and cursor == "carried item" and worn[10].link == "gloves")
cursor = nil
-- A moved second item must prevent the first click from equipping anything.
bag[3], bag[1] = bag[1], nil
row.action:OnClick()
assert(failure and worn[10].link == "gloves")
-- A different copy with an identical link must not be substituted.
bag[1] = piece(1,"new helm",10)
bag[1].guid, failure = "other copy", nil
row.action:OnClick()
assert(failure and worn[10].link == "gloves")
bag[1], bag[3] = bag[3], nil
row.action:OnClick()
assert(worn[10].link == "new gloves" and worn[1].link == "helm")
rescan()
assert(row.action.text == "Equip 2/2" and not row.second.shown and row.item.slot == 1)
row.action:OnClick()
rescan()
assert(worn[1].link == "new helm" and not window:IsShown())

worn = {[16] = piece(16, "staff", 100)}
worn[16].both = true
bag = {piece(16, "wand", 60)}
bankItem = piece(17, "book", 50)
ns.Check("manual")
assert(row.action.text == "Bank" and not row.action.enabled)
row:OnClick()
assert(worn[16].link == "staff")
bag[2], bankItem = bankItem, nil
ns.Check("manual")
row.action:OnClick()
rescan()
assert(row.item.slot == 17 and row.action.text == "Equip 2/2")
row.action:OnClick()
rescan()
assert(worn[16].link == "wand" and worn[17].link == "book")
worn[10] = piece(10, "gloves", 10)
includeTier = {charges = 1, tierCount = 2}
profile.checks.tier = true
ns.Check("manual")
assert(row.item.catalyst and not row.action.shown and row.ignore.shown)
assert(row.name.text == "gloves" and row.detail.text:find("Missing tier") and row.detail.text:find("2/4"))
row:OnEnter()
assert(tip == 10 and tipLines[1]:find("1 charge"))
row:OnClick()
assert(worn[10].link == "gloves")
includeTier = {charges = 0, tokens = 1, tierCount = 2}
refresh = nil
changes:OnEvent("CURRENCY_DISPLAY_UPDATE", 888)
assert(not refresh)
changes:OnEvent("CURRENCY_DISPLAY_UPDATE", 3465)
assert(refresh)()
row:OnEnter()
assert(tipLines[1]:find("Crystallized Venomblight Manaflux"))

local log, messages = print, {}
print = function(message) messages[#messages+1] = message end
profile.mode = "chat"
bag = {piece(16, "new wand", 70)}
ns.Check("manual")
print = log
assert(messages[1]:find("new wand") and messages[2]:find("Critical Strike") and messages[3]:find("Missing tier") and messages[4]:find("Crystallized"))
-- Review-only completion rows never equip a lower-scoring item.
includeTier, profile.mode, profile.checks.tierCompletion = false, "popup", true
worn = {[1] = piece(1, "helm", 10, true), [10] = piece(10, "gloves", 10)}
bag = {piece(10, "set gloves", 8, true)}
ns.Check("manual")
assert(row.item.tierOpportunity and row.detail.text:find("Complete 2%-set"))
assert(row.action.text == "Review" and not row.action.enabled and window.checks.shown)
row:OnEnter()
assert(table.concat(tipLines, " "):find("equipping manually"))
row:OnClick()
assert(worn[10].link == "gloves" and bag[1].link == "set gloves")

-- The best accessory or dual-wield pair is shown once. After step one the remaining
-- item is rescored against both slots before it is offered for step two.
for _, slot in ipairs({16, 11, 13}) do
    worn = {[slot] = piece(slot, "old A", 10), [slot+1] = piece(slot+1, "old B", 12)}
    bag = {piece(slot, "new A", 15), piece(slot, "new B", 13)}
    for _, item in pairs(bag) do item.slots = {slot, slot+1} end
    C_TooltipInfo = {GetHyperlink = function(link)
        local effects = {["old B"] = "Use: Prior", ["new A"] = "Chance on hit: New"}
        return {lines = {{leftText = effects[link] or link}}}
    end}
    profile.checks.effects = true
    ns.Check("trigger", {["new A"] = true})
    assert(row.item.partner and row.warning.shown and row.warning.text:find("proc"))
    assert(row.action.text == "Equip 1/2" and row.second.shown)
    row.second:OnEnter()
    assert(table.concat(tipLines, " "):find("on%-use"))
    row.action:OnClick()
    rescan()
    assert(row.item.slot == slot + 1 and row.action.text == "Equip 2/2")
    assert(row.warning.shown and row.warning.text == "Review on-use effects")
    row.action:OnClick()
    rescan()
    assert(not window:IsShown() and worn[slot].link == "new A" and worn[slot+1].link == "new B")
end

-- A re-used row clears the old warning. Chat identifies each effect source.
bag = {piece(13, "even better", 18)}
bag[1].slots = {13,14}
ns.Check("manual")
assert(not row.warning.shown)
worn[14].link = "old B"
profile.mode, messages = "chat", {}
print = function(message) messages[#messages+1] = message end
ns.Check("manual")
print = log
assert(messages[2]:find("Review on%-use") and messages[3]:find("Equipped trinket 2"))
-- A lower-scoring weapon that resolves a mismatch is a warning, never
-- a positive upgrade. Both the row and its button must be safe to click.
profile.mode = "popup"
worn = {[16] = piece(16, "old sword", 340), [17] = piece(17, "other dagger", 345)}
worn[16].mismatch = "Dagger recommended for main hand"
bag = {piece(16, "spare dagger", 330)}
bag[1].slots = {16, 17}
ns.Check("trigger")
assert(row.item.weaponReview and row.warning.shown and row.warning.text == worn[16].mismatch)
assert(row.action.text == "Review" and not row.action.enabled and window.checks.shown)
assert(row.detail.text:find("340.00") and row.detail.text:find("330.00"))
row:OnEnter()
assert(table.concat(tipLines, " "):find("manually"))
row:OnClick()
row.action:OnClick()
assert(worn[16].link == "old sword" and bag[1].link == "spare dagger")
profile.mode, messages = "chat", {}
print = function(message) messages[#messages+1] = message end
ns.Check("manual")
print = log
assert(messages[1]:find("Review") and messages[1]:find("spare dagger"))
assert(messages[2]:find("Dagger recommended for main hand"))
print("Paired equip, weapon reviews, loot, effects, tier advisories and chat tests passed.")
