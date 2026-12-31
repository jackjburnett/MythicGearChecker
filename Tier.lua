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

-- Only a new Epic piece of the same current-season set can bypass the
-- Simple secondary filter. Recheck this against planned swaps too.
function ns.AdvancesTier(item, slot, worn)
    local id = ns.TierID(item, slot)
    if not item.epic or not id or id < firstCurrentSet or ns.TierID(worn[slot], slot) == id then return false end
    local counts, current = ns.TierCounts(worn)
    if not counts or current >= 4 then return false end
    for set in pairs(counts) do
        if set >= firstCurrentSet and set ~= id then return false end
    end
    return true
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
    local craftedQuality = C_TradeSkillUI and C_TradeSkillUI.GetItemCraftedQualityByItemInfo
    if craftedQuality and (craftedQuality(item.link) or 0) > 0 then return false end
    local loc = ItemLocation:CreateFromEquipmentSlot(slot)
    local ok, valid = pcall(C_Item.IsItemConvertibleAndValidForPlayer, loc)
    local interaction = C_ItemInteraction
    if interaction and interaction.GetItemConversionCurrencyCost then
        local found, cost = pcall(interaction.GetItemConversionCurrencyCost, loc)
        if found and cost then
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
