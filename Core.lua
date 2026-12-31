local addonName, ns = ...

ns.icon = "Interface\\AddOns\\" .. addonName .. "\\Logo.tga"

ns.slots = {
    { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulders" }, { 15, "Back" },
    { 5, "Chest" }, { 9, "Wrists" }, { 10, "Hands" }, { 6, "Waist" },
    { 7, "Legs" }, { 8, "Feet" }, { 11, "Ring 1" }, { 12, "Ring 2" },
    { 13, "Trinket 1" }, { 14, "Trinket 2" }, { 16, "Main Hand" }, { 17, "Off Hand" },
}

function ns.GetDB()
    if not MythicGearCheckerDB then
        MythicGearCheckerDB = { profiles = {}, bank = {} }
    end
    return MythicGearCheckerDB
end

function ns.GetActiveSpec()
    local index = C_SpecializationInfo.GetSpecialization()
    if not index or index <= 0 then return 0 end
    local id, _, _, _, _, primaryStat = C_SpecializationInfo.GetSpecializationInfo(index)
    return id or 0, primaryStat
end

function ns.GetProfile()
    local db = ns.GetDB()
    -- Migrate once, after the active spec is known. Keep all old profiles
    -- intact so their weapons, weights and priorities survive the upgrade.
    if db.perSpec then
        local id = ns.GetActiveSpec()
        if id > 0 then
            if db.profiles[id] and db.profiles[id].mode then db.sharedProfile = id end
            db.perSpec = nil
        end
    end
    local key = db.sharedProfile or "character"
    if not db.profiles[key] then
        db.profiles[key] = {
            mode = "popup", environments = { world = false }, ignoredItems = {}, ignoredSlots = {},
        }
    end
    -- Fill missing defaults without overriding a player's opt-outs.
    local profile = db.profiles[key]
    profile.environments = profile.environments or {world = false}
    profile.ignoredItems = profile.ignoredItems or {}
    profile.ignoredSlots = profile.ignoredSlots or {}
    if profile.ignoreSpecificSlots == nil then
        profile.ignoreSpecificSlots = false
        for _, slot in ipairs(ns.slots) do
            if profile.ignoredSlots[slot[1]] then
                profile.ignoreSpecificSlots = true
                break
            end
        end
    end
    if profile.onlyBest == nil then profile.onlyBest = true end
    if profile.showSettingsButton == nil then profile.showSettingsButton = true end
    if profile.simplifyOutputs == nil then profile.simplifyOutputs = false end
    local triggers = profile.triggers or {}
    for _, key in ipairs({ "loot", "level", "spec", "ready" }) do
        if triggers[key] == nil then triggers[key] = true end
    end
    profile.triggers = triggers
    if profile.preserveTier == nil then profile.preserveTier = true end
    local checks = profile.checks or {}
    if checks.tier == nil then checks.tier = true end
    if checks.trinketSpec == nil then checks.trinketSpec = true end
    if checks.effects == nil then checks.effects = true end
    if checks.ignoreLevelling == nil then checks.ignoreLevelling = true end
    if checks.enchants == nil then checks.enchants = true end
    if checks.gems == nil then checks.gems = true end
    if checks.sockets == nil then checks.sockets = true end
    profile.checks = checks
    return profile
end

local noSlots = {}
function ns.ActiveIgnoredSlots(profile)
    return profile.ignoreSpecificSlots and profile.ignoredSlots or noSlots
end

-- A shared 1.0 profile seeds each specialization independently. Leave the
-- template untouched, including any weights hidden by the current mode.
function ns.StatSettings(specID)
    local db = ns.GetDB()
    local id = specID or ns.GetActiveSpec()
    local stats = db.profiles[id]
    if not stats then
        local source = not db.sharedProfile and db.profiles.character or {}
        local picks = source.priority or {}
        stats = {
            usePriority = source.usePriority == true, statMode = source.statMode or "simple",
            priority = {picks[1], picks[2], picks[3]}, tierIgnoresPriority = source.tierIgnoresPriority,
            weights = {}, useTertiary = source.useTertiary == true,
            breakdown = source.breakdown == true, pawnScale = source.pawnScale,
        }
        for key, weight in pairs(source.weights or {}) do stats.weights[key] = weight end
        db.profiles[id] = stats
    end
    stats.priority = stats.priority or {}
    if stats.priority[3] == nil then stats.priority[3] = "none" end
    if stats.tierIgnoresPriority == nil then stats.tierIgnoresPriority = true end
    stats.statMode = stats.statMode or "simple"
    stats.weights = stats.weights or {}
    return stats
end

-- Read the particular copy in this slot. A link can describe a loot preview.
function ns.BagItemLevel(bag, slot)
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    return C_Item.GetCurrentItemLevel(location)
end

-- Bank slots are inaccessible away from the bank. Save their last observed
-- levels alongside the full links. Replacing a tab also records withdrawals.
local bank = CreateFrame("Frame")
local character = Enum.BankType.Character
local function snapshot()
    if not C_Bank.CanViewBank(character) then return end
    local tabs = C_Bank.FetchPurchasedBankTabIDs(character)
    local saved = ns.GetDB().bank
    for _, bag in ipairs(tabs) do
        local size = C_Container.GetContainerNumSlots(bag)
        if size > 0 then
            local items = {}
            for slot = 1, size do
                local id = C_Container.GetContainerItemID(bag, slot)
                if id then
                    local loc = select(4, C_Item.GetItemInfoInstant(id))
                    if ns.locations[loc] then
                        local link = C_Container.GetContainerItemLink(bag, slot)
                        if link then
                            items[#items + 1] = {link = link, level = ns.BagItemLevel(bag, slot)}
                        end
                    end
                end
            end
            saved[bag] = items
        end
    end
end

bank:RegisterEvent("BANKFRAME_OPENED")
bank:RegisterEvent("BANKFRAME_CLOSED")
bank:SetScript("OnEvent", function(self, event)
    if event == "BANKFRAME_CLOSED" then
        self:UnregisterEvent("BAG_UPDATE_DELAYED")
        self:UnregisterEvent("PLAYERBANKSLOTS_CHANGED")
        self:UnregisterEvent("BANK_TABS_CHANGED")
        return
    elseif event == "BANKFRAME_OPENED" then
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
        self:RegisterEvent("BANK_TABS_CHANGED")
    end
    snapshot()
end)
