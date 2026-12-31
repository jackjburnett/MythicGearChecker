-- Run from the project root with Lua 5.1.
local ns = {locations = {INVTYPE_HEAD = {1}}}
local handlers, timer, result = {}, nil, nil
local kind, difficulty, challenge = "none", 0, false
local bank, combat, level, spec = nil, false, 42, 71
local bags, worn = {"existing"}, {[1] = "equipped"}
function CreateFrame()
    return {
        RegisterEvent = function(self, name) handlers[name] = self end,
        SetScript = function(self, name, method) self[name] = method end,
    }
end
function GetInstanceInfo() return "Map", kind, difficulty end
function InCombatLockdown() return combat end
function UnitLevel() return level end
function GetInventoryItemID(_, slot) return worn[slot] and 123 end
Enum = {BankType = {Character = 0}}
C_Bank = {AreAnyBankTypesViewable = function() return bank end}
C_ChallengeMode = {IsChallengeModeActive = function() return challenge end}
C_SpecializationInfo = {
    GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return spec end,
}
C_Timer = {NewTimer = function(_, callback)
    assert(not timer, "multiple trigger timers")
    timer = callback
    return {Cancel = function() timer = nil end}
end}
NUM_BAG_SLOTS = 0
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return worn[slot] end,
    CreateFromBagAndSlot = function(_, bag, slot) return bags[slot] end,
}
C_Item = {
    GetItemIconByID = function() return 1 end,
    GetItemGUID = function(location) return location end,
    GetItemInfoInstant = function(id) return id, nil, nil, id == 123 and "INVTYPE_HEAD" or "" end,
}
C_Container = {
    GetContainerNumSlots = function() return #bags end,
    GetContainerItemID = function(_, slot) return bags[slot] == "potion" and 456 or 123 end,
}
function ns.Check(key, loot)
    assert(not result and not combat, "unexpected extra check")
    result = {key = key, loot = loot}
end
function ns.Dismiss() end
assert(loadfile("Core.lua"))("MythicGearChecker", ns)
assert(loadfile("Environments.lua"))("MythicGearChecker", ns)

local function fire(name, arg)
    handlers[name]:OnEvent(name, arg)
end
local function tick()
    local callback = assert(timer)
    timer = nil
    callback()
end
local function expect(key, ...)
    if timer then tick() end
    assert(not timer, "unexpected extra timer")
    assert((result and result.key) == key, "expected " .. tostring(key))
    if result then
        local expected = {...}
        if #expected == 0 then assert(result.loot == nil) end
        for _, guid in ipairs(expected) do
            assert(result.loot[guid], "missing new item " .. guid)
            result.loot[guid] = nil
        end
        assert(not result.loot or not next(result.loot), "unrelated item included")
    end
    result = nil
end
local function enter(map, id)
    fire("PLAYER_LEAVING_WORLD")
    kind, difficulty = map, id
    fire("PLAYER_ENTERING_WORLD")
end
local function add(guid)
    bags[#bags + 1] = guid
    fire("BAG_UPDATE_DELAYED")
end

-- Open World entry starts disabled. Other triggers are independent.
local triggers = ns.GetProfile().triggers
enter("none", 0)
fire("PLAYER_ENTERING_WORLD")
fire("PLAYER_SPECIALIZATION_CHANGED", "player")
expect(nil)
add("potion")
bags[1], worn[1] = worn[1], bags[1]
fire("PLAYER_EQUIPMENT_CHANGED", 1)
fire("BAG_UPDATE_DELAYED")
expect(nil)
bank = true
add("withdrawal")
bank = false
fire("BAG_UPDATE_DELAYED")
expect(nil)
-- All equipment has the same item ID. Only new copies should be returned.
add("reward")
add("drop")
expect("trigger", "reward", "drop")
bags[1], bags[3] = bags[3], bags[1]
fire("BAG_UPDATE_DELAYED")
expect(nil)
triggers.loot = false
add("disabled")
expect(nil)
triggers.loot = true
add("another")
expect("trigger", "another")

fire("PLAYER_LEVEL_UP", 43)
add("quest")
tick()
assert(not result, "must wait for the level to update")
level = 43
expect("trigger")
triggers.level = false
level = 44
fire("PLAYER_LEVEL_UP", 44)
expect(nil)
fire("PLAYER_SPECIALIZATION_CHANGED", "party1")
expect(nil)
spec = 72
ns.GetProfile().triggers.spec = false
fire("PLAYER_SPECIALIZATION_CHANGED", "player")
expect(nil)
fire("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
spec = 71
assert(not ns.GetProfile().triggers.spec)
triggers.spec = true
fire("PLAYER_SPECIALIZATION_CHANGED", "player")
expect("trigger")
fire("PLAYER_SPECIALIZATION_CHANGED", "player")
expect(nil)

enter("raid", 16)
fire("READY_CHECK")
expect("mythicRaid")
fire("READY_CHECK")
fire("READY_CHECK")
expect("trigger")
triggers.ready = false
fire("READY_CHECK")
expect(nil)
triggers.ready = true
add("boss")
combat = true
tick()
expect(nil)
combat = false
fire("PLAYER_REGEN_ENABLED")
expect("trigger", "boss")

fire("READY_CHECK")
enter("arena", 4)
fire("READY_CHECK")
add("arena")
expect(nil)
enter("pvp", 34)
fire("READY_CHECK")
expect(nil)
enter("party", 23)
expect("mythicDungeon")
fire("READY_CHECK")
fire("CHALLENGE_MODE_START")
challenge, difficulty = true, 8
fire("READY_CHECK")
add("early")
expect(nil)
fire("CHALLENGE_MODE_COMPLETED")
expect("trigger", "early")
add("chest")
expect("trigger", "chest")
-- Rejoining an active key has no local start event.
enter("party", 8)
fire("READY_CHECK")
expect(nil)
fire("CHALLENGE_MODE_COMPLETED")
expect(nil)
add("late")
expect("trigger", "late")
print("Automatic trigger tests passed.")
