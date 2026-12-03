-- `shared`, each writer: load a record of its own and add to the counter every role adds to at
-- once, through that record (requirement P6, design 34: the player path, exactly once), and say
-- how each addition settled. A's first write of the counter lands and its call raises: the core
-- sends it again, and the key must count it once. The record is released at the end.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local KuraTypes = require("../../../src/KuraTypes")

local LAND_THEN_RAISE: CoreRunTypes.WireStep = { kind = "landThenRaise", seconds = 0 }

local function sharedWriter(stage: CoreRunTypes.Stage)
    local name = stage.counterName
    if stage.role == "A" then
        stage.wire.plan(name.store, name.key, { LAND_THEN_RAISE })
    end
    local player = CoreRunFormat.SHARED_PLAYERS[stage.role]
    local started = stage.elapsed()
    local session = stage.load(CoreRunFormat.SHARED, player)
    local pendings: { KuraTypes.Pending<nil> } = {}
    if session ~= nil then
        for _ = 1, CoreRunFormat.SHARED_WRITES do
            table.insert(pendings, stage.counter.applyFor(player, CoreRunFormat.SHARED_ID, stage.hatch, nil))
            stage.wait(CoreRunFormat.SHARED_GAP_SECONDS)
        end
    end
    local done, failed, unresolved = 0, 0, 0
    local reasons: { string } = {}
    for _, pending in pendings do
        local result = pending.awaitAsync()
        local status = pending.status()
        if result.ok then
            done += 1
        else
            table.insert(reasons, result.reason)
            if status == "failed" then
                failed += 1
            else
                unresolved += 1
            end
        end
    end
    stage.emit(CoreRunFormat.SHARED, "applied", {
        loaded = session ~= nil,
        tried = #pendings,
        done = done,
        failed = failed,
        unresolved = unresolved,
        reasons = table.concat(reasons, ","),
        raised = stage.wire.raised(name.store, name.key),
        seconds = stage.elapsed() - started,
    })
    if session ~= nil then
        stage.release(CoreRunFormat.SHARED, session)
    end
    stage.sync.mark(`shared.done.{stage.role}`)
end

return sharedWriter
