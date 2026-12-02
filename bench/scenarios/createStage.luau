-- What a scenario script is given: the world, the platform, and the few things it does to them.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameTypes = require("../game/GameTypes")
local ScenarioTypes = require("./ScenarioTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local sweepOf = require("./sweepOf")

-- The coins an order of the tools gives (capability `orders`).
local ORDER_COINS = 25

local function createStage(
    world: WorldTypes.World,
    platform: GameTypes.Platform,
    adapter: AdapterTypes.Adapter
): ScenarioTypes.Stage
    local scheduler = world.scheduler

    -- Runs `fn` in a thread of the server and waits for it. An error of `fn` is the run's.
    local function runOn(server: WorldTypes.Server, fn: () -> ())
        local done = false
        server.spawn(function()
            fn()
            done = true
        end)
        while not done and server.status() == "running" do
            world.sleep(SimFormat.FRAME_SECONDS)
        end
    end

    -- The machine the tools run on: not a game server, it has no game and no player.
    local function toolServer(): WorldTypes.Server
        return world.findServer(SimFormat.TOOLS_OWNER) or world.addServer(SimFormat.TOOLS_OWNER)
    end

    local function runTool(
        name: string,
        userId: number?,
        detail: string?,
        tool: ((server: WorldTypes.Server) -> boolean)?,
        amount: number?
    ): boolean
        local server = toolServer()
        -- When the tool started: a session opened later cannot have been in its way.
        world.history.record({ kind = "toolStart", server = server.name, user = userId, id = name, detail = detail })
        local ok = false
        if tool ~= nil then
            runOn(server, function()
                local ran, answer = pcall(tool, server)
                ok = ran and answer == true
            end)
        end
        world.history.record({
            kind = "tool",
            server = server.name,
            user = userId,
            id = name,
            detail = detail,
            amount = amount,
            result = if ok then "done" else "failed",
        })
        return ok
    end

    local tools = adapter.tools
    return {
        world = world,
        platform = platform,
        adapter = adapter,
        random = world.scenarioRandom,
        server = function(name: string, options: WorldTypes.ServerOptions?, build: GameTypes.Build?): WorldTypes.Server
            local server = world.addServer(name, options)
            platform.gameOf(name, build)
            return server
        end,
        act = function(server: string, userId: number, action: string, args: GameTypes.ActionArgs?)
            scheduler.spawn(server, platform.gameOf(server).act, userId, action, args)
        end,
        onServer = function(name: string, fn: () -> ())
            local server = world.findServer(name)
            assert(server, `no server named {name}`)
            runOn(server, fn)
        end,
        sleep = world.sleep,
        waitServed = function(userId: number, server: string, timeout: number): boolean
            local deadline = scheduler.now() + timeout
            local game = platform.gameOf(server)
            while not game.isServing(userId) and scheduler.now() < deadline do
                world.sleep(0.25)
            end
            return game.isServing(userId)
        end,
        tools = {
            erase = function(userId: number): boolean
                local erase = tools.erase
                return runTool("erase", userId, nil, erase and function(server: WorldTypes.Server): boolean
                    return erase(server, userId)
                end)
            end,
            refund = function(userId: number, purchaseId: string): boolean
                local refund = tools.refund
                return runTool("refund", userId, purchaseId, refund and function(server: WorldTypes.Server): boolean
                    return refund(server, userId, purchaseId)
                end)
            end,
            order = function(userId: number, kind: AdapterTypes.OrderKind, via: AdapterTypes.OrderPath): string?
                local order = tools.order
                local placed: AdapterTypes.ToolOrder = {
                    id = world.nextId("order"),
                    kind = kind,
                    amount = if kind == "grant" then ORDER_COINS else 0,
                    via = via,
                }
                local build = platform.deployedBuild()
                local name = `order{string.upper(string.sub(kind, 1, 1))}{string.sub(kind, 2)}`
                local done = runTool(name, userId, placed.id, order and function(server: WorldTypes.Server): boolean
                    return order(server, userId, placed, build)
                end, placed.amount)
                return if done then placed.id else nil
            end,
            restore = function(userId: number): boolean
                local restore = tools.restore
                local versions = world.backend.versions(adapter.store, adapter.keyOf(userId))
                local oldest = versions[1]
                local build = platform.deployedBuild()
                return runTool(
                    "restore",
                    userId,
                    nil,
                    restore
                        and oldest
                        and function(server: WorldTypes.Server): boolean
                            return restore(server, userId, oldest.createdMs, build)
                        end
                )
            end,
            repair = function(userId: number): boolean
                local repair = tools.repair
                local build = platform.deployedBuild()
                return runTool("repair", userId, nil, repair and function(server: WorldTypes.Server): boolean
                    return repair(server, userId, build)
                end)
            end,
            setSwitch = function(channel: string, on: boolean): boolean
                local setSwitch = tools.setSwitch
                local name = if on then "switchOn" else "switchOff"
                return runTool(name, nil, channel, setSwitch and function(server: WorldTypes.Server): boolean
                    return setSwitch(server, channel, on)
                end)
            end,
            rollOut = function(build: GameTypes.Build, back: GameTypes.Build?): boolean
                local rollOut = tools.rollOut
                local name = if back then "rollBack" else "rollOut"
                local pair = `serializer{build.serializers}.v{#build.migrations}`
                platform.deploy(back or build)
                return runTool(name, nil, pair, rollOut and function(server: WorldTypes.Server): boolean
                    return rollOut(server, build, back)
                end)
            end,
            isolate = function(userId: number, on: boolean): boolean
                local isolate = tools.isolate
                local name = if on then "isolateOn" else "isolateOff"
                return runTool(name, userId, nil, isolate and function(server: WorldTypes.Server): boolean
                    return isolate(server, userId, on)
                end)
            end,
            sweep = function(): boolean
                return runTool("sweep", nil, nil, sweepOf(world, adapter, platform.deployedBuild()))
            end,
        },
        tamper = function(userId: number, change: (data: { [unknown]: unknown }) -> ())
            runTool("tamper", userId, nil, function(server: WorldTypes.Server): boolean
                server.getDataStore(adapter.store):UpdateAsync(adapter.keyOf(userId), function(value: unknown): unknown
                    if value == nil then
                        return nil
                    end
                    return adapter.tamper(value, change)
                end)
                return true
            end)
        end,
    }
end

return createStage
