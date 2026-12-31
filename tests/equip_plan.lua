-- Run from the project root with Lua 5.1.
local ns = {}
for _, name in ipairs({"Stats", "Tier", "Combinations", "EquipAll"}) do
    assert(loadfile(name .. ".lua"))("MythicGearChecker", ns)
end

local profile = {ignoredSlots = {}, preserveTier = true}
local tier, serial = 2055, 0
local function item(slot, level, setID, score)
    serial = serial + 1
    return {
        slots = {slot}, level = level or 300, setID = setID, epic = true, score = score, rank = 0,
        guid = "copy" .. serial, link = "item:" .. serial, bag = 0, index = serial, bank = false,
    }
end

local function check(worn, candidates, expected, locked)
    local rows = ns.Recommend(worn, candidates, profile)
    local plan = ns.EquipPlan(rows, worn, profile, function(piece) return piece.guid ~= locked end)
    local count, seen = 0, {}
    for _ in pairs(expected) do count = count + 1 end
    assert(#plan == count, "expected " .. count .. " pieces, got " .. #plan)
    for _, step in ipairs(plan) do
        assert(expected[step.slot] and expected[step.slot].guid == step.guid, "wrong item in slot " .. step.slot)
        assert(not seen[step.guid])
        seen[step.guid] = true
    end
    return plan, rows
end

-- Manual weights and Pawn produce the same score fields. Simple uses rank for ties.
local boots, lower = item(8, 315, nil, 41), item(8, 291, nil, 53)
local worn = {[8] = item(8, 300, nil, 40)}
check(worn, {boots, lower}, {[8] = lower})
check(worn, {boots, lower}, {[8] = boots}, lower.guid)
boots.score, lower.score, worn[8].score = nil, nil, nil
check(worn, {boots, lower}, {[8] = boots})
lower.level, lower.rank = boots.level, 2
check(worn, {boots, lower}, {[8] = lower})

-- A two-hander gains 14 average levels vs 12 from the pair. Weighted gains
-- are already totals, so the pair wins 24 to 14 once scores are present.
worn = {[16] = item(16), [17] = item(17)}
local staff, main, off = item(16, 314), item(16, 313), item(17, 311)
staff.both = true
check(worn, {main, off, staff}, {[16] = staff})
worn[16].score, worn[17].score = 50, 50
main.score, off.score, staff.score = 63, 61, 114
worn[17].limits, main.limits = {[42] = 1}, {[42] = 1}
local plan = check(worn, {main, off, staff}, {[16] = main, [17] = off})
assert(plan[1].slot == 17) -- remove the conflicting off hand first
check(worn, {main, off, staff}, {[16] = staff}, main.guid)
off.bank, off.bag, off.guid = true, nil, nil
check(worn, {main, off, staff}, {[16] = staff})

-- Two separate copies can share a link. Repeated references cannot add a piece.
local a, b = item(11, 312), item(11, 311)
a.slots, b.slots, b.link = {11, 12}, {11, 12}, a.link
check({}, {a, b}, {[11] = a, [12] = b})
b.guid = a.guid
check({}, {a, b}, {[11] = a})

-- An embellishment is already equipped. Spending the last allowance on
-- the second slot and taking a plain belt beats the best belt by itself.
local belt, plain, wrist = item(6, 315), item(6, 309), item(9, 312)
worn = {[6] = item(6), [9] = item(9), [15] = item(15)}
worn[15].limits, belt.limits, wrist.limits = {[11] = 2}, {[11] = 2}, {[11] = 2}
check(worn, {belt, plain, wrist}, {[6] = plain, [9] = wrist})
-- Releasing an equipped embellishment makes room for both new ones.
local cloak = item(15, 305)
plan = check(worn, {belt, wrist, cloak}, {[6] = belt, [9] = wrist, [15] = cloak})
assert(plan[1].slot == 15)
belt.limits, wrist.limits = {[12] = 1}, {[12] = 1}
check(worn, {belt, wrist}, {[6] = belt})
wrist.limits[12] = 2
check(worn, {belt, wrist}, {[6] = belt})

-- Two legal singles must not collectively break a bonus at 3 or 5 pieces.
local head, shoulders = item(1, 315), item(3, 312)
worn = {[1] = item(1, 300, tier), [3] = item(3, 300, tier), [5] = item(5, 300, tier)}
check(worn, {head, shoulders}, {[1] = head})
local extraTier = item(10, 312, tier)
plan = check(worn, {head, shoulders, extraTier}, {[1] = head, [3] = shoulders, [10] = extraTier})
assert(plan[2].slot == 10) -- 3 -> 2 -> 3 -> 2, never drop a bonus
worn[7], worn[10] = item(7, 300, tier), item(10, 300, tier)
check(worn, {head, shoulders}, {[1] = head})
profile.preserveTier = false
check(worn, {head, shoulders}, {[1] = head, [3] = shoulders})
profile.preserveTier = true

-- Both protected upgrades need the same replacement. It goes on first.
worn[5], worn[7], worn[10] = nil, nil, item(10)
local replacement = item(10, 298, tier)
plan = check(worn, {head, shoulders, replacement}, {[10] = replacement, [1] = head})
assert(plan[1].guid == replacement.guid)
check(worn, {head, shoulders, replacement}, {}, replacement.guid)
local setHead, gloves = item(1, 309, tier), item(10, 308)
check(worn, {head, replacement, setHead, gloves}, {[1] = setHead, [10] = gloves})

-- Only the incompatible weapon warrants a review. A real tier upgrade can be equipped.
worn = {[1] = item(1, 300, tier), [3] = item(3), [16] = item(16)}
worn[16].mismatch = "Requires a dagger"
local setShoulders, dagger = item(3, 295, tier), item(16, 290)
local _, rows = check(worn, {setShoulders, dagger}, {})
assert(#rows == 1 and rows[1].weaponReview)
setShoulders.level = 310
_, rows = check(worn, {setShoulders, dagger}, {[3] = setShoulders})
assert(rows[1].tierTarget == 2)
print("Equip All planning tests passed.")
