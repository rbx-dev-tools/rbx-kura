-- Loads one golden case on the golden build of today (requirement A35): its keys put in a new
-- memory world, the profile loaded (past the lease of a crashed server when it is held), then
-- every record a read names. Answers the problems: a load refused, a value that lost something
-- (`findLost`), a failure reported.
local GoldenFormat = require("./GoldenFormat")
local GoldenTypes = require("./GoldenTypes")
local KuraTypes = require("../../src/KuraTypes")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local declareGolden = require("./declareGolden")
local decodeSnapshot = require("../../src/testing/decodeSnapshot")
local findLost = require("./findLost")

local function readSlice(golden: GoldenTypes.Golden, id: KuraTypes.Id, slice: string): unknown
    local store = golden.store
    if slice == "coins" then
        return store.read(id, golden.coins)
    elseif slice == "bag" then
        return store.read(id, golden.bag)
    elseif slice == "settings" then
        return store.read(id, golden.settings)
    elseif slice == "badge" then
        return store.read(id, golden.badge)
    elseif slice == "level" then
        local level = golden.level
        return if level ~= nil then store.read(id, level) else nil
    end
    return nil
end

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
        golden.services.tasks.spawn(function()
            result = store.loadAsync(id)
        end)
        local waited = 0
        while result == nil and waited < GoldenFormat.WAIT_SECONDS do
            world.advance(1)
            waited += 1
        end
        local answer = result
        if answer == nil then
            table.insert(problems, `{case.name}: the load of {id} still waits after {waited} s`)
        elseif not answer.ok then
            table.insert(problems, `{case.name}: the load of {id} is refused ({answer.reason})`)
        end
    end
    load(GoldenFormat.PLAYER)
    for _, read in case.reads do
        local id: KuraTypes.Id = tonumber(read.id) or read.id
        load(id)
        local lost = findLost(read.value, readSlice(golden, id, read.slice), `{read.id} {read.slice}`)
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
