local _, ns = ...

local panel = CreateFrame("Frame")
panel:Hide()
local content, ignoredSection

local function label(text, x, y, font, parent)
    local line = (parent or content):CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetText(text)
    return line
end

local function checkbox(text, x, y, callback, parent)
    local box = CreateFrame("CheckButton", nil, parent or content, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    box:SetPoint("TOPLEFT", x, -y)
    box.Text:SetText(text)
    box:SetHitRectInsets(0, -box.Text:GetStringWidth(), 0, 0)
    box:SetScript("OnClick", function(self)
        callback(self:GetChecked())
        ns.Changed()
    end)
    return box
end

local function grid(options, field, y, columns, spacing)
    local boxes = {}
    for i, option in ipairs(options) do
        local key, text = option[1], option[2]
        local x = 8 + ((i - 1) % columns) * spacing
        local top = y + math.floor((i - 1) / columns) * 24
        boxes[key] = checkbox(text, x, top, function(enabled)
            ns.GetProfile()[field][key] = enabled
        end)
    end
    return boxes
end

local function dropdown(x, y, width)
    local menu = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate")
    menu:SetPoint("TOPLEFT", x, -y)
    menu:SetWidth(width)
    return menu
end

function ns.IgnoreItem(id)
    ns.GetProfile().ignoredItems[id] = true
    if panel:IsShown() then panel:RefreshIgnoredItems() end
end

local function createIgnoredRow(index)
    local row = CreateFrame("Frame", nil, ignoredSection)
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
    remove:SetText("Stop ignoring")
    remove:SetScript("OnClick", function()
        ns.GetProfile().ignoredItems[row.itemID] = nil
        ns.Changed()
        panel:RefreshIgnoredItems()
    end)
    return row
end

local function buildItemControls()
    ignoredSection = CreateFrame("Frame", nil, content)
    ignoredSection:SetWidth(620)
    label("Ignored items", 12, 0, nil, ignoredSection)
    local showIgnore = checkbox("Enable ignore button", 126, -6, function(checked)
        ns.GetProfile().showIgnoreButton = checked
    end, ignoredSection)
    label("Enter an item ID or focus the field and Shift-click an item. All copies share the same ID.",
        12, 20, "GameFontHighlight", ignoredSection)

    local input = CreateFrame("EditBox", nil, ignoredSection, "InputBoxTemplate")
    input:SetAutoFocus(false)
    input:SetPoint("TOPLEFT", 18, -42)
    input:SetSize(230, 24)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
        if input:HasFocus() and not issecretvalue(link) and type(link) == "string" and link:find("item:", 1, true) then
            input:SetText(link)
        end
    end)

    local add = CreateFrame("Button", nil, ignoredSection, "UIPanelButtonTemplate")
    add:SetPoint("LEFT", input, "RIGHT", 10, 0)
    add:SetSize(100, 24)
    add:SetText("Ignore")
    local status = label("", 370, 48, "GameFontHighlight", ignoredSection)
    local empty = label("No ignored items.", 12, 80, "GameFontDisable", ignoredSection)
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
            local row = rows[i] or createIgnoredRow(i)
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
        ignoredSection:SetHeight(84 + math.max(1, #ids) * 34)
        content:SetHeight(self.ignoredTop + ignoredSection:GetHeight())
    end

    local function refresh()
        input:SetText("")
        input:ClearFocus()
        showIgnore:SetChecked(ns.GetProfile().showIgnoreButton == true)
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

local checksTop = 251
local trinketsTop = checksTop + 76
local slotsTop = trinketsTop + 52
local weaponsTop = slotsTop + 28 + math.ceil(#ns.slots / 4) * 24
local priorityTop = weaponsTop + 108

local function buildWeaponControls()
    local heading = label("Weapon types", 12, weaponsTop)
    local hint = label("", 12, weaponsTop + 81, "GameFontHighlightSmall")
    local function toggle(title, key, x)
        return checkbox(title, x, weaponsTop + 19, function(checked)
            local specID = ns.GetActiveSpec()
            if specID == 0 then return end
            ns.WeaponSettings(specID)[key] = checked
            panel:OnRefresh()
        end)
    end
    local automatic = toggle("Use spec defaults", "auto", 8)
    local manual = toggle("Manual filter", "manual", 316)
    label("Main hand", 12, weaponsTop + 54, "GameFontHighlight")
    label("Off hand", 320, weaponsTop + 54, "GameFontHighlight")

    local function fallback(specID, slot)
        local group = ns.WeaponGroup(specID, slot)
        if not group or not ns.WeaponSettings(specID).auto then return "Any eligible type" end
        if #group.choices == 0 then return "Two-handed" end
        return "Auto (" .. group.title .. ")"
    end

    local function handMenu(slot, x)
        local menu = dropdown(x, weaponsTop + 47, 208)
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
    return function(name)
        local specID = ns.GetActiveSpec()
        local supported = ns.WeaponGroup(specID, 16) ~= nil
        local settings = supported and ns.WeaponSettings(specID)
        heading:SetText(name and ("Weapon types for " .. name) or "Weapon types")
        automatic:SetEnabled(supported)
        manual:SetEnabled(supported)
        automatic:SetChecked(supported and settings.auto)
        manual:SetChecked(supported and settings.manual)
        refreshMain(specID, supported and settings.manual)
        refreshOff(specID, supported and settings.manual)
        if not supported then
            hint:SetText("Choose a specialization to set weapon filters.")
        elseif settings.manual and settings.auto then
            hint:SetText("Manual choices replace the spec default for that hand. Clear them to restore the default.")
        elseif settings.manual then
            hint:SetText("Choose one or more types per hand. Leave a hand empty to allow any eligible type.")
        elseif settings.auto then
            hint:SetText("Using your spec's weapon types. Enable Manual filter to change either hand.")
        else
            hint:SetText("All weapons eligible for your character and specialization are considered.")
        end
    end
end

local function buildWeightFields()
    local fields = {}
    for i, stat in ipairs(ns.stats) do
        local key = stat[1]
        local field = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
        fields[i] = field
        field:SetSize(86, 24)
        field:SetPoint("TOPLEFT", 121 + ((i - 1) % 3) * 212, -priorityTop - 30 - math.floor((i - 1) / 3) * 30)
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
        function field:Refresh(profile, visible)
            -- Finish editing the previous profile before binding a different spec.
            self:ClearFocus()
            self.weights = profile.weights
            reset()
            self:SetEnabled(profile.usePriority)
            self:SetShown(visible and (not stat.tertiary or profile.useTertiary == true))
        end
    end
    return fields
end

local function buildPriorities()
    label("Stat Priority", 12, priorityTop)
    local mode = dropdown(298, priorityTop - 7, 176)
    local menus, fields = {}, buildWeightFields()
    local pawnTitle = label("Pawn scale", 12, priorityTop + 36, "GameFontHighlight")
    local pawnMenu = dropdown(105, priorityTop + 29, 334)
    pawnMenu:SetDefaultText("Choose a Pawn scale")
    local tertiary
    local breakdown = checkbox("Show stat weight breakdown", 8, priorityTop + 120, function(checked)
        ns.GetProfile().breakdown = checked
    end)
    breakdown:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Stat weight breakdown")
        GameTooltip_AddNormalLine(GameTooltip, "Show stat gains, losses and score contributions in upgrade tooltips or chat.")
        GameTooltip:Show()
    end)
    breakdown:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local transfer = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    transfer:SetSize(160, 24)
    transfer:SetScript("OnClick", function() ns.OpenWeightTransfer(panel) end)
    transfer:SetText("Import / Export")
    local hint = label("", 12, priorityTop + 67, "GameFontHighlight")
    hint:SetJustifyH("LEFT")
    local function refresh()
        local profile = ns.GetProfile()
        local pawn = profile.statMode == "pawn"
        local weighted = profile.statMode == "weighted" or pawn
        mode:GenerateMenu()
        pawnTitle:SetShown(pawn)
        pawnMenu:SetShown(pawn)
        if pawn then
            pawnMenu:SetEnabled(profile.usePriority and ns.PawnReady() or false)
            pawnMenu:GenerateMenu()
        end
        tertiary:SetShown(weighted)
        tertiary:SetEnabled(profile.usePriority)
        tertiary:SetChecked(profile.useTertiary == true)
        for _, menu in ipairs(menus) do
            menu:SetShown(not weighted)
            menu:SetEnabled(profile.usePriority)
            menu:GenerateMenu()
        end
        for _, field in ipairs(fields) do field:Refresh(profile, weighted and not pawn) end
        local priority = profile.priority
        local toolbar = priorityTop + (pawn and 62 or (profile.useTertiary and 154 or 124))
        breakdown:SetPoint("TOPLEFT", 8, -toolbar)
        breakdown:SetShown(weighted)
        breakdown:SetEnabled(profile.usePriority)
        breakdown:SetChecked(profile.breakdown == true)
        transfer:SetPoint("TOPLEFT", 300, -toolbar)
        transfer:SetShown(weighted and not pawn)
        local hintTop = weighted and (toolbar + 32) or (priorityTop + 67)
        hint:SetPoint("TOPLEFT", 12, -hintTop)
        if not profile.usePriority then
            hint:SetText("Stat priority is off. Eligible gear is compared by item level only.")
        elseif pawn then
            local _, problem, title = ns.PawnWeights(profile, select(2, ns.GetActiveSpec()))
            if problem then
                hint:SetText(problem .. "\nComparing by item level until a usable scale is selected.")
            else
                hint:SetText("Pawn scale   " .. title .. "\n"
                    .. "Automatic follows Pawn when exactly one scale is visible.")
            end
        elseif weighted then
            hint:SetText("Each stat adds its value times its weight to the score. Primary Stat follows your spec.\n"
                .. "Use decimals such as 0.75. Zero ignores a stat. If both scores are zero, item level decides.")
        elseif not (priority[1] and priority[2] and priority[3]) then
            hint:SetText(NORMAL_FONT_COLOR:WrapTextInColorCode(
                "Choose all three priorities to activate the filter. Third can be None."))
        else
            hint:SetText("Gear with secondary stats needs your first pick. With two or more, it also needs your\n"
                .. "second or third pick. Second wins ties. Gear without secondary stats passes this filter.")
        end
        panel.ignoredTop = hintTop + 46
        ignoredSection:SetPoint("TOPLEFT", 0, -panel.ignoredTop)
        content:SetHeight(panel.ignoredTop + ignoredSection:GetHeight())
    end
    local enabled = checkbox("Use stat priority", 132, priorityTop - 6, function(checked)
        ns.GetProfile().usePriority = checked
        refresh()
    end)
    tertiary = checkbox("Tertiary stats", 484, priorityTop - 6, function(checked)
        ns.GetProfile().useTertiary = checked
        refresh()
    end)
    mode:SetupMenu(function(_, root)
        local function selected(key) return ns.GetProfile().statMode == key end
        local function choose(key)
            ns.GetProfile().statMode = key
            ns.Changed()
            refresh()
        end
        root:CreateRadio("Simple", selected, choose, "simple")
        root:CreateRadio("Stat Weighting", selected, choose, "weighted")
        if ns.PawnReady() or selected("pawn") then root:CreateRadio("Pawn", selected, choose, "pawn") end
    end)
    pawnMenu:SetupMenu(function(_, root)
        local profile = ns.GetProfile()
        if profile.statMode ~= "pawn" then return end
        local function selected(name) return profile.pawnScale == name end
        local function choose(name)
            if profile ~= ns.GetProfile() or profile.statMode ~= "pawn" then return end
            profile.pawnScale = name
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
        local menu = dropdown(62 + (index - 1) * 212, priorityTop + 30, 146)
        local caption = menu:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        caption:SetPoint("RIGHT", menu, "LEFT", -6, 0)
        caption:SetText(title)
        menus[index] = menu
        menu:SetDefaultText("Choose a stat")
        menu:SetupMenu(function(_, root)
            local priority = ns.GetProfile().priority
            local function selected(key)
                return priority[index] == key
            end
            local function choose(key)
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
    return function()
        enabled:SetChecked(ns.GetProfile().usePriority)
        refresh()
    end
end

local function buildPanel()
    local scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -28, 0)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(620, 610)
    scroll:SetScrollChild(content)

    label("Mythic Gear Checker", 12, 10, "GameFontNormalLarge")
    local minimap = checkbox("Minimap button", 220, 6, function(checked)
        ns.GetProfile().showMinimap = checked
        ns.UpdateMinimap()
    end)
    local skin = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    skin:SetPoint("TOPLEFT", 372, -6)
    skin:SetSize(110, 24)
    skin:SetText("Skin")
    skin:SetScript("OnClick", ns.OpenSkinPicker)
    label("Show upgrades in", 12, 46, "GameFontHighlight")
    local mode = dropdown(139, 39, 136)
    mode:SetupMenu(function(_, root)
        local function selected(value)
            return ns.GetProfile().mode == value
        end
        local function choose(value)
            ns.GetProfile().mode = value
            ns.Changed()
        end
        root:CreateRadio("Pop-up", selected, choose, "popup")
        root:CreateRadio("Chat", selected, choose, "chat")
    end)
    local active = label("", 322, 46, "GameFontHighlight")
    local separate = checkbox("Per spec", 502, 39, function(checked)
        ns.CloseSkinPicker()
        ns.GetDB().perSpec = checked
        ns.UpdateMinimap()
        panel:OnRefresh()
    end)
    label("Check for upgrades", 12, 75)
    local environments = grid(ns.environments, "environments", 94, 3, 212)
    label("Also check on", 12, 199)
    local triggers = grid({
        { "loot", "New loot" }, { "level", "Level up" }, { "spec", "Spec change" }, { "ready", "Ready check" },
    }, "triggers", 218, 4, 159)
    label("Additional Checks", 12, checksTop)
    local checks = grid({
        { "enchants", "Enchants" }, { "gems", "Gems" }, { "sockets", "Sockets" }, { "tier", "Missing tier" },
    }, "checks", checksTop + 19, 4, 159)
    local function tooltip(box, title, hint)
        box:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(title)
            GameTooltip_AddNormalLine(GameTooltip, hint)
            GameTooltip:Show()
        end)
        box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function comparisonOption(key, text, x, y, hint)
        checks[key] = checkbox(text, x, y, function(checked)
            ns.GetProfile().checks[key] = checked
        end)
        tooltip(checks[key], text, hint)
    end
    tooltip(checks.sockets, "Miasmic Jewelbinder", "Check socketless Season 2 PvE helms, bracers and belts.")
    tooltip(checks.tier, "Missing tier",
        "Flag equipped Epic items you can convert to Season 2 tier if you have a Catalyst charge or crystallized token and fewer than four pieces equipped.")
    local preserve = checkbox("Preserve 2-set/4-set", 8, checksTop + 43, function(checked)
        ns.GetProfile().preserveTier = checked
    end)
    tooltip(preserve, "Protect active tier bonuses",
        "Only suggest replacing a required tier piece if another slot can keep the bonus and both swaps together are an upgrade.")
    comparisonOption("tierCompletion", "Show tier completion", 316, checksTop + 43,
        "At max level, show which Epic items can unlock the next Season 2 bonus, even if their combined score or item level is lower.")

    label("Trinkets", 12, trinketsTop)
    comparisonOption("trinketSpec", "Filter trinkets by spec", 8, trinketsTop + 19,
        "Use the active spec's loot tags. For untagged trinkets, skip incompatible fixed primary stats. Turn off to consider cross-role choices.")
    comparisonOption("effects", "Proc warnings", 316, trinketsTop + 19,
        "Flag proc, on-use and equip effects on recommended and equipped gear. These effects are excluded from the comparison.")

    label("Ignored slots", 12, slotsTop)
    comparisonOption("ignoreLevelling", "Ignore levelling gear", 132, slotsTop - 6,
        "Only check enchants, gems and sockets on gear that requires max level. You will still see gear upgrades while levelling.")
    local slots = grid(ns.slots, "ignoredSlots", slotsTop + 19, 4, 159)
    local refreshWeapons = buildWeaponControls()
    local refreshItems = buildItemControls()
    local refreshPriorities = buildPriorities()

    function panel:OnRefresh()
        local perSpec = ns.GetDB().perSpec
        local profile = ns.GetProfile()
        local spec = C_SpecializationInfo.GetSpecialization()
        local name = spec and spec > 0 and select(2, C_SpecializationInfo.GetSpecializationInfo(spec))
        active:SetText("Editing " .. (perSpec and name or "all specializations"))
        separate:SetChecked(perSpec)
        minimap:SetChecked(profile.showMinimap == true)
        mode:GenerateMenu()
        for key, box in pairs(environments) do
            box:SetChecked(profile.environments[key] ~= false)
        end
        preserve:SetChecked(profile.preserveTier)
        for key, box in pairs(triggers) do
            box:SetChecked(profile.triggers[key])
        end
        for key, box in pairs(checks) do
            box:SetChecked(profile.checks[key] == true)
        end
        for slot, box in pairs(slots) do
            box:SetChecked(profile.ignoredSlots[slot])
        end
        refreshWeapons(name)
        refreshPriorities()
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

SLASH_MYTHICGEARCHECKER1 = "/mgc"
SlashCmdList.MYTHICGEARCHECKER = function(message)
    local command = (message or ""):lower():match("^%s*(%S*)%s*$")
    if command == "" or command == "check" then return ns.Check("manual") end
    if command == "options" then return Settings.OpenToCategory(category:GetID()) end
    if command == "skin" then return ns.OpenSkinPicker() end
    print("Use /mgc to check gear, /mgc options for settings or /mgc skin to choose a skin.")
end
