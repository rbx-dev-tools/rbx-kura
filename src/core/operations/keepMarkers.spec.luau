-- The markers of a record (requirement A26, design 31.7): an operation that declares a marker is
-- applied once per record, across saves, servers and visits; a second application is refused with
-- "Duplicate" and changes nothing, and so is one that repeats a marker inside one `applyAll`.
local MarkerFormat = require("./MarkerFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")

local USER_ID = 1234567890

type CoinsGame = createCoinsGame.CoinsGame

-- The starter pack, once per record, and a code, once per record and per code.
local function declareGrants(game: CoinsGame)
    local starter = game.coins.action({
        name = "Coins.starter",
        marker = function(): string
            return "Starter"
        end,
        run = function(data)
            return { balance = data.balance + 100 }, data.balance + 100
        end,
    })
    local redeem = game.coins.operation({
        name = "Coins.redeem",
        marker = function(code: string): string
            return `Code.{code}`
        end,
        run = function(data, _code: string)
            return { balance = data.balance + 10 }, data.balance + 10
        end,
    })
    return starter, redeem
end

return function(spec: SpecTypes.Spec)
    spec.test("a marked grant applies once, and the second is refused with its name", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local starter, redeem = declareGrants(game)
        expect.truthy(game.store.loadAsync(USER_ID).ok, "loaded")
        expect.equal(game.store.apply(USER_ID, starter), { ok = true, value = 100, data = { balance = 100 } })
        expect.equal(game.store.apply(USER_ID, starter), { ok = false, reason = "Duplicate", detail = "Starter" })
        expect.truthy(game.store.apply(USER_ID, redeem, "SUMMER").ok, "a code")
        expect.truthy(game.store.apply(USER_ID, redeem, "WINTER").ok, "another code")
        local again = game.store.apply(USER_ID, redeem, "SUMMER")
        expect.equal(again, { ok = false, reason = "Duplicate", detail = "Code.SUMMER" })
        expect.equal(game.balance(USER_ID), 120, "nothing changed by a refusal")
        expect.equal(world.failures, {})
    end)

    spec.test("past MAX_MARKERS a new marker is refused with TooMany and the grant is not given", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local _, redeem = declareGrants(game)
        expect.truthy(game.store.loadAsync(USER_ID).ok, "loaded")
        for index = 1, MarkerFormat.MAX_MARKERS do
            expect.truthy(game.store.apply(USER_ID, redeem, `C{index}`).ok, "under the bound")
        end
        local over = game.store.apply(USER_ID, redeem, "ONEMORE")
        expect.equal(over, { ok = false, reason = "TooMany", detail = "Code.ONEMORE" })
        expect.equal(game.balance(USER_ID), 10 * MarkerFormat.MAX_MARKERS, "the refused grant gave nothing")
        local again = game.store.apply(USER_ID, redeem, "C1")
        expect.equal(again, { ok = false, reason = "Duplicate", detail = "Code.C1" }, "a kept one is still refused")
        expect.equal(world.failures, {})
    end)

    spec.test("the markers are saved with the grant, and hold on another server", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local starter = declareGrants(game)
        local loaded = game.store.loadAsync(USER_ID)
        assert(loaded.ok, "loaded")
        expect.truthy(game.store.apply(USER_ID, starter).ok, "granted")
        expect.equal(game.store.releaseAsync(loaded.value), "Saved")
        local name = game.store.nameOf(USER_ID)
        local record = asTable(world.stored(name.store, name.key))
        local meta = if record ~= nil then asTable(record.meta) else nil
        local markers = if meta ~= nil then asTable(meta[MarkerFormat.ZONE]) else nil
        expect.equal(
            type(if markers ~= nil then markers.Starter else nil),
            "number",
            "the marker is kept, with its time"
        )

        local next = createCoinsGame(world, "job-b")
        local nextStarter = declareGrants(next)
        expect.truthy(next.store.loadAsync(USER_ID).ok, "loaded on another server")
        local refused = next.store.apply(USER_ID, nextStarter)
        expect.equal(refused, { ok = false, reason = "Duplicate", detail = "Starter" })
        expect.equal(next.balance(USER_ID), 100)
    end)

    spec.test("a server that declares no marker keeps the markers it loaded", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local starter = declareGrants(game)
        local loaded = game.store.loadAsync(USER_ID)
        assert(loaded.ok, "loaded")
        game.store.apply(USER_ID, starter)
        game.store.releaseAsync(loaded.value)

        local plain = createCoinsGame(world, "job-b")
        local held = plain.store.loadAsync(USER_ID)
        assert(held.ok, "loaded by a build with no marker")
        plain.store.apply(USER_ID, plain.earn, 1)
        expect.equal(plain.store.releaseAsync(held.value), "Saved")

        local later = createCoinsGame(world, "job-c")
        local laterStarter = declareGrants(later)
        expect.truthy(later.store.loadAsync(USER_ID).ok, "loaded")
        expect.equal(later.store.apply(USER_ID, laterStarter).ok, false, "the marker survived")
    end)

    spec.test("a marker twice in one applyAll refuses the step that repeats it", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        local _, redeem = declareGrants(game)
        expect.truthy(game.store.loadAsync(USER_ID).ok, "loaded")
        local result = game.store.applyAll({
            game.store.step(USER_ID, redeem, "A"),
            game.store.step(USER_ID, redeem, "A"),
        })
        expect.equal(result.ok, false)
        if not result.ok then
            expect.equal(result.reason, "Duplicate")
            expect.equal(
                result.step,
                { index = 2, operation = "Coins.redeem", slice = "coins", cause = { kind = "rule" } }
            )
        end
        expect.equal(game.balance(USER_ID), 0, "all or nothing")
        expect.truthy(game.store.apply(USER_ID, redeem, "A").ok, "nothing was marked")
    end)

    spec.test("a marker that is not a name is a raise, and declarations of a marker are checked", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local blank = game.coins.action({
            name = "Coins.blank",
            marker = function(): string
                return ""
            end,
            run = function(data)
                return data, nil
            end,
        })
        expect.truthy(game.store.loadAsync(USER_ID).ok, "loaded")
        local refused = game.store.apply(USER_ID, blank)
        expect.equal(if refused.ok then nil else refused.reason, "Raised")
        expect.equal(#world.failures, 1, "reported")
        local late = createCoinsGame(createMemoryWorld(), "job-a")
        late.store.loadAsync(USER_ID)
        local message = expect.fails(function()
            late.coins.action({
                name = "Coins.late",
                marker = function(): string
                    return "Late"
                end,
                run = function(data)
                    return data, nil
                end,
            })
        end)
        expect.equal(
            message,
            'the operation "Coins.late" is the first to declare a marker, after the first load: declare it before'
        )
        local unlocked = createStore({ services = world.server("job-u"), storeName = "spec", mode = "unlocked" })
        local settings = unlocked.slice({ key = "settings", default = { music = true } })
        expect.fails(function()
            settings.action({
                name = "Settings.once",
                marker = function(): string
                    return "Once"
                end,
                run = function(data)
                    return data, nil
                end,
            })
        end, "an unlocked instance keeps no marker")
    end)
end
