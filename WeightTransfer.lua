local _, ns = ...

local function formatWeight(value)
    return (string.format("%.6f", value):gsub("0+$", ""):gsub("%.$", ""))
end

local function exportWeights(profile)
    local parts = { "tertiary=" .. (profile.useTertiary and "1" or "0") }
    for _, stat in ipairs(ns.stats) do
        local key = stat[1]
        parts[#parts + 1] = key .. "=" .. formatWeight(profile.weights[key] or 0)
    end
    return "MGC1:" .. table.concat(parts, ",")
end

local aliases = {
    int = "primary", intellect = "primary", str = "primary", strength = "primary",
    agi = "primary", agility = "primary", sta = "stamina", vers = "versatility",
    critrating = "crit", criticalstrikerating = "crit", hasterating = "haste", masteryrating = "mastery",
    versatilityrating = "versatility", wdps = "dps", speedrating = "speed", movementspeed = "speed",
    leechrating = "leech", avoidancerating = "avoidance",
}
local stats = {}
for _, stat in ipairs(ns.stats) do
    stats[stat[1]] = stat
    aliases[stat[2]:lower():gsub(" ", "")] = stat[1]
end

-- Never apply a partial export. External lists can omit stats, which then
-- have zero weight. The native format also preserves disabled tertiary values.
local function parseWeights(text)
    if #text > 2048 then return nil, "Paste just one set of weights (up to 2048 characters)." end
    text = text:lower():match("^%s*(.-)%s*$")
    local native = text:match("^mgc1:%s*(.*)$")
    local pawn = text:match('^%(%s*pawn:%s*v1:%s*"[^"]*"%s*:%s*(.-)%s*%)$')
    if text:sub(1, 1) == "(" and not pawn then return nil, "Paste a complete Pawn v1 string." end
    text = native or pawn or text:gsub("^scale%s+factors%s*:%s*", "")
    local weights, seen, tertiary = {}, {}, false
    local pos = 1
    while pos <= #text do
        local _, last, name, raw = text:find("^([%a_ ]-)%s*[:=]%s*([^,;%s]+)", pos)
        if not name or name == "" then return nil, "Use stat=value pairs, for example Haste=0.75." end
        name = name:gsub("[ _]", "")
        if pawn and name == "speed" then
            return nil, "Pawn Speed means weapon speed. Use MovementSpeed for movement speed."
        end
        local key = aliases[name] or name
        if seen[key] then return nil, "Duplicate field for " .. (stats[key] and stats[key][2] or key) .. "." end
        seen[key] = true
        if native and key == "tertiary" then
            if raw ~= "1" and raw ~= "0" then return nil, "Use tertiary=1 or tertiary=0." end
            tertiary = raw == "1"
        elseif pawn and (name == "class" or name == "spec") then
            -- Pawn's scale metadata is descriptive. It never selects the destination profile.
            if not raw:match("^[%w_]+$") then return nil, "Invalid Pawn class or specialization." end
            -- Multi-word labels such as Death Knight end at the next comma.
            local _, comma = text:find("^ +[%a ]+,", last + 1)
            if comma then last = comma - 1 end
        else
            local stat = stats[key]
            if not stat or (native and name ~= key) then
                return nil, "Unknown stat '" .. name:sub(1, 30) .. "'. Remove it before importing."
            end
            -- SimulationCraft text reports can append the sampling error in parentheses.
            if not native and not pawn then raw = raw:gsub("%(%d+%.?%d*%)$", "") end
            local value = raw:match("^%d*%.?%d*$") and tonumber(raw)
            if not value or value >= 1e10 or raw:find("%.%d%d%d%d%d%d%d") or #formatWeight(value) > 10 then
                return nil, stat[2] .. " needs a non-negative weight with up to 6 decimals and 10 characters."
            end
            weights[key] = value
            if not native and stat.tertiary and value > 0 then tertiary = true end
        end
        if last == #text then break end
        local separator = text:match("^%s*[,;]%s*", last + 1) or text:match("^%s+", last + 1)
        if not separator or last + #separator == #text then return nil, "Incomplete list of weights." end
        pos = last + #separator + 1
    end
    if native then
        if not seen.tertiary then return nil, "Incomplete MGC export. Copy the entire string." end
        for _, stat in ipairs(ns.stats) do
            if not seen[stat[1]] then return nil, "Incomplete MGC export. Missing " .. stat[2] .. "." end
        end
    end
    if not next(weights) then return nil, "Paste at least one stat weight." end
    return weights, tertiary
end

local dialog
local function buildDialog(parent)
    local frame = CreateFrame("Frame", nil, parent or SettingsPanel, "BasicFrameTemplateWithInset")
    frame:Hide()
    frame:SetSize(530, 295)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:EnableMouse(true)
    frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
    local function label(top)
        local line = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        line:SetPoint("TOPLEFT", 20, -top)
        line:SetWidth(490)
        line:SetJustifyH("LEFT")
        return line
    end
    local help = label(40)
    help:SetText("Press Ctrl+C to copy. Paste MGC, Pawn or plain weights with Ctrl+V.\n"
        .. "For example, Agi=1 Crit=0.8 Haste=0.75")
    local status = label(218)
    local scroll = CreateFrame("ScrollFrame", nil, frame, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, -82)
    scroll:SetSize(466, 122)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    local background = scroll:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.55)
    local input = CreateFrame("EditBox", nil, scroll)
    input:SetSize(466, 122)
    input:SetTextInsets(6, 6, 6, 6)
    input:SetMultiLine(true)
    input:SetFontObject(ChatFontNormal)
    input:SetAutoFocus(false)
    input:SetMaxLetters(2049) -- reserve a character to detect a truncated paste
    scroll:SetScrollChild(input)
    scroll:SetScript("OnMouseDown", function() input:SetFocus() end)
    input:SetScript("OnEscapePressed", function() frame:Hide() end)
    input:SetScript("OnCursorChanged", function(_, _, y, _, height)
        local top = scroll:GetVerticalScroll()
        if -y < top then scroll:SetVerticalScroll(-y)
        elseif -y + height > top + scroll:GetHeight() then
            scroll:SetVerticalScroll(-y + height - scroll:GetHeight())
        end
    end)
    local function showHint()
        status:SetText("Import replaces this profile's weights. Omitted weights become zero.")
    end
    input:SetScript("OnTextChanged", showHint)
    local function button(text, offset, click)
        local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        b:SetSize(106, 24)
        b:SetPoint("BOTTOM", offset, 14)
        b:SetText(text)
        b:SetScript("OnClick", click)
    end
    function frame:Export()
        if self.profile ~= ns.GetProfile() then return self:Hide() end
        input:SetFocus() -- commit any pending edit in the settings panel first
        input:SetText(exportWeights(self.profile))
        input:SetCursorPosition(0)
        input:HighlightText()
        showHint()
    end
    button("Export", -112, function() frame:Export() end)
    button("Import", 0, function()
        local profile = ns.GetProfile()
        if frame.profile ~= profile then return frame:Hide() end
        local weights, tertiary = parseWeights(input:GetText())
        if not weights then
            status:SetText(RED_FONT_COLOR:WrapTextInColorCode(tertiary))
            return
        end
        profile.weights, profile.useTertiary = weights, tertiary
        frame:Hide()
        ns.Changed()
        ns.RefreshSettings()
    end)
    button("Cancel", 112, function() frame:Hide() end)
    frame:SetScript("OnEvent", function(self) self:Hide() end)
    frame:SetScript("OnHide", function(self)
        self:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED")
        self.profile = nil
        input:ClearFocus()
        if self:IsShown() then self:Hide() end -- keep closed when Settings is shown again
    end)
    return frame
end

function ns.OpenWeightTransfer(parent)
    if not dialog then dialog = buildDialog(parent) end
    dialog.profile = ns.GetProfile()
    dialog.TitleText:SetText("Stat weights for " .. (ns.GetDB().perSpec and "this specialization" or "all specializations"))
    dialog:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    dialog:Show()
    dialog:Raise()
    dialog:Export()
end
