local _, ns = ...

-- The text after the number can vary with grammar, even within one locale.
local function prefix(format, fallback)
    return format and format:match("^([^%%]+)%%") or fallback
end

local minimum = prefix(PVP_ITEM_LEVEL_TOOLTIP, "Increases item level to a minimum of ")
local label = prefix(ITEM_UPGRADE_PVP_ITEM_LEVEL_STAT_FORMAT, "PvP Item Level ")

-- Miasmic Jewelbinder (Midnight Season 2). Returning dungeon items can
-- have an older expansion ID. In the overlap with Season 1, use the new
-- upgrade track caps and skip untracked items of uncertain eligibility.
function ns.CanAddVaultSocket(link, level)
    if level <= 289 then
        local track = C_Item.GetItemUpgradeInfo(link)
        if not track or (track.maxItemLevel ~= 282 and track.maxItemLevel < 295) then return false end
    end

    -- PvP scaling disqualifies an item here, but never changes its PvE level.
    local tooltip = C_TooltipInfo.GetHyperlink(link)
    if not tooltip or not tooltip.lines or #tooltip.lines == 0 then return nil end
    for _, line in ipairs(tooltip.lines) do
        local text = line.leftText
        if (issecretvalue and issecretvalue(text)) or (text and text == RETRIEVING_ITEM_INFO) then return nil end
        if text then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
            if text:find(minimum, 1, true) or text:find(label, 1, true) then return false end
        end
    end
    return true
end
