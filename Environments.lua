local _, ns = ...

ns.environments = {
    { "normalDungeon", "Normal", "Normal Dungeons" },
    { "heroicDungeon", "Heroic", "Heroic Dungeons" },
    { "mythicDungeon", "Mythic(+)", "Mythic dungeons and completed Mythic+ runs." },
    { "timewalking", "Timewalking", "Timewalking dungeons and raids." },
    { "raidFinder", "LFR", "Raid Finder" },
    { "normalRaid", "Normal", "Normal Raids" },
    { "heroicRaid", "Heroic", "Heroic Raids" },
    { "mythicRaid", "Mythic", "Mythic Raids" },
    { "delve", "Delves" },
    { "follower", "Follower Dungeons" },
    { "scenario", "Scenarios" },
    { "world", "Open World" },
}

-- Match difficulty IDs rather than localized names, including legacy raids.
local function environment(completed)
    local _, kind, difficulty = GetInstanceInfo()
    if kind == "party" then
        -- Both Mythic and keystone groups enter on 23. Once the key starts
        -- (8), gear is locked, including when rejoining an active run.
        if completed then return "mythicDungeon" end
        if difficulty == 8 or C_ChallengeMode.IsChallengeModeActive() then return end
        if difficulty == 23 then return "mythicDungeon" end
        if difficulty == 2 then return "heroicDungeon" end
        if difficulty == 24 then return "timewalking" end
        if difficulty == 205 then return "follower" end
        return "normalDungeon"
    elseif kind == "raid" then
        if difficulty == 16 then return "mythicRaid" end
        if difficulty == 15 or difficulty == 5 or difficulty == 6 then return "heroicRaid" end
        if difficulty == 17 or difficulty == 7 then return "raidFinder" end
        if difficulty == 33 or difficulty == 151 then return "timewalking" end
        return "normalRaid"
    elseif kind == "scenario" then
        -- World PvP and PvP island expeditions also report "scenario".
        if difficulty == 25 or difficulty == 32 or difficulty == 45 then return end
        return difficulty == 208 and "delve" or "scenario"
    elseif kind == "none" then
        return "world"
    end
end

-- Keep item identities for this visit, including equipped items. Two copies
-- can have identical links, and sorting or swapping gear isn't new loot.
local seen, spec, locked, completed
local function rememberEquipped(slot)
    if GetInventoryItemID("player", slot) then
        local guid = C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(slot))
        if guid then seen[guid] = true end
    end
end

local function newGear()
    local added = {}
    for bag = 0, NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and ns.locations[select(4, C_Item.GetItemInfoInstant(id))] then
                local guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
                if guid and not seen[guid] then
                    seen[guid], added[guid] = true, true
                end
            end
        end
    end
    return added
end

local pending, batch = nil, {}
local function flush()
    pending = nil
    if InCombatLockdown() then return end
    -- PLAYER_LEVEL_UP can precede the UnitLevel change used by the scan.
    if batch.level and UnitLevel("player") < batch.level and (batch.retries or 0) < 4 then
        batch.retries = (batch.retries or 0) + 1
        pending = C_Timer.NewTimer(0.25, flush)
        return
    end

    local request = batch
    batch = {}
    local key = environment(completed)
    if not key then return end
    local loot = request.bags and newGear()
    local changed = false
    if request.spec then
        local current = ns.GetActiveSpec()
        changed = current ~= spec and current > 0
        spec = current
    end
    -- Read settings after a spec change. Entry preferences only control
    -- entry scans; the other triggers also work in the open world.
    local profile = ns.GetProfile()
    local triggers = profile.triggers
    if request.entry and profile.environments[key] ~= false then
        ns.Check(key)
    elseif (changed and triggers.spec) or (request.level and triggers.level)
        or (request.ready and triggers.ready) then
        ns.Check("trigger")
    elseif triggers.loot and loot and next(loot) then
        ns.Check("trigger", loot)
    end
end

local function schedule()
    if not pending and next(batch) and not InCombatLockdown() then
        pending = C_Timer.NewTimer(0.5, flush)
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "CHALLENGE_MODE_START",
    "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET", "PLAYER_REGEN_ENABLED",
    "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP",
    "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "READY_CHECK",
}) do events:RegisterEvent(event) end

events:SetScript("OnEvent", function(_, event, arg)
    if event == "PLAYER_LEAVING_WORLD" or event == "CHALLENGE_MODE_START" then
        if pending then pending:Cancel() end
        pending, batch, completed = nil, {}, false
        locked = event == "CHALLENGE_MODE_START"
        if not locked then seen = nil end
        ns.Dismiss()
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        if seen then return end
        seen, spec = {}, ns.GetActiveSpec()
        for _, slot in ipairs(ns.slots) do rememberEquipped(slot[1]) end
        newGear()
        batch.entry = true
    elseif not seen then
        return
    elseif event == "CHALLENGE_MODE_COMPLETED" then
        -- The instance can still show difficulty 8 when the chest opens.
        -- Catch rewards landing on either side of the completion event.
        locked, completed, batch.bags = false, true, true
    elseif event == "CHALLENGE_MODE_RESET" then
        locked, completed = false, false
        newGear()
    elseif locked then
        return
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        rememberEquipped(arg)
    elseif event == "BAG_UPDATE_DELAYED" then
        -- Record withdrawals before the bank can close during the delay.
        if C_Bank.AreAnyBankTypesViewable() then
            newGear()
        else
            batch.bags = true
        end
    elseif event == "PLAYER_LEVEL_UP" then
        batch.level = arg
    elseif event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED"
        or (event == "PLAYER_SPECIALIZATION_CHANGED" and arg == "player") then
        batch.spec = true
    elseif event == "READY_CHECK" then
        batch.ready = true
    end
    -- A combat-deferred batch also reaches this point on PLAYER_REGEN_ENABLED.
    schedule()
end)
