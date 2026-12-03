-- Waiting for the record of a player (requirement A23): the session once loaded, the reason of a
-- refused load, `Left` for a player who left while loading, `Timeout`, and no poll on the way.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local StoreTypes = require("../store/StoreTypes")
local bindPlayersAsync = require("../store/bindPlayers")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayersPort = require("../../testing/createPlayersPort")
local hostOf = require("../store/hostOf")

type Answer = KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.WaitReason>

local USER_ID = 1234567890
local STORE, KEY = "spec", "u1234567890"
local MESSAGES: StoreTypes.PlayerMessages = { loadFailed = "no data", sessionLost = "moved" }

local function describe(answer: Answer?): string
    if answer == nil then
        return "waiting"
    end
    return if answer.ok then "ok" else answer.reason
end

return function(spec: SpecTypes.Spec)
    spec.test("a caller waits for the load and gets its session, and a record held answers at once", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local services = world.server("job-a")
        local answers: { Answer } = {}
        for _ = 1, 2 do
            services.tasks.spawn(function()
                table.insert(answers, game.store.waitForLoadAsync(USER_ID))
            end)
        end
        expect.equal(#answers, 0, "nothing loaded yet")
        local loaded = game.store.loadAsync(USER_ID)
        expect.equal(#answers, 2, "both callers woken by the load")
        for _, answer in answers do
            expect.truthy(answer.ok and loaded.ok and answer.value == loaded.value, "the session of the load")
        end
        expect.equal(describe(game.store.waitForLoadAsync(USER_ID)), "ok", "held: no wait")
        expect.equal(describe(game.store.waitForLoadAsync(1234567891, 0)), "Timeout", "no time: no wait")
        local wrong = pcall(game.store.waitForLoadAsync, USER_ID, -1)
        expect.truthy(not wrong, "a negative limit raises")
    end)

    spec.test("a refused load answers its reason, and a time limit answers Timeout", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local services = world.server("job-a")
        world.put(STORE, KEY, { coins = 12 })
        local refused: Answer? = nil
        services.tasks.spawn(function()
            refused = game.store.waitForLoadAsync(USER_ID)
        end)
        game.store.loadAsync(USER_ID)
        expect.equal(describe(refused), "Corrupt", "the reason of the load")

        local late: Answer? = nil
        local started = services.clocks.clock()
        services.tasks.spawn(function()
            late = game.store.waitForLoadAsync(1234567891, 5)
        end)
        world.advance(4)
        expect.equal(describe(late), "waiting")
        world.advance(2)
        expect.equal(describe(late), "Timeout")
        expect.truthy(services.clocks.clock() - started >= 5, "after its limit")
        local after = game.store.loadAsync(1234567891)
        expect.truthy(after.ok, "a later load finds no caller left to wake")
    end)

    spec.test("a player who leaves while their record loads answers Left", function(expect)
        local world = createMemoryWorld()
        local other = createCoinsGame(world, "job-b")
        other.store.loadAsync(USER_ID)
        local game = createCoinsGame(world, "job-a")
        local services = hostOf(game.store).services -- the instance's: what bindPlayersAsync reads
        local players = createPlayersPort(services.tasks.spawn)
        services.players = players.port
        bindPlayersAsync(game.store, MESSAGES)

        local answer: Answer? = nil
        services.tasks.spawn(function()
            answer = game.store.waitForLoadAsync(USER_ID)
        end)
        players.join(USER_ID)
        expect.equal(describe(answer), "waiting", "the record is held by another server")
        players.leave(USER_ID)
        world.advance(30)
        expect.equal(describe(answer), "Left")
        expect.equal(game.store.sessionOf(USER_ID), nil)
    end)

    spec.test("a caller still waiting when the server closes answers Closing", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local answer: Answer? = nil
        -- A thread of its own: asking the world for the services of job-a again would forget the
        -- close callback the instance registered.
        coroutine.wrap(function()
            answer = game.store.waitForLoadAsync(USER_ID)
        end)()
        world.close("job-a")
        world.advance(1)
        expect.equal(describe(answer), "Closing")
        expect.equal(describe(game.store.waitForLoadAsync(USER_ID)), "Closing", "and a later call at once")
    end)
end
