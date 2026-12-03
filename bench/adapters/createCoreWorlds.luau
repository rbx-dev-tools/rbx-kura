-- The world records of the test game on the core (capability `worlds`, requirement T4): a second
-- instance over the services of the server, with a store name of its own (`WORLD_STORE`), as a
-- game with a store of players and a store of worlds makes it. A world's id is a string; the server
-- that holds it has no player on it. Its instance is made at the first hold, so a run that holds no
-- world has the same instances, timers and requests as before the capability.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local CoreAdapterTypes = require("./CoreAdapterTypes")
local KuraTypes = require("../../src/KuraTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local createStore = require("../../src/core/store/createStore")

type WorldState = CoreAdapterTypes.WorldState

type Worlds = {
    store: KuraTypes.Store,
    state: KuraTypes.Slice<WorldState>,
    tick: KuraTypes.Operation<number, number, WorldState>,
    -- The hooks of the world held, by id, and the counter each save took.
    hooks: { [string]: AdapterTypes.WorldHooks },
    collected: { [string]: number },
}

local function makeWorlds(services: ServiceTypes.Services): Worlds
    local store = createStore({ services = services, storeName = CoreAdapterFormat.WORLD_STORE })
    local state = store.slice<<WorldState>>({ key = CoreAdapterFormat.WORLD_SLICE, default = { ticks = 0 } })
    local tick = state.operation({
        name = "World.tick",
        run = function(data, amount: number): (WorldState?, number)
            return { ticks = data.ticks + amount }, data.ticks + amount
        end,
    })
    local worlds: Worlds = { store = store, state = state, tick = tick, hooks = {}, collected = {} }
    state.beforeSave(function(id: KuraTypes.Id, data: WorldState): WorldState?
        if type(id) == "string" then
            worlds.collected[id] = data.ticks
        end
        return nil
    end)
    store.signals.saved.connect(function(id, outcome)
        local hooks = if type(id) == "string" then worlds.hooks[id] else nil
        local ticks = if type(id) == "string" then worlds.collected[id] else nil
        if hooks ~= nil and ticks ~= nil and outcome == "Saved" then
            hooks.onSaved(ticks)
        end
    end)
    local function ended(id: KuraTypes.Id, how: AdapterTypes.WorldEnd)
        local hooks = if type(id) == "string" then worlds.hooks[id] else nil
        if type(id) == "string" and hooks ~= nil then
            worlds.hooks[id] = nil
            hooks.onEnded(how)
        end
    end
    store.signals.sessionLost.connect(function(id)
        ended(id, "lost")
    end)
    store.signals.released.connect(function(id, how)
        -- "Requested": the release was saved on another server's request, as cleanly.
        ended(id, if how == "Saved" or how == "Requested" then "released" else "lost")
    end)
    return worlds
end

local function createCoreWorlds(services: ServiceTypes.Services): AdapterTypes.WorldPort
    local made: Worlds? = nil
    return {
        hold = function(worldId: string, hooks: AdapterTypes.WorldHooks): (AdapterTypes.WorldHold?, string?)
            local worlds = made or makeWorlds(services)
            made = worlds
            local store = worlds.store
            worlds.hooks[worldId] = hooks
            local loaded = store.loadAsync(worldId)
            if not loaded.ok then
                worlds.hooks[worldId] = nil
                return nil, loaded.reason
            end
            local session = loaded.value
            local function current(): boolean
                local now = store.sessionOf(worldId)
                return now ~= nil and now.sessionId == session.sessionId
            end
            return {
                tick = function(amount: number): number?
                    if not current() then
                        return nil
                    end
                    local applied = store.apply(worldId, worlds.tick, amount)
                    return if applied.ok then applied.value else nil
                end,
                ticks = function(): number?
                    local data = if current() then store.read(worldId, worlds.state) else nil
                    return if data ~= nil then data.ticks else nil
                end,
            },
                nil
        end,
    }
end

return createCoreWorlds
