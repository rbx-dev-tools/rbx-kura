-- Deletes what a run wrote to the experience's data stores: every key of every store whose name
-- carries the run's id (`.r<runId>-<scenario>`, buildName and describeAction). A run on the
-- memory storage wrote nothing there.
-- The stores themselves stay listed, empty: only Open Cloud deletes a store, and the Studio runner
-- has no key.
local StudioFormat = require("./StudioFormat")
local StudioTypes = require("./StudioTypes")

local function cleanupRun(engine: StudioTypes.Engine, runId: string): string
    local reachable, problem = engine.reachDataStores()
    if not reachable then
        return `nothing to delete: the data stores are out of reach ({problem})`
    end
    local marker = ".r" .. runId .. "-"
    local stores, keys = 0, 0
    for _, store in engine.listStores(StudioFormat.GAME .. ".") do
        if string.find(store, marker, 1, true) ~= nil then
            stores += 1
            for _, key in engine.listKeys(store) do
                engine.removeKey(store, key)
                keys += 1
            end
        end
    end
    return `removed {keys} keys from {stores} stores of run {runId}`
end

return cleanupRun
