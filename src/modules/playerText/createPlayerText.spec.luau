-- The player text module (requirement E11, design 25), on the simulated services with a fake
-- filter that takes half a second, as `TextService` takes some time: the record holds the raw text
-- and its author and never filtered text, a failed filter shows nothing, and the cache of a server
-- filters a text once per viewer.
local PlayerDataTypes = require("../../PlayerDataTypes")
local PlayerTextFormat = require("./PlayerTextFormat")
local PlayerTextTypes = require("./PlayerTextTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../../core/store/createPlayerData")
local createPlayerText = require("./createPlayerText")

local AUTHOR, VIEWER, OTHER = 1234567890, 2345678901, 3456789012
local STORE, KEY = "spec.player.test.v1", "u1234567890"
local FILTER_SECONDS = 0.5

type Calls = { filter: number, broadcast: number, forUser: number }

-- A filter that hides the word "darn", for everyone and for each viewer. `failing` makes the next
-- calls of that kind raise.
type Fake = { port: PlayerTextTypes.TextFilter, calls: Calls, failing: { [string]: boolean } }

local function createFake(wait: (seconds: number) -> number): Fake
    local calls: Calls = { filter = 0, broadcast = 0, forUser = 0 }
    local failing: { [string]: boolean } = {}
    local function hide(text: string): string
        return (string.gsub(text, "darn", "####"))
    end
    local port: PlayerTextTypes.TextFilter = {
        filter = function(text: string, author: number, _: PlayerTextTypes.FilterContext): PlayerTextTypes.FilteredText
            calls.filter += 1
            wait(FILTER_SECONDS)
            if failing.filter then
                error(`the filter is down for {author}`)
            end
            return {
                broadcast = function(): string
                    calls.broadcast += 1
                    if failing.broadcast then
                        error("broadcast failed")
                    end
                    return hide(text)
                end,
                forUser = function(viewer: number): string
                    calls.forUser += 1
                    if failing.forUser then
                        error(`no text for {viewer}`)
                    end
                    return hide(text)
                end,
            }
        end,
    }
    return { port = port, calls = calls, failing = failing }
end

type Setup = {
    world: TestingTypes.MemoryWorld,
    playerData: PlayerDataTypes.PlayerData,
    text: PlayerTextTypes.PlayerText,
    fake: Fake,
}

local function setup(config: { cacheSeconds: number?, maxEntries: number? }?): Setup
    local world = createMemoryWorld()
    local services = world.server("job-a")
    local playerData = createPlayerData(services, { game = "spec", dataVersion = 1, environment = "test" })
    local fake = createFake(services.tasks.wait)
    local text = createPlayerText(playerData, {
        filter = fake.port,
        cacheSeconds = if config then config.cacheSeconds else nil,
        maxEntries = if config then config.maxEntries else nil,
    })
    return { world = world, playerData = playerData, text = text, fake = fake }
end

-- Runs `showAsync` in a thread of its own, as a game's handler would; the result once it returned.
local function start(given: Setup, entry: PlayerTextTypes.Entry, viewer: number?): () -> (boolean, string?)
    local done, shown = false, nil
    local thread = coroutine.create(function()
        shown = given.text.showAsync(entry, viewer)
        done = true
    end)
    local ok, problem = coroutine.resume(thread)
    assert(ok, problem)
    return function(): (boolean, string?)
        return done, shown
    end
end

local function entryOf(given: Setup, text: string): PlayerTextTypes.Entry
    local made = given.text.entry(text, AUTHOR)
    assert(made.ok, "a valid entry")
    return made.value
end

return function(spec: SpecTypes.Spec)
    spec.test("the record holds the raw text and its author, never filtered text", function(expect)
        local s = setup()
        local none: PlayerTextTypes.Entry = { text = "", author = AUTHOR }
        local sign = s.playerData.slice({ key = "sign", default = none, validate = s.text.isEntry })
        expect.truthy(s.playerData.loadAsync(AUTHOR).ok)
        local written = entryOf(s, "darn this sign")
        expect.equal(
            s.playerData.update(AUTHOR, sign, function(): PlayerTextTypes.Entry?
                return written
            end).ok,
            true
        )
        local result = start(s, written, VIEWER)
        s.world.advance(1)
        expect.equal(select(2, result()), "#### this sign", "shown filtered")
        expect.equal(s.playerData.saveAsync(AUTHOR), "Saved")
        local record = asTable(s.world.stored(STORE, KEY))
        local data = if record then asTable(record.data) else nil
        expect.equal(if data then data.sign else nil, { text = "darn this sign", author = AUTHOR })
        expect.equal(s.playerData.read(AUTHOR, sign), written, "and in memory, the raw text too")
    end)

    spec.test("an entry is refused when it is not UTF-8, too long, or has no author", function(expect)
        local s = setup()
        local function reason(text: string, author: number): string?
            local made = s.text.entry(text, author)
            return if made.ok then nil else made.reason
        end
        expect.equal(reason("ok", AUTHOR), nil)
        expect.equal(reason("bad \xFF byte", AUTHOR), "Invalid")
        expect.equal(reason(string.rep("\u{E9}", PlayerTextFormat.MAX_LENGTH), AUTHOR), nil, "characters, not bytes")
        expect.equal(reason(string.rep("a", PlayerTextFormat.MAX_LENGTH + 1), AUTHOR), "TooLarge")
        expect.equal(reason("ok", 0), "Invalid")
        expect.equal(reason("ok", 1.5), "Invalid")
        expect.equal(s.text.isEntry({ text = "ok", author = AUTHOR }), true)
        expect.equal(s.text.isEntry({ text = "ok", author = AUTHOR, filtered = "ok" }), false)
        expect.equal(s.text.isEntry({ text = "\xC3", author = AUTHOR }), false)
    end)

    spec.test("a failed filter shows nothing, never the raw text, and is asked again later", function(expect)
        local s = setup()
        local written = entryOf(s, "darn")
        s.fake.failing.filter = true
        local result = start(s, written, nil)
        s.world.advance(1)
        local done, shown = result()
        expect.equal(done, true)
        expect.equal(shown, nil)
        expect.equal(s.text.show(written, nil), nil, "nothing while the failure is recent")
        expect.equal(s.world.counts["playerText.filterFailed"], 1)
        s.world.advance(1)
        expect.equal(s.fake.calls.filter, 1, "not asked again at once")
        s.fake.failing.filter = false
        s.world.advance(PlayerTextFormat.FAILURE_RETRY_SECONDS)
        expect.equal(s.text.show(written, nil), nil, "this call starts the filter again")
        s.world.advance(1)
        expect.equal(s.text.show(written, nil), "####")
        expect.equal(s.fake.calls.filter, 2)
    end)

    spec.test("a viewer whose call fails sees nothing; the others still see the text", function(expect)
        local s = setup()
        local written = entryOf(s, "darn")
        s.fake.failing.forUser = true
        local forViewer, forAll = start(s, written, VIEWER), start(s, written, nil)
        s.world.advance(1)
        expect.equal(select(2, forViewer()), nil)
        expect.equal(select(2, forAll()), "####")
    end)

    spec.test("the cache filters a text once, and asks each viewer's string once", function(expect)
        local s = setup()
        local written = entryOf(s, "darn it")
        local first, second, third = start(s, written, VIEWER), start(s, written, VIEWER), start(s, written, OTHER)
        s.world.advance(1)
        expect.equal({ select(2, first()) }, { "#### it" })
        expect.equal({ select(2, second()) }, { "#### it" })
        expect.equal({ select(2, third()) }, { "#### it" })
        expect.equal(s.fake.calls.filter, 1, "one FilterStringAsync for three shows in flight at once")
        expect.equal(s.fake.calls.forUser, 2, "one call per viewer")
        expect.equal(s.text.show(written, VIEWER), "#### it", "found in the cache, without waiting")
        expect.equal(s.fake.calls.forUser, 2)
    end)

    spec.test("show never waits: nil at first, the text once the filter answered", function(expect)
        local s = setup()
        local written = entryOf(s, "hello")
        expect.equal(s.text.show(written, VIEWER), nil)
        expect.equal(s.text.show(written, VIEWER), nil, "still running: not started twice")
        s.world.advance(1)
        expect.equal(s.text.show(written, VIEWER), "hello")
        expect.equal(s.fake.calls.filter, 1)
    end)

    spec.test("a cached text expires, so a change of the filter reaches a long-lived server", function(expect)
        local s = setup({ cacheSeconds = 60 })
        local written = entryOf(s, "hello")
        s.text.show(written, nil)
        s.world.advance(1)
        expect.equal(s.text.show(written, nil), "hello")
        s.world.advance(60)
        expect.equal(s.text.show(written, nil), nil, "expired: filtered again")
        s.world.advance(1)
        expect.equal(s.text.show(written, nil), "hello")
        expect.equal(s.fake.calls.filter, 2)
    end)

    spec.test("the cache is bounded: the oldest text goes first", function(expect)
        local s = setup({ maxEntries = 2 })
        local texts = { entryOf(s, "one"), entryOf(s, "two"), entryOf(s, "three") }
        for _, written in texts do
            s.text.show(written, nil)
            s.world.advance(1)
        end
        expect.equal(s.fake.calls.filter, 3)
        expect.equal(s.text.show(texts[3], nil), "three")
        expect.equal(s.text.show(texts[1], nil), nil, "dropped: filtered again")
        s.world.advance(1)
        expect.equal(s.fake.calls.filter, 4)
    end)
end
