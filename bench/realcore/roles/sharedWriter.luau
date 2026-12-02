-- `shared`, each writer: add to the counter every role adds to at once, from the server
-- (requirement P6, design 34), and say how each addition settled. A's first write lands and its
-- call raises: the core sends it again, and the key must count it once.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local PlayerDataTypes = require("../../../src/PlayerDataTypes")

local LAND_THEN_RAISE: CoreRunTypes.WireStep = { kind = "landThenRaise", seconds = 0 }

local function sharedWriter(stage: CoreRunTypes.Stage)
    local name = stage.counterName
    if stage.role == "A" then
        stage.wire.plan(name.store, name.key, { LAND_THEN_RAISE })
    end
    local started = stage.elapsed()
    local pendings: { PlayerDataTypes.Pending<nil> } = {}
    for _ = 1, CoreRunFormat.SHARED_WRITES do
        table.insert(pendings, stage.counter.apply(CoreRunFormat.SHARED_ID, stage.hatch, nil))
        stage.wait(CoreRunFormat.SHARED_GAP_SECONDS)
    end
    local done, failed, unresolved = 0, 0, 0
    local reasons: { string } = {}
    for _, pending in pendings do
        local result = pending.await()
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
        tried = #pendings,
        done = done,
        failed = failed,
        unresolved = unresolved,
        reasons = table.concat(reasons, ","),
        raised = stage.wire.raised(name.store, name.key),
        seconds = stage.elapsed() - started,
    })
    stage.sync.mark(`shared.done.{stage.role}`)
end

return sharedWriter
