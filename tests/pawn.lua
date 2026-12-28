-- Live integration uses read-only Pawn APIs. No in-game addon required.
local ns = {}
for _, name in ipairs({"Stats", "PawnWeights"}) do
    assert(loadfile(name .. ".lua"))("MythicGearChecker", ns)
end
local profile = {usePriority = true, statMode = "pawn", weights = {crit = 42}}
local function active(primary)
    return ns.ActiveWeights(profile, primary or 2)
end
local weights, why = active()
assert(not weights and why:find("unavailable"))

local ready, reads = false, 0
local scales = {
    {Name = '"Provider":Rogue', LocalizedName = "Subtlety", IsProvider = true, IsVisible = true},
    {Name = "Custom", LocalizedName = "Subtlety", IsVisible = false},
}
local values = {
    Strength = 1, Agility = 2, Intellect = 3, CritRating = 4, HasteRating = 5, MasteryRating = 6,
    Versatility = 7, Dps = 8, Armor = 9, Stamina = 10, MovementSpeed = 11, Speed = 20,
    Leech = 12, Avoidance = 13, Indestructible = 14, IsPolearm = -1000000,
}
local custom = {CritRating = 2.5}
function PawnIsReady() return ready end
function PawnGetAllScalesEx() assert(ready) return scales end
function PawnGetAllStatValues(key)
    reads = reads + 1
    if key == scales[1].Name then return values end
    assert(key == "Custom")
    return custom
end
assert(not active() and reads == 0)
ready = true
local title
weights, why, title = active()
assert(title:find("Subtlety") and title:find(scales[1].Name, 1, true) and not why)
assert(title ~= ns.PawnScaleLabel(scales[2], scales) and weights.primary == 2 and reads == 1)
assert(ns.PawnScaleLabel(scales[1], {scales[1]}) == "Subtlety")
assert(active(1).primary == 1 and active(4).primary == 3)
assert(weights.crit == 4 and weights.haste == 5 and weights.mastery == 6 and weights.versatility == 7)
assert(weights.dps == 8 and weights.armor == 9 and weights.stamina == 10 and not weights.IsPolearm)
assert(not weights.speed and not weights.leech and not weights.sturdiness and not weights.avoidance)
profile.useTertiary = true
weights = active()
assert(weights.speed == 11 and weights.leech == 12 and weights.avoidance == 13 and weights.sturdiness == 14)
weights.speed = 0
assert(values.MovementSpeed == 11 and profile.weights.crit == 42)
scales[2].IsVisible = true
weights, why = active()
assert(not weights and why:find("Multiple"))
profile.pawnScale = "Custom"
scales[2].IsVisible = false
assert(active().crit == 2.5)
custom.CritRating = 3
assert(active().crit == 3)
profile.pawnScale = "Deleted"
weights, why = active()
assert(not weights and why:find("missing"))
profile.pawnScale = nil
scales[1].IsVisible = false
assert(not active())
scales[2].IsVisible = true
custom.CritRating, custom.Speed, custom.HasteRating = 0, 100, -1000000
assert(not active())
custom.MinDamage, custom.MaxDamage = 0.5, 0.75
weights = active()
local raw = {ITEM_MOD_CRIT_RATING_SHORT = 1}
function PawnGetItemData(link)
    assert(link == "weapon")
    return {UnenchantedStats = {MinDamage = 100, MaxDamage = 200}, Stats = {MaxDamage = 500}}
end
local stats = ns.PawnWeaponStats("weapon", raw, weights)
assert(not raw.MinDamage and ns.Score(stats, weights, 2) == 200)
assert(#ns.ScoreBreakdown(weights, 2, {stats = stats}) == 2)
PawnGetItemData = function() error("Item missing") end
assert(not ns.PawnWeaponStats("weapon", raw, weights))
PawnGetAllStatValues = function() error("Removed") end
assert(not active())
PawnGetAllScalesEx = function() error("Unavailable") end
assert(not active())
profile.statMode = "weighted"
assert(active().crit == 42)
profile.statMode, profile.usePriority = "pawn", false
weights, why = active()
assert(not weights and not why)
print("Live Pawn weights, fallback, primary, tertiary and weapon damage tests passed.")
