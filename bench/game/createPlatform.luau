-- The Roblox platform around the servers: it knows where each real player is, tells a server when a
-- player joins or leaves (or does not tell it, for a server that has not noticed), and calls
-- ProcessReceipt for every purchase until a server answers PurchaseGranted.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameTypes = require("./GameTypes")
local WorldTypes = require("../sim/WorldTypes")
local createBuild = require("./createBuild")
local createGame = require("./createGame")

type Presence = { server: string, instance: string }

local function createPlatform(world: WorldTypes.World, adapter: AdapterTypes.Adapter): GameTypes.Platform
    local history = world.history
    local games: { [string]: GameTypes.Game } = {}
    local presence: { [number]: Presence } = {}
    -- Visits a server was not told the end of, by server then user.
    local unnoticed: { [string]: { [number]: string } } = {}
    local owed: { [number]: { string } } = {}
    local answerLoss = 0
    -- The newest build a game started with: the highest store name version, then the most migrations,
    -- then the later one.
    local newest: GameTypes.Build? = nil
    -- The build a tool last rolled out, or rolled back to.
    local deployed: GameTypes.Build? = nil
    local platform = {}

    function platform.gameOf(name: string, build: GameTypes.Build?): GameTypes.Game
        local game = games[name]
        if game == nil then
            local server = world.findServer(name)
            assert(server, `no server named {name}`)
            local started = build or createBuild()
            local known = newest
            if
                known == nil
                or started.storeVersion > known.storeVersion
                or (started.storeVersion == known.storeVersion and #started.migrations >= #known.migrations)
            then
                newest = started
            end
            game = createGame(world, server, adapter, platform, started)
            games[name] = game
        end
        return game
    end

    function platform.newestBuild(): GameTypes.Build
        return newest or createBuild()
    end

    function platform.deploy(build: GameTypes.Build)
        deployed = build
    end

    function platform.deployedBuild(): GameTypes.Build
        return deployed or createBuild()
    end

    function platform.whereIs(userId: number): string?
        local present = presence[userId]
        return if present then present.server else nil
    end

    function platform.join(userId: number, name: string)
        local game = platform.gameOf(name)
        local instance = world.nextId("player")
        presence[userId] = { server = name, instance = instance }
        history.record({ kind = "connect", server = name, user = userId, id = instance })
        world.scheduler.spawn(name, game.join, userId, instance)
    end

    function platform.leave(userId: number, isUnnoticed: boolean?)
        local present = presence[userId]
        if present == nil then
            return
        end
        presence[userId] = nil
        history.record({
            kind = "disconnect",
            server = present.server,
            user = userId,
            detail = if isUnnoticed then "unnoticed" else nil,
        })
        if isUnnoticed then
            local visits = unnoticed[present.server] or {}
            unnoticed[present.server] = visits
            visits[userId] = present.instance
        else
            world.scheduler.spawn(present.server, platform.gameOf(present.server).leave, userId, present.instance)
        end
    end

    function platform.teleport(userId: number, to: string, fate: GameTypes.TeleportFate?)
        local present = presence[userId]
        if present == nil then
            return
        end
        local from, instance = present.server, present.instance
        local outcome: GameTypes.TeleportFate = fate or "arrive"
        world.scheduler.spawn(from, function()
            platform.gameOf(from).teleport(userId, instance, function()
                -- TeleportService, as the game calls it: the player is on their way from here.
                history.record({ kind = "teleport", server = from, user = userId, detail = to, result = outcome })
                if outcome == "raise" then
                    error("the teleport was refused", 0)
                elseif outcome == "initFailed" then
                    world.scheduler.spawn(from, function()
                        world.scheduler.sleep(world.scenarioRandom.range(0.2, 2))
                        history.record({ kind = "teleportInitFailed", server = from, user = userId })
                        platform.gameOf(from).teleportFailed(userId, instance)
                    end)
                else
                    presence[userId] = nil
                    platform.join(userId, to)
                end
            end)
        end)
    end

    function platform.notice(userId: number, name: string)
        local visits = unnoticed[name]
        local instance = if visits then visits[userId] else nil
        if visits ~= nil and instance ~= nil then
            visits[userId] = nil
            world.scheduler.spawn(name, platform.gameOf(name).leave, userId, instance)
        end
    end

    function platform.kicked(userId: number, name: string)
        local present = presence[userId]
        if present ~= nil and present.server == name then
            presence[userId] = nil
            history.record({ kind = "kick", server = name, user = userId })
        end
    end

    local function deliver(userId: number, purchaseId: string)
        local present = presence[userId]
        if present == nil then
            return
        end
        local name = present.server
        world.scheduler.spawn(name, function()
            local answer = platform.gameOf(name).processReceipt(userId, purchaseId)
            local heard = answer == "PurchaseGranted" and not world.scenarioRandom.chance(answerLoss)
            history.record({
                kind = "receipt",
                server = name,
                user = userId,
                id = purchaseId,
                result = answer,
                detail = if answer == "PurchaseGranted" and not heard then "answer lost" else nil,
            })
            if heard then
                local list = owed[userId] or {}
                local index = table.find(list, purchaseId)
                if index then
                    table.remove(list, index)
                end
            end
        end)
    end

    function platform.purchase(userId: number): string?
        if presence[userId] == nil then
            return nil
        end
        local purchaseId = world.nextId("receipt")
        local list = owed[userId] or {}
        owed[userId] = list
        table.insert(list, purchaseId)
        history.record({ kind = "purchase", server = presence[userId].server, user = userId, id = purchaseId })
        deliver(userId, purchaseId)
        return purchaseId
    end

    function platform.replayReceipts(userId: number)
        local list: { string } = table.clone(owed[userId] or {})
        for _, purchaseId in list do
            deliver(userId, purchaseId)
        end
    end

    function platform.setAnswerLoss(chance: number)
        answerLoss = chance
    end

    -- The game pass of each player (T7), and the chance that a check of it raises.
    local passes: { [number]: GameTypes.PassOwnership } = {}
    local passFailures = 0

    function platform.setPass(userId: number, ownership: GameTypes.PassOwnership, prompted: boolean)
        passes[userId] = { owned = ownership.owned, active = ownership.active }
        history.record({
            kind = "pass",
            user = userId,
            result = if ownership.owned then "owned" elseif ownership.active then "trial" else "none",
        })
        local present = presence[userId]
        if prompted and present ~= nil then
            local name = present.server
            world.scheduler.spawn(name, platform.gameOf(name).passPrompted, userId)
        end
    end

    function platform.passOf(userId: number): GameTypes.PassOwnership
        -- No draw while no failure is asked for: the other scenarios keep their sequences.
        if passFailures > 0 and world.scenarioRandom.chance(passFailures) then
            error("GetPassOwnershipAsync: HTTP 503 (Service Unavailable)", 0)
        end
        local ownership = passes[userId]
        return if ownership ~= nil
            then { owned = ownership.owned, active = ownership.active }
            else { owned = false, active = false }
    end

    function platform.setPassFailures(chance: number)
        passFailures = chance
    end

    return platform
end

return createPlatform
