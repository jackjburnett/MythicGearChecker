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
assert(ns.TierID(item(1, 1990), 1) == 1990)
assert(ns.TierID(item(1, 2067), 1) == 2067)
assert(not ns.TierID(item(1, 2068), 1))
assert(not ns.TierID(item(2, current), 2))

-- A set bonus never turns a downgrade, tie or two-piece trade-off into a recommendation.
local worn = {[1] = item(1, current), [3] = item(3, nil, 305), [5] = item(5, nil, 320)}
local shoulder, chest = item(3, current, 302), item(5, current, 310)
local function recommend()
    return ns.Recommend(worn, {shoulder, chest}, profile)
end
assert(#recommend() == 0)
shoulder.level = 305
assert(#recommend() == 0)
shoulder.level = 306
local rows = recommend()
assert(#rows == 1 and rows[1].tierTarget == 2 and rows[1].gain == 1)
profile.ignoredSlots[3] = true
assert(#recommend() == 0)
profile.ignoredSlots[3] = nil

-- Only the current set counts, and an upgrade to an existing set slot
-- cannot activate another bonus.
shoulder.setID = previous
assert(not recommend()[1].tierTarget)
shoulder.setID = current
worn[3].setID = current
assert(not recommend()[1].tierTarget)
worn[3].setID = nil

-- A weighted upgrade may have lower item level. A higher item level
-- with a lower score is still excluded.
worn[3].score, worn[5].score = 100, 100
shoulder.score, chest.score = 90, 103
rows = recommend()
assert(#rows == 1 and rows[1].link == chest.link and rows[1].tierTarget == 2)
worn[7] = item(7, current)
assert(not recommend()[1].tierTarget)
worn[10] = item(10, current)
assert(recommend()[1].tierTarget == 4)
worn[3].setID = current
assert(not recommend()[1].tierTarget)

-- The protection can still move the fourth piece to a different slot
-- if both swaps together improve the score.
worn[1].score, chest.score = 50, 97
local newHead = item(1, nil, 310, 54)
rows = ns.Recommend(worn, {newHead, chest}, profile)
assert(#rows == 1 and rows[1].partner.link == newHead.link and rows[1].link == chest.link)
assert(rows[1].gain == 1 and rows[1].reason == "Keep 4-set" and not rows[1].tierTarget)
newHead.score = 53
assert(#ns.Recommend(worn, {newHead, chest}, profile) == 0)
print("Tier upgrade labels and set protection tests passed.")
