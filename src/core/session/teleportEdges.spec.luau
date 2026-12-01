-- What overtakes a teleport (design 23.1): a release asked for while its write is away, and a
-- slice a plug-in reserves while its collectors still hold something for the last save.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local interceptCalls = require("../../testing/interceptCalls")

type Coins = createCoinsGame.Coins
type Result = PlayerDataTypes.Result<nil>

local USER_ID = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

-- The session id that owns the key, nil when the record is free, and the balance it holds.
local function stored(world: TestingTypes.MemoryWorld): (string?, number?)
    local record = asTable(world.stored(STORE, KEY))
    local meta = if record then asTable(record.meta) else nil
    local owner = if meta then asTable(meta.owner) else nil
    local data = if record then asTable(record.data) else nil
    local coins = if data then asTable(data.coins) else nil
    return if owner and type(owner.sessionId) == "string" then owner.sessionId else nil,
        if coins and type(coins.balance) == "number" then coins.balance else nil
end

local function reasonOf(result: Result?): string
    if result == nil then
        return "pending"
    end
    return if result.ok then "ok" else result.reason
end

-- What the game heard of its sessions, in order.
local function listen(playerData: PlayerDataTypes.PlayerData): { string }
    local heard: { string } = {}
    playerData.signals.loaded.connect(function()
        table.insert(heard, "loaded")
    end)
    playerData.signals.released.connect(function(_, how: string)
        table.insert(heard, `released {how}`)
    end)
    playerData.signals.sessionLost.connect(function()
        table.insert(heard, "lost")
    end)
    return heard
end

-- A game whose coins have a collector holding 7 coins for the next save, and a plug-in that
-- reserves the coins while `reserved.on`.
local function withReservation(world: TestingTypes.MemoryWorld)
    local game = createCoinsGame(world, "job-a")
    local reserved = { on = false }
    game.playerData.host.register({
        name = "spec-reservation",
        zones = {},
        changeBlocked = function(_: PlayerDataTypes.Session, slice: string): PlayerDataTypes.Reason?
            return if reserved.on and slice == "coins" then "Busy" else nil
        end,
    })
    local pocket = { coins = 7, calls = 0 }
    game.playerData.beforeSave(game.coins, function(_: PlayerDataTypes.Id, data: Coins): Coins?
        pocket.calls += 1
        local flushed = pocket.coins
        pocket.coins = 0
        return if flushed > 0 then { balance = data.balance + flushed } else nil
    end)
    return game, reserved, pocket
end

return function(spec: SpecTypes.Spec)
    spec.test(
        "a release asked for while the write of the teleport is away: the player is not sent, nothing is loaded again",
        function(expect)
            local game: createCoinsGame.CoinsGame? = nil
            local handle: PlayerDataTypes.Session? = nil
            local armed = false
            local released: { outcome: PlayerDataTypes.SaveOutcome? } = {}
            local memory = createMemoryWorld()
            local world = interceptCalls(memory, function(when: TestingTypes.FailWhen, op: string)
                if armed and when == "before" and op == "UpdateAsync" and game ~= nil and handle ~= nil then
                    -- The player leaves while the request is on its way: PlayerRemoving releases.
                    armed = false
                    local playerData, session = game.playerData, handle
                    playerData.host.services.tasks.spawn(function()
                        released.outcome = playerData.releaseAsync(session)
                    end)
                end
            end)
            local made = createCoinsGame(world, "job-a")
            game = made
            local heard = listen(made.playerData)
            local loaded = made.playerData.loadAsync(USER_ID)
            handle = if loaded.ok then loaded.value else nil
            made.playerData.apply(USER_ID, made.earn, 12)

            armed = true
            local sends = 0
            local result = made.playerData.teleportAsync(USER_ID, function()
                sends += 1
            end)
            expect.equal(armed, false, "the release was asked for during the write")
            expect.equal(sends, 0, "a player who is gone is not sent")
            expect.equal(reasonOf(result), "Releasing")
            expect.equal(released.outcome, "Saved", "the release is served by the write that landed")
            memory.advance(60)
            expect.equal(heard, { "loaded", "released Saved" }, "and the record is not loaded again")
            local owner, balance = stored(memory)
            expect.equal(owner, nil, "the record stays free")
            expect.equal(balance, 12)
            expect.equal(#memory.failures, 0)
        end
    )

    spec.test(
        "a teleport waits for a reserved slice its collectors feed, then sends with what they held",
        function(expect)
            local world = createMemoryWorld()
            local game, reserved, pocket = withReservation(world)
            game.playerData.loadAsync(USER_ID)
            game.playerData.apply(USER_ID, game.earn, 10)
            pocket.coins, pocket.calls = 7, 0

            reserved.on = true
            local sends = 0
            local answer: { result: Result? } = {}
            game.playerData.host.services.tasks.spawn(function()
                answer.result = game.playerData.teleportAsync(USER_ID, function()
                    sends += 1
                end)
            end)
            world.advance(2)
            expect.equal(reasonOf(answer.result), "pending", "the write waits for the reservation")
            expect.equal(pocket.calls, 0, "no collector was called on a reserved slice")
            local early = game.playerData.apply(USER_ID, game.earn, 1)
            expect.equal(if early.ok then "ok" else early.reason, "Releasing", "read-only meanwhile")

            reserved.on = false
            world.advance(1)
            expect.equal(reasonOf(answer.result), "ok")
            expect.equal(sends, 1)
            local owner, balance = stored(world)
            expect.equal(owner, nil)
            expect.equal(balance, 17, "the coins the collector held went with the write that released")
            expect.equal(world.counts["collect.reserved"], nil, "no slice was skipped")
            expect.equal(#world.failures, 0)
        end
    )

    spec.test("a slice still reserved after the wait cancels the teleport, and nothing is written", function(expect)
        local world = createMemoryWorld()
        local game, reserved, pocket = withReservation(world)
        local heard = listen(game.playerData)
        local loaded = game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 10)
        game.playerData.saveAsync(USER_ID)
        pocket.coins, pocket.calls = 7, 0
        local owner = stored(world)

        reserved.on = true
        local sends = 0
        local answer: { result: Result? } = {}
        game.playerData.host.services.tasks.spawn(function()
            answer.result = game.playerData.teleportAsync(USER_ID, function()
                sends += 1
            end)
        end)
        world.advance(6)
        expect.equal(reasonOf(answer.result), "Busy")
        expect.equal(sends, 0, "the player is not sent")
        expect.equal(world.counts["teleport.reserved"], 1)
        expect.equal(game.playerData.sessionOf(USER_ID), if loaded.ok then loaded.value else nil, "the same session")
        expect.equal(heard, { "loaded" })
        local ownerAfter = stored(world)
        expect.equal(ownerAfter, owner, "the record never left this session")
        expect.equal(pocket.coins, 7, "and the collector still holds its coins")

        -- The session goes on: once the reservation ends, it changes, saves and teleports again.
        reserved.on = false
        expect.truthy(game.playerData.apply(USER_ID, game.earn, 1).ok, "held again")
        expect.equal(
            reasonOf(game.playerData.teleportAsync(USER_ID, function()
                sends += 1
            end)),
            "ok"
        )
        expect.equal(sends, 1)
        local _, balance = stored(world)
        expect.equal(balance, 25, "10 earned, 7 collected by the first save, 1 earned, 7 collected by the teleport")
        expect.equal(#world.failures, 0)
    end)
end
