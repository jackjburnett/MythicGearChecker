-- Run from the project root with Lua 5.1.
local ns, events = {}, {}
local worn, bag, gear = {}, {}, {}
local spec, primary = 71, 1
local function noop() end
function CreateFrame()
    return {
        RegisterEvent = function(self, name) events[name] = self end,
        UnregisterEvent = function(self, name) events[name] = nil end,
        SetScript = function(self, name, fn) self[name] = fn end,
    }
end
Enum = { ItemQuality = {Epic = 4}, BankType = { Character = 0 }, ItemArmorSubclass = { Plate = 4 }, ItemClass = { Weapon = 2 } }
C_SpecializationInfo = {
    GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return spec, nil, nil, nil, nil, primary end,
}
function UnitClass() return "Warrior", "WARRIOR", 1 end
local playerLevel = 90
function UnitLevel() return playerLevel end
function GetMaxLevelForLatestExpansion() return 90 end
function GetInventoryItemLink(_, slot) return worn[slot] end
function GetInventoryItemID(_, slot) return worn[slot] and gear[worn[slot]].id end
function InCombatLockdown() return false end
function CanDualWield() return true end
C_SpellBook = { IsSpellKnown = function() return false end }
NUM_BAG_SLOTS = 0
local equippedLevels, bagLevels = {}, {}
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return {slot = slot} end,
    CreateFromBagAndSlot = function(_, id, slot) return {bag = id, slot = slot} end,
}
C_Container = {
    GetContainerNumSlots = function() return #bag end,
    GetContainerItemID = function(_, slot) return gear[bag[slot]].id end,
    GetContainerItemLink = function(_, slot) return bag[slot] end,
}
C_Item = {
    GetItemIconByID = noop,
    GetItemGUID = function(location) return (location.bag or "worn") .. ":" .. location.slot end,
    GetItemInfoInstant = function(link)
        local item = gear[link]
        return item.id, nil, nil, item.loc, nil, item.class, item.subclass or 4
    end,
    GetItemInfo = function(link)
        if link == 275707 then return nil end -- use the socket name fallback
        local item = gear[link]
        return link, link, item.quality or 4, 0, item.required or 90, nil, nil, 1, item.loc, nil, nil, item.class, item.subclass or 4, nil, nil, item.setID
    end,
    GetItemStats = function(link) return gear[link].stats end,
    GetCurrentItemLevel = function(location)
        local slot = location.slot
        if location.bag then
            assert(location.bag == 0 or location.bag == 6)
            return bagLevels[slot] or gear[bag[slot]].level
        end
        return equippedLevels[slot] or gear[worn[slot]].level
    end,
    GetDetailedItemLevelInfo = function(link) return gear[link].level, gear[link].preview end,
    GetItemUniquenessByID = noop,
    GetItemUniqueness = function(link) return gear[link].group, 1 end,
    IsEquippableItem = function() return true end,
    GetItemSpecInfo = function(link) return gear[link].specs end,
    DoesItemContainSpec = function() return true end,
    GetItemNumSockets = function(link) return gear[link].sockets or 0 end,
    GetItemGemID = noop,
    GetItemUpgradeInfo = function(link) return gear[link].track end,
}
C_TooltipInfo = {
    GetHyperlink = function(link)
        return {lines = {{leftText = gear[link].tooltip or link}}}
    end,
}
for _, file in ipairs({"Core", "Stats", "PawnWeights", "Sockets", "Weapons", "Tier", "Combinations", "EquipAll", "Effects", "Gear", "Environments"}) do
    assert(loadfile(file .. ".lua"))("MythicGearChecker", ns)
end

-- Migration must keep the shared copy as the template for untouched specs,
-- never a live reference to a spec's mutable priorities or weights.
do
    local shared = {mode = "chat", ignoredSlots = {[1] = false}, ignoredItems = {}, environments = {},
        statMode = "weighted", weights = {haste = 0.6}, priority = {"haste", "crit"}, usePriority = true,
        useTertiary = true, breakdown = true, pawnScale = "old", showSettingsButton = false, onlyBest = false}
    MythicGearCheckerDB = {profiles = {character = shared}, bank = {}}
    assert(ns.GetProfile() == shared and not shared.ignoreSpecificSlots)
    assert(not shared.showSettingsButton and not shared.onlyBest)
    local a = ns.StatSettings()
    assert(a.statMode == "weighted" and a.priority[3] == "none" and a.usePriority and a.tierIgnoresPriority)
    assert(a.useTertiary and a.breakdown and a.pawnScale == "old")
    a.weights.haste, a.priority[1], a.pawnScale = 5, "mastery", "new"
    local b = ns.StatSettings(72)
    assert(b.weights.haste == 0.6 and b.priority[1] == "haste" and b.pawnScale == "old")
    assert(b.weights ~= shared.weights and b.priority ~= shared.priority)

    local arms = {mode = "popup", ignoredSlots = {[3] = true}, triggers = {loot = false},
        weights = {crit = 3}, statMode = "weighted", priority = {}, ignoredItems = {[5] = true}}
    local fury = {mode = "chat", statMode = "pawn", pawnScale = "Fury", weights = {}, priority = {}}
    MythicGearCheckerDB = {perSpec = true, profiles = {character = shared, [71] = arms, [72] = fury}, bank = {}}
    spec = 0
    assert(ns.GetProfile() == shared and ns.GetDB().perSpec)
    spec = 71
    assert(ns.GetProfile() == arms and arms.ignoreSpecificSlots and not arms.triggers.loot)
    assert(ns.StatSettings().weights.crit == 3 and not ns.GetDB().perSpec)
    spec = 72
    assert(ns.GetProfile() == arms and ns.GetProfile().ignoredItems[5])
    assert(ns.StatSettings() == fury and fury.pawnScale == "Fury" and fury.mode == "chat")
    assert(not ns.StatSettings(73).usePriority and not next(ns.StatSettings(73).weights))
    spec, MythicGearCheckerDB = 71, nil
end

local p = ns.GetProfile()
assert(p.checks.ignoreLevelling == true)
assert(p.checks.enchants and p.checks.gems and p.checks.sockets and p.checks.tier)
-- General checks stay shared and stat selections are always per spec.
p.checks.sockets, p.checks.tier = false, false
assert(p.onlyBest and p.showSettingsButton and not p.simplifyOutputs and not p.ignoreSpecificSlots)
local priorities = ns.StatSettings()
assert(priorities.statMode == "simple" and not priorities.usePriority and p.environments.world == false)
priorities.weights.primary = 2
spec, primary = 72, 2
assert(ns.StatSettings().weights.primary == nil)
assert(ns.GetProfile() == p and not p.checks.sockets and not p.checks.tier)
spec, primary = 71, 1
assert(ns.StatSettings().weights.primary == 2)
-- Exercise the full recommendation list and slot filters throughout the legacy cases.
p.onlyBest, p.ignoreSpecificSlots = false, true
p.checks.enchants = false

local function item(id, loc, level, stats, class)
    local link = "item:" .. id .. ":0"
    gear[id] = { id = id, loc = "INVTYPE_" .. loc, level = level, stats = stats, class = class or 4 }
    if loc == "2HWEAPON" then gear[id].subclass = 5 end
    gear[link] = gear[id]
    return link
end
local function scan(count)
    local rows, pending = ns.Scan(p)
    assert(not pending)
    assert(#rows == count, "expected " .. count .. " results, got " .. #rows)
    return unpack(rows)
end

-- A live Pawn scale can favor lower-level gear. Read it once per scan,
-- including when more than one candidate is present.
do
    local reads, haste = 0, 4
    function PawnIsReady() return true end
    function PawnGetAllScalesEx() return {{Name = "Test", IsVisible = true}} end
    function PawnGetAllStatValues() reads = reads + 1 return {HasteRating = haste, MasteryRating = 1} end
    priorities.statMode, priorities.usePriority = "pawn", true
    worn[1] = item(101, "HEAD", 300, {ITEM_MOD_MASTERY_RATING_SHORT = 10})
    bag = {item(102, "HEAD", 290, {ITEM_MOD_HASTE_RATING_SHORT = 5}), item(103, "HEAD", 310, {})}
    assert(scan(1).link == bag[1] and reads == 1)
    haste = 1
    scan(0)
    assert(reads == 2)
    PawnIsReady = nil
    local rows, pending, warning = ns.Scan(p)
    assert(not pending and warning and #rows == 1 and rows[1].link == bag[2] and not rows[1].score)
    priorities.usePriority = false
    rows, pending, warning = ns.Scan(p)
    assert(not warning and rows[1].link == bag[2])
    bag, worn, priorities.statMode = {}, {}, "simple"
end

-- A batch rescan must keep the approved assignments after a bag sort.
-- Neither a higher-level drop nor the bank can replace one of these rings.
do
    local getGUID = C_Item.GetItemGUID
    C_Item.GetItemGUID = function(loc) return (loc.bag and bag or worn)[loc.slot] end
    local a, b, drop = item(401, "FINGER", 310), item(402, "FINGER", 315), item(403, "FINGER", 340)
    worn = {[11] = item(404, "FINGER", 300), [12] = item(405, "FINGER", 290)}
    bag = {a, b}
    local rows, pending, warning, equipped = ns.Scan(p, {[a] = true})
    assert(not pending and not warning and equipped[11].guid == worn[11])
    local plan = ns.EquipPlan(rows, equipped, p, function() return true end)
    assert(#plan == 2 and plan[1].guid == a and plan[2].guid == b)
    local selected = {[a] = plan[1], [b] = plan[2]}
    ns.GetDB().bank = {{{link = item(406, "FINGER", 350), level = 350}}}
    bag = {b, drop, a}
    rows, pending = ns.Scan(p, {[a] = true, [drop] = true}, selected)
    assert(not pending and #rows == 1 and rows[1].guid == a and rows[1].index == 3 and rows[1].partner.guid == b)
    worn[11], bag[3], selected[a] = a, worn[11], nil
    rows, pending = ns.Scan(p, {[a] = true}, selected)
    assert(not pending and #rows == 1 and rows[1].guid == b and rows[1].slot == 12)
    bag, worn, ns.GetDB().bank, C_Item.GetItemGUID = {}, {}, {}, getGUID
end

-- Timewalking copies can report a minimum level through their shared link.
-- Slot levels must win on both sides, including after a popup refresh.
local scaled = item(15, "HEAD", 30, {})
gear[15].preview = true
worn[1], bag[1], bag[2] = scaled, scaled, scaled
equippedLevels[1], bagLevels[1], bagLevels[2] = 205, 203, 218
local upgrade = scan(1)
assert(upgrade.index == 2 and upgrade.old == 205 and upgrade.level == 218)
bagLevels[2] = 204
scan(0)
bagLevels[2] = 0
local unavailable, retry = ns.Scan(p)
assert(retry and #unavailable == 0)
bagLevels[2], equippedLevels[1] = 218, 0
unavailable, retry = ns.Scan(p)
assert(retry and #unavailable == 0)
equippedLevels[1] = 205

-- Snapshot the bank's actual slot levels, then compare away from the bank.
C_Bank = {
    CanViewBank = function() return true end,
    FetchPurchasedBankTabIDs = function() return {6} end,
}
events.BANKFRAME_OPENED:OnEvent("BANKFRAME_OPENED")
events.BANKFRAME_CLOSED:OnEvent("BANKFRAME_CLOSED")
bag, bagLevels = {}, {}
upgrade = scan(1)
assert(upgrade.bank and upgrade.level == 218 and upgrade.old == 205)
-- A legacy preview-only link must not manufacture a bank upgrade.
ns.GetDB().bank = {{scaled}}
gear[15].level = 350
scan(0)
ns.GetDB().bank, equippedLevels, worn = {}, {}, {}

local crit, haste, mastery = "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_MASTERY_RATING_SHORT"
worn[1] = item(1, "HEAD", 300, {[crit] = 10})
bag[1] = item(2, "HEAD", 299, {[haste] = 20})
gear[2].tooltip = "PvP Item Level 350"
scan(0)
priorities.usePriority, priorities.priority = true, {"crit", "haste", "mastery"}
bag[2] = item(3, "HEAD", 301, {[crit] = 1, [mastery] = 1})
bag[3] = item(4, "HEAD", 301, {[crit] = 1, [haste] = 1})
bag[4] = item(5, "HEAD", 302, {[haste] = 1})
assert(scan(2).link == bag[3])
p.onlyBest = true
assert(scan(1).link == bag[3]) -- second stat wins an item-level tie
p.ignoredSlots[1] = true
scan(0)
p.ignoreSpecificSlots = false
assert(scan(1).link == bag[3] and p.ignoredSlots[1])
local visible, _, _, current = ns.Scan(p)
assert(#ns.EquipPlan(visible, current, p, function() return true end) == 1)
p.ignoreSpecificSlots, p.ignoredSlots[1] = true, nil
p.onlyBest = false
priorities.statMode, priorities.weights = "weighted", {crit = 1, haste = 0.75}
local row = scan(1)
assert(row.link == bag[1] and row.score == 15 and row.oldScore == 10)
-- Hidden tertiary weights should have no effect, even when they are
-- the only nonzero weights saved in this profile.
assert(not priorities.useTertiary)
priorities.weights.speed, priorities.weights.leech, priorities.weights.avoidance, priorities.weights.sturdiness = 2, 3, 4, 5
local stats = gear[2].stats
stats.ITEM_MOD_CR_SPEED_SHORT, stats.ITEM_MOD_CR_LIFESTEAL_SHORT = 2, 3
stats.ITEM_MOD_CR_AVOIDANCE_SHORT, stats.ITEM_MOD_CR_STURDINESS_SHORT = 4, 10
assert(scan(1).score == 15)
priorities.useTertiary = true
assert(scan(1).score == 15 + 4 + 9 + 16 + 5)
priorities.useTertiary = false
assert(scan(1).score == 15 and priorities.weights.speed == 2)
assert(not ns.ActiveWeights({usePriority = true, statMode = "weighted", weights = {speed = 2}}))
p.ignoredItems[2] = true
scan(0)
p.ignoredItems = {}
bag = {}
ns.GetDB().bank = {{ "item:2:0" }}
assert(scan(1).bank)
gear[1].stats = nil
local rows, pending = ns.Scan(p)
assert(pending and #rows == 0)
ns.GetDB().bank = {}
gear[1].stats = {}

local adaptive = {ITEM_MOD_STRENGTH_SHORT = 12, ITEM_MOD_AGILITY_SHORT = 11, ITEM_MOD_INTELLECT_SHORT = 10}
priorities.weights = {primary = 1.5}
assert(ns.Score(adaptive, priorities.weights, 1) == 18)
assert(ns.Score(adaptive, priorities.weights, 2) == 16.5)
assert(ns.Score(adaptive, priorities.weights, 4) == 15)
for _, stat in ipairs(ns.stats) do
    if stat[3] then assert(ns.Score({[stat[3]] = 1}, {[stat[1]] = 0.25}, 1) == 0.25) end
end
spec = 251 -- Frost supports both dual wield and two-handed weapons.
priorities = ns.StatSettings()
priorities.weights.primary = 1.5
worn = {
    [16] = item(6, "WEAPON", 310, {ITEM_MOD_STRENGTH_SHORT = 5}, 2),
    [17] = item(7, "WEAPON", 309, {ITEM_MOD_STRENGTH_SHORT = 6}, 2),
}
bag = {
    item(8, "2HWEAPON", 315, {ITEM_MOD_STRENGTH_SHORT = 10}, 2),
    item(9, "2HWEAPON", 300, adaptive, 2),
    item(10, "WEAPON", 320, {ITEM_MOD_INTELLECT_SHORT = 99}, 2),
}
-- With priority disabled, saved settings and missing stat data cannot
-- exclude an otherwise eligible weapon or promote a lower-level item.
priorities.usePriority = false
local readStats = C_Item.GetItemStats
C_Item.GetItemStats = function() error("Item-level checks must not read stats") end
for _, mode in ipairs({"simple", "weighted"}) do
    priorities.statMode = mode
    local mainHand, offHand = scan(2)
    assert(mainHand.link == bag[1] and mainHand.old == 309.5 and not mainHand.score)
    assert(offHand.link == bag[3] and offHand.old == 309 and not offHand.score)
    primary = nil
    scan(2)
    primary = 1
end
C_Item.GetItemStats = readStats
priorities.usePriority = true
row = scan(1)
assert(row.slot == 16 and row.oldScore == 16.5 and row.score == 18)
p.ignoredSlots[17] = true
scan(0)
p.ignoredSlots = {}

spec = 71
priorities = ns.StatSettings()
worn = {[11] = item(11, "FINGER", 300, {[crit] = 10}), [12] = item(12, "FINGER", 310, {[crit] = 1})}
bag = {item(13, "FINGER", 290, {[crit] = 15})}
priorities.weights = {crit = 1}
assert(scan(1).slot == 12)
gear[11].group, gear[13].group = 42, 42
assert(scan(1).slot == 11)
priorities.weights = {primary = 1}
gear[13].level = 315
assert(scan(1).oldScore == nil)

-- Optimize both slots together. Equal results keep the equipped piece.
do
    assert(p.checks.trinketSpec and p.checks.effects and p.checks.tierCompletion == nil)
    priorities.usePriority = false
    worn = {[11] = item(51, "FINGER", 280, {[crit] = 10}), [12] = item(52, "FINGER", 290, {[crit] = 12})}
    bag = {item(53, "FINGER", 300, {[crit] = 14}), item(54, "FINGER", 305, {[crit] = 13})}
    local pair = scan(1)
    assert(pair.slot == 11 and pair.partner.slot == 12 and pair.old == 570 and pair.level == 605)
    assert(pair.reason == "Rings" and pair.link ~= pair.partner.link)
    local fresh = ns.Scan(p, {["0:2"] = true})
    assert(#fresh == 1 and fresh[1].partner)
    gear[53].level = 290
    assert(not scan(1).partner)
    gear[53].level = 279
    assert(#ns.Scan(p, {["0:1"] = true}) == 0)
    gear[53].level = 300
    p.ignoredSlots[12] = true
    assert(scan(1).link == bag[2] and not scan(1).partner)
    p.ignoredSlots[12] = nil
    gear[53].group, gear[54].group = 101, 101
    assert(scan(1).link == bag[2] and not scan(1).partner)
    -- An existing ring can require the opposite slot or a particular order.
    gear[54].group, gear[52].group = nil, 101
    gear[51].group, gear[54].group = 102, 102
    pair = scan(1)
    assert(pair.partner and ((pair.link == bag[2] and pair.slot == 11) or (pair.link == bag[1] and pair.slot == 12)))
    gear[51].group, gear[52].group, gear[53].group, gear[54].group = nil, nil, nil, nil
    priorities.usePriority, priorities.weights, priorities.breakdown = true, {crit = 1}, true
    pair = scan(1)
    assert(pair.oldScore == 22 and pair.score == 27 and pair.breakdown[1]:find("+5", 1, true))
    gear[53].stats[crit] = 9
    assert(scan(1).link == bag[2] and not scan(1).partner)
    priorities.usePriority, priorities.breakdown = false, false
    local bankLink = item(55, "FINGER", 350, {})
    ns.GetDB().bank = {{bankLink}}
    local first, second = scan(2)
    assert(first.needsBank and first.level == 655 and not second.needsBank and second.level == 605)
    p.onlyBest = true
    assert(scan(1).needsBank)
    gear[55].level = 300
    assert(not scan(1).needsBank) -- prefer the bag pair on a tie
    p.onlyBest = false
    ns.GetDB().bank = {}
    bag[2] = bag[1]
    pair = scan(1)
    assert(pair.partner and pair.guid ~= pair.partner.guid)
    bag[2] = nil
    assert(not scan(1).partner)

    -- Explicit loot tags, universal items, fixed primaries, unknown
    -- specialization, disabled checks and tooltip effects.
    worn = {[13] = item(61, "TRINKET", 280, {}), [14] = item(62, "TRINKET", 290, {})}
    bag = {item(63, "TRINKET", 305, {}), item(64, "TRINKET", 310, {})}
    gear[63].specs, gear[64].specs = {72, 71}, {65, 270}
    assert(scan(1).link == bag[1] and #ns.Scan(p, {["0:2"] = true}) == 0)
    ns.GetDB().bank = {{item(65, "TRINKET", 340, {})}}
    gear[65].specs = {256}
    assert(scan(1).link == bag[1])
    ns.GetDB().bank = {}
    p.checks.trinketSpec = false
    assert(scan(1).reason == "Trinkets")
    p.checks.trinketSpec = true
    spec = 0
    assert(scan(1).partner)
    spec = 71
    gear[64].specs, gear[64].stats = {}, {ITEM_MOD_INTELLECT_SHORT = 120}
    assert(not scan(1).partner)
    gear[64].stats = adaptive
    assert(scan(1).partner)
    gear[64].specs, gear[64].stats = nil, {}
    gear[61].tooltip, gear[64].tooltip = "Use: Example", "Chance on hit: Example"
    pair = scan(1)
    assert(pair.partner and pair.effectWarning:find("proc") and #pair.effectDetails == 2)
    p.checks.effects = false
    assert(not scan(1).effectWarning)
    p.checks.effects = true
end

bag, worn = {}, {[1] = "item:1:0"}
scan(0)
p.checks.sockets = true
assert(scan(1).missing == "Missing socket (Miasmic Jewelbinder)")
gear[1].tooltip = "Increases item level to a minimum of 330 in PvP"
scan(0)
gear[1].tooltip, gear[1].level = nil, 279
gear[1].track = {maxItemLevel = 289}
scan(0)
gear[1].track = {maxItemLevel = 295}
scan(1)
gear[1].sockets = 1
assert(scan(1).missing == "Missing gem")

-- Levelling gear should still participate in upgrade comparisons.
p.checks.enchants = true
gear[1].required = 87
playerLevel = 88
bag = {item(14, "HEAD", 280, {})}
gear[14].required = 88
assert(scan(1).link == bag[1])
bag = {}
playerLevel = 90
scan(0)
gear[1].sockets = 0
scan(0)
p.checks.ignoreLevelling = false
assert(ns.GetProfile().checks.ignoreLevelling == false)
assert(scan(1).missing == "Missing enchant and socket (Miasmic Jewelbinder)")
gear[1].sockets = 1
playerLevel = 88
assert(scan(1).missing == "Missing enchant and gem")
-- Existing profiles get the new default, without resetting individual checks.
p.checks.ignoreLevelling = nil
assert(ns.GetProfile().checks.ignoreLevelling and p.checks.sockets)
scan(0)
playerLevel, gear[1].required = 90, 90
assert(scan(1).missing == "Missing enchant and gem")

-- Either newly looted member can enable a pair. An unrelated GUID cannot.
local function checkLootPair(first, second)
    for _, guid in ipairs({"0:1", "0:2"}) do
        local matches, retry = ns.Scan(p, {[guid] = true})
        assert(not retry and #matches == 1)
        assert(matches[1].link == first and matches[1].partner.link == second)
    end
    local matches, retry = ns.Scan(p, {["0:3"] = true})
    assert(not retry and #matches == 0)
end

assert(p.preserveTier and not p.checks.tier)
p.checks.enchants, p.checks.sockets, priorities.usePriority = false, false, false
local currentSet, previousSet = 2067, 1990
local function setPiece(id, slot)
    local link = item(id, slot, 300, {[crit] = 10})
    gear[id].setID = currentSet
    return link
end

-- Only Epic current-season pieces that progress the next tier bonus can
-- bypass Simple priorities. The fourth ends the exception for the whole plan.
do
    worn = {[1] = setPiece(451, "HEAD"), [3] = setPiece(452, "SHOULDER"), [5] = setPiece(453, "CHEST")}
    bag = {item(454, "HAND", 315, {[haste] = 5}), item(455, "LEGS", 310, {[haste] = 6})}
    gear[454].setID, gear[455].setID = currentSet, currentSet
    p.onlyBest = true
    priorities.statMode, priorities.usePriority = "simple", true
    priorities.priority = {"crit", "mastery", "none"}
    local best = scan(1)
    assert(best.tierException and best.link == bag[1])
    p.onlyBest = false
    local rows, _, _, equipped = ns.Scan(p)
    assert(#rows == 2 and #ns.EquipPlan(rows, equipped, p, function() return true end) == 1)
    priorities.tierIgnoresPriority = false
    scan(0)
    priorities.tierIgnoresPriority = true
    gear[454].setID, gear[455].quality = previousSet, 3
    scan(0)
    gear[454].setID, gear[455].quality = currentSet, 4
    worn[7] = setPiece(456, "LEGS")
    scan(0)
    worn[7] = nil
    priorities.statMode, priorities.usePriority = "weighted", false
end

-- A stronger helm may displace tier only if we can equip the same set in
-- another slot first, and the two changes together are strictly better.
for _, pieces in ipairs({2, 4}) do
    worn = {
        [1] = setPiece(20, "HEAD"), [3] = setPiece(21, "SHOULDER"),
        [10] = item(22, "HAND", 300, {[haste] = 12}),
    }
    if pieces == 4 then
        worn[5], worn[7] = setPiece(23, "CHEST"), setPiece(24, "LEGS")
    end
    bag = {item(25, "HEAD", 310, {[crit] = 18})}
    scan(0)
    p.preserveTier = false
    assert(scan(1).slot == 1)
    p.preserveTier = true
    gear[25].setID = currentSet
    assert(not scan(1).partner)
    gear[25].setID = previousSet
    scan(0)
    gear[25].setID = nil
    bag[2] = item(26, "HAND", 291, {[haste] = 8})
    gear[26].setID = previousSet
    scan(0)
    gear[26].setID = currentSet
    gear[26].quality = 3
    scan(0) -- no non-Epic replacement in a tier-preserving swap
    gear[26].quality = 4
    row = scan(1)
    assert(row.link == bag[2] and row.slot == 10 and row.partner.link == bag[1] and row.partner.slot == 1)
    assert(row.reason == "Keep " .. pieces .. "-set" and row.gain == 1)
    checkLootPair(bag[2], bag[1])
    -- A better bank swap should not hide the pair we can equip now.
    local bankGloves = item(27, "HAND", 299, {[haste] = 9})
    gear[27].setID = currentSet
    ns.GetDB().bank = {{bankGloves}}
    local bankSwap, bagSwap = scan(2)
    p.onlyBest = true
    local only, pending, _, equipped = ns.Scan(p)
    assert(#only == 1 and not pending)
    local best = only[1]
    assert(best.needsBank and best.partner and best.link == bankGloves)
    assert(#ns.EquipPlan(only, equipped, p, function() return true end) == 0)
    p.onlyBest = false
    assert(bankSwap.needsBank and bankSwap.link == bankGloves and bankSwap.gain == 9)
    assert(not bagSwap.needsBank and bagSwap.link == bag[2] and bagSwap.gain == 1)
    gear[27].level = 291
    assert(not scan(1).needsBank)
    ns.GetDB().bank = {}
    gear[26].level = 290
    scan(0)
    gear[26].level = 289
    scan(0)

    -- +8 crit and -4 haste, despite the lower combined item level.
    priorities.usePriority, priorities.weights, priorities.breakdown = true, {crit = 1, haste = 1.5}, true
    row = scan(1)
    assert(row.oldScore == 28 and row.score == 30 and row.gain == 2)
    assert(#row.breakdown == 2 and row.breakdown[1]:find("+8", 1, true) and row.breakdown[2]:find("-4", 1, true))
    priorities.weights.haste = 2
    scan(0)
    priorities.weights.haste = 2.5
    scan(0)
    priorities.usePriority, priorities.breakdown, gear[26].level = false, false, 291
    p.ignoredSlots[1] = true
    scan(0)
    p.ignoredSlots = {[10] = true}
    scan(0)
    -- Ignoring a worn shoulder does not remove it from the set count.
    p.ignoredSlots = {[3] = true}
    assert(scan(1).partner.slot == 1)
    p.ignoredSlots = {}
    p.ignoredItems[26] = true
    scan(0)
    p.ignoredItems = {}

    -- A third or fifth equipped piece makes the helm swap safe alone.
    worn[10], bag[2] = bag[2], nil
    assert(not scan(1).partner)
end

-- Don't break a second active two-piece bonus to save the first one.
worn[10], bag[2] = "item:22:0", worn[10]
gear[22].setID, gear[23].setID, gear[24].setID = previousSet, previousSet, nil
scan(0)
gear[22].setID = nil
assert(scan(1).partner.link == bag[1])
gear[20].setID, gear[21].setID = 1458, 1458
assert(not scan(1).partner)
gear[20].setID, gear[21].setID = currentSet, currentSet
gear[26].group, gear[20].group = 100, 100
scan(0) -- new gloves conflict with the helm still worn at step one
gear[20].group, gear[25].group = nil, 100
scan(0) -- new pieces conflict with each other
gear[26].group, gear[22].group = nil, 100
assert(scan(1).partner.link == bag[1]) -- old gloves already removed at step two

-- Missing tier is an equipped-item reminder, not a generic tier count.
do
    bag, p.checks.tier, p.ignoredSlots = {}, true, {[1] = true}
    local charges, tokens, currency, amount = 0, 0, 3465, 1
    local valid, atCatalyst, reads = true, false, 0
    C_CurrencyInfo = {GetCurrencyInfo = function(id)
        assert(id == 3465)
        return {quantity = charges}
    end}
    C_Item.GetItemCount = function(id, bank, _, reagent, account)
        assert(id == 274707 and not bank and not reagent and not account)
        return tokens
    end
    C_Item.IsItemConvertibleAndValidForPlayer = function(loc)
        reads = reads + 1
        assert(loc.slot == 10 or loc.slot == 7)
        return valid
    end
    Enum.UIItemInteractionType = {ItemConversion = 1}
    C_ItemInteraction = {
        GetItemConversionCurrencyCost = function(loc)
            if currency then return {currencyID = currency, amount = amount} end
        end,
        GetItemInteractionInfo = function() if atCatalyst then return {interactionType = 1} end end,
    }
    worn = {[1] = setPiece(81, "HEAD"), [3] = setPiece(82, "SHOULDER"),
        [10] = item(83, "HAND", 310, {}), [9] = item(84, "WRIST", 310, {})}
    scan(0)
    assert(reads == 0)
    tokens = 1
    -- Even a positive conversion cost and a token cannot qualify non-Epics.
    for _, quality in ipairs({2, 3, 5, 7}) do
        gear[83].quality = quality
        scan(0)
    end
    assert(reads == 0)
    gear[83].quality = 4
    C_TradeSkillUI = {GetItemCraftedQualityByItemInfo = function() return 5 end}
    scan(0)
    C_TradeSkillUI = nil
    local note = scan(1)
    assert(note.catalyst.tokens == 1 and note.catalyst.charges == 0 and note.catalyst.tierCount == 2)
    assert(note.link == worn[10] and note.slot == 10 and note.missing == "Missing tier")
    tokens, charges = 0, 1
    assert(scan(1).catalyst.charges == 1)
    gear[83].sockets, p.checks.gems = 1, true
    local combined = scan(1)
    assert(combined.missing == "Missing gem and tier" and combined.catalyst.charges == 1)
    gear[83].quality = 3
    local gem = scan(1)
    assert(gem.missing == "Missing gem" and not gem.catalyst)
    gear[83].quality, gear[83].sockets = 4, 0
    assert(#ns.Scan(p, {["0:1"] = true}) == 0)
    p.ignoredSlots[10] = true
    scan(0)
    p.ignoredSlots[10], p.ignoredItems[83] = nil, true
    scan(0)
    p.ignoredItems[83] = nil
    equippedLevels[3] = 0
    unavailable, retry = ns.Scan(p)
    assert(retry and #unavailable == 0)
    equippedLevels[3] = nil
    playerLevel = 89
    scan(0)
    playerLevel = 90
    valid = false
    scan(0)
    valid, currency = true, 999
    scan(0)
    currency, amount = 3465, 0
    scan(0)
    amount = 2
    scan(0)
    amount, currency, valid = 1, nil, false
    -- Without a conversion cost away from the Catalyst, ilvl by itself
    -- cannot prove season or eligibility. Use only current Veteran+ tracks.
    scan(0)
    gear[83].track = {maxItemLevel = 282}
    scan(0)
    for _, cap in ipairs({295, 308, 321, 334}) do
        gear[83].track.maxItemLevel = cap
        assert(scan(1).slot == 10)
    end
    currency = 0
    scan(0) -- a reported free conversion overrides the upgrade-track fallback
    currency = nil
    gear[83].quality = 3
    scan(0) -- quality still applies when only the upgrade track is known
    gear[83].quality = 4
    atCatalyst = true
    scan(0)
    atCatalyst, currency, valid = false, 3465, true
    worn[7] = item(85, "LEGS", 305, {})
    local opt1, opt2 = scan(2)
    assert(opt1.slot ~= opt2.slot and opt1.catalyst and opt2.catalyst)
    gear[85].setID = currentSet
    assert(scan(1).catalyst.tierCount == 3)
    worn[5] = setPiece(86, "CHEST")
    reads = 0
    scan(0)
    assert(reads == 0)
    gear[86].setID = previousSet
    assert(scan(1).catalyst.tierCount == 3)
    gear[83].setID = previousSet
    scan(0)
    p.checks.tier, p.ignoredSlots = false, {}
end

-- A retired setting from an old profile must not produce a separate tier review.
worn = {[1] = setPiece(71, "HEAD"), [10] = item(72, "HAND", 310, {})}
bag = {setPiece(73, "HAND")}
p.checks.tierCompletion = true
scan(0)
assert(#ns.Scan(p, {["0:1"] = true}) == 0)
p.checks.tierCompletion = nil
gear[73].level, gear[73].quality = 315, 3
row = scan(1)
assert(not row.tierTarget and row.gain == 5)
gear[73].quality = 4
row = scan(1)
assert(row.tierTarget == 2 and row.gain == 5)
assert(ns.Scan(p, {["0:1"] = true})[1].tierTarget == 2)
playerLevel, gear[73].required = 89, 89
assert(not scan(1).tierTarget)
playerLevel = 90

-- One weapon occupying two slots compares against the pair's average
-- item level, but weighted stats are summed in both directions.
spec = 251
priorities = ns.StatSettings()
priorities.usePriority = false
worn = {[16] = item(30, "2HWEAPON", 300, {[crit] = 20}, 2)}
bag = {item(31, "WEAPONMAINHAND", 310, {[crit] = 12}, 2)}
scan(0)
bag[2] = item(32, "WEAPONOFFHAND", 289, {[haste] = 4}, 2)
scan(0)
gear[32].level = 290
scan(0)
gear[32].level = 291
row = scan(1)
assert(row.slot == 16 and row.partner.slot == 17 and row.level == 300.5 and row.old == 300)
checkLootPair(bag[1], bag[2])
for _, slot in ipairs({16, 17}) do
    p.ignoredSlots[slot] = true
    scan(0)
    p.ignoredSlots[slot] = nil
end
gear[31].group, gear[32].group = 101, 101
scan(0)
gear[31].group, gear[32].group = nil, nil
priorities.usePriority, priorities.weights = true, {crit = 1, haste = 1}
scan(0)
priorities.weights.haste = 2
scan(0)
priorities.weights.haste = 2.25
row = scan(1)
assert(row.score == 21 and row.oldScore == 20 and row.gain == 1)
priorities.usePriority = false
worn, bag = {[16] = bag[1], [17] = bag[2]}, {worn[16]}
scan(0)
gear[30].level = 301
row = scan(1)
assert(row.both and row.old == 300.5 and row.level == 301 and row.gain == 0.5)

-- Identical links can fill both hands only with two distinct copies.
worn, bag = {[16] = bag[1]}, {item(33, "WEAPON", 310, {}, 2)}
scan(0)
bag[2] = bag[1]
row = scan(1)
assert(row.index ~= row.partner.index)
-- Keep a bag-only alternative if the strongest pair needs the bank.
ns.GetDB().bank = {{item(34, "WEAPONOFFHAND", 320, {}, 2)}}
local bankPair, bagPair = scan(2)
assert(bankPair.needsBank and bankPair.partner.bank and not bagPair.needsBank)
ns.GetDB().bank, worn, bag = {}, {}, {}

-- Blizzard can mark swords as eligible for Subtlety. Default to daggers
-- in both hands, even when the sword is a much larger ilvl/score upgrade.
spec, primary = 261, 2
priorities = ns.StatSettings()
priorities.statMode = "weighted"
priorities.usePriority, priorities.weights = false, {crit = 1}
local function weapon(id, subclass, level)
    local link = item(id, "WEAPON", level, {[crit] = level}, 2)
    gear[id].subclass = subclass
    return link
end
worn = {[16] = weapon(40, 15, 285), [17] = weapon(41, 15, 295)}
bag = {weapon(42, 7, 340), weapon(43, 15, 300)}
ns.GetDB().bank = {{weapon(44, 7, 330)}}
assert(scan(1).link == bag[2])
priorities.usePriority = true
assert(scan(1).link == bag[2])
local loot = ns.Scan(p, {["0:1"] = true})
assert(#loot == 0)
priorities.usePriority = false
ns.GetDB().bank = {}
-- Both toggles belong to this spec, even with shared profiles. Switching
-- off both restores WoW eligibility without consulting the addon presets.
local sub = ns.WeaponSettings(261)
assert(sub.auto and not sub.manual)
sub.auto = false
assert(scan(1).partner)
sub.manual = true
ns.SetWeaponSelection(261, 16, 15)
ns.SetWeaponSelection(261, 17, 15)
assert(scan(1).link == bag[2])
ns.SetWeaponSelection(261, 16, nil)
-- Make the off hand the weaker slot. The sword should still only be
-- recommended for the unrestricted main hand.
worn[16], worn[17] = worn[17], worn[16]
local sword = scan(1)
assert(sword.link == bag[1] and sword.slot == 16)
assert(sword.partner.link == bag[2] and sword.partner.slot == 17)
worn[16], worn[17] = worn[17], worn[16]
sub.manual = false
assert(ns.WeaponSelection(261, 17)[15])
assert(scan(1).partner)
sub.auto = true
assert(scan(1).link == bag[2])
-- Upgrading an old profile with a selected off hand keeps it active.
ns.GetDB().weaponTypes[261] = {[17] = {[7] = true}}
sub = ns.WeaponSettings(261)
assert(sub.auto and sub.manual)
local mh = scan(1)
assert(mh.link == bag[2] and mh.slot == 16)
assert(mh.partner.link == bag[1] and mh.partner.slot == 17 and mh.weaponWarning)
sub.manual = false
assert(scan(1).link == bag[2])
sub.manual = true
assert(ns.WeaponSelection(261, 17)[7])
ns.SetWeaponSelection(261, 17, 15)
assert(ns.WeaponSelection(261,17)[15] and ns.WeaponSelection(261,17)[7])
spec = 259
assert(ns.WeaponSettings(259).auto and not ns.WeaponSettings(259).manual)
assert(scan(1).link == bag[2])
spec = 260
mh = scan(1)
assert(mh.link == bag[1] and mh.slot == 16 and mh.partner.link == bag[2] and mh.partner.slot == 17)
spec = 261
assert(ns.WeaponSelection(261, 17)[7])
ns.SetWeaponSelection(261, 17, nil)
assert(scan(1).link == bag[2])
ns.SetWeaponSelection(261, 17, 7)
ns.SetWeaponSelection(261, 17, 7)
assert(not ns.WeaponSelection(261, 17))
local specTest = C_Item.DoesItemContainSpec
C_Item.DoesItemContainSpec = function() return false end
scan(0)
sub.auto, sub.manual = false, false
scan(0)
C_Item.DoesItemContainSpec = specTest

-- Swapping specs can leave a numerically better but unsuitable weapon
-- equipped. Preserve the comparison and make the downgrade review-only.
do
    sub.auto, sub.manual = true, false
    worn = {[16] = weapon(130, 7, 340), [17] = weapon(131, 15, 345)}
    bag = {weapon(132, 15, 330)}
    spec = 260
    scan(0)
    spec = 261
    local fix = scan(1)
    assert(fix.weaponWarning:find("Dagger") and fix.weaponReview)
    assert(fix.slot == 16 and fix.link == bag[1] and fix.old == 340 and fix.level == 330 and fix.gain == -10)
    assert(#ns.Scan(p, {["0:2"] = true}) == 0)
    assert(ns.Scan(p, {["0:1"] = true})[1].weaponReview)
    priorities.usePriority, priorities.breakdown = true, true
    fix = scan(1)
    assert(fix.weaponReview and fix.oldScore == 340 and fix.score == 330 and fix.breakdown[1]:find("-10"))
    priorities.usePriority, priorities.breakdown = false, false
    gear[132].level = 340
    assert(scan(1).weaponReview)
    gear[132].level = 350
    fix = scan(1)
    assert(fix.weaponWarning and not fix.weaponReview and fix.slot == 16)
    gear[132].level = 330
    p.ignoredItems[132] = true
    fix = scan(1)
    assert(fix.link == worn[16] and fix.missing and fix.weaponWarning)
    p.ignoredItems[132], p.ignoredItems[130] = nil, true
    scan(0)
    p.ignoredItems[130], p.ignoredSlots[16] = nil, true
    scan(0)
    p.ignoredSlots[16] = nil
    sub.auto = false
    scan(0)
    sub.auto, sub.manual = true, true
    ns.SetWeaponSelection(261, 16, 7)
    scan(0)
    ns.SetWeaponSelection(261, 16, nil)
    sub.manual = false
    bag = {}
    assert(scan(1).missing)
    ns.GetDB().bank = {{"item:132:0"}}
    fix = scan(1)
    assert(fix.weaponReview and fix.needsBank and fix.bank)
    ns.GetDB().bank = {}

    -- Two bag slots, two distinct hands. The best single stays visible when
    -- the other candidate would lower the total or violate a unique limit.
    worn = {[16] = weapon(130, 15, 280), [17] = weapon(131, 15, 290)}
    bag = {weapon(132, 15, 300), weapon(133, 15, 305)}
    local pair = scan(1)
    assert(pair.slot == 16 and pair.partner.slot == 17 and pair.link == bag[2] and pair.partner.link == bag[1])
    assert(pair.level == 605 and pair.old == 570 and pair.gain == 35 and pair.totalLevel)
    assert(not pair.weaponWarning and not pair.weaponReview)
    assert(ns.Scan(p, {["0:1"] = true})[1].partner)
    priorities.usePriority, priorities.breakdown = true, true
    gear[132].stats[crit] = 310
    pair = scan(1)
    assert(pair.link == bag[1] and pair.partner.link == bag[2] and pair.gain == 45 and pair.breakdown[1]:find("+45", 1, true))
    priorities.usePriority, priorities.breakdown = false, false
    gear[132].level = 290
    assert(not scan(1).partner and scan(1).link == bag[2])
    gear[132].level = 300
    gear[132].group, gear[133].group = 100, 100
    assert(not scan(1).partner and scan(1).link == bag[2])
    gear[132].group, gear[133].group = nil, nil
    p.ignoredSlots[16] = true
    assert(scan(1).slot == 17 and not scan(1).partner)
    p.ignoredSlots[16] = nil
    ns.GetDB().bank = {{weapon(134, 15, 315)}}
    local best, localOnly = scan(2)
    assert(best.needsBank and best.level == 620 and not localOnly.needsBank and localOnly.level == 605)
    ns.GetDB().bank = {}
    bag[1] = bag[2]
    pair = scan(1)
    assert(pair.partner and pair.guid ~= pair.partner.guid)
    -- A stronger off-hand-only item cannot be sent to the main hand.
    bag = {weapon(132, 15, 300), weapon(133, 15, 305)}
    gear[133].loc = "INVTYPE_WEAPONOFFHAND"
    pair = scan(1)
    assert(pair.slot == 16 and pair.link == bag[1] and pair.partner.link == bag[2])
    -- Main hand conflicts with the equipped off hand until it is removed.
    gear[132].loc = "INVTYPE_WEAPONMAINHAND"
    gear[132].group, gear[131].group = 42, 42
    pair = scan(1)
    assert(pair.slot == 17 and pair.link == bag[2] and pair.partner.slot == 16)
    gear[131].group = nil
    gear[130].group, gear[133].group, gear[131].group = 43, 43, 42
    scan(0)
    worn, bag = {}, {}
end

-- Every playable specialization has presets for both hands. Manual
-- choices include the default weapon types for the corresponding hand.
local allSpecs = {
    71, 72, 73, 65, 66, 70, 253, 254, 255, 259, 260, 261, 256, 257, 258,
    250, 251, 252, 262, 263, 264, 62, 63, 64, 265, 266, 267, 268, 269,
    270, 102, 103, 104, 105, 577, 581, 1480, 1467, 1468, 1473,
}
for _, id in ipairs(allSpecs) do
    for hand = 16, 17 do
        local options = {}
        for _, kind in ipairs(ns.WeaponChoices(id, hand)) do
            assert(ns.weaponNames[kind] and not options[kind])
            options[kind] = true
        end
        for kind in pairs(ns.WeaponGroup(id, hand).allowed) do assert(options[kind]) end
    end
end
assert(#ns.WeaponChoices(71, 17) == 1 and ns.WeaponChoices(71, 17)[1] == "INVTYPE_SHIELD")
assert(#ns.WeaponChoices(73, 17) == 1 and ns.WeaponChoices(73, 17)[1] == "INVTYPE_SHIELD")

-- Type 0 is a real weapon subclass (one-handed axe).
ns.SetWeaponSelection(260, 16, 0)
assert(ns.WeaponSelection(260, 16)[0])
ns.SetWeaponSelection(260, 16, nil)
local either = {16, 17}
local function permits(id, kind, slot, loc)
    local slots = ns.FilterWeaponSlots(id, either, loc or "INVTYPE_WEAPON", kind)
    return slots and (slots[1] == slot or slots[2] == slot)
end
assert(permits(73, 6, 17, "INVTYPE_SHIELD") and not permits(73, 7, 17))
assert(permits(71, 8, 16) and not permits(71, 7, 16))
assert(permits(253, 2, 16) and not permits(254, 8, 16))
assert(permits(255, 15, 17) and permits(255, 6, 16))
assert(permits(1480, 15, 16) and not permits(577, 15, 16))
assert(permits(263, 0, 17) and not permits(263, 10, 16))
assert(permits(62, 0, 17, "INVTYPE_HOLDABLE") and not permits(62, 15, 17))
assert(permits(72, 0, 16) and not permits(72, 8, 16))
ns.WeaponSettings(72).manual = true
ns.SetWeaponSelection(72, 17, 0)
assert(permits(72, 0, 17) and not permits(72, 7, 17))
C_SpellBook.IsSpellKnown = function(id) return id == 46917 end
assert(not ns.WeaponSelection(72, 17))
assert(permits(72, 8, 17) and not permits(72, 0, 17))
ns.SetWeaponSelection(72, 17, 8)
assert(permits(72, 8, 17) and not permits(72, 0, 17) and not permits(72, 5, 17))
worn, bag = {}, {}
spec, primary = 71, 1

local kind, difficulty, timer, check
function GetInstanceInfo() return "Example", kind, difficulty end
C_ChallengeMode = {IsChallengeModeActive = function() return false end}
C_Timer = {NewTimer = function(_, fn) timer = fn return {Cancel = function() timer = nil end} end}
ns.Check = function(key) check = key end
ns.Dismiss = function() check = nil end
local function fire(event) events[event]:OnEvent(event) end
local function enter(instance, id, expected)
    fire("PLAYER_LEAVING_WORLD")
    kind, difficulty = instance, id
    fire("PLAYER_ENTERING_WORLD")
    timer()
    assert(check == expected)
end
enter("none", 0, nil)
p.environments.world = true
enter("none", 0, "world")
enter("party", 1, "normalDungeon")
enter("party", 2, "heroicDungeon")
enter("party", 24, "timewalking")
enter("party", 205, "follower")
enter("party", 23, "mythicDungeon")
fire("CHALLENGE_MODE_START")
assert(not check)
enter("party", 8, nil)
enter("raid", 14, "normalRaid")
enter("raid", 15, "heroicRaid")
enter("raid", 16, "mythicRaid")
enter("raid", 17, "raidFinder")
enter("raid", 33, "timewalking")
enter("scenario", 12, "scenario")
enter("scenario", 45, nil)
enter("scenario", 208, "delve")
enter("arena", 4, nil)
enter("pvp", 0, nil)
p.environments.mythicDungeon = false
enter("party", 23, nil)
print("Gear, profile, socket and environment tests passed.")
