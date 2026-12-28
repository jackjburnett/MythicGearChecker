local _, ns = ...

-- GetSpecializationInfo returns the index of the active primary stat.
local primaryStats = {
    [1] = "ITEM_MOD_STRENGTH_SHORT",
    [2] = "ITEM_MOD_AGILITY_SHORT",
    [4] = "ITEM_MOD_INTELLECT_SHORT",
}

-- Keep the weight controls and scoring in the same order.
ns.stats = {
    { "primary", "Primary Stat" },
    { "stamina", "Stamina", "ITEM_MOD_STAMINA_SHORT" },
    { "armor", "Armor", "RESISTANCE0_NAME" },
    { "crit", "Critical Strike", "ITEM_MOD_CRIT_RATING_SHORT" },
    { "haste", "Haste", "ITEM_MOD_HASTE_RATING_SHORT" },
    { "mastery", "Mastery", "ITEM_MOD_MASTERY_RATING_SHORT" },
    { "versatility", "Versatility", "ITEM_MOD_VERSATILITY" },
    { "dps", "Weapon DPS", "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" },
    { "leech", "Leech", "ITEM_MOD_CR_LIFESTEAL_SHORT", tertiary = true },
    { "avoidance", "Avoidance", "ITEM_MOD_CR_AVOIDANCE_SHORT", tertiary = true },
    { "speed", "Speed", "ITEM_MOD_CR_SPEED_SHORT", tertiary = true },
    { "sturdiness", "Indestructible", "ITEM_MOD_CR_STURDINESS_SHORT", tertiary = true },
}

-- Pawn can weight a damage range. These two entries are for calculation
-- and breakdowns only. Manual fields and the MGC1 export keep their layout.
ns.scoredStats = {}
for i, stat in ipairs(ns.stats) do ns.scoredStats[i] = stat end
table.insert(ns.scoredStats, {"minDamage", "Minimum weapon damage", "MinDamage"})
table.insert(ns.scoredStats, {"maxDamage", "Maximum weapon damage", "MaxDamage"})

local ratings = {}
ns.secondaries = {}
for _, stat in ipairs(ns.stats) do
    local key = stat[1]
    if key == "crit" or key == "haste" or key == "mastery" or key == "versatility" then
        ratings[key] = stat[3]
        ns.secondaries[#ns.secondaries + 1] = stat
    end
end

function ns.ActiveWeights(profile, primary)
    if not profile.usePriority then return end
    if profile.statMode == "pawn" then return ns.PawnWeights(profile, primary) end
    if profile.statMode ~= "weighted" then return end
    -- Filter once per scan without clearing the profile's hidden weights.
    local active = {}
    for _, stat in ipairs(ns.stats) do
        local key = stat[1]
        local weight = profile.weights[key]
        if weight and weight > 0 and (not stat.tertiary or profile.useTertiary) then
            active[key] = weight
        end
    end
    if next(active) then return active end
end

-- Use the same precision as the weight fields to prevent floating-point
-- noise from turning equal totals into upgrades.
function ns.RoundScore(score)
    return math.floor(score * 1000000 + 0.5) / 1000000
end

local function amount(stats, stat, primary)
    if not stats then return 0 end
    local value = stats[stat[3] or primaryStats[primary]] or 0
    if stat[1] == "sturdiness" and value > 0 then return 1 end
    return value
end

function ns.Score(stats, weights, primary)
    local score = 0
    for _, stat in ipairs(ns.scoredStats) do
        local weight = weights[stat[1]]
        if weight and weight > 0 then
            score = score + weight * amount(stats, stat, primary)
        end
    end
    return ns.RoundScore(score)
end

local function number(value)
    return (string.format("%.6f", value):gsub("0+$", ""):gsub("%.$", ""))
end

function ns.ScoreBreakdown(weights, primary, first, second, old, other)
    local lines = {}
    for _, stat in ipairs(ns.scoredStats) do
        local weight = weights[stat[1]]
        if weight then
            local function points(item) return amount(item and item.stats, stat, primary) end
            local delta = ns.RoundScore(points(first) + points(second) - points(old) - points(other))
            if delta ~= 0 then
                local sign = delta > 0 and "+" or ""
                lines[#lines + 1] = stat[2] .. "  " .. sign .. number(delta) .. " x " .. number(weight)
                    .. " = " .. sign .. number(ns.RoundScore(delta * weight))
            end
        end
    end
    return lines
end

local function countStats(stats, keys)
    local count = 0
    for _, key in pairs(keys) do
        if (stats[key] or 0) > 0 then count = count + 1 end
    end
    return count
end

-- Loot tags are hints, not equip restrictions. When none are available,
-- reject only a clearly incompatible fixed primary. A statless or adaptive
-- trinket stays eligible even when it has no specialization list.
function ns.TrinketMatches(item, specID, primary)
    if specID <= 0 then return true end
    local specs = C_Item.GetItemSpecInfo(item.link)
    if specs and #specs > 0 then
        for _, id in ipairs(specs) do
            if id == specID then return true end
        end
        return false
    end
    local key = primaryStats[primary]
    if not key then return true end
    local stats = item.stats or C_Item.GetItemStats(item.link)
    if not stats then return true end
    return (stats[key] or 0) > 0 or countStats(stats, primaryStats) ~= 1
end

function ns.StatRank(item, profile, primary)
    if not profile.usePriority then return 0 end
    local p = profile.priority
    local filter = profile.statMode == "simple" and p[1] and p[2] and p[3]
    local weaponStat = item.weapon and primaryStats[primary]
    if not weaponStat and not filter then return 0 end
    local stats = item.stats or C_Item.GetItemStats(item.link)
    if not stats then return nil end

    -- Reject mismatched fixed primaries, leaving adaptive and statless weapons alone.
    if weaponStat and (stats[weaponStat] or 0) <= 0 and countStats(stats, primaryStats) == 1 then return -1 end

    if not filter then return 0 end
    local count = countStats(stats, ratings)
    if count == 0 then return 0 end
    if (stats[ratings[p[1]]] or 0) <= 0 then return -1 end
    if (stats[ratings[p[2]]] or 0) > 0 then return 2 end
    if count == 1 or (stats[ratings[p[3]]] or 0) > 0 then return 1 end
    return -1
end
