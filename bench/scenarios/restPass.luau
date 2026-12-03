-- The rest pass of a run, after the `rest` event and only for an adapter with the capability
-- `sweep`: every player comes back once, to a fresh server of the newest build, which loads the
-- record and releases it at once (a short session), and the sweep tool then runs on the decision
-- keys that are left. A load is what resolves a record prepared for a transaction, and the sweep
-- is what clears a decision key nobody acknowledged (requirement T6), as at the end of the trade
-- scenarios (`bench/transactions/restTrades`), whose sweep is the same one (`sweepPortsOf`).
--
-- Only T6 and the conservation of value judge what the pass writes (`readFacts`, `settled`): every
-- other check judges the run as it stood at `rest`, so the extra loads change no other measure.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameTypes = require("../game/GameTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local sweepOf = require("./sweepOf")

-- What a short session asks of the hooks: nothing.
local HOOKS: AdapterTypes.SessionHooks = {
    onSave = function() end,
    onSessionLost = function() end,
    cancelled = function(): boolean
        return false
    end,
}

local function restPass(world: WorldTypes.World, platform: GameTypes.Platform, adapter: AdapterTypes.Adapter)
    if not adapter.capabilities.sweep or adapter.tools.sweep == nil then
        return
    end
    local function waitFor(done: () -> boolean)
        local waited = 0
        while not done() and waited < SimFormat.REST_SECONDS do
            world.sleep(1)
            waited += 1
        end
    end

    -- The bugs of a build are fixed by the time the players come back, and the pass clears nothing.
    local build = table.clone(platform.newestBuild())
    build.brokenValidate, build.leak, build.freshOnJoin = false, 0, false
    -- The sweep is a tool: it declares the build a tool rolled out, which reads the records. After
    -- a rolled back deployment the loads of the pass wrote the records in the newest build, which
    -- the deployed one is refused (`NewerData`): a key left by the first sweep is swept again by
    -- one that declares the build the players came back to. The newest build is not the first
    -- choice: a migration of it that throws (`failingMigration`) would let it read nothing.
    local deployed = sweepOf(world, adapter, platform.deployedBuild())
    local returned = sweepOf(world, adapter, build)
    if deployed == nil or returned == nil then
        return
    end
    local users: { number } = {}
    for _, key in world.backend.keys(adapter.store) do
        local userId = adapter.userOf(key)
        if userId ~= nil then
            table.insert(users, userId)
        end
    end
    table.sort(users)
    world.history.record({ kind = "restPass", amount = #users })

    local server = world.addServer(SimFormat.REST_OWNER)
    local left = #users
    server.spawn(function()
        local library = adapter.boot(server, { build = build })
        for _, userId in users do
            server.spawn(function()
                local session = library.load(userId, HOOKS)
                if session ~= nil then
                    session.release()
                end
                left -= 1
            end)
        end
    end)
    waitFor(function(): boolean
        return left == 0
    end)
    server.crash()

    local tools = world.addServer(SimFormat.REST_TOOLS_OWNER)
    local swept: boolean? = nil
    tools.spawn(function()
        local done = deployed(tools)
        if not done then
            done = returned(tools)
        end
        swept = done
    end)
    waitFor(function(): boolean
        return swept ~= nil
    end)
    tools.crash()
    world.history.record({
        kind = "restSwept",
        amount = left,
        result = if swept then "done" else "failed",
    })
end

return restPass
