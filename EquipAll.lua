local _, ns = ...

-- Keep the same priorities as the recommendations. A zero-score fallback
-- contributes item levels, never points to a weighted comparison.
local function value(row, worn)
    local gain = row.gain
    if row.both and not row.score and worn[16] and worn[17] then
        -- Against two equipped weapons the two-hander was compared to
        -- their average. A dual-wield row reports the sum of both gains.
        gain = gain * 2
    end
    return {row.fixes or 0, row.score and gain or 0, row.score and 0 or gain, row.rank or 0,
        row.needsBank and -1 or 0}
end

local function add(a, b)
    return {a[1] + b[1], ns.RoundScore(a[2] + b[2]), a[3] + b[3], a[4] + b[4], a[5] + b[5]}
end

local function better(a, b)
    for i = 1, #a do
        if a[i] ~= b[i] then return a[i] > b[i] end
    end
    return false
end

local function eligible(piece, worn, profile, available)
    local old = worn[piece.slot]
    return piece.guid and piece.bag and piece.index and not piece.bank and not piece.needsBank
        and not piece.missing and not piece.weaponReview
        and (not old or old.guid) and (not piece.both or not worn[17] or worn[17].guid)
        and (profile.ignoreSpecificSlots == false or not profile.ignoredSlots[piece.slot]) and available(piece)
end

local function equipRow(row, worn, profile, available)
    if not eligible(row, worn, profile, available)
        or (row.both and profile.ignoreSpecificSlots ~= false and profile.ignoredSlots[17]) then return end
    local partner = row.partner
    if partner and (partner.guid == row.guid or not eligible(partner, worn, profile, available)) then return end
    if not row.partnerFirst then return row end
    -- Keep the original hand assignments and the manual buttons' order.
    -- Only reverse a pair if both swaps are also legal in this order.
    if ns.Allowed(partner, partner.slot, worn) and ns.Allowed(row, row.slot, worn, partner, partner.slot) then
        local first = ns.Piece(partner, partner.slot)
        first.partner = ns.Piece(row, row.slot)
        return first
    end
end

-- Recheck the exact choices. After a successful swap a partner can become
-- a single recommendation with a different gain.
function ns.EquipStep(rows, worn, batch, profile, available)
    local step, following = batch.plan[batch.index], batch.plan[batch.index + 1]
    local ready, nextItem = {}, nil
    for _, original in ipairs(rows) do
        local row = equipRow(original, worn, profile, available)
        if row then
            local second = row.partner
            ready[row.guid] = row
            if second then ready[second.guid] = second end
            -- Never start with a partner whose legality depends on another swap.
            if row.guid == step.guid and (not second or (following and following.guid == second.guid)) then
                nextItem = row
            end
        end
    end
    for guid, original in pairs(batch.selected) do
        local item = ready[guid]
        if not item or item.slot ~= original.slot or item.link ~= original.link then return end
    end
    return nextItem
end

-- Keep paired recommendations atomic. Group alternatives by the first slot
-- they occupy, even if the off hand or an extra set piece must go on first.
local function selectUpgrades(rows, worn, profile, available)
    local options, groups, values = {}, {}, {}
    for _, original in ipairs(rows) do
        local row
        if available then
            row = equipRow(original, worn, profile, available)
        elseif not original.weaponReview and not original.missing then
            row = original
        end
        if row then
            local second = row.partner
            local slot = second and math.min(row.slot, second.slot) or row.slot
            if slot == 17 then slot = 16 end
            if not options[slot] then
                options[slot] = {}
                groups[#groups + 1] = slot
            end
            local group = options[slot]
            local other = second and second.slot or (row.both and 17)
            if (worn[row.slot] and worn[row.slot].limits) or (worn[other] and worn[other].limits) then
                group.releases = true
            end
            if row.limits or second or row.both or ns.TierID(row, slot) then group.constrained = true end
            values[row] = value(original, worn)
            group[#group + 1] = row
        end
    end

    local zero = {0, 0, 0, 0, 0}
    for _, group in pairs(options) do
        table.sort(group, function(a, b) return better(values[a], values[b]) end)
    end

    local projected, used, steps = {}, {}, {}
    for slot, item in pairs(worn) do projected[slot] = item end
    local function push(item)
        local slot = item.slot
        if used[item.guid or item] or used[slot] or (item.both and used[17]) then return false end
        if not ns.Allowed(item, slot, projected) then return false end
        if item.tierException and not ns.AdvancesTier(item, slot, projected) then return false end
        if profile.preserveTier and ns.tierSlots[slot] then
            local id = ns.TierID(projected[slot], slot)
            if id and id ~= ns.TierID(item, slot) then
                local counts = ns.TierCounts(projected)
                if not counts or counts[id] == 2 or counts[id] == 4 then return false end
            end
        end
        used[item.guid or item], used[slot], projected[slot] = true, true, item
        if item.both then used[17], projected[17] = true, nil end
        steps[#steps + 1] = item
        return true
    end
    local function pop(item)
        used[item.guid or item], used[item.slot], projected[item.slot] = nil, nil, worn[item.slot]
        if item.both then used[17], projected[17] = nil, worn[17] end
        steps[#steps] = nil
    end

    -- Replacing a limited item can free an embellishment for a later slot.
    -- Spend a spare tier piece before adding another, then defer protected
    -- slots until a replacement is on. Recheck the counts after each row.
    local function priority(slot, counts)
        local id = counts and ns.TierID(projected[slot], slot)
        if options[slot].releases then return 4 end
        if id and (counts[id] == 2 or counts[id] == 4) then return 1 end
        if id then return 3 end
        -- Resolve competing limits before exploring independent slots.
        return options[slot].constrained and 2 or 0
    end

    local best, plan = zero, {}
    local function choose(i, total)
        if i > #groups then
            if better(total, best) then best, plan = total, {unpack(steps)} end
            return
        end
        local counts = profile.preserveTier and ns.TierCounts(projected)
        local first = i
        for j = i + 1, #groups do
            if priority(groups[j], counts) > priority(groups[first], counts) then first = j end
        end
        groups[i], groups[first] = groups[first], groups[i]
        -- Stop exploring alternatives once even taking every remaining
        -- group's strongest row couldn't beat the best legal combination.
        local remaining = zero
        for j = i + 1, #groups do remaining = add(remaining, values[options[groups[j]][1]]) end
        for _, row in ipairs(options[groups[i]]) do
            local nextTotal = add(total, values[row])
            if not better(add(nextTotal, remaining), best) then break end
            if push(row) then
                if not row.partner or push(row.partner) then
                    choose(i + 1, nextTotal)
                    if row.partner then pop(row.partner) end
                end
                pop(row)
            end
        end
        if better(add(total, remaining), best) then choose(i + 1, total) end
        groups[i], groups[first] = groups[first], groups[i]
    end
    choose(1, zero)
    return plan
end

-- The display includes the character bank. Keep whole rows in the original
-- display order and leave manual reviews outside the competition for slots.
function ns.BestUpgrades(rows, worn, profile)
    local chosen, results = {}, {}
    for _, item in ipairs(selectUpgrades(rows, worn, profile)) do chosen[item] = true end
    for _, row in ipairs(rows) do
        if chosen[row] or row.weaponReview or row.missing then
            results[#results + 1] = row
        end
    end
    return results
end

function ns.EquipPlan(rows, worn, profile, available)
    return selectUpgrades(rows, worn, profile, available)
end
