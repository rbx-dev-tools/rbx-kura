-- A record that belongs to no player (requirement T4): the world "w-1234", in a store of worlds,
-- held in turn by four servers no player ever joins. Each holder loads it with `loadAsync`, adds
-- to it through an operation every few seconds, and lets the periodic saves carry it. The first
-- shuts down (the release is part of BindToClose), sometimes while the next is already asking for
-- the record. A tenth of the writes of the second fail before they land and as many after, then
-- it crashes, and the third loads the world as for a player, waiting for the lock; the third
-- shuts down and the fourth reads it back. Judged by `checkWorlds`.
local AdapterTypes = require("../../adapters/AdapterTypes")
local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")

local WORLD_ID = "w-1234"
local NAMES = { "W1", "W2", "W3", "W4" }
-- How long a load is tried again after a refusal, and how often.
local LOAD_ATTEMPTS, LOAD_GAP_SECONDS = 20, 10
-- The store the world lives in, and how often its writes fail while the second server holds it.
local WORLD_STORE = "worlds.world"
local FAULT_CHANCE = 0.1

local scenario: ScenarioTypes.Scenario = {
    name = "worldRecord",
    summary = "A world record with a string id, held in turn by servers with no player: changed by "
        .. "operations, saved periodically, released at shutdown or lost in a crash, then taken by the next.",
    proves = { "T4", "P1", "E3", "E4" },
    needs = { "worlds" },
    lossless = false,
    run = function(stage)
        local history = stage.world.history
        local ports: { [string]: AdapterTypes.WorldPort? } = {}
        for _, name in NAMES do
            local server = stage.server(name)
            stage.onServer(name, function()
                ports[name] = stage.adapter.boot(server, { build = createBuild() }).worlds
            end)
        end

        -- Holds the world on `name`, in a thread of that server, and adds to it until the session
        -- ends or the server stops.
        local function hold(name: string)
            local server, port = stage.world.findServer(name), ports[name]
            assert(server ~= nil and port ~= nil, `no world port on {name}`)
            local hooks: AdapterTypes.WorldHooks = {
                onSaved = function(ticks: number)
                    history.record({ kind = "worldSaved", server = name, id = WORLD_ID, amount = ticks })
                end,
                onEnded = function(how: AdapterTypes.WorldEnd)
                    history.record({ kind = "worldEnded", server = name, id = WORLD_ID, result = how })
                end,
            }
            server.spawn(function()
                for _ = 1, LOAD_ATTEMPTS do
                    local held, reason = port.hold(WORLD_ID, hooks)
                    local loaded = if held ~= nil then held.ticks() else nil
                    history.record({
                        kind = "worldLoad",
                        server = name,
                        id = WORLD_ID,
                        result = reason or "ok",
                        amount = loaded,
                    })
                    if held ~= nil then
                        while server.status() == "running" do
                            local ticks = held.tick(1)
                            if ticks == nil then
                                return
                            end
                            history.record({ kind = "worldTick", server = name, id = WORLD_ID, amount = ticks })
                            server.sleep(stage.random.range(0.5, 3))
                        end
                        return
                    end
                    server.sleep(LOAD_GAP_SECONDS)
                end
            end)
        end

        local function shutdown(name: string)
            local server = stage.world.findServer(name)
            assert(server ~= nil, `no server named {name}`)
            local seconds, finished = server.shutdown()
            history.record({
                kind = "worldClose",
                server = name,
                id = WORLD_ID,
                amount = seconds,
                result = if finished then "finished" else "late",
            })
        end

        hold("W1")
        stage.sleep(stage.random.range(60, 400))
        local contended = stage.random.chance(0.5)
        if contended then
            -- The next server asks for the record while its holder is still running.
            hold("W2")
            stage.sleep(stage.random.range(0, 3))
        end
        shutdown("W1")
        if not contended then
            hold("W2")
        end
        -- While W2 holds the world, a fifth of its writes fail before or after they land.
        local restores = {
            stage.world.faults.add({ kind = "error", op = "UpdateAsync", store = WORLD_STORE, chance = FAULT_CHANCE }),
            stage.world.faults.add({
                kind = "committedError",
                op = "UpdateAsync",
                store = WORLD_STORE,
                chance = FAULT_CHANCE,
            }),
        }
        stage.sleep(stage.random.range(60, 400))
        for _, restore in restores do
            restore()
        end
        local w2 = stage.world.findServer("W2")
        if w2 ~= nil then
            w2.crash()
            history.record({ kind = "worldCrash", server = "W2", id = WORLD_ID })
        end
        hold("W3")
        stage.sleep(stage.random.range(200, 500))
        shutdown("W3")
        hold("W4")
        stage.sleep(30)
        shutdown("W4")
    end,
}

return scenario
