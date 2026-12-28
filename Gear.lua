local _, ns = ...

local main, off, either = { 16 }, { 17 }, { 16, 17 }
local trinkets = { 13, 14 }
ns.locations = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = trinkets,
    INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPONMAINHAND = main, INVTYPE_WEAPON = main,
    INVTYPE_2HWEAPON = main, INVTYPE_RANGED = main, INVTYPE_RANGEDRIGHT = main,
    INVTYPE_SHIELD = off, INVTYPE_HOLDABLE = off, INVTYPE_WEAPONOFFHAND = off,
}

-- Only these eight slots count toward the class armor bonus. Cloaks often
-- report Cloth even when intended for a plate wearer.
local armorSlots = {
    [1] = true, [3] = true, [5] = true, [6] = true,
    [7] = true, [8] = true, [9] = true, [10] = true,
}
local armor = Enum.ItemArmorSubclass
local classArmor = {
    MAGE = armor.Cloth, PRIEST = armor.Cloth, WARLOCK = armor.Cloth,
    DEMONHUNTER = armor.Leather, DRUID = armor.Leather, MONK = armor.Leather, ROGUE = armor.Leather,
    EVOKER = armor.Mail, HUNTER = armor.Mail, SHAMAN = armor.Mail,
    DEATHKNIGHT = armor.Plate, PALADIN = armor.Plate, WARRIOR = armor.Plate,
}

local function weaponSlots(loc, subclass)
    if loc == "INVTYPE_WEAPON" and CanDualWield() then return either end
    if loc == "INVTYPE_WEAPONOFFHAND" and not CanDualWield() then return nil end
    if loc == "INVTYPE_2HWEAPON" then
        if C_SpellBook.IsSpellKnown(46917) then return either end -- Titan's Grip
        return main, true
    end
    -- Wands are one-handed, unlike bows, guns and crossbows.
    if loc == "INVTYPE_RANGED" or loc == "INVTYPE_RANGEDRIGHT" then
        return main, subclass ~= 19
    end
    return ns.locations[loc]
end

-- The individual craft and the base item can report different categories.
-- Keep both so an embellishment never masks another unique-equipped limit.
local function equipLimits(link)
    local unique, _, limit, category = C_Item.GetItemUniquenessByID(link)
    local group, maximum = C_Item.GetItemUniqueness(link)
    if not category or category <= 0 then category = nil end
    if not group or group <= 0 or not maximum or maximum <= 0 then group = nil end
    if not category and not group and not unique then return end
    local limits = {}
    if category then limits[category] = math.max(1, limit or 1) end
    if group then limits[group] = maximum end
    if unique and not category then limits[link:match("item:%d+")] = 1 end
    return limits
end

local function gear(link, level, weights, primary, specID, equippedSlot)
    local name, _, quality, _, required, _, _, _, loc, _, _, classID, subclass, _, _, setID = C_Item.GetItemInfo(link)
    if not name or not level or level <= 0 then return end
    local slots, both = weaponSlots(loc, subclass)
    local mismatch
    if equippedSlot == 16 or equippedSlot == 17 then
        mismatch = ns.WeaponMismatch(specID, equippedSlot, loc, subclass)
    elseif not equippedSlot and slots and (slots[1] == 16 or slots[1] == 17) then
        slots = ns.FilterWeaponSlots(specID, slots, loc, subclass)
    end
    local item = {
        link = link, level = level, slots = slots, both = both, setID = setID,
        epic = quality == Enum.ItemQuality.Epic, mismatch = mismatch,
        weapon = classID == Enum.ItemClass.Weapon, required = required, limits = equipLimits(link),
    }
    if weights and (equippedSlot or slots) then
        item.stats = C_Item.GetItemStats(link)
        if item.stats and item.weapon and (weights.minDamage or weights.maxDamage or weights.pawnDps) then
            item.stats = ns.PawnWeaponStats(link, item.stats, weights)
        end
        if not item.stats then return end
        item.score = ns.Score(item.stats, weights, primary)
    end
    return item
end

-- Midnight permanent enchants, including leg armor and spellthread. Only
-- actual weapons qualify in the hand slots (no shields or held items).
local enchantSlots = { [1] = true, [3] = true, [5] = true, [8] = true, [11] = true, [12] = true }
local socketSlots = { [1] = true, [6] = true, [9] = true }

local function missingUpgrades(item, slot, checks, playerLevel, balance)
    local link = item.link
    local missing, retry = {}, false
    if checks.enchants then
        local eligible = (enchantSlots[slot] or item.weapon) and item.level >= 120
            or (slot == 7 and playerLevel >= 81)
        -- The enchant field in the link excludes temporary weapon buffs.
        if eligible and (tonumber(link:match("item:%d+:(%d*)")) or 0) == 0 then
            missing[#missing + 1] = "enchant"
        end
    end
    local canAdd = checks.sockets and socketSlots[slot] and playerLevel >= 90
    if checks.gems or canAdd then
        local sockets = C_Item.GetItemNumSockets(link)
        if canAdd and sockets == 0 then
            local eligible = ns.CanAddVaultSocket(link, item.level)
            retry = eligible == nil
            if eligible then missing[#missing + 1] = "socket" end
        elseif checks.gems then
            local empty = 0
            for i = 1, sockets do
                if (C_Item.GetItemGemID(link, i) or 0) == 0 then empty = empty + 1 end
            end
            if empty > 0 then missing[#missing + 1] = empty == 1 and "gem" or (empty .. " gems") end
        end
    end
    local tier = balance and ns.CanConvertTier(item, slot, balance)
    if tier then missing[#missing + 1] = "tier" end
    return #missing > 0 and ("Missing " .. table.concat(missing, " and ")) or nil, retry, tier
end

function ns.Scan(profile, onlyLoot)
    local worn, candidates, pending = {}, {}, false
    local specID, primary = ns.GetActiveSpec()
    local weights, weightWarning = ns.ActiveWeights(profile, primary)
    local checks = profile.checks
    if weights and (weights.primary or 0) > 0 and specID > 0 and not primary then
        return {}, true
    end
    for _, slot in ipairs(ns.slots) do
        local n = slot[1]
        local link = GetInventoryItemLink("player", n)
        if link then
            local location = ItemLocation:CreateFromEquipmentSlot(n)
            worn[n] = gear(link, C_Item.GetCurrentItemLevel(location), weights, primary, specID, n)
            if worn[n] and worn[n].mismatch and (profile.ignoredSlots[n]
                or profile.ignoredItems[GetInventoryItemID("player", n)]) then
                worn[n].mismatch = nil
            end
        end
        if not worn[n] and (link or GetInventoryItemID("player", n)) then
            -- An unresolved item is never an empty slot.
            pending = true
            worn[n] = { level = math.huge, both = n == 16 }
        end
    end

    local playerLevel = UnitLevel("player")
    local _, class, classID = UnitClass("player")
    local function consider(link, bag, slot, level)
        if not link then pending = true return end
        local id, _, _, loc, _, _, subclass = C_Item.GetItemInfoInstant(link)
        local slots = ns.locations[loc]
        if not slots or profile.ignoredItems[id] then return end
        if armorSlots[slots[1]] and subclass ~= classArmor[class] then return end
        if bag then
            -- Retry unloaded slots instead of substituting a link's minimum level.
            level = ns.BagItemLevel(bag, slot)
        elseif not level or level <= 0 then
            -- Older bank snapshots only stored links. A preview is not a usable level.
            local actual, preview = C_Item.GetDetailedItemLevelInfo(link)
            if preview then return end
            level = actual
        end
        local item = gear(link, level, weights, primary, specID)
        if not item then pending = true return end
        if not item.slots or item.required > playerLevel or not C_Item.IsEquippableItem(link) then return end
        -- Check both hands (including shields and held items) against the
        -- active specialization, independently of loot spec and profile scope.
        if (slots == main or slots == off) and specID > 0
            and not C_Item.DoesItemContainSpec(link, classID, specID) then return end
        if slots == trinkets and checks.trinketSpec then
            local matches = ns.TrinketMatches(item, specID, primary)
            if matches == nil then pending = true return end
            if not matches then return end
        end
        -- Item-level checks do not need the specialization's primary stat.
        if profile.usePriority and item.weapon and specID > 0 and not primary then pending = true return end
        item.rank = ns.StatRank(item, profile, primary)
        if not item.rank then pending = true return end
        if item.rank < 0 then return end
        item.bag, item.index, item.bank = bag, slot, bag == nil
        if bag then
            item.guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
            item.fresh = onlyLoot and item.guid and onlyLoot[item.guid]
        end
        candidates[#candidates + 1] = item
    end

    for bag = 0, NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and ns.locations[select(4, C_Item.GetItemInfoInstant(id))] then
                consider(C_Container.GetContainerItemLink(bag, slot), bag, slot)
            end
        end
    end
    for _, tab in pairs(ns.GetDB().bank) do
        for _, entry in ipairs(tab) do
            if type(entry) == "string" then
                consider(entry)
            else
                consider(entry.link, nil, nil, entry.level)
            end
        end
    end
    local showCompletion = checks.tierCompletion and playerLevel >= GetMaxLevelForLatestExpansion()
    local results, tierCount = ns.Recommend(worn, candidates, profile, weights, primary, onlyLoot, showCompletion)
    if checks.effects and ns.EffectWarnings(results, worn) then pending = true end
    if onlyLoot then return results, pending, weightWarning end
    -- Even without a legal replacement, surface a mismatch on a full scan.
    -- A new-loot scan should not repeat unrelated equipment warnings.
    for slot = 16, 17 do
        local item = worn[slot]
        if item and item.mismatch then
            local covered = false
            for _, row in ipairs(results) do
                if row.slot == slot or (row.partner and row.partner.slot == slot) or row.both then
                    covered = true
                    break
                end
            end
            if not covered then
                results[#results + 1] = {link = item.link, slot = slot, missing = item.mismatch, weaponWarning = item.mismatch}
            end
        end
    end
    -- Append equipped items after sorting so all reminders stay together.
    -- Use the required character level, independent of the item's upgrade level.
    local minLevel = checks.ignoreLevelling and GetMaxLevelForLatestExpansion() or 0
    local balance = checks.tier and playerLevel >= GetMaxLevelForLatestExpansion() and ns.CatalystBalance(tierCount)
    if playerLevel >= minLevel and (checks.enchants or checks.gems or checks.sockets or balance) then
        for _, slot in ipairs(ns.slots) do
            local n = slot[1]
            local item = worn[n]
            if item and item.link and (item.required or 0) >= minLevel
                and not profile.ignoredSlots[n]
                and not profile.ignoredItems[GetInventoryItemID("player", n)] then
                local missing, retry, tier = missingUpgrades(item, n, checks, playerLevel, balance)
                if retry then pending = true end
                if missing then
                    results[#results + 1] = { link = item.link, slot = n, missing = missing, catalyst = tier and balance }
                end
            end
        end
    end
    return results, pending, weightWarning
end
