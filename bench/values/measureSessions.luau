-- The same work on one simulated server (src/testing) with freezeValues off and then on: players
-- load, take a profile, then each makes `updates` edits, reading its value before each one, with a
-- save every 50 edits. The difference of the CPU seconds is what freezing every value handed out
-- costs a whole session: the load, the updates, the reads, the saves. The two runs alternate over
-- `repeats` rounds and the fastest of each is kept, to keep the noise of the machine out.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ValuesTypes = require("./ValuesTypes")
local asTable = require("../../src/libraries/asTable")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createPlayerData = require("../../src/core/store/createPlayerData")

local FIRST_USER_ID = 1234567890

local function runOnce(profile: ValuesTypes.Profile, players: number, updates: number, freeze: boolean): number
    local world = createMemoryWorld()
    local playerData = createPlayerData({
        services = world.server("5b2c1f0e-3a4d-4e6f-8a9b-0c1d2e3f4a5b"),
        game = "values",
        dataVersion = 1,
        environment = "test",
        freezeValues = freeze,
    })
    local empty: { [string]: unknown } = {}
    local slice = playerData.slice({ key = "profile", default = empty })
    local started = os.clock()
    for player = 1, players do
        local id: PlayerDataTypes.Id = FIRST_USER_ID + player
        assert(playerData.loadAsync(id).ok, "a load failed")
        slice.update(id, function(): { [string]: unknown }?
            -- The handle knows the type of the slice: the profile is copied field by field into it.
            local copy: { [string]: unknown } = {}
            local fields: { [unknown]: unknown } = asTable(profile.value) or {}
            for key, value in fields do
                if type(key) == "string" then
                    copy[key] = value
                end
            end
            return copy
        end)
        for edit = 1, updates do
            local current = playerData.read(id, slice)
            assert(current ~= nil, "no value")
            local items = asTable(current.items)
            slice.update(id, function(old: { [string]: unknown }): { [string]: unknown }?
                local new: { [string]: unknown } = table.clone(old)
                if items ~= nil and #items > 0 then
                    local list = table.clone(items)
                    local index = edit % #list + 1
                    local item: { [unknown]: unknown } = table.clone(asTable(list[index]) or {})
                    item.level = (tonumber(item.level) or 0) + 1
                    list[index] = item
                    new.items = list
                end
                new.xp = (tonumber(old.xp) or 0) + 1
                return new
            end)
            if edit % 50 == 0 then
                playerData.saveAsync(id)
            end
        end
    end
    return os.clock() - started
end

local function measureSessions(
    profiles: { ValuesTypes.Profile },
    players: number,
    updates: number,
    repeats: number
): { ValuesTypes.SessionRow }
    local rows: { ValuesTypes.SessionRow } = {}
    for _, profile in profiles do
        local off, on = math.huge, math.huge
        for _ = 1, repeats do
            off = math.min(off, runOnce(profile, players, updates, false))
            on = math.min(on, runOnce(profile, players, updates, true))
        end
        table.insert(rows, { name = profile.name, updates = players * updates, off = off, on = on })
    end
    return rows
end

return measureSessions
