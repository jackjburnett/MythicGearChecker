local addonName, ns = ...

local panel = CreateFrame("Frame")
panel:Hide()
local content
local width = 620
local columns = {8, 160, 320, 452}
local checksTop = 26
local additionalTop = checksTop + 126
local upgradesTop = additionalTop + 52
local specTop = upgradesTop + 56
local priorityTop = specTop + 26
-- Weapon and ignored gear controls move together below the stat choices.
local gearTop = 64
local slotsTop = gearTop + 26
local slotHeight = math.ceil(#ns.slots / #columns) * 24

local function label(text, x, y, font, parent)
    local line = (parent or content):CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetText(text)
    return line
end

local function heading(text, y, parent)
    parent = parent or content
    local title = label(text, 12, y, "GameFontNormalLarge", parent)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("LEFT", title, "RIGHT", 10, 0)
    rule:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
    rule:SetHeight(1)
    rule:SetColorTexture(1, 0.82, 0, 0.24)
    return title
end

local function checkbox(text, x, y, callback, parent, font)
    local box = CreateFrame("CheckButton", nil, parent or content, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    box:SetPoint("TOPLEFT", x, -y)
    if font then box.Text:SetFontObject(font) end
    box.Text:SetText(text)
    box:SetHitRectInsets(0, -box.Text:GetStringWidth(), 0, 0)
    box:SetScript("OnClick", function(self)
        callback(not not self:GetChecked())
        ns.Changed()
    end)
    return box
end

local function sectionToggle(text, top, callback, parent)
    return checkbox(text, 8, top - 6, callback, parent, GameFontNormal)
end

local function tooltip(box, hint)
    box:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.Text:GetText())
        GameTooltip_AddNormalLine(GameTooltip, hint)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function grid(options, field, y, parent, offsets)
    offsets = offsets or columns
    local boxes = {}
    for i, option in ipairs(options) do
        local key, text, hint = option[1], option[2], option[3]
        local x = offsets[(i - 1) % #offsets + 1]
        local top = y + math.floor((i - 1) / #offsets) * 24
        boxes[key] = checkbox(text, x, top, function(enabled)
            ns.GetProfile()[field][key] = enabled
        end, parent, GameFontNormalSmall)
        if hint then tooltip(boxes[key], hint) end
    end
    return boxes
end

local function dropdown(x, y, menuWidth, parent)
    local menu = CreateFrame("DropdownButton", nil, parent or content, "WowStyle1DropdownTemplate")
    menu:SetPoint("TOPLEFT", x, -y)
    menu:SetWidth(menuWidth)
    return menu
end

function ns.IgnoreItem(id)
    ns.GetProfile().ignoredItems[id] = true
    if panel:IsShown() then panel:RefreshIgnoredItems() end
end

local function createIgnoredRow(parent, index)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", 12, -74 - (index - 1) * 34)
    row:SetSize(600, 32)
    row.icon = CreateFrame("ItemButton", nil, row)
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(row.itemID)
    end)
    row.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT", 38, 0)
    row.name:SetWidth(330)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.idText = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.idText:SetPoint("RIGHT", -150, 0)
    local remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    remove:SetPoint("RIGHT")
    remove:SetSize(132, 24)
    remove:SetText("Remove")
    remove:SetScript("OnClick", function()
        ns.GetProfile().ignoredItems[row.itemID] = nil
        ns.Changed()
        panel:RefreshIgnoredItems()
    end)
    return row
end

local function buildItemControls(parent, layout)
    label("Ignored Items", 12, 0, nil, parent)
    label("Enter an item ID or focus the field and Shift-click an item. All copies share the same ID.",
        12, 20, "GameFontHighlight", parent)

    local input = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    input:SetAutoFocus(false)
    input:SetPoint("TOPLEFT", 18, -42)
    input:SetSize(230, 24)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
        if input:HasFocus() and not issecretvalue(link) and type(link) == "string" and link:find("item:", 1, true) then
            input:SetText(link)
        end
    end)

    local add = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    add:SetPoint("LEFT", input, "RIGHT", 10, 0)
    add:SetSize(100, 24)
    add:SetText("Ignore")
    local status = label("", 370, 48, "GameFontHighlight", parent)
    local empty = label("No ignored items.", 12, 80, "GameFontDisable", parent)
    local rows = {}

    function panel:RefreshIgnoredItems()
        status:SetText("")
        local ids = {}
        for id in pairs(ns.GetProfile().ignoredItems) do
            ids[#ids + 1] = id
        end
        table.sort(ids)
        empty:SetShown(#ids == 0)
        for i, id in ipairs(ids) do
            local row = rows[i] or createIgnoredRow(parent, i)
            rows[i] = row
            row.itemID = id
            row.idText:SetText("ID " .. id)
            row.name:SetText("Item " .. id)
            row.icon:SetItem(id)
            if C_Item.DoesItemExistByID(id) then
                local item = Item:CreateFromItemID(id)
                item:ContinueOnItemLoad(function()
                    -- A removal or profile change can reuse a row before the data arrives.
                    if row.itemID == id then
                        row.name:SetText(item:GetItemLink() or item:GetItemName() or ("Item " .. id))
                    end
                end)
            end
            row:Show()
        end
        for i = #ids + 1, #rows do
            rows[i].itemID = nil
            rows[i]:Hide()
        end
        parent:SetHeight(84 + math.max(1, #ids) * 34)
        layout()
    end

    local function refresh()
        input:SetText("")
        input:ClearFocus()
        panel:RefreshIgnoredItems()
    end

    local function ignore()
        local text = input:GetText()
        local id = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
        if not id or id < 1 or id > 2147483647 then
            status:SetText(RED_FONT_COLOR:WrapTextInColorCode("Enter an item ID or item link."))
            return
        end
        ns.IgnoreItem(id)
        ns.Changed()
        input:SetText("")
        input:ClearFocus()
        status:SetText("Ignoring item " .. id .. ".")
    end
    add:SetScript("OnClick", ignore)
    input:SetScript("OnEnterPressed", ignore)
    return refresh
end

local function buildWeaponControls(parent)
    label("Weapon Types", 12, 0, nil, parent)
    label("Main Hand", 12, 28, "GameFontHighlight", parent)
    label("Off Hand", 320, 28, "GameFontHighlight", parent)

    local function fallback(specID, slot)
        local group = ns.WeaponGroup(specID, slot)
        if not group or not ns.WeaponSettings(specID).auto then return "Any eligible type" end
        if #group.choices == 0 then return group.title end
        return "Auto (" .. group.title .. ")"
    end

    local function handMenu(slot, x)
        local menu = dropdown(x, 21, 208, parent)
        menu:SetSelectionText(function()
            local specID = ns.GetActiveSpec()
            local selected = specID > 0 and ns.WeaponSettings(specID).manual and ns.WeaponSelection(specID, slot)
            if not selected then return fallback(specID, slot) end
            local count, last = 0, nil
            for kind in pairs(selected) do count, last = count + 1, kind end
            return count == 1 and ns.weaponNames[last] or (count .. " types selected")
        end)
        menu:SetupMenu(function(_, root)
            local specID = ns.GetActiveSpec()
            local choices = ns.WeaponChoices(specID, slot)
            if not choices or not ns.WeaponSettings(specID).manual then return end
            local function choose(kind)
                if specID ~= ns.GetActiveSpec() or not ns.WeaponSettings(specID).manual then return end
                ns.SetWeaponSelection(specID, slot, kind)
                ns.Changed()
                menu:GenerateMenu()
            end
            root:CreateRadio(fallback(specID, slot), function()
                return not ns.WeaponSelection(specID, slot)
            end, function() choose(nil) end)
            local function checked(kind)
                local selected = ns.WeaponSelection(specID, slot)
                return selected and selected[kind] or false
            end
            for _, kind in ipairs(choices) do
                root:CreateCheckbox(ns.weaponNames[kind], checked, choose, kind)
            end
        end)
        return function(specID, enabled)
            local choices = ns.WeaponChoices(specID, slot)
            menu:SetEnabled(enabled and choices ~= nil and #choices > 0)
            menu:SetDefaultText(fallback(specID, slot))
            menu:GenerateMenu()
        end
    end
    local refreshMain = handMenu(16, 93)
    local refreshOff = handMenu(17, 400)
    local function toggle(title, key, x)
        return checkbox(title, x, -6, function(checked)
            local id = ns.GetActiveSpec()
            if not ns.WeaponGroup(id, 16) then return end
            local settings = ns.WeaponSettings(id)
            settings[key] = checked
            refreshMain(id, settings.manual)
            refreshOff(id, settings.manual)
        end, parent)
    end
    local automatic = toggle("Use Spec Defaults", "auto", 136)
    local manual = toggle("Custom Weapon Types", "manual", 316)
    tooltip(automatic, "Use the recommended weapon types for this specialization. Turn off both filters to allow any eligible type.")
    tooltip(manual, "Choose one or more weapon types for each hand. Your choices override spec defaults for that hand. Clear them to restore the default.")
    return function()
        local specID = ns.GetActiveSpec()
        local supported = ns.WeaponGroup(specID, 16) ~= nil
        local settings = supported and ns.WeaponSettings(specID)
        local enabled = supported and settings.manual
        automatic:SetEnabled(supported)
        automatic:SetChecked(supported and settings.auto)
        manual:SetEnabled(supported)
        manual:SetChecked(enabled)
        refreshMain(specID, enabled)
        refreshOff(specID, enabled)
    end
end

local function buildWeightFields(parent)
    local fields = {}
    for i, stat in ipairs(ns.stats) do
        local key = stat[1]
        local field = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        fields[i] = field
        field:SetSize(80, 24)
        field:SetPoint("TOPLEFT", 114 + ((i - 1) % 3) * 207, -32 - math.floor((i - 1) / 3) * 30)
        field:SetAutoFocus(false)
        field:SetMaxLetters(10)
        local caption = field:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        caption:SetPoint("RIGHT", field, "LEFT", -10, 0)
        caption:SetText(stat[2])
        local function reset()
            local text = string.format("%.6f", field.weights[key] or 0)
            field:SetText((text:gsub("0+$", ""):gsub("%.$", "")))
        end
        field:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        field:SetScript("OnEnterPressed", field.ClearFocus)
        field:SetScript("OnEscapePressed", function(self)
            reset()
            self:ClearFocus()
        end)
        field:SetScript("OnTabPressed", function()
            local step = IsShiftKeyDown() and -1 or 1
            local index = i
            repeat
                index = (index - 1 + step) % #fields + 1
            until fields[index]:IsShown() or index == i
            fields[index]:SetFocus()
        end)
        field:SetScript("OnEditFocusLost", function(self)
            self:HighlightText(0, 0)
            local text = self:GetText():gsub(",", "."):match("^%s*(.-)%s*$")
            local value = text == "" and 0 or (text:match("^%d*%.?%d*$") and tonumber(text))
            if not value or text:find("%.%d%d%d%d%d%d%d") then
                UIErrorsFrame:AddMessage("Enter a non-negative weight with up to six decimal places.", RED_FONT_COLOR:GetRGB())
            elseif value ~= (self.weights[key] or 0) then
                self.weights[key] = value
                ns.Changed()
            end
            reset()
        end)
        field:SetScript("OnHide", field.ClearFocus)
        function field:Refresh(stats, visible)
            -- Finish editing the previous weights before binding a different spec.
            self:ClearFocus()
            self.weights = stats.weights
            reset()
            self:SetShown(visible and (not stat.tertiary or stats.useTertiary == true))
        end
    end
    return fields
end

local function buildPriorities(controls, layout)
    local mode = dropdown(180, -2, 166, controls)
    local menus, fields = {}, buildWeightFields(controls)
    local pawnTitle = label("Pawn Scale", 12, 39, "GameFontHighlight", controls)
    local pawnMenu = dropdown(105, 32, 334, controls)
    pawnMenu:SetDefaultText("Choose a Pawn scale")
    local tier = checkbox("Prioritise Tier Bonuses", 366, 0, function(checked)
        ns.StatSettings().tierIgnoresPriority = checked
    end, controls)
    tooltip(tier,
        "Allow upgrades toward your current season's 2-piece or 4-piece bonus even if their secondary stats don't match your priorities.")
    local breakdown = checkbox("Show Stat Weight Breakdown", 8, 0, function(checked)
        ns.StatSettings().breakdown = checked
    end, controls)
    tooltip(breakdown, "Show stat gains, losses and score contributions in upgrade tooltips or chat.")
    local transfer = CreateFrame("Button", nil, controls, "UIPanelButtonTemplate")
    transfer:SetSize(160, 24)
    transfer:SetScript("OnClick", function() ns.OpenWeightTransfer(panel) end)
    transfer:SetText("Import / Export")
    local hint = label("", 12, 0, "GameFontHighlightSmall", controls)
    hint:SetWidth(width - 24)
    hint:SetJustifyH("LEFT")

    local enabled, tertiary
    local function refresh()
        local specID = ns.GetActiveSpec()
        local stats = ns.StatSettings(specID)
        local active = specID > 0 and stats.usePriority == true
        enabled:SetEnabled(specID > 0)
        enabled:SetChecked(active)
        controls:SetShown(active)
        if not active then
            layout()
            return
        end
        local pawn = stats.statMode == "pawn"
        local weighted = stats.statMode == "weighted" or pawn
        mode:GenerateMenu()
        tier:SetShown(not weighted)
        tier:SetChecked(stats.tierIgnoresPriority)
        pawnTitle:SetShown(pawn)
        pawnMenu:SetShown(pawn)
        if pawn then
            pawnMenu:SetEnabled(ns.PawnReady() or false)
            pawnMenu:GenerateMenu()
        end
        tertiary:SetShown(weighted)
        tertiary:SetChecked(stats.useTertiary == true)
        for _, menu in ipairs(menus) do
            menu:SetShown(not weighted)
            if not weighted then menu:GenerateMenu() end
        end
        for _, field in ipairs(fields) do field:Refresh(stats, weighted and not pawn) end
        breakdown:SetShown(weighted)
        breakdown:SetChecked(stats.breakdown == true)
        transfer:SetShown(weighted and not pawn)
        hint:SetShown(weighted)
        if weighted then
            local toolbar = pawn and 64 or (stats.useTertiary and 154 or 124)
            breakdown:SetPoint("TOPLEFT", 8, -toolbar)
            transfer:SetPoint("TOPLEFT", 300, -toolbar)
            hint:SetPoint("TOPLEFT", 12, -toolbar - 32)
            if pawn then
                local _, problem, title = ns.PawnWeights(stats, select(2, ns.GetActiveSpec()))
                if problem then
                    hint:SetText(problem .. "\nComparing by item level until a usable scale is selected.")
                else
                    hint:SetText("Pawn scale   " .. title .. "\nAutomatic follows Pawn when exactly one scale is visible.")
                end
            else
                hint:SetText("Each stat adds its value times its weight to the score. Primary Stat follows your spec.\n"
                    .. "Use decimals such as 0.75. Zero ignores a stat. If both scores are zero, item level decides.")
            end
            controls:SetHeight(toolbar + 40 + math.max(30, hint:GetHeight()))
        else
            controls:SetHeight(60)
        end
        layout()
    end

    enabled = sectionToggle("Use Stat Priority", priorityTop, function(checked)
        ns.StatSettings().usePriority = checked
        refresh()
    end)
    tooltip(enabled, "When off, gear is compared by item level. In Simple mode, choose two stats to activate the filter. "
        .. "Gear with secondary stats must have your first choice. If it has more than one, it also needs your second "
        .. "or optional third choice. Your second choice wins ties.")
    tertiary = checkbox("Tertiary Stats", 366, 0, function(checked)
        ns.StatSettings().useTertiary = checked
        refresh()
    end, controls)
    tooltip(tertiary, "Include Speed, Leech, Avoidance and Indestructible in your weights.")
    mode:SetupMenu(function(_, root)
        local stats = ns.StatSettings()
        local function selected(key) return stats.statMode == key end
        local function choose(key)
            if stats ~= ns.StatSettings() or not controls:IsShown() then return end
            stats.statMode = key
            ns.Changed()
            refresh()
        end
        root:CreateRadio("Simple", selected, choose, "simple")
        root:CreateRadio("Stat Weighting", selected, choose, "weighted")
        if ns.PawnReady() or selected("pawn") then root:CreateRadio("Pawn", selected, choose, "pawn") end
    end)
    pawnMenu:SetupMenu(function(_, root)
        local stats = ns.StatSettings()
        if stats.statMode ~= "pawn" then return end
        local function selected(name) return stats.pawnScale == name end
        local function choose(name)
            if stats ~= ns.StatSettings() or stats.statMode ~= "pawn" or not controls:IsShown() then return end
            stats.pawnScale = name
            ns.Changed()
            refresh()
        end
        root:CreateRadio("Automatic", function() return selected(nil) end, function() choose(nil) end)
        local scales = ns.PawnScales() or {}
        if #scales > 12 and root.SetScrollMode then root:SetScrollMode(300) end
        for _, scale in ipairs(scales) do
            root:CreateRadio(ns.PawnScaleLabel(scale, scales), selected, choose, scale.Name)
        end
    end)
    for index, title in ipairs({ "First", "Second", "Third" }) do
        local menu = dropdown(60 + (index - 1) * 202, 32, 146, controls)
        local caption = menu:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        caption:SetPoint("RIGHT", menu, "LEFT", -6, 0)
        caption:SetText(title)
        menus[index] = menu
        menu:SetDefaultText("Choose a stat")
        menu:SetupMenu(function(_, root)
            local specID = ns.GetActiveSpec()
            local priority = ns.StatSettings(specID).priority
            local function selected(key)
                return priority[index] == key
            end
            local function choose(key)
                if specID ~= ns.GetActiveSpec() or not controls:IsShown() then return end
                -- Swap priorities when possible. Only the third allows None.
                for i = 1, 3 do
                    if priority[i] == key then
                        priority[i] = priority[index] ~= "none" and priority[index] or nil
                    end
                end
                priority[index] = key
                ns.Changed()
                refresh()
            end
            for _, choice in ipairs(ns.secondaries) do
                root:CreateRadio(choice[2], selected, choose, choice[1])
            end
            if index == 3 then root:CreateRadio("None", selected, choose, "none") end
        end)
    end
    return refresh
end

local function buildPanel()
    local scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -28, 0)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    local canvas = CreateFrame("Frame", nil, scroll)
    canvas:SetWidth(width)
    scroll:SetScrollChild(canvas)

    local title = label("Mythic Gear Checker", 12, 10, "GameFontNormalLarge", canvas)
    local author = canvas:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    author:SetPoint("LEFT", title, "RIGHT", 8, -1)
    author:SetText("by Karvel")
    local version = C_AddOns and C_AddOns.GetAddOnMetadata(addonName, "Version")
    if not version or version == "" or version:sub(1, 1) == "@" then version = "1.1.0" end
    local versionText = canvas:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    versionText:SetPoint("LEFT", author, "RIGHT", 5, 0)
    versionText:SetText("· v" .. version)
    local minimap = checkbox("Show Minimap Button", 0, 6, function(checked)
        ns.GetProfile().showMinimap = checked
        ns.UpdateMinimap()
    end, canvas)
    minimap:ClearAllPoints()
    minimap:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", -14 - minimap.Text:GetStringWidth(), -6)

    label("Show upgrades in", 12, 46, "GameFontHighlight", canvas)
    local mode = dropdown(139, 39, 136, canvas)
    local skin = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
    skin:SetPoint("LEFT", mode, "RIGHT", 10, 0)
    skin:SetSize(80, 24)
    skin:SetText("Skin")
    skin:SetScript("OnClick", ns.OpenSkinPicker)

    -- Both alert modes use the same best-upgrade checkbox.
    local headerHeight, optionsHeight = 76, 64
    local options = CreateFrame("Frame", nil, canvas)
    options:SetPoint("TOPLEFT", 0, -headerHeight)
    options:SetSize(width, optionsHeight)
    local optionsTitle = heading("Pop-up Options", 0, options)
    local onlyBest = checkbox("Show Best Upgrades Only", 8, 25, function(checked)
        ns.GetProfile().onlyBest = checked
    end, options, GameFontNormalSmall)
    tooltip(onlyBest,
        "Show the best compatible upgrades. A better bank item can hide a bag upgrade. Additional checks stay visible.")
    local showIgnore = checkbox("Show Ignore Button", 216, 25, function(checked)
        ns.GetProfile().showIgnoreButton = checked
    end, options, GameFontNormalSmall)
    local showSettings = checkbox("Show Settings Button", 424, 25, function(checked)
        ns.GetProfile().showSettingsButton = checked
    end, options, GameFontNormalSmall)
    tooltip(showSettings, "Add a cog beside the close button on gear alerts. Click it to open these settings.")
    local simplify = checkbox("Compact Chat Messages", 216, 25, function(checked)
        ns.GetProfile().simplifyOutputs = checked
    end, options, GameFontNormalSmall)
    local function showOptions(value)
        local chat = value == "chat"
        optionsTitle:SetText(chat and "Chat Options" or "Pop-up Options")
        skin:SetShown(not chat)
        showIgnore:SetShown(not chat)
        showSettings:SetShown(not chat)
        simplify:SetShown(chat)
    end
    mode:SetupMenu(function(_, root)
        local function selected(value)
            return ns.GetProfile().mode == value
        end
        local function choose(value)
            ns.GetProfile().mode = value
            showOptions(value)
            ns.Changed()
        end
        root:CreateRadio("Pop-up", selected, choose, "popup")
        root:CreateRadio("Chat", selected, choose, "chat")
    end)

    content = CreateFrame("Frame", nil, canvas)
    content:SetPoint("TOPLEFT", 0, -headerHeight - optionsHeight)
    content:SetWidth(width)
    local statControls = CreateFrame("Frame", nil, content)
    statControls:SetPoint("TOPLEFT", 0, -priorityTop + 6)
    statControls:SetSize(width, 56)
    local lower = CreateFrame("Frame", nil, content)
    lower:SetWidth(width)
    local slotGrid = CreateFrame("Frame", nil, lower)
    slotGrid:SetPoint("TOPLEFT", 0, -slotsTop - 21)
    slotGrid:SetSize(width, slotHeight)
    local itemList = CreateFrame("Frame", nil, lower)
    itemList:SetWidth(width)
    local function layout()
        local weaponsTop = priorityTop + (statControls:IsShown() and statControls:GetHeight() + 4 or 32)
        lower:SetPoint("TOPLEFT", 0, -weaponsTop)
        local showSlots = ns.GetProfile().ignoreSpecificSlots
        slotGrid:SetShown(showSlots)
        local itemsTop = slotsTop + 30 + (showSlots and slotHeight or 0)
        itemList:SetPoint("TOPLEFT", 0, -itemsTop)
        lower:SetHeight(itemsTop + itemList:GetHeight())
        content:SetHeight(weaponsTop + lower:GetHeight())
        canvas:SetHeight(headerHeight + optionsHeight + content:GetHeight())
    end

    heading("Checks", 0)
    label("Check for PvE upgrades in:", 12, checksTop)
    local activityTop = checksTop + 19
    local activityColumns = {124, 228, 378, 494}
    for row, name in ipairs({"Dungeons", "Raids", "Misc PvE", "Other"}) do
        label(name, 12, activityTop + (row - 1) * 24 + 6, "GameFontHighlight")
    end
    local environments = grid(ns.environments, "environments", activityTop, content, activityColumns)
    local triggers = grid({
        { "loot", "New Loot", "Check purchases, rewards and drops for upgrades. Alerts wait until combat ends." },
        { "level", "Level Up" }, { "spec", "Spec Change" }, { "ready", "Ready Check" },
    }, "triggers", activityTop + 3 * 24, content, activityColumns)

    label("Additional Checks", 12, additionalTop)
    local checks = grid({
        { "enchants", "Missing Enchants" }, { "gems", "Missing Gems" },
        { "sockets", "Missing Sockets" }, { "tier", "Catalyst Conversions" },
    }, "checks", additionalTop + 19)
    tooltip(checks.gems, "Find empty sockets on equipped gear, including rings and necklaces.")
    tooltip(checks.sockets, "Check Season 2 PvE helms, bracers and belts that can have a socket added with a Miasmic Jewelbinder.")
    tooltip(checks.tier,
        "Flag equipped Epic items you can convert to Season 2 tier when you have a Catalyst charge or crystallized token and fewer than four pieces equipped.")

    label("Upgrade Options", 12, upgradesTop)
    local preserve = checkbox("Preserve 2-set/4-set", 8, upgradesTop + 19, function(checked)
        ns.GetProfile().preserveTier = checked
    end, content, GameFontNormalSmall)
    tooltip(preserve,
        "Only suggest replacing a required tier piece if another slot can keep the bonus and both swaps together are an upgrade.")
    local function comparisonOption(key, text, x, y, hint, parent)
        checks[key] = checkbox(text, x, y, function(checked)
            ns.GetProfile().checks[key] = checked
        end, parent, parent and GameFontNormal or GameFontNormalSmall)
        tooltip(checks[key], hint)
    end
    comparisonOption("trinketSpec", "Filter Trinkets by Spec", 216, upgradesTop + 19,
        "Use the active spec's loot tags. For untagged trinkets, skip incompatible fixed primary stats. Turn off to consider cross-role choices.")
    comparisonOption("effects", "Proc Warnings", 424, upgradesTop + 19,
        "Flag proc, on-use and equip effects on recommended and equipped gear. These effects are excluded from the comparison.")

    local specTitle = heading("Specialization Settings", specTop)
    local refreshPriorities = buildPriorities(statControls, layout)
    local refreshWeapons = buildWeaponControls(lower)
    heading("Ignored Gear", gearTop, lower)
    local ignoreSlots = sectionToggle("Ignore Specific Slots", slotsTop, function(checked)
        ns.GetProfile().ignoreSpecificSlots = checked
        layout()
    end, lower)
    tooltip(ignoreSlots,
        "Skip the selected slots during gear checks. Turn this off to check all slots and keep your selections.")
    comparisonOption("ignoreLevelling", "Ignore Levelling Gear", 320, slotsTop - 6,
        "Only check enchants, gems, sockets and Catalyst conversions on gear that requires max level. You will still see gear upgrades while levelling.", lower)
    local slots = grid(ns.slots, "ignoredSlots", 0, slotGrid)
    local refreshItems = buildItemControls(itemList, layout)

    function panel:OnRefresh()
        local profile = ns.GetProfile()
        local spec = C_SpecializationInfo.GetSpecialization()
        local name = spec and spec > 0 and select(2, C_SpecializationInfo.GetSpecializationInfo(spec))
        specTitle:SetText(name and (name .. " Settings") or "Specialization Settings")
        ignoreSlots:SetChecked(profile.ignoreSpecificSlots)
        minimap:SetChecked(profile.showMinimap == true)
        showIgnore:SetChecked(profile.showIgnoreButton == true)
        showSettings:SetChecked(profile.showSettingsButton == true)
        simplify:SetChecked(profile.simplifyOutputs == true)
        onlyBest:SetChecked(profile.onlyBest)
        preserve:SetChecked(profile.preserveTier)
        for key, box in pairs(triggers) do box:SetChecked(profile.triggers[key]) end
        showOptions(profile.mode)
        mode:GenerateMenu()
        for key, box in pairs(environments) do
            box:SetChecked(profile.environments[key] ~= false)
        end
        for key, box in pairs(checks) do
            box:SetChecked(profile.checks[key] == true)
        end
        for slot, box in pairs(slots) do
            box:SetChecked(profile.ignoredSlots[slot])
        end
        refreshPriorities()
        refreshWeapons()
        refreshItems()
    end
end

function ns.RefreshSettings()
    if panel:IsShown() and panel.OnRefresh then panel:OnRefresh() end
end

panel:SetScript("OnShow", function(self)
    if not self.OnRefresh then
        buildPanel()
    end
    self:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    self:OnRefresh()
end)
panel:SetScript("OnEvent", function(self)
    self:OnRefresh()
end)
panel:SetScript("OnHide", function(self)
    self:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED")
end)

local category = Settings.RegisterCanvasLayoutCategory(panel, "Mythic Gear Checker")
Settings.RegisterAddOnCategory(category)

function ns.OpenSettings()
    return Settings.OpenToCategory(category:GetID())
end

SLASH_MYTHICGEARCHECKER1 = "/mgc"
SlashCmdList.MYTHICGEARCHECKER = function(message)
    local command = (message or ""):lower():match("^%s*(%S*)%s*$")
    if command == "" or command == "check" then return ns.Check("manual") end
    if command == "options" then return ns.OpenSettings() end
    if command == "skin" then return ns.OpenSkinPicker() end
    print("Use /mgc to check gear, /mgc options for settings or /mgc skin to choose a skin.")
end
