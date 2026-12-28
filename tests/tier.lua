-- Run from the project root with Lua 5.1.
local ns = {}
for _, name in ipairs({"Stats", "Tier", "Combinations"}) do
    assert(loadfile(name .. ".lua"))("MythicGearChecker", ns)
end

local current, previous = 2055, 1978
local profile = {ignoredSlots = {}, preserveTier = true}
local serial = 0
local function item(slot, set, level, score)
    serial = serial + 1
    return {
        slots = {slot}, setID = set, epic = true, level = level or 300, score = score, rank = 0,
        link = "item:" .. serial, guid = "copy" .. serial, bag = 0, index = serial, bank = false,
    }
end
local function unrestricted() return true end
local function find(worn, candidates, onlyLoot)
    local counts = ns.TierCounts(worn)
    local rows = ns.TierOpportunities(worn, candidates, counts, profile, onlyLoot, unrestricted)
    assert(#rows <= 1)
    if rows[1] then assert(rows[1].tierOpportunity) end
    return rows[1]
end

assert(ns.TierID(item(1, 1990), 1) == 1990)
assert(ns.TierID(item(1, 2067), 1) == 2067)
assert(not ns.TierID(item(1, 2068), 1))
assert(not ns.TierID(item(2, current), 2))

-- The cheapest piece to activate the bonus need not be the highest level.
local worn = {[1] = item(1, current), [3] = item(3, nil, 305), [5] = item(5, nil, 320)}
local shoulder, chest = item(3, current, 302), item(5, current, 310)
local options = {chest, shoulder, item(1, current, 400), item(7, previous), item(10, 2056)}
local row = find(worn, options)
assert(row.link == shoulder.link and row.slot == 3 and row.tierTarget == 2)
assert(row.guid == shoulder.guid and row.gain == -3 and not row.score and not row.partner)
profile.ignoredSlots[3] = true
assert(find(worn, options).link == chest.link)
profile.ignoredSlots[3] = nil
assert(not find(worn, options, {}))
chest.fresh = true
assert(find(worn, options, {[chest.guid] = true}).link == chest.link)
shoulder.level = 305
assert(find(worn, options).gain == 0)
shoulder.level = 306
assert(find(worn, options).gain == 1)
local rows = ns.Recommend(worn, {shoulder}, profile, nil, nil, nil, true)
assert(#rows == 1 and rows[1].tierTarget == 2 and not rows[1].tierOpportunity)

-- A higher weighted gain takes priority even when it costs more levels.
worn[3].score, worn[5].score = 100, 100
shoulder.score, chest.score = 90, 99.99
row = find(worn, options)
assert(row.slot == 5 and row.score == 99.99 and row.oldScore == 100 and row.gain == -0.01)
chest.score, worn[5].score = 0, 0
row = find(worn, options)
assert(row.slot == 5 and row.gain == -10 and not row.score)

-- Two pieces must be different slots of the same set. Never assume an
-- unresolved worn slot is empty, or recommend a fifth set piece.
assert(not find({}, {chest, item(5, current)}))
assert(not find({}, {chest, item(3, 2056)}))
assert(not find({[10] = {}}, {chest, shoulder}))
local legs, gloves = item(7, current, 285, 20), item(10, current, 290, 30)
gloves.bank, gloves.bag, gloves.index = true, nil, nil
local pair = {legs, gloves}
row = find({}, pair)
assert(row.tierTarget == 2 and row.level == 575 and row.old == 0 and row.score == 50)
assert(row.needsBank and row.partner.bank and row.partner.link == gloves.link)
gloves.epic = false
assert(not find({}, pair))
gloves.epic = true
worn = {[1] = item(1, current), [3] = item(3, current), [7] = item(7, nil, 300, 22),
    [10] = item(10, nil, 305, 31)}
assert(not find(worn, pair, {}))
gloves.fresh = true
row = find(worn, pair, {[gloves.guid] = true})
assert(row.tierTarget == 4 and row.old == 605 and row.oldScore == 53 and row.gain == -3)
local betterLegs = item(7, current, 289, 21)
row = find(worn, {legs, gloves, betterLegs})
assert(row.gain == -2 and row.level == 579)
profile.ignoredSlots[7] = true
assert(not find(worn, pair))
profile.ignoredSlots[7] = nil

-- An existing unique-equipped piece blocks the legs until gloves go on.
legs.limits, worn[10].limits = {[100] = 1}, {[100] = 1}
rows = ns.Recommend(worn, pair, profile)
assert(#rows == 0)
rows = ns.Recommend(worn, pair, profile, nil, nil, nil, true)
assert(#rows == 1 and rows[1].tierOpportunity and rows[1].slot == 10 and rows[1].partner.slot == 7)
gloves.limits = {[100] = 1}
rows = ns.Recommend(worn, pair, profile, nil, nil, nil, true)
assert(#rows == 0)
legs.limits, gloves.limits, worn[10].limits = nil, nil, nil
worn[7] = legs
row = find(worn, pair)
assert(row.tierTarget == 4 and row.slot == 10 and not row.partner)
worn[10] = gloves
assert(not find(worn, {chest}))

-- Each replacement alone is safe at 3/5. Together they break the old 2-set.
worn = {[1] = item(1, previous), [7] = item(7, previous), [10] = item(10, previous)}
assert(not find(worn, pair))
assert(find(worn, {legs, chest}))
worn[1] = item(1, current)
assert(not find(worn, pair))
profile.preserveTier = false
assert(find(worn, pair).tierTarget == 2)
print("Tier opportunity tests passed.")
