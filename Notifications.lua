local _, ns = ...
local popup, timer, environment, scan
local onlyLoot, followUp
local changes = CreateFrame("Frame")
local pageSize = 5
local prefix = NORMAL_FONT_COLOR:WrapTextInColorCode("Mythic Gear Checker") .. "  "
local labels = {}
for _, entry in ipairs(ns.slots) do labels[entry[1]] = entry[2] end

local function review(item)
    return item.tierOpportunity or item.weaponReview
end

local function detail(item)
    if item.missing then
        if item.weaponWarning then return item.weaponWarning end
        local count = item.catalyst and ("   (" .. item.catalyst.tierCount .. "/4)") or ""
        return labels[item.slot] .. "   " .. item.missing .. count
    end
    local name = item.reason or (item.both and "Both hands" or labels[item.slot])
    if item.tierTarget then name = "Complete " .. item.tierTarget .. "-set" end
    local function highlight(value)
        if review(item) then return value end
        return GREEN_FONT_COLOR:WrapTextInColorCode(value)
    end
    if item.oldScore then
        local format = math.abs(item.gain) > 0 and math.abs(item.gain) < 0.01 and "%.6f" or "%.2f"
        return name .. "   Score " .. string.format(format, item.oldScore) .. "  >  "
            .. highlight(string.format(format, item.score))
    end
    if item.totalLevel then name = name .. "   Total ilvl" end
    local old = item.old > 0 and item.old or "Empty"
    return name .. "   " .. old .. "  >  " .. highlight(tostring(item.level))
end

local function clearCheck()
    if timer then timer:Cancel() end
    timer, environment, onlyLoot, followUp = nil, nil, nil, nil
    changes:UnregisterAllEvents()
    if popup then popup.items = nil end
end

function ns.Dismiss()
    clearCheck()
    if popup then popup:Hide() end
end

ns.Changed = ns.Dismiss

local function bagGUID(item)
    return C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(item.bag, item.index))
end

local function inPlace(item)
    local info = C_Container.GetContainerItemInfo(item.bag, item.index)
    return info and info.hyperlink == item.link and not info.isLocked
        and (not item.guid or item.guid == bagGUID(item))
end

local function equip(row)
    local item = row.item
    if item.missing or review(item) or item.bank or item.needsBank or timer then return end
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage("Leave combat before equipping.", RED_FONT_COLOR:GetRGB())
        return
    end
    if GetCursorInfo() then return end
    -- Never equip a replacement that has moved into the displayed bag slot.
    if not inPlace(item) or (item.partner and not inPlace(item.partner)) then
        UIErrorsFrame:AddMessage("Item moved or locked. Check your bags.", RED_FONT_COLOR:GetRGB())
        return
    end
    -- Each click equips just one item. Confirm the first swap on the
    -- next scan before offering the second, even if the bag was sorted.
    followUp = nil
    if item.partner then
        local first, second = bagGUID(item), bagGUID(item.partner)
        if not first or not second then return end
        followUp = {first = first, second = second, slot = item.slot, target = item.partner.slot}
        if onlyLoot then onlyLoot[second] = true end
    end
    -- Crafted pieces with different stats can share the same name and ID.
    C_Container.PickupContainerItem(item.bag, item.index)
    if CursorHasItem() then
        EquipCursorItem(item.slot)
        ClearCursor()
    end
end

local function ignore(item)
    if not item or not item.link or not ns.GetProfile().showIgnoreButton then return end
    local id = C_Item.GetItemInfoInstant(item.link)
    if not id then return end
    GameTooltip:Hide()
    ns.IgnoreItem(id)
    -- Refresh results and clamp the page after removing all copies.
    if timer then timer:Cancel() end
    scan(0)
end

local function catalystHint(balance)
    if balance.charges == 0 then
        return "Use Crystallized Venomblight Manaflux first, then convert this item at the Catalyst."
    end
    return "Convert to Season 2 tier at the Catalyst. You have " .. balance.charges
        .. (balance.charges == 1 and " charge." or " charges.")
end

local function tooltip(row, partner)
    local plan = row.item
    local item = partner and plan.partner or plan
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    -- Use the same item instance as the comparison while it is still in place.
    if item.bag and C_Container.GetContainerItemLink(item.bag, item.index) == item.link then
        GameTooltip:SetBagItem(item.bag, item.index)
    elseif item.missing and GetInventoryItemLink("player", item.slot) == item.link then
        GameTooltip:SetInventoryItem("player", item.slot)
    else
        GameTooltip:SetHyperlink(item.link)
    end
    if plan.weaponWarning then
        GameTooltip_AddNormalLine(GameTooltip, plan.weaponWarning)
        if plan.weaponReview then
            GameTooltip_AddNormalLine(GameTooltip, "This option fits your weapon settings. Review the trade-off before equipping manually.")
        elseif plan.missing then
            GameTooltip_AddNormalLine(GameTooltip, "No suitable replacement found. Check Weapon types in /mgc options.")
        end
    end
    if item.catalyst then GameTooltip_AddNormalLine(GameTooltip, catalystHint(item.catalyst)) end
    if item.bank then
        GameTooltip_AddNormalLine(GameTooltip, "Last seen in your character bank. Withdraw to equip.")
    end
    if plan.partner then
        GameTooltip_AddNormalLine(GameTooltip, "1. " .. labels[plan.slot] .. "   2. " .. labels[plan.partner.slot])
        if plan.needsBank then
            GameTooltip_AddNormalLine(GameTooltip, "Withdraw the bank item(s) before starting.")
        elseif not review(plan) then
            GameTooltip_AddNormalLine(GameTooltip, "The comparison includes both items. Equip them in order, one click at a time.")
        end
    end
    if plan.tierTarget then
        GameTooltip_AddNormalLine(GameTooltip, "Completes the Season 2 " .. plan.tierTarget .. "-piece bonus. The bonus is not scored.")
        if plan.tierOpportunity then
            GameTooltip_AddNormalLine(GameTooltip, "Review the trade-off before equipping manually.")
        end
    end
    if plan.effectDetails then
        for _, line in ipairs(plan.effectDetails) do GameTooltip_AddNormalLine(GameTooltip, line) end
    end
    if plan.breakdown then
        GameTooltip_AddNormalLine(GameTooltip, "Weighted stat changes")
        for _, line in ipairs(plan.breakdown) do GameTooltip_AddNormalLine(GameTooltip, line) end
    end
    GameTooltip:Show()
end

local function pieceName(item)
    return (item.bank and "Bank " or "") .. item.link
end

local function draw(page)
    local items = popup.items
    local pages = math.ceil(#items / pageSize)
    page = math.min(page, pages)
    popup.page = page
    local start = (page - 1) * pageSize
    local hasChecks = items[#items].missing or review(items[#items])
    local showIgnore = ns.GetProfile().showIgnoreButton == true
    local extra = showIgnore and 82 or 0
    popup:SetWidth(430 + extra)
    popup.upgrades:Hide()
    popup.checks:Hide()
    local top = 32
    popup.prev:SetShown(pages > 1)
    popup.next:SetShown(pages > 1)
    popup.prev:SetEnabled(page > 1)
    popup.next:SetEnabled(page < pages)
    popup.number:SetText(pages > 1 and (page .. " / " .. pages) or "")
    for i, row in ipairs(popup.rows) do
        local item = items[start + i]
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            -- Repeat the current section heading when a list spans pages.
            if hasChecks then
                local header = (item.missing or review(item)) and popup.checks or popup.upgrades
                if not header:IsShown() then
                    header:SetPoint("TOPLEFT", 16, -top)
                    header:Show()
                    top = top + 22
                end
            end
            row:SetPoint("TOPLEFT", 12, -top)
            row:SetWidth(406 + extra)
            local partner = item.partner
            local warning = item.effectWarning
            local warningHeight = warning and 16 or 0
            if item.weaponWarning and not item.missing then
                warning = item.weaponWarning .. (warning and ("\n" .. warning) or "")
                warningHeight = warningHeight + 16
            end
            local height = (partner and 70 or 46) + warningHeight
            row:SetHeight(height)
            top = top + height + 2
            row.icon:SetItem(item.link)
            row.name:SetWidth(item.missing and 350 or 268)
            row.name:SetText(partner and "1. " .. pieceName(item) or item.link)
            row.second:SetShown(partner ~= nil)
            if partner then row.second.text:SetText("2. " .. pieceName(partner)) end
            row.detail:SetPoint("BOTTOMLEFT", 49, 7 + warningHeight)
            row.detail:SetText(detail(item))
            row.warning:SetShown(warning ~= nil)
            if warning then row.warning:SetText(warning) end
            row.ignore:SetPoint("LEFT", row.action, "RIGHT", 6, partner and 14 or 0)
            row.ignore:SetShown(showIgnore)
            row.ignoreSecond:SetShown(showIgnore and partner ~= nil)
            row.action:SetShown(not item.missing)
            local action = partner and "Equip 1/2" or (item.finalStep and "Equip 2/2" or "Equip")
            row.action:SetText(item.needsBank and "Bank" or (review(item) and "Review" or action))
            row.action:SetEnabled(not item.needsBank and not item.missing and not review(item))
            if GameTooltip:IsOwned(row) then tooltip(row, partner and row.second:IsMouseOver()) end
        end
    end
    popup:SetHeight(top + 10 + (pages > 1 and 32 or 0))
    popup:Show()
end

function ns.CreateGearRow(frame)
    local row = CreateFrame("Button", nil, frame)
    row:SetSize(406, 46)
    row.icon = CreateFrame("ItemButton", nil, row)
    row.icon:EnableMouse(false)
    row.icon:SetPoint("LEFT", 5, 0)
    row.icon:SetSize(36, 36)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 49, -7)
    row.name:SetWidth(268)
    row.name:SetWordWrap(false)
    row.name:SetJustifyH("LEFT")
    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.detail:SetPoint("BOTTOMLEFT", 49, 7)
    row.warning = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.warning:SetPoint("BOTTOMLEFT", 49, 7)
    row.warning:SetWidth(268)
    row.warning:SetJustifyH("LEFT")
    row.warning:SetWordWrap(false)
    row.warning:Hide()
    row.action = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.action:SetSize(76, 24)
    row.action:SetPoint("LEFT", 326, 0)
    return row
end

local function createPopup(frame)
    frame:SetSize(430, 90)
    frame.TitleText:SetText("Mythic Gear Checker")
    frame:SetPoint("TOP", UIParent, "TOP", 0, -150)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame.upgrades = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.upgrades:SetText("Gear upgrades")
    frame.checks = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.checks:SetText("Additional checks")
    table.insert(UISpecialFrames, frame:GetName())
    frame:SetScript("OnHide", function(self)
        -- Escape hides the frame directly. Cancel pending refreshes as well.
        if self == popup and environment and not self:IsShown() then clearCheck() end
    end)
    frame.CloseButton:SetScript("OnClick", ns.Dismiss)
    frame.rows = {}
    for i = 1, pageSize do
        local row = ns.CreateGearRow(frame)
        frame.rows[i] = row
        row.action:SetScript("OnClick", function() equip(row) end)
        row.action:SetScript("OnEnter", function() tooltip(row) end)
        row.action:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.second = CreateFrame("Button", nil, row)
        row.second:SetPoint("TOPLEFT", 49, -25)
        row.second:SetSize(268, 20)
        row.second.text = row.second:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.second.text:SetAllPoints()
        row.second.text:SetJustifyH("LEFT")
        row.second.text:SetWordWrap(false)
        row.second:SetScript("OnEnter", function() tooltip(row, true) end)
        row.second:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local function ignoreButton(second)
            local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            button:SetSize(76, 24)
            button:SetPoint("LEFT", row.action, "RIGHT", 6, second and -14 or 0)
            button:SetText("Ignore")
            button:SetScript("OnClick", function()
                ignore(second and row.item.partner or row.item)
            end)
            button:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Ignore all copies of this item")
                GameTooltip_AddNormalLine(GameTooltip, "To undo, open /mgc options and find Ignored items.")
                GameTooltip:Show()
            end)
            button:SetScript("OnLeave", function() GameTooltip:Hide() end)
            return button
        end
        row.ignore, row.ignoreSecond = ignoreButton(false), ignoreButton(true)
        row:SetScript("OnClick", equip)
        row:SetScript("OnEnter", function() tooltip(row) end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function button(text, offset, step)
        local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        b:SetSize(88, 23)
        b:SetPoint("BOTTOM", offset, 9)
        b:SetText(text)
        b:SetScript("OnClick", function() draw(frame.page + step) end)
        return b
    end
    frame.prev = button("Previous", -86, -1)
    frame.next = button("Next", 86, 1)
    frame.number = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.number:SetPoint("BOTTOM", 0, 14)
end

local windows = {}
local function showPopup(items, page)
    local previous = popup
    popup = ns.SkinWindow(windows, ns.GetProfile().skin, UIParent, "MythicGearCheckerPopup", createPopup)
    if previous and previous ~= popup then
        popup:ClearAllPoints()
        popup:SetPoint(previous:GetPoint())
        previous.items = nil
        previous:Hide()
    end
    popup.items = items
    draw(page)
end

function ns.RefreshPopupSkin()
    if popup and popup.items then showPopup(popup.items, popup.page) end
end

local lastWeightWarning
scan = function(attempt)
    timer = nil
    local profile = ns.GetProfile()
    if environment ~= "manual" and profile.environments[environment] == false then return ns.Dismiss() end
    local items, pending, weightWarning = ns.Scan(profile, onlyLoot)
    if weightWarning and (lastWeightWarning ~= weightWarning or (environment == "manual" and attempt == 0 and not (popup and popup.items))) then
        print(prefix .. weightWarning .. " Comparing by item level.")
    end
    lastWeightWarning = weightWarning
    if pending and attempt < 4 then
        -- Item data may arrive after the loading screen.
        timer = C_Timer.NewTimer(0.15 * 2 ^ attempt, function() scan(attempt + 1) end)
        return
    end
    if environment == "manual" and not (popup and popup.items) then
        if pending then
            print(prefix .. "Some items couldn't be checked. Try /mgc again shortly.")
        elseif #items == 0 then
            local checks = profile.checks
            if checks.enchants or checks.gems or checks.sockets or checks.tier then
                print(prefix .. "No upgrades or missing enhancements found.")
            else
                print(prefix .. "No upgrades found.")
            end
        end
    end
    if #items == 0 then return ns.Dismiss() end
    if profile.mode == "chat" then
        for _, item in ipairs(items) do
            local name = item.link
            if item.partner then
                name = "1. " .. pieceName(item) .. "   2. " .. pieceName(item.partner)
            else
                local source = item.missing and "Equipped" or (item.bank and "Bank" or "Bags")
                name = name .. " (" .. source .. ")"
            end
            if review(item) then name = "Review  " .. name end
            print(prefix .. name .. "  " .. detail(item))
            if item.catalyst then print(prefix .. catalystHint(item.catalyst)) end
            if item.tierTarget then print(prefix .. "The tier bonus is excluded from the comparison.") end
            if item.weaponWarning and not item.missing then print(prefix .. item.weaponWarning) end
            if item.effectWarning then print(prefix .. item.effectWarning) end
            if item.effectDetails then
                for _, line in ipairs(item.effectDetails) do print(prefix .. line) end
            end
            if item.breakdown then print(prefix .. table.concat(item.breakdown, "   ")) end
        end
        return ns.Dismiss()
    end
    if followUp then
        local location = ItemLocation:CreateFromEquipmentSlot(followUp.slot)
        if GetInventoryItemID("player", followUp.slot) and C_Item.GetItemGUID(location) == followUp.first then
            for i, item in ipairs(items) do
                if item.bag and not review(item) and not item.partner and item.slot == followUp.target and bagGUID(item) == followUp.second then
                    item.finalStep = true
                    table.remove(items, i)
                    table.insert(items, 1, item)
                    if popup then popup.page = 1 end
                    break
                end
            end
        end
    end
    changes:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    changes:RegisterEvent("BAG_UPDATE_DELAYED")
    if profile.checks.tier and not onlyLoot then changes:RegisterEvent("CURRENCY_DISPLAY_UPDATE") end
    if items[#items].missing then changes:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player") end
    showPopup(items, popup and popup.items and popup.page or 1)
end

function ns.Check(key, newLoot)
    if newLoot and environment then
        -- Preserve existing full checks and combine bursts of new loot.
        if onlyLoot then
            for guid in pairs(newLoot) do onlyLoot[guid] = true end
        end
        if not timer then scan(0) end
        return
    end
    ns.Dismiss()
    environment, onlyLoot = key, newLoot
    changes:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    changes:RegisterEvent("PLAYER_LEAVING_WORLD")
    scan(0)
end

changes:SetScript("OnEvent", function(_, event, id)
    if not environment then return end
    if event == "CURRENCY_DISPLAY_UPDATE" and id and id ~= ns.catalystCurrency then return end
    if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "PLAYER_LEAVING_WORLD" then
        ns.Dismiss()
    elseif popup and popup:IsShown() and not timer then
        timer = C_Timer.NewTimer(0.1, function() scan(0) end)
    end
end)
