local _, ns = ...

local types = Enum and Enum.TooltipDataLineType or {}
local triggers = {
    { "proc", types.ItemSpellTriggerOnProc, ITEM_SPELL_TRIGGER_ONPROC or "Chance on hit:" },
    { "on-use", types.ItemSpellTriggerOnUse, ITEM_SPELL_TRIGGER_ONUSE or "Use:" },
    { "equip", types.ItemSpellTriggerOnEquip, ITEM_SPELL_TRIGGER_ONEQUIP or "Equip:" },
}
local slots = {}
for _, entry in ipairs(ns.slots or {}) do slots[entry[1]] = entry[2]:lower() end

local function describe(found)
    local names = {}
    for _, trigger in ipairs(triggers) do
        if found[trigger[1]] then names[#names + 1] = trigger[1] end
    end
    if #names == 0 then return end
    if #names == 1 then return names[1] .. " effects" end
    local last = table.remove(names)
    return table.concat(names, ", ") .. " and " .. last .. " effects"
end

local function inspectLine(line, found)
    local kind = line.type
    if issecretvalue and issecretvalue(kind) then return false end
    if kind and kind ~= 0 then
        for _, trigger in ipairs(triggers) do
            if kind == trigger[2] then
                found[trigger[1]] = true
                return true
            end
        end
        -- In particular, don't mistake a gem or enchant for an item effect.
        if kind ~= types.ItemName then return true end
    end
    -- Some effects are supplied as plain text. Match the localized prefix
    -- only at the start of the line, after any tooltip coloring.
    local text = line.leftText
    if issecretvalue and issecretvalue(text) then return false end
    if not text then return true end
    if text:find("|", 1, true) then
        text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
    end
    text = text:gsub("^%s+", "")
    if text == RETRIEVING_ITEM_INFO then return false end
    if kind and kind == types.ItemName then return true end
    for _, trigger in ipairs(triggers) do
        if text:find(trigger[3], 1, true) == 1 then found[trigger[1]] = true end
    end
    return true
end

local function inspect(link)
    local found = {}
    local tooltip = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link)
    if not tooltip or not tooltip.lines or #tooltip.lines == 0 then
        found.unavailable = true
    else
        for _, line in ipairs(tooltip.lines) do
            if not inspectLine(line, found) then found.unavailable = true end
        end
    end
    -- The use spell can be available while the tooltip is still loading.
    if not found["on-use"] and C_Item and C_Item.GetItemSpell then
        local _, id = C_Item.GetItemSpell(link)
        if not (issecretvalue and issecretvalue(id)) and id and id > 0 then found["on-use"] = true end
    end
    found.description = describe(found)
    return found
end

-- Only inspect displayed swaps. Cache by full item link for this scan so
-- repeated comparisons reuse data without conflating crafted variants.
function ns.EffectWarnings(results, worn)
    local cache, retry = {}, false
    for _, row in ipairs(results) do
        if not row.missing then
            local effects, details = {}, {}
            local function include(item, slot, source)
                local link = item and item.link
                local found
                if issecretvalue and issecretvalue(link) then
                    found = {unavailable = true}
                elseif link then
                    found = cache[link] or inspect(link)
                    cache[link] = found
                else
                    return
                end
                if found.unavailable and C_TooltipInfo and C_TooltipInfo.GetHyperlink then retry = true end
                if not found.description and not found.unavailable then return end
                for _, trigger in ipairs(triggers) do
                    if found[trigger[1]] then effects[trigger[1]] = true end
                end
                local label = slots[slot] or ("slot " .. slot)
                details[#details + 1] = source .. label .. "   " .. (found.description or "Effects unavailable")
            end
            include(row, row.slot, "New ")
            include(worn[row.slot], row.slot, "Equipped ")
            if row.partner then
                local slot = row.partner.slot
                include(row.partner, slot, "New ")
                include(worn[slot], slot, "Equipped ")
            elseif row.both then
                include(worn[17], 17, "Equipped ")
            end
            row.effectWarning, row.effectDetails = nil, nil
            if #details > 0 then
                local summary = describe(effects)
                row.effectWarning = summary and ("Review " .. summary) or "Effects unavailable"
                row.effectDetails = details
            end
        end
    end
    return retry
end
