local _, ns = ...

local tierSlots, tierID, tierCounts = ns.tierSlots, ns.TierID, ns.TierCounts

-- Validate in equip order. The first item must be legal while the second
-- old item is still worn. Check the second against the new first item.
local function allowed(item, target, worn, first, firstSlot)
    if not item.limits then return true end
    for category, limit in pairs(item.limits) do
        local count = 0
        if first and first.limits and first.limits[category] then
            count = 1
            limit = math.min(limit, first.limits[category])
        end
        for slot, other in pairs(worn) do
            if slot ~= target and slot ~= firstSlot and not (item.both and slot == 17) then
                if not other.link then return false end
                if other.limits and other.limits[category] then
                    count = count + 1
                    limit = math.min(limit, other.limits[category])
                end
            end
        end
        if count >= limit then return false end
    end
    return true
end
ns.Allowed = allowed

function ns.Piece(item, slot)
    return {
        link = item.link, guid = item.guid, slot = slot, bag = item.bag, index = item.index,
        bank = item.bank, both = item.both, rank = item.rank, stats = item.stats,
        limits = item.limits, setID = item.setID, epic = item.epic, tierException = item.tierException,
    }
end

local function compare(a, b)
    if a.weaponReview ~= b.weaponReview then return not a.weaponReview end
    if a.slot ~= b.slot then return a.slot < b.slot end
    if (a.score or 0) ~= (b.score or 0) then return (a.score or 0) > (b.score or 0) end
    if a.level ~= b.level then return a.level > b.level end
    if a.rank ~= b.rank then return a.rank > b.rank end
    if a.needsBank ~= b.needsBank then return b.needsBank end
    return a.link < b.link
end

-- Correcting a hand that violates the active weapon rules takes priority
-- over adding points to a hand that already fits. Equal gains keep a single.
local function improves(a, b)
    if not a then return false end
    if not b then return true end
    if a.fixes ~= b.fixes then return a.fixes > b.fixes end
    -- A zero-score fallback uses item levels, which are not score points.
    if a.score and not b.score then return true end
    if b.score and not a.score then return false end
    return a.gain > b.gain
end

local function better(a, b)
    if improves(a, b) then return a end
    if not a or improves(b, a) then return b end
    if a.needsBank ~= b.needsBank then return a.needsBank and b or a end
    if a.rank > b.rank then return a end
    return b
end

local function upgrades(item, old)
    local score, previous = item.score or 0, old.score or 0
    if score > 0 or previous > 0 then return score > previous end
    return item.level > old.level
end

-- Keep either or both equipped pieces when that gives the best total.
-- A pair has to beat each of its legal single swaps, including when a
-- new drop is compared alongside a stronger item already in the bags.
local function pairedSlots(results, pool, slot, plan, onlyLoot, replacingTwoHand)
    local other = slot + 1
    local label = slot == 11 and "Rings" or (slot == 13 and "Trinkets" or "Both hands")
    local best, bagBest
    local function consider(row)
        if not row then return end
        best = better(row, best)
        if not row.needsBank then bagBest = better(row, bagBest) end
    end
    local function fits(item, target)
        return item.slots[1] == target or item.slots[2] == target
    end
    local function assignment(left, right)
        if not fits(left, slot) or not fits(right, other) then return end
        local row = plan(left, slot, right, other, label)
        -- A unique-equipped conflict may force the off hand to go first.
        -- That is never legal while a two-hander occupies both hands.
        if not row and not replacingTwoHand then row = plan(right, other, left, slot, label) end
        return row
    end
    local single = {}
    if not replacingTwoHand then
        for _, item in ipairs(pool) do
            local row
            for _, target in ipairs(item.slots) do
                row = better(plan(item, target, nil, nil, nil, true), row)
            end
            single[item] = row
            if not onlyLoot or item.fresh then consider(row) end
        end
    end
    for i, a in ipairs(pool) do
        for j = i + 1, #pool do
            local b = pool[j]
            if not onlyLoot or a.fresh or b.fresh then
                -- Prefer the stronger weapon in the main hand if both
                -- assignments are legal and have the same total.
                local left, right = a, b
                if slot == 16 and ((b.score or 0) > (a.score or 0)
                    or (a.score == b.score and b.level > a.level)) then
                    left, right = b, a
                end
                local pair = assignment(left, right) or assignment(right, left)
                if improves(pair, better(single[a], single[b])) then consider(pair) end
            end
        end
    end
    if best then results[#results + 1] = best end
    if bagBest and bagBest ~= best then results[#results + 1] = bagBest end
end

function ns.Recommend(worn, candidates, profile, weights, primary, onlyLoot)
    local results, replacements = {}, {}
    local paired = {[11] = {}, [13] = {}, [16] = {}}
    local function poolFor(item)
        if item.both then return end
        local slot = item.slots[1]
        return paired[slot == 17 and 16 or slot]
    end
    local ignored = profile.ignoredSlots
    local counts, currentTier = tierCounts(worn)
    local twoHanded = worn[16] and worn[16].both

    -- Index non-upgrades too. A weaker piece may enable a stronger combination.
    for _, item in ipairs(candidates) do
        local slot = item.slots[1]
        local id = tierID(item, slot)
        local pool = poolFor(item)
        if pool then
            table.insert(pool, item)
        elseif id and item.epic and not ignored[slot] then
            replacements[id] = replacements[id] or {}
            table.insert(replacements[id], item)
        end
    end

    local function protected(slot, item)
        if not profile.preserveTier or not tierSlots[slot] then return end
        local id = tierID(worn[slot], slot)
        if id and id ~= tierID(item, slot) and (counts[id] == 2 or counts[id] == 4) then
            return id
        end
    end

    local function plan(first, slot, second, otherSlot, reason, compareOnly)
        if onlyLoot and not compareOnly and not first.fresh and not (second and second.fresh) then return end
        -- A bag sort must not reassign a previously approved ring or hand.
        if (first.target and first.target ~= slot)
            or (second and second.target and second.target ~= otherSlot) then return end
        if first == second or (second and first.guid and first.guid == second.guid)
            or ignored[slot] or (otherSlot and ignored[otherSlot]) then return end
        local old, other = worn[slot], worn[otherSlot]
        if (old and not old.link) or (other and not other.link) then return end
        if not allowed(first, slot, worn) then return end
        if second and not allowed(second, otherSlot, worn, first, slot) then return end

        local level = first.level + (second and second.level or 0)
        local oldLevel = (old and old.level or 0) + (other and other.level or 0)
        -- Compare both hand slots on the same scale. A two-hander fills
        -- both slots but its actual stat budget counts only once.
        if slot == 16 and otherSlot == 17 and (first.both or twoHanded) then
            if second then level = level / 2 end
            if old and other then oldLevel = oldLevel / 2 end
        end
        local score = (first.score or 0) + (second and second.score or 0)
        local oldScore = (old and old.score or 0) + (other and other.score or 0)
        local weighted = score > 0 or oldScore > 0
        local gain = weighted and ns.RoundScore(score - oldScore) or level - oldLevel
        local issue, otherIssue = old and old.mismatch, other and other.mismatch
        if gain <= 0 and not issue and not otherIssue then return end

        local row = ns.Piece(first, slot)
        row.fixes = (issue and 1 or 0) + (otherIssue and 1 or 0)
        if row.fixes > 0 then
            row.weaponWarning = row.fixes == 2 and "Both hands outside weapon filters" or issue or otherIssue
            if gain <= 0 then row.weaponReview = true end
        end
        row.level, row.old, row.gain = level, oldLevel, gain
        row.needsBank = first.bank or (second and second.bank) or false
        if second then
            row.partner = ns.Piece(second, otherSlot)
            -- A net-positive correction can include a weaker weapon. If left
            -- until last it would become a review-only recommendation.
            row.partnerFirst = row.fixes > 0 and other and not upgrades(second, other)
            row.rank = first.rank + second.rank
            row.reason = reason
            row.totalLevel = not (slot == 16 and twoHanded)
        end
        if weighted then row.score, row.oldScore = score, oldScore end
        return row
    end

    local function tierSwap(item, slot, id)
        -- The item going into the protected slot must be an upgrade on its
        -- own too. Otherwise the other swap alone is the better option.
        if not upgrades(item, worn[slot]) then return end
        local best, inBags
        for _, replacement in ipairs(replacements[id] or {}) do
            local other = replacement.slots[1]
            if other ~= slot and tierID(worn[other], other) ~= id and not protected(other, replacement) then
                -- Put the extra set piece on first, so neither step breaks a bonus.
                local row = plan(replacement, other, item, slot, "Keep " .. counts[id] .. "-set")
                best = better(row, best)
                if row and not row.needsBank then inBags = better(row, inBags) end
            end
        end
        if inBags and inBags ~= best then results[#results + 1] = inBags end
        return best
    end

    for _, item in ipairs(candidates) do
        if not poolFor(item) then
            local slot = item.slots[1]
            if not ignored[slot] and not (profile.preserveTier and tierSlots[slot] and not counts) then
                local id = protected(slot, item)
                local row
                if id then
                    row = tierSwap(item, slot, id)
                else
                    row = plan(item, slot, nil, item.both and worn[17] and 17 or nil)
                    -- Label a bonus only after the piece qualifies as an upgrade.
                    if row and not profile.levelling and (currentTier == 1 or currentTier == 3)
                        and ns.AdvancesTier(item, slot, worn) then
                        row.tierTarget = currentTier + 1
                    end
                end
                if row then results[#results + 1] = row end
            end
        end
    end
    for slot, pool in pairs(paired) do
        pairedSlots(results, pool, slot, plan, onlyLoot, slot == 16 and twoHanded)
    end
    -- Format breakdowns only for the combinations we actually display.
    if weights and profile.breakdown then
        for _, row in ipairs(results) do
            if row.score then
                local other = row.partner and row.partner.slot or (row.both and 17)
                row.breakdown = ns.ScoreBreakdown(weights, primary, row, row.partner, worn[row.slot], worn[other])
            end
        end
    end
    table.sort(results, compare)
    return results, currentTier
end
