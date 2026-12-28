local _, ns = ...

-- Midnight class sets, grouped by set ID (not by the number of tier slots).
-- Season 1 pieces can still be worn alongside Season 2 pieces.
ns.tierSlots = { [1] = true, [3] = true, [5] = true, [7] = true, [10] = true }
local firstCurrentSet = 2055
function ns.TierID(item, slot)
    local id = item and item.setID
    if id and ns.tierSlots[slot] and ((id >= 1978 and id <= 1990) or (id >= firstCurrentSet and id <= 2067)) then
        return id
    end
end

function ns.TierCounts(worn)
    local counts, current = {}, 0
    for slot in pairs(ns.tierSlots) do
        local item = worn[slot]
        if item and not item.link then return nil, nil end
        local id = ns.TierID(item, slot)
        if id then
            counts[id] = (counts[id] or 0) + 1
            if id >= firstCurrentSet then current = math.max(current, counts[id]) end
        end
    end
    return counts, current
end

-- Midnight Season 2 uses one Venomblight Manaflux per conversion.
-- A crystallized token in the bags grants a charge when used.
ns.catalystCurrency = 3465
local crystallizedManaflux = 274707
local seasonTracks = {[295] = true, [308] = true, [321] = true, [334] = true}

function ns.CatalystBalance(tierCount)
    if not tierCount or tierCount >= 4 then return end
    local info = C_CurrencyInfo.GetCurrencyInfo(ns.catalystCurrency)
    local charges = info and info.quantity or 0
    local tokens = C_Item.GetItemCount(crystallizedManaflux, false, false, false, false) or 0
    if charges + tokens <= 0 then return end
    return {charges = charges, tokens = tokens, tierCount = tierCount}
end

function ns.CanConvertTier(item, slot, balance)
    if not item.epic or not ns.tierSlots[slot] or ns.TierID(item, slot) then return false end
    local loc = ItemLocation:CreateFromEquipmentSlot(slot)
    local ok, valid = pcall(C_Item.IsItemConvertibleAndValidForPlayer, loc)
    local interaction = C_ItemInteraction
    if interaction and interaction.GetItemConversionCurrencyCost then
        local found, cost = pcall(interaction.GetItemConversionCurrencyCost, loc)
        if found and cost and cost.currencyID and cost.currencyID > 0 then
            -- Exclude free legacy conversions and other seasons.
            return not (ok and valid == false) and cost.currencyID == ns.catalystCurrency
                and cost.amount and cost.amount > 0 and cost.amount <= balance.charges + balance.tokens
        end
    end
    -- The interaction APIs can return no conversion data away from the
    -- Catalyst. Never override a rejection while the station is open.
    local frame = interaction and interaction.GetItemInteractionInfo and interaction.GetItemInteractionInfo()
    if frame and frame.interactionType == Enum.UIItemInteractionType.ItemConversion and (not ok or not valid) then
        return false
    end
    -- Require a current Veteran, Champion, Hero or Myth upgrade track.
    -- Raw item level alone could include crafts or an older season.
    local track = C_Item.GetItemUpgradeInfo(item.link)
    return track and seasonTracks[track.maxItemLevel] == true or false
end

-- Compare the cost of activating a bonus without assigning a value to the
-- bonus itself. A pair with no weighted stats has zero weighted cost.
local function better(row, best)
    if not best then return true end
    local gain, other = row.score and row.gain or 0, best.score and best.gain or 0
    if gain ~= other then return gain > other end
    local levels, otherLevels = row.level - row.old, best.level - best.old
    if levels ~= otherLevels then return levels > otherLevels end
    if row.rank ~= best.rank then return row.rank > best.rank end
    if row.needsBank ~= best.needsBank then return not row.needsBank end
    return row.link < best.link
end

function ns.TierOpportunities(worn, candidates, counts, profile, onlyLoot, allowed)
    if not counts then return {} end
    local current = 0
    for id, count in pairs(counts) do
        if id >= firstCurrentSet then current = math.max(current, count) end
    end
    if current >= 4 then return {} end
    local target = current >= 2 and 4 or 2

    -- Even if either swap alone is safe, removing both pieces of a
    -- three-piece older set would cost its active two-piece bonus.
    local function protected(slot, otherSlot)
        if not profile.preserveTier then return false end
        local id = ns.TierID(worn[slot], slot)
        if not id or counts[id] < 2 then return false end
        return counts[id] % 2 == 0 or (otherSlot and ns.TierID(worn[otherSlot], otherSlot) == id)
    end

    -- Scan has already excluded ignored items and ineligible gear.
    local options = {}
    for _, item in ipairs(candidates) do
        local slot = item.slots[1]
        local id = ns.TierID(item, slot)
        if item.epic and id and id >= firstCurrentSet and (counts[id] or 0) == current
            and not profile.ignoredSlots[slot] and ns.TierID(worn[slot], slot) ~= id
            and not protected(slot) then
            options[#options + 1] = item
        end
    end

    local best
    local function consider(first, second)
        if onlyLoot and not first.fresh and not (second and second.fresh) then return end
        local slot, otherSlot = first.slots[1], second and second.slots[1]
        if not allowed(first, slot, worn) then return end
        if second and not allowed(second, otherSlot, worn, first, slot) then return end
        local old, other = worn[slot], worn[otherSlot]
        local row = ns.Piece(first, slot)
        row.tierOpportunity, row.tierTarget, row.tierSetID = true, target, first.setID
        row.needsBank = first.bank or (second and second.bank) or false
        row.level = first.level + (second and second.level or 0)
        row.old = (old and old.level or 0) + (other and other.level or 0)
        row.gain = row.level - row.old
        if second then
            row.partner = ns.Piece(second, otherSlot)
            row.rank = first.rank + second.rank
        end
        local score = (first.score or 0) + (second and second.score or 0)
        local oldScore = (old and old.score or 0) + (other and other.score or 0)
        if score > 0 or oldScore > 0 then
            row.score, row.oldScore = score, oldScore
            row.gain = ns.RoundScore(score - oldScore)
        end
        if better(row, best) then best = row end
        return true
    end

    for i, item in ipairs(options) do
        if target - current == 1 then
            consider(item)
        else
            for j = i + 1, #options do
                local partner = options[j]
                local slot, other = item.slots[1], partner.slots[1]
                if item.setID == partner.setID and slot ~= other and not protected(slot, other) then
                    -- A unique-equipped item may have to come off first.
                    if not consider(item, partner) then consider(partner, item) end
                end
            end
        end
    end
    return best and {best} or {}
end
