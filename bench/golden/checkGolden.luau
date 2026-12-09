-- Loads one golden case on the golden build of today (requirement A35): its keys put in a new
-- memory world, the profile loaded (past the lease of a crashed server when it is held), then
-- every record a read names, and each read made (`readGolden`). Answers the problems: a load
-- refused, a value that lost something (`findLost`), a failure reported.
local GoldenFormat = require("./GoldenFormat")
local GoldenTypes = require("./GoldenTypes")
local KuraTypes = require("../../src/KuraTypes")
local awaitGolden = require("./awaitGolden")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local declareGolden = require("./declareGolden")
local decodeSnapshot = require("../../src/testing/decodeSnapshot")
local findLost = require("./findLost")
local readGolden = require("./readGolden")

local function checkGolden(case: GoldenTypes.Case): { string }
    local problems: { string } = {}
    local world = createMemoryWorld()
    for _, key in case.keys do
        world.put(key.store, key.key, decodeSnapshot(key.value))
    end
    local golden = declareGolden(world, "job-today", false)
    local store = golden.store
    local loaded: { [string]: boolean } = {}
    local function load(id: KuraTypes.Id)
        if loaded[tostring(id)] then
            return
        end
        loaded[tostring(id)] = true
        local result: KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.LoadReason>? = nil
        awaitGolden(world, golden, function()
            result = store.loadAsync(id)
        end)
        local answer = result
        if answer == nil then
            table.insert(problems, `{case.name}: the load of {id} still waits after {GoldenFormat.WAIT_SECONDS} s`)
        elseif not answer.ok then
            table.insert(problems, `{case.name}: the load of {id} is refused ({answer.reason})`)
        end
    end
    load(GoldenFormat.PLAYER)
    for _, read in case.reads do
        local id: KuraTypes.Id = tonumber(read.id) or read.id
        load(id)
        local lost = findLost(read.value, readGolden(world, golden, id, read.slice), `{read.id} {read.slice}`)
        if lost ~= nil then
            table.insert(problems, `{case.name}: {lost}`)
        end
    end
    for _, failure in world.failures do
        table.insert(problems, `{case.name}: reported {failure}`)
    end
    return problems
end

return checkGolden
