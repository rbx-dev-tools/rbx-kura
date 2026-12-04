local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local seeProblems = require("./seeProblems")

local USER, OTHER = 1234567890, 1234567891

type Post = { url: string, body: string }

-- The globals the recipe reads, over the world's services: an HttpService that keeps each post,
-- and a `task` whose threads run on the world's clock.
local function fakeRoblox(services: Kura.Services, posts: { Post })
    local http = {
        PostAsync = function(_: unknown, url: string, body: string): string
            table.insert(posts, { url = url, body = body })
            return "ok"
        end,
        JSONEncode = function(_: unknown, value: { content: string }): string
            return `\{"content":"{value.content}"\}`
        end,
    }
    local game = {
        GetService = function(_: unknown, name: string): unknown
            assert(name == "HttpService", name)
            return http
        end,
    }
    local task = {
        spawn = function(fn: () -> ())
            services.tasks.spawn(fn)
        end,
        delay = function(seconds: number, fn: () -> ())
            services.tasks.delay(seconds, fn)
        end,
    }
    return game, task
end

return function(spec: SpecTypes.Spec)
    spec.test("each problem reaches the webhook, ten a minute at most, then one line says so", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        declareCoins(store)
        local posts: { Post } = {}
        local game, task = fakeRoblox(services, posts)
        local time = 120
        seeProblems(store, game, task, function(): number
            return time
        end)
        assert(store.loadAsync(USER).ok, "loaded")
        local name = store.nameOf(USER)

        world.failNext("UpdateAsync", name.key, "before")
        expect.equal(store.saveAsync(USER), "Unknown")
        expect.equal(#posts, 1)
        expect.equal(posts[1].url, "https://example.com/your-webhook")
        local head = `\{"content":"SaveUnknown docs/{name.key} on a: the save may have landed`
        expect.equal(string.find(posts[1].body, head, 1, true), 1, posts[1].body)

        -- A burst: the saves of twelve more players fail in the same minute.
        for player = OTHER, OTHER + 11 do
            assert(store.loadAsync(player).ok, "loaded")
            world.failNext("UpdateAsync", store.nameOf(player).key, "before")
            store.saveAsync(player)
        end
        expect.truthy(#world.warnings > 12, "every problem is in the console")
        expect.equal(#posts, 11, "ten problems, then the line that says the rest is in the console")
        expect.truthy(string.find(posts[11].body, "more problems this minute", 1, true) ~= nil, posts[11].body)

        -- The next minute sends again (a save of the first player lands, so its next failure is a
        -- new problem: a streak of failures of one record is told once).
        time += 60
        expect.equal(store.saveAsync(USER), "Saved")
        world.failNext("UpdateAsync", name.key, "before")
        store.saveAsync(USER)
        expect.equal(#posts, 12)
        expect.equal(world.failures, {})
    end)

    spec.test("one player is traced for a while, and nobody else", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        declareCoins(store)
        local game, task = fakeRoblox(services, {})
        local recipe = seeProblems(store, game, task, function(): number
            return os.time()
        end)
        assert(store.loadAsync(USER).ok and store.loadAsync(OTHER).ok, "loaded")
        recipe.tracePlayer(USER, 10)
        store.saveAsync(USER)
        store.saveAsync(OTHER)
        world.advance(1)
        local traced: { [number | string]: boolean } = {}
        for _, event in world.logs do
            if event.level == "debug" and event.user ~= nil then
                traced[event.user] = true
            end
        end
        expect.equal(traced[USER], true, "the traced player")
        expect.equal(traced[OTHER], nil, "and nobody else")

        local before = #world.logs
        world.advance(10 * 60)
        local after = #world.logs
        store.saveAsync(USER)
        world.advance(1)
        expect.equal(#world.logs, after, "off again after ten minutes")
        expect.truthy(after > before, "traced until then")
        expect.equal(world.failures, {})
    end)
end
