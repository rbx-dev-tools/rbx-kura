-- The quick rejoin, exhaustively (requirement P4, design 7.2, 23.1): a player leaves the server,
-- and in one case out of two joins it again at once, at every step of a load, of a teleport that
-- does not happen and of a release. A step is one data store call of the story, cut just before
-- it reaches the store and again just after it answered; every story is played once for each
-- cut, and its periodic saves are steps like the others.
--
-- Whatever the cut, a player who is away has no session here, is never teleported, and leaves a
-- record that is free, complete and untouched; a player who came back ends with one session, and
-- only ever one at a time, holding everything they had.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local StoreTypes = require("./StoreTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local bindPlayers = require("./bindPlayers")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayersPort = require("../../testing/createPlayersPort")
local interceptCalls = require("../../testing/interceptCalls")

local USER_ID = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"
local MESSAGES: StoreTypes.PlayerMessages = { loadFailed = "no data", sessionLost = "moved" }
local EARNED = 5
-- Longer than a load, a release or the settling of a teleport may take.
local SETTLE_SECONDS = 150

type Stage = {
    world: TestingTypes.MemoryWorld,
    game: createCoinsGame.CoinsGame,
    players: TestingTypes.PlayersStage,
    -- Runs `fn` in a thread of the server, as a handler of the game would.
    spawn: (fn: () -> ()) -> (),
    -- Times the game's teleport call ran for a player who had left.
    sentGone: number,
}

-- A story: `prepare` brings the player where the story starts, uncut; `play` is what is cut;
-- `earned` is what the player holds when it starts.
type Story = { name: string, earned: number, prepare: (stage: Stage) -> (), play: (stage: Stage) -> () }

-- The player leaves at a call of the story, before or after it, and comes back at once or not.
type Cut = { call: number, when: TestingTypes.FailWhen, rejoins: boolean }

-- A key over a stretch of time in which nothing may write it.
type Quiet = { before: unknown, after: unknown }

-- What the server held for a player who was gone when the story settled.
type Away = { held: boolean, owner: string?, balance: number?, quiet: Quiet }

-- What one run of a story ended with.
type Ending = {
    -- Data store calls the story made.
    calls: number,
    -- The most sessions of the player this server held at once.
    mostHeld: number,
    held: boolean,
    balance: number?,
    -- Whether the key names the session the game holds.
    ownsKey: boolean,
    kicks: number,
    failures: { string },
    -- Times the game's teleport call ran for a player who had left.
    sentGone: number,
    away: Away?,
    -- After the last departure: who owns the key, what it holds, and the key later on.
    ownerAfter: string?,
    storedAfter: number?,
    quiet: Quiet,
}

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

local function joinAndEarn(stage: Stage)
    stage.players.join(USER_ID)
    stage.game.playerData.apply(USER_ID, stage.game.earn, EARNED)
end

-- The game teleports the player, with no `cancelled`: only the visit knows who is present.
local function teleport(stage: Stage, send: () -> ())
    stage.spawn(function()
        stage.game.playerData.teleportAsync(USER_ID, function()
            if not stage.players.present(USER_ID) then
                stage.sentGone += 1
            end
            send()
        end)
    end)
end

local STORIES: { Story } = {
    {
        name = "a load",
        earned = 0,
        prepare = function() end,
        play = function(stage: Stage)
            stage.players.join(USER_ID)
        end,
    },
    {
        name = "a load whose first call fails",
        earned = 0,
        prepare = function(stage: Stage)
            stage.world.failNext("UpdateAsync", KEY, "before")
        end,
        play = function(stage: Stage)
            stage.players.join(USER_ID)
        end,
    },
    {
        name = "a release",
        earned = EARNED,
        prepare = joinAndEarn,
        play = function(stage: Stage)
            stage.players.leave(USER_ID)
        end,
    },
    {
        name = "a release whose write lands and raises",
        earned = EARNED,
        prepare = function(stage: Stage)
            joinAndEarn(stage)
            stage.world.failNext("UpdateAsync", KEY, "after")
        end,
        play = function(stage: Stage)
            stage.players.leave(USER_ID)
        end,
    },
    {
        name = "a teleport that raises after the release",
        earned = EARNED,
        prepare = joinAndEarn,
        play = function(stage: Stage)
            teleport(stage, function()
                error("the place is closed", 0)
            end)
        end,
    },
    {
        name = "a teleport whose write is unknown and had landed",
        earned = EARNED,
        prepare = function(stage: Stage)
            joinAndEarn(stage)
            stage.world.failNext("UpdateAsync", KEY, "after")
        end,
        play = function(stage: Stage)
            teleport(stage, function() end)
        end,
    },
    {
        name = "a teleport whose write is unknown and had not landed",
        earned = EARNED,
        prepare = function(stage: Stage)
            joinAndEarn(stage)
            stage.world.failNext("UpdateAsync", KEY, "before")
        end,
        play = function(stage: Stage)
            teleport(stage, function() end)
        end,
    },
    {
        name = "a teleport that is sent, then TeleportInitFailed",
        earned = EARNED,
        prepare = joinAndEarn,
        play = function(stage: Stage)
            teleport(stage, function() end)
            stage.players.failTeleport(USER_ID)
        end,
    },
}
-- Plays a story to its end and past the last departure, with the player leaving at `cut`, and
-- joining again at once when the cut says so.
local function run(story: Story, cut: Cut?): Ending
    local memory = createMemoryWorld()
    local playing = false
    local calls = 0
    local act: (() -> ())? = nil
    local world = interceptCalls(memory, function(when: TestingTypes.FailWhen)
        if not playing then
            return
        end
        if when == "before" then
            calls += 1
        end
        if cut ~= nil and act ~= nil and calls == cut.call and when == cut.when then
            local now = act
            act = nil
            now()
        end
    end)
    local game = createCoinsGame(world, "job-a")
    local services = game.playerData.host.services -- the instance's: what bindPlayers reads
    local players = createPlayersPort(services.tasks.spawn)
    services.players = players.port
    bindPlayers(game.playerData, MESSAGES)
    local held, mostHeld = 0, 0
    game.playerData.signals.loaded.connect(function()
        held += 1
        mostHeld = math.max(mostHeld, held)
    end)
    game.playerData.signals.released.connect(function()
        held -= 1
    end)
    game.playerData.signals.sessionLost.connect(function()
        held -= 1
    end)
    local stage: Stage = {
        world = memory,
        game = game,
        players = players,
        spawn = services.tasks.spawn,
        sentGone = 0,
    }
    act = function()
        -- PlayerRemoving of the old Player object and, for a rejoin, PlayerAdded of the new one
        -- in the same frame.
        players.leave(USER_ID)
        if cut ~= nil and cut.rejoins then
            players.join(USER_ID)
        end
    end

    story.prepare(stage)
    playing = true
    story.play(stage)
    memory.advance(SETTLE_SECONDS)
    playing = false
    local away: Away? = nil
    if not players.present(USER_ID) then
        -- The player is gone: what this server still holds for them, before they come back.
        local owner, balance = stored(memory)
        local before = memory.stored(STORE, KEY)
        memory.advance(SETTLE_SECONDS)
        away = {
            held = game.playerData.sessionOf(USER_ID) ~= nil,
            owner = owner,
            balance = balance,
            quiet = { before = before, after = memory.stored(STORE, KEY) },
        }
        players.join(USER_ID)
        memory.advance(SETTLE_SECONDS)
    end

    local session = game.playerData.sessionOf(USER_ID)
    local owner = stored(memory)
    local ending: Ending = {
        calls = calls,
        mostHeld = mostHeld,
        sentGone = stage.sentGone,
        away = away,
        held = session ~= nil,
        balance = game.balance(USER_ID),
        ownsKey = session ~= nil and owner == session.sessionId,
        kicks = #players.kicks,
        failures = memory.failures,
        ownerAfter = nil,
        storedAfter = nil,
        quiet = { before = nil, after = nil },
    }
    players.leave(USER_ID)
    memory.advance(SETTLE_SECONDS)
    ending.ownerAfter, ending.storedAfter = stored(memory)
    ending.quiet.before = memory.stored(STORE, KEY)
    memory.advance(SETTLE_SECONDS)
    ending.quiet.after = memory.stored(STORE, KEY)
    return ending
end

return function(spec: SpecTypes.Spec)
    for _, story in STORIES do
        spec.test(`{story.name}: the player leaves, or leaves and rejoins, at every step`, function(expect)
            local function check(at: string, ending: Ending)
                expect.equal(ending.failures, {}, `{at}: no thread raised`)
                expect.equal(ending.kicks, 0, `{at}: nobody was sent away`)
                expect.equal(ending.sentGone, 0, `{at}: nobody is teleported once they left`)
                local away = ending.away
                if away ~= nil then
                    expect.equal(away.held, false, `{at}: no session for a player who is gone`)
                    expect.equal(away.owner, nil, `{at}: no record left held while the player is away`)
                    -- A load cut before its first write leaves an empty key, which holds nothing to lose.
                    expect.equal(away.balance or 0, story.earned, `{at}: everything saved at the departure`)
                    expect.equal(
                        away.quiet.after,
                        away.quiet.before,
                        `{at}: nothing renews the record of a gone player`
                    )
                end
                expect.equal(ending.held, true, `{at}: no lost session`)
                expect.equal(ending.ownsKey, true, `{at}: the session the game holds owns the key`)
                expect.truthy(ending.mostHeld <= 1, `{at}: no double session ({ending.mostHeld} held at once)`)
                expect.equal(ending.balance, story.earned, `{at}: nothing lost`)
                expect.equal(ending.ownerAfter, nil, `{at}: no record left held`)
                expect.equal(ending.storedAfter, story.earned, `{at}: everything saved at the last departure`)
                expect.equal(ending.quiet.after, ending.quiet.before, `{at}: nothing writes once the player is gone`)
            end

            local whole = run(story, nil)
            expect.truthy(whole.calls >= 1, "the story makes at least one call to cut")
            check("no cut", whole)
            local function cutAt(call: number, when: TestingTypes.FailWhen, rejoins: boolean)
                local what = if rejoins then "leave and rejoin" else "leave"
                check(`{what} {when} call {call}`, run(story, { call = call, when = when, rejoins = rejoins }))
            end
            for call = 1, whole.calls do
                cutAt(call, "before", true)
                cutAt(call, "before", false)
                cutAt(call, "after", true)
                cutAt(call, "after", false)
            end
        end)
    end
end
