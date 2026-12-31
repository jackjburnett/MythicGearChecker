-- Exercise paired recommendations with the real planner and mocked WoW widgets.
local ns, window, changes = {}, nil, nil
local function noop() end
local function widget()
    local frame = {}
    function frame:SetScript(name, fn) self[name] = fn end
    function frame:SetPoint(anchor, x, y) self.anchor, self.x, self.y = anchor, x, y end
    function frame:SetText(text) self.text = text end
    function frame:SetNormalAtlas(atlas) self.atlas = atlas end
    function frame:SetWidth(width) self.width = width end
    function frame:SetHeight(height) self.height = height end
    function frame:GetStringHeight() return #self.text * 6 > self.width and 28 or 14 end
    function frame:SetShown(visible) self.shown = visible end
    function frame:SetEnabled(enabled) self.enabled = enabled end
    function frame:Show() self.shown = true end
    function frame:Hide()
        local shown = self.shown
        self.shown = false
        if shown then self:OnHide() end
    end
    function frame:IsShown() return self.shown end
    function frame:CreateFontString() return widget() end
    function frame:CreateTexture() return widget() end
    return setmetatable(frame, {__index = function(_, key)
        if key:match("^%u") then return noop end
    end})
end
function CreateFrame(_, name, _, template)
    local frame = widget()
    function frame:GetName() return name end
    if template == "BasicFrameTemplateWithInset" then
        window = frame
        frame.TitleText, frame.CloseButton = widget(), widget()
    elseif template == "BackdropTemplate" then window = frame
    elseif not changes then changes = frame end
    return frame
end
local styled = {}
EllesmereUI = {RegisterSkin = function(_, register)
    register({IsEnabled = function() return true end, Shell = noop, CloseButton = noop, Font = noop,
        StateButtonLabel = noop, Button = function(button) styled[button] = "ellesmere" end})
end}
NORMAL_FONT_COLOR = {WrapTextInColorCode = function(_, t) return t end}
GREEN_FONT_COLOR, RED_FONT_COLOR = NORMAL_FONT_COLOR, {GetRGB = noop}
UISpecialFrames = {}
local failure, tip, tipLines
UIErrorsFrame = {AddMessage = function(_, text) failure = text end}
GameTooltip = {
    SetOwner = function() tipLines = {} end, IsOwned = function() return false end, Show = noop, Hide = noop,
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
    GetContainerItemInfo = function(_, i) return bag[i] and {hyperlink = bag[i].link, isLocked = bag[i].locked} end,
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
ns.slots = {{1,"Head"}, {2,"Neck"}, {3,"Shoulders"}, {5,"Chest"}, {6,"Waist"}, {7,"Legs"}, {10,"Hands"},
    {11,"Ring 1"}, {12,"Ring 2"}, {13,"Trinket 1"}, {14,"Trinket 2"}, {16,"Main hand"}, {17,"Off hand"}}
function ns.GetProfile() return profile end
local settingsOpens = 0
function ns.OpenSettings() settingsOpens = settingsOpens + 1 end
for _, module in ipairs({"Stats", "Tier", "Combinations", "EquipAll", "Effects", "Skins", "Notifications"}) do
    assert(loadfile(module .. ".lua"))("MythicGearChecker", ns)
end
local function piece(slot, link, score, tier)
    return {slots = {slot}, link = link, guid = link, level = 300, epic = true, setID = tier and 2067 or nil,
        score = score, stats = {ITEM_MOD_CRIT_RATING_SHORT = score}, rank = 0}
end
local includeTier, bankItem, scans = nil, nil, 0
function ns.Scan(_, loot, selected)
    scans = scans + 1
    loot = selected or loot
    local candidates, equipped = {}, {}
    for slot, item in pairs(worn) do equipped[slot] = item end
    for i, item in pairs(bag) do
        item.bag, item.index, item.bank = 0, i, false
        item.fresh = loot and loot[item.guid]
        item.target = selected and selected[item.guid] and selected[item.guid].slot
        if not selected or selected[item.guid] then candidates[#candidates + 1] = item end
    end
    if bankItem and not selected then
        bankItem.bank = true
        candidates[#candidates + 1] = bankItem
    end
    local rows = ns.Recommend(equipped, candidates, profile, {crit = 1}, 1, loot)
    if profile.checks.effects then ns.EffectWarnings(rows, equipped) end
    if includeTier then
        rows[#rows+1] = {link = "gloves", slot = 10, missing = includeTier.missing or "Missing tier", catalyst = includeTier}
    end
    return rows, false, nil, equipped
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
assert(not window.settingsButton)
profile.showSettingsButton = true
ns.RefreshPopupSkin()
local cog = window.settingsButton
assert(cog:IsShown() and cog.enabled and cog.anchor == "RIGHT" and cog.x == window.CloseButton and cog.y == "LEFT")
cog:OnEnter()
assert(cog.atlas:find("hover") and tipLines[1] == "/mgc options")
cog:OnLeave()
assert(not cog.atlas:find("hover"))
cog:OnClick()
assert(settingsOpens == 1 and not window:IsShown() and not window.items and worn[1].link == "helm")
profile.showSettingsButton = false
ns.Check("trigger", {["new gloves"] = true})
assert(window.settingsButton == cog and not cog:IsShown())
profile.showSettingsButton = true
ns.RefreshPopupSkin()
assert(cog:IsShown() and cog.enabled)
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
assert(window.checks.text == "Additional Checks" and row.height == 46)
includeTier.missing = "Missing enchant, socket (Miasmic Jewelbinder) and tier"
ns.Check("manual")
assert(row.detail.width == 350 and row.detail.text:find("Miasmic Jewelbinder") and row.height == 60)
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
-- Setting a bonus within reach must never turn a downgrade into a suggestion.
includeTier, profile.mode = false, "popup"
worn = {[1] = piece(1, "helm", 10, true), [10] = piece(10, "gloves", 10)}
bag = {piece(10, "set gloves", 8, true)}
ns.Check("trigger")
assert(not window:IsShown() and not window.items)
bag[1] = piece(10, "set gloves", 12, true)
ns.Check("manual")
assert(#window.items == 1 and row.item.tierTarget == 2 and row.detail.text:find("Complete 2%-set"))
assert(row.action.text == "Equip" and row.action.enabled and not window.checks.shown)
row:OnEnter()
assert(table.concat(tipLines, " "):find("2%-piece bonus"))
worn[3], worn[5] = piece(3, "pads", 10, true), piece(5, "chest", 10, true)
ns.Check("manual")
assert(row.item.tierTarget == 4 and row.detail.text:find("Complete 4%-set") and row.action.enabled)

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

-- Compact chat keeps the comparison unit, bank source, and review warnings.
local function chat(compact)
    profile.simplifyOutputs, messages = compact, {}
    print = function(text) messages[#messages+1] = text end
    ns.Check("manual")
    print = log
    return messages
end
chat(true)
assert(#messages == 1 and messages[1] == "MGC: Review spare dagger -10 score (Dagger recommended for main hand)")
worn = {[16] = piece(16, "staff", 0)}
worn[16].both = true
bag, bankItem = {piece(16, "wand", 0)}, piece(17, "book", 0)
bag[1].level, bankItem.level = 310, 303
chat(true)
assert(#messages == 1 and messages[1] == "MGC: wand + (Bank) book +6.5 ilvl")
chat(false)
assert(messages[1]:find("Mythic Gear Checker  1. Main hand wand   2. Off hand (Bank) book", 1, true))
bankItem = nil
worn = {[1] = piece(1, "helm", 10, true), [10] = piece(10, "gloves", 10)}
bag = {piece(10, "set gloves", 8, true)}
assert(chat(true)[1] == "MGC: No upgrades or missing enhancements found." and #messages == 1)
assert(chat(false)[1] == "Mythic Gear Checker  No upgrades or missing enhancements found." and #messages == 1)
bag = {piece(10, "set gloves", 10.000001, true)}
chat(true)
assert(#messages == 1 and messages[1] == "MGC: set gloves +0.000001 score (2-set)")
chat(false)
assert(messages[1]:find("Complete 2%-set") and not messages[1]:find("Review"))
worn[3], worn[5] = piece(3, "pads", 10, true), piece(5, "chest", 10, true)
assert(chat(true)[1] == "MGC: set gloves +0.000001 score (4-set)")
assert(chat(false)[1]:find("Complete 4%-set"))
worn[3], worn[5] = nil, nil
includeTier = {charges = 1, tierCount = 2}
bag = {piece(3, "new A", 5)}
chat(true)
assert(#messages == 2 and messages[1]:find("MGC: new A +5 score", 1, true) and messages[1]:find("proc"))
assert(messages[2] == "MGC: gloves Missing tier")
bag, includeTier = {}, nil
assert(chat(true)[1] == "MGC: No upgrades or missing enhancements found.")
assert(chat(false)[1] == "Mythic Gear Checker  No upgrades or missing enhancements found.")
print("Paired equip, weapon reviews, loot, effects, tier upgrades and chat tests passed.")

-- Equip All uses the same recommendations and widgets. Deliver bag and
-- equipment events independently to exercise the confirmation boundary.
local timers, swaps, delayed = {}, {}, false
function C_Timer.NewTimer(_, fn)
    local timer = {run = fn}
    function timer:Cancel() self.run = noop end
    timers[#timers + 1] = timer
    return timer
end
local function flush()
    for i = 1, 64 do
        if not timers[1] then return end
        table.remove(timers, 1).run()
    end
    error("Equip All kept retrying")
end
function C_Container.PickupContainerItem(_, index) cursor = assert(bag[index]) end
local function confirm(step)
    local slot, item = step.slot, step.item
    worn[slot], bag[item.index] = item, worn[slot]
    if item.both then worn[17] = nil end
    changes:OnEvent("PLAYER_EQUIPMENT_CHANGED", slot)
end
function EquipCursorItem(slot)
    assert(not swaps[1] or swaps[#swaps].scan < scans, "Each swap requires a fresh scan")
    swaps[#swaps + 1] = {item = cursor, slot = slot, scan = scans}
    if not delayed then confirm(swaps[#swaps]) end
end
local all = window.equipAll
local function expectAll(count)
    assert(window:IsShown() and all:IsShown() and all.enabled)
    assert(all.text == "Equip All (" .. count .. ")" and all.anchor == "TOP" and all.x == 0)
end
profile.mode, profile.newLoot = "popup", true

-- The weaker alternative has a higher item level. Choose the weighted best
-- once across all pages, even when clicking on a page with reminders.
worn, bag = {}, {}
for i, slot in ipairs({1, 2, 3, 5, 6, 7}) do bag[i] = piece(slot, "upgrade " .. i, 15) end
bag[7] = piece(1, "higher level", 11)
bag[7].level = 350
includeTier = {charges = 1, tierCount = 0}
ns.Check("manual")
expectAll(6)
assert(window.next.enabled and all.y < window.rows[5].y)
window.next:OnClick()
expectAll(6)
assert(window.checks.shown and all.y < row.y and all.y > window.checks.y)
assert(window.upgrades.text == "Gear Upgrades")
all:OnClick()
assert(not cog.enabled)
cog:OnClick()
assert(settingsOpens == 1 and window:IsShown())
flush()
assert(cog.enabled)
assert(#swaps == 6 and worn[1].link == "upgrade 1" and bag[7] and not all:IsShown())

-- A weapon review, a tier downgrade, a bank upgrade and a reminder
-- cannot turn a single proc-bearing upgrade into a batch.
worn = {[1] = piece(1, "helm", 10, true), [10] = piece(10, "gloves", 10), [16] = piece(16, "sword", 20)}
worn[16].mismatch = "Dagger recommended for main hand"
bankItem = piece(2, "bank necklace", 20)
bag = {piece(10, "set gloves", 8, true), piece(16, "dagger", 10), piece(3, "new A", 15)}
ns.Check("manual")
assert(#window.items == 4 and not all:IsShown())
assert(window.items[2].effectWarning and window.items[3].weaponReview)
for _, result in ipairs(window.items) do assert(result.link ~= "set gloves") end
-- Turning the same tier piece into a real upgrade must retain tierTarget.
bag[1] = piece(10, "set gloves", 12, true)
swaps = {}
ns.Check("manual")
expectAll(2)
assert(window.items[3].tierTarget == 2 and window.rows[3].action.enabled)
all:OnClick()
flush()
assert(#swaps == 2 and worn[3].link == "new A" and worn[10].link == "set gloves")
assert(not worn[2] and worn[16].link == "sword" and not all:IsShown())
bankItem, includeTier = nil, nil

-- Start with a small individual loss to protect the bonus. The partner
-- is older than the loot alert and must still finish the approved pair.
worn = {[1] = piece(1, "helm", 10, true), [3] = piece(3, "shoulders", 10, true), [10] = piece(10, "gloves", 10)}
bag, swaps = {piece(1, "new helm", 14), piece(10, "new gloves", 9, true), piece(11, "ring", 12)}, {}
ns.Check("trigger", {["new gloves"] = true, ring = true})
expectAll(3)
all:OnClick()
flush()
local first = swaps[1].slot == 10 and 1 or 2
assert(#swaps == 3 and swaps[first].slot == 10 and swaps[first + 1].slot == 1 and not window:IsShown())

for _, slot in ipairs({11, 13, 16}) do
    worn = {[slot] = piece(slot, "old A", 10), [slot+1] = piece(slot+1, "old B", 12)}
    bag, swaps = {piece(slot, "new A", 15), piece(slot, "new B", 13)}, {}
    for _, item in ipairs(bag) do item.slots = {slot, slot+1} end
    ns.Check("manual")
    expectAll(2)
    assert(row.item.partner)
    all:OnClick()
    flush()
    assert(#swaps == 2 and worn[slot].link == "new A" and worn[slot+1].link == "new B")
end

-- Both hands need correcting. The approved pair gains 30 points, but
-- leaving the off hand until last would turn it into a weapon review.
worn = {[16] = piece(16, "sword A", 290), [17] = piece(17, "sword B", 320)}
worn[16].mismatch, worn[17].mismatch = "Use a dagger", "Use a dagger"
bag, swaps = {piece(16, "dagger A", 330), piece(16, "dagger B", 310)}, {}
for _, item in ipairs(bag) do item.slots = {16,17} end
ns.Check("manual")
expectAll(2)
assert(row.item.slot == 16 and row.item.gain == 30)
all:OnClick()
flush()
assert(#swaps == 2 and swaps[1].slot == 17 and worn[16].link == "dagger A" and worn[17].link == "dagger B")

-- The first swap turns two separate upgrades into a tier-preserving pair.
worn = {[1] = piece(1, "helm", 10, true), [3] = piece(3, "pads", 10, true),
    [5] = piece(5, "chest", 10, true), [10] = piece(10, "gloves", 10)}
bag, swaps = {piece(1, "new helm", 15), piece(3, "new pads", 12), piece(10, "set gloves", 12, true)}, {}
ns.Check("manual")
expectAll(3)
all:OnClick()
flush()
assert(#swaps == 3 and swaps[2].slot == 10 and worn[10].setID and worn[5].setID)

-- A two-hander takes both hands, but only counts as one piece.
worn = {[16] = piece(16, "wand", 60), [17] = piece(17, "book", 50)}
bag, swaps = {piece(16, "staff", 120), piece(1, "head", 15)}, {}
bag[1].both = true
ns.Check("manual")
expectAll(2)
all:OnClick()
flush()
assert(#swaps == 2 and worn[16].link == "staff" and not worn[17] and worn[1])
-- The reverse switch must start with the main hand.
bag, swaps = {piece(16, "sword", 65), piece(17, "orb", 60)}, {}
ns.Check("manual")
expectAll(2)
all:OnClick()
flush()
assert(#swaps == 2 and swaps[1].slot == 16 and swaps[2].slot == 17)

local function begin()
    worn, bag, swaps = {}, {piece(1, "hat", 12), piece(3, "pads", 13)}, {}
    ns.Check("manual")
    expectAll(2)
end
begin()
cursor = "carried item"
all:OnClick()
flush()
assert(#swaps == 0 and cursor == "carried item")
cursor = nil
-- A bag event alone cannot confirm the first pickup. Suppress all click
-- paths until confirmation, then follow the original GUID after a bag sort.
begin()
delayed = true
all:OnClick()
assert(not all.enabled and not row.action.enabled and not row.ignore.enabled)
all:OnClick()
row.action:OnClick()
row:OnClick()
changes:OnEvent("BAG_UPDATE_DELAYED")
table.remove(timers, 1).run()
assert(#swaps == 1 and not next(worn))
delayed = false
confirm(swaps[1])
local index, remaining = next(bag)
bag[4], bag[index] = remaining, piece(remaining.slots[1], "new arrival", 90)
ns.Check("trigger", {["new arrival"] = true})
flush()
assert(#swaps == 2 and swaps[2].item == remaining and bag[index].link == "new arrival")

-- An unconfirmed request must time out without repeating or advancing.
begin()
delayed = true
all:OnClick()
flush()
delayed = false
assert(#swaps == 1 and not next(worn) and not cursor and all.enabled)
row.action:OnClick()
flush()
assert(#swaps == 2 and worn[1] and not worn[3] and not all:IsShown())

local function interrupt(stop)
    begin()
    all:OnClick()
    assert(#swaps == 1)
    local index, remaining = next(bag)
    stop(index, remaining)
    flush()
    if combat then
        combat = false
        changes:OnEvent("PLAYER_REGEN_ENABLED")
    end
    remaining.locked = nil
    changes:OnEvent("BAG_UPDATE_DELAYED")
    flush()
    assert(#swaps == 1 and not cursor)
end
interrupt(function() combat = true changes:OnEvent("PLAYER_REGEN_DISABLED") end)
interrupt(function() window:Hide() end)
interrupt(function(_, item) item.locked = true end)
interrupt(function(i) bag[i] = nil end)
-- A same-link copy in the target slot does not confirm the requested swap.
interrupt(function() worn[swaps[1].slot].guid = "unexpected equipped copy" end)
interrupt(function(_, item)
    local slot = item.slots[1]
    worn[slot] = piece(slot, "external swap", 1)
end)
interrupt(function(i, item)
    bag[i] = piece(item.slots[1], item.link, item.score)
    bag[i].guid = "another copy"
end)

-- All skin providers should get a working button on their own frame.
ElvUI = {{GetModule = function()
    return {HandleFrame = noop, HandleButton = function(_, button) styled[button] = "elvui" end}
end}}
Details = {GetInstance = function() return {row_info = {}} end}
begin()
for _, skin in ipairs({"dialog", "details", "elvui", "ellesmere"}) do
    local previous = window
    profile.skin = skin
    ns.RefreshPopupSkin()
    assert(window.equipAll ~= all and not previous:IsShown())
    assert(window.settingsButton:IsShown() and window.settingsButton.x == window.CloseButton)
    all = window.equipAll
    expectAll(2)
    if skin == "elvui" or skin == "ellesmere" then assert(styled[all] == skin) end
end
all:OnClick()
flush()
assert(#swaps == 2 and not window:IsShown())
print("Equip All popup, skins, selection, confirmation and interruption tests passed.")
