-- The values the bench's own game saved in one run of the `soup` scenario with this library: the
-- slice of each player as it was in its key at the end, the largest first. These are the profiles
-- the fault-injection bench really writes; their ids are unique, so they are the hard case for a
-- form that writes a repeated string once.
local NamingFormat = require("../../src/core/naming/NamingFormat")
local ValuesTypes = require("./ValuesTypes")
local adapterFactories = require("../adapters/adapterFactories")
local buildName = require("../../src/core/naming/buildName")
local measureBytes = require("../../src/libraries/measureBytes")
local readRecord = require("../../src/core/record/readRecord")
local runScenario = require("../scenarios/runScenario")
local scenarios = require("../scenarios/scenarios")

local function benchProfiles(seed: number): { ValuesTypes.Profile }
    local soup = nil
    for _, scenario in scenarios do
        if scenario.name == "soup" then
            soup = scenario
        end
    end
    assert(soup ~= nil, "the bench has no soup scenario")
    local result = runScenario(soup, adapterFactories.playerdata(), seed)
    local store =
        buildName({ game = "bench", environment = "test", dataVersion = 1 }, NamingFormat.PLAYER_KIND, nil, false).store
    local profiles: { ValuesTypes.Profile } = {}
    for _, key in result.world.backend.keys(store) do
        local record = readRecord((result.world.backend.read(store, key)))
        if record ~= nil and record.data.game ~= nil then
            table.insert(profiles, { name = key, source = `soup seed {seed}`, value = record.data.game })
        end
    end
    table.sort(profiles, function(a, b)
        return measureBytes(a.value) > measureBytes(b.value)
    end)
    return profiles
end

return benchProfiles
