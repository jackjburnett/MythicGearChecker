local _, ns = ...

-- Query Pawn after it initializes. Keep its internal names and tables
-- intact, including when the user has multiple scales with similar labels.
function ns.PawnReady()
    if type(PawnIsReady) ~= "function" or type(PawnGetAllScalesEx) ~= "function"
        or type(PawnGetAllStatValues) ~= "function" then return false end
    local ok, ready = pcall(PawnIsReady)
    return ok and ready
end

function ns.PawnScales()
    if not ns.PawnReady() then return end
    local ok, scales = pcall(PawnGetAllScalesEx)
    if ok and type(scales) == "table" then return scales end
end

-- Several providers can use the same localized title. Include the
-- internal key only when needed to tell two choices apart.
function ns.PawnScaleLabel(scale, scales)
    local title = scale.LocalizedName or scale.Name
    for _, other in ipairs(scales) do
        if title == "Automatic" or (other.Name ~= scale.Name and (other.LocalizedName or other.Name) == title) then
            return title .. " (" .. scale.Name .. ")"
        end
    end
    return title
end

local primaryNames = {[1] = "Strength", [2] = "Agility", [4] = "Intellect"}
local names = {
    stamina = "Stamina", armor = "Armor", crit = "CritRating", haste = "HasteRating",
    mastery = "MasteryRating", versatility = "Versatility", dps = "Dps",
    speed = "MovementSpeed", leech = "Leech", avoidance = "Avoidance", sturdiness = "Indestructible",
    minDamage = "MinDamage", maxDamage = "MaxDamage",
}

-- Resolve once per scan. Automatic follows Pawn's visible scale on spec
-- changes. A named selection stays pinned until explicitly changed.
function ns.PawnWeights(profile, primary)
    local scales = ns.PawnScales()
    if not scales then return nil, "Pawn is unavailable." end
    local selected
    for _, scale in ipairs(scales) do
        if profile.pawnScale then
            if scale.Name == profile.pawnScale then selected = scale break end
        elseif scale.IsVisible then
            if selected then return nil, "Multiple Pawn scales are visible. Choose one in /mgc options." end
            selected = scale
        end
    end
    if not selected then
        return nil, profile.pawnScale and "The selected Pawn scale is missing." or "No Pawn scale is visible."
    end
    local ok, values = pcall(PawnGetAllStatValues, selected.Name)
    if not ok or type(values) ~= "table" then return nil, "Unable to read the Pawn scale." end
    if not primary then primary = select(2, ns.GetActiveSpec()) end
    local weights = {}
    for _, stat in ipairs(ns.scoredStats) do
        local key = stat[1]
        local name = key == "primary" and primaryNames[primary] or names[key]
        local value = values[name]
        -- Pawn's negative item exclusions are not numerical stat weights.
        if type(value) == "number" and value > 0 and value < math.huge
            and (not stat.tertiary or profile.useTertiary) then
            weights[key] = value
        end
    end
    if not next(weights) then return nil, "The Pawn scale has no active supported weights." end
    if weights.dps then weights.pawnDps = true end
    return weights, nil, ns.PawnScaleLabel(selected, scales)
end

-- Some provider scales weight each end of the damage range instead of
-- DPS. Read those values only for weapons, from the exact item link.
function ns.PawnWeaponStats(link, stats, weights)
    local dps = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"
    local range = weights.minDamage or weights.maxDamage
    if not range and not (weights.dps and not stats[dps]) then return stats end
    if type(PawnGetItemData) ~= "function" then return end
    local ok, item = pcall(PawnGetItemData, link)
    if not ok or type(item) ~= "table" then return end
    local weapon = item.UnenchantedStats or item.Stats
    if type(weapon) ~= "table" or (weights.minDamage and not weapon.MinDamage)
        or (weights.maxDamage and not weapon.MaxDamage)
        or (weights.dps and not (stats[dps] or weapon.Dps)) then return end
    local copy = {}
    for key, value in pairs(stats) do copy[key] = value end
    copy.MinDamage, copy.MaxDamage = weapon.MinDamage, weapon.MaxDamage
    copy[dps] = copy[dps] or weapon.Dps
    return copy
end
