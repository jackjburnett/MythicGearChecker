-- Run from the project root with Lua 5.1.
local ns = {slots = {{1, "Head"}, {11, "Ring 1"}, {13, "Trinket 1"}, {16, "Main hand"}, {17, "Off hand"}}}
local types = {ItemName = 22, ItemSpellTriggerOnUse = 44, ItemSpellTriggerOnEquip = 45, ItemSpellTriggerOnProc = 46}
Enum = {TooltipDataLineType = types}
ITEM_SPELL_TRIGGER_ONEQUIP = "Anlegen:"
ITEM_SPELL_TRIGGER_ONUSE = "Benutzen:"
ITEM_SPELL_TRIGGER_ONPROC = "Trefferchance:"
RETRIEVING_ITEM_INFO = "Loading"
local secret = {}
function issecretvalue(value) return value == secret end

local lines, spells, reads = {}, {}, {}
C_TooltipInfo = {GetHyperlink = function(link)
    reads[link] = (reads[link] or 0) + 1
    if lines[link] then return {lines = lines[link]} end
end}
C_Item = {GetItemSpell = function(link)
    if spells[link] then return "Activate", spells[link] end
end}
local function loadEffects()
    assert(loadfile("Effects.lua"))("MythicGearChecker", ns)
end
loadEffects()

-- Distinct variants of the same item can have different effects.
local ring, variant = "item:1:0", "item:1:1"
lines[ring] = {{type = types.ItemSpellTriggerOnUse}, {type = types.ItemSpellTriggerOnUse}}
lines[variant] = {{type = types.ItemSpellTriggerOnEquip, leftText = secret}}
lines.plain = {{leftText = "Requires level 90"}, {leftText = "Flavor text about Benutzen:"},
    {type = 15, leftText = "Anlegen: Enchant"}, {type = 30, leftText = "Trefferchance: Gem"}}
local worn = {[11] = {link = ring}, [17] = {link = "unused"}}
local rows = {{slot = 11, link = variant}, {slot = 11, link = "plain"}, {slot = 1, link = "plain"},
    {slot = 13, missing = "Missing gem", link = "missing"}, {missing = "Missing tier", catalyst = {}, link = "tier"}}
assert(ns.EffectWarnings(rows, worn) == false)
assert(reads[ring] == 1 and reads[variant] == 1 and reads.plain == 1 and not reads.unused and not reads.missing)
assert(rows[1].effectWarning == "Review on-use and equip effects")
assert(#rows[1].effectDetails == 2 and rows[1].effectDetails[1]:find("New ring 1"))
assert(rows[1].effectDetails[2]:find("Equipped ring 1"))
assert(rows[2].effectWarning == "Review on-use effects")
for i = 3, 5 do assert(not rows[i].effectWarning and not rows[i].effectDetails) end

-- Both members and both displaced slots contribute, including a bank item.
lines.main = {{type = types.ItemSpellTriggerOnProc}}
lines.off = {{leftText = "   |cnITEM_EPIC_COLOR:Anlegen:|r Something"}}
lines.oldMain = {{type = 0, leftText = "|cff00ff00Trefferchance:|r Something"}}
lines.oldOff = {{leftText = "Benutzen: Something"}}
worn = {[16] = {link = "oldMain"}, [17] = {link = "oldOff"}}
local pair = {slot = 16, link = "main", partner = {slot = 17, link = "off", bank = true}}
local both = {slot = 16, link = "plain", both = true}
assert(not ns.EffectWarnings({pair, both}, worn))
assert(pair.effectWarning == "Review proc, on-use and equip effects" and #pair.effectWarning <= 45)
assert(#pair.effectDetails == 4 and pair.effectDetails[3]:find("New off hand"))
assert(both.effectWarning == "Review proc and on-use effects")
assert(#both.effectDetails == 2 and both.effectDetails[2]:find("Equipped off hand"))
assert(reads.oldMain == 1 and reads.oldOff == 1)

-- Missing data retries on a fresh scan. A known use spell is still useful.
local trinket = {slot = 13, link = "trinket"}
rows = {trinket}
assert(ns.EffectWarnings(rows, {}) and trinket.effectWarning == "Effects unavailable")
lines.trinket = {}
spells.trinket = 42
assert(ns.EffectWarnings(rows, {}) and trinket.effectWarning == "Review on-use effects")
spells.trinket = secret
for _, line in ipairs({{leftText = secret}, {type = secret}, {leftText = RETRIEVING_ITEM_INFO},
    {type = types.ItemName, leftText = "|cffff0000Loading|r"}}) do
    lines.trinket = {line}
    assert(ns.EffectWarnings(rows, {}) and trinket.effectWarning == "Effects unavailable")
end
trinket.link = secret
assert(ns.EffectWarnings(rows, {}) and trinket.effectWarning == "Effects unavailable" and not reads[secret])
trinket.link = "trinket"
lines.trinket = lines.plain
assert(not ns.EffectWarnings(rows, {}) and not trinket.effectWarning and not trinket.effectDetails)

-- Plain localized lines remain usable when optional APIs are unavailable.
Enum.TooltipDataLineType, C_Item.GetItemSpell = nil, nil
loadEffects()
lines.trinket = {{leftText = "Anlegen: Something"}}
assert(not ns.EffectWarnings(rows, {}) and trinket.effectWarning == "Review equip effects")
C_TooltipInfo = nil
assert(not ns.EffectWarnings(rows, {}) and trinket.effectWarning == "Effects unavailable")
print("Effect warning tests passed.")
