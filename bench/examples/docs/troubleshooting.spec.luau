-- Makes each mistake of the troubleshooting page and checks that the page quotes what the library
-- says: a message that changes fails here.
local PlayerData = require("../../../src")
local SpecTypes = require("../../spec/SpecTypes")
local Testing = require("../../../src/testing")
local fs = require("@lune/fs")
local renameSlice = require("./troubleshooting/renameSlice")

local PAGE = "docs/guides/troubleshooting.md"
local USER = 1234567890

-- An instance with a slice of coins, loaded when `load` says so.
local function start(load: boolean)
    local world = Testing.createMemoryWorld()
    local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)
    if load then
        assert(playerData.loadAsync(USER).ok, "loaded")
    end
    return world, playerData, coins
end

-- What a raised error says, without the place the runner puts before it.
local function quoted(message: string): string
    local line = string.match(message, "^[^\n]*") or message
    return string.match(line, "^.-:%d+: (.*)$") or line
end

local function pageHolds(text: string): boolean
    return string.find(fs.readFile(PAGE), text, 1, true) ~= nil
end

return function(spec: SpecTypes.Spec)
    local function expectQuoted(expect: SpecTypes.Expect, message: string)
        expect.truthy(pageHolds(message), `{PAGE} does not quote: {message}`)
    end

    spec.test("1, 7: a change in place, and an update that takes value away", function(expect)
        local _, playerData, coins = start(true)
        local held = playerData.read(USER, coins)
        local frozen = expect.fails(function()
            if held ~= nil then
                held.balance += 1
            end
        end)
        expectQuoted(expect, quoted(frozen))
        coins.update(USER, function()
            return { balance = 5 }
        end)
        local lowered = expect.fails(function()
            coins.update(USER, function()
                return { balance = 1 }
            end)
        end)
        expectQuoted(expect, quoted(lowered))
    end)

    spec.test("3: a renamed slice keeps its data, and a new player starts from the default", function(expect)
        local world = Testing.createMemoryWorld()
        local before = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local setting = before.slice({ key = "setting", default = { music = true } })
        local session = before.loadAsync(USER)
        setting.update(USER, function()
            return { music = false }
        end)
        if session.ok then
            before.releaseAsync(session.value)
        end
        local after = PlayerData.createPlayerData({ services = world.server("b"), game = "docs", dataVersion = 1 })
        local settings = renameSlice(after)
        expect.truthy(after.loadAsync(USER).ok)
        expect.equal(after.read(USER, settings), { music = false })
        expect.truthy(after.loadAsync(USER + 1).ok)
        expect.equal(after.read(USER + 1, settings), { music = true })
        expect.equal(world.failures, {})

        local misspelt = PlayerData.createPlayerData({ services = world.server("c"), game = "docs", dataVersion = 1 })
        misspelt.slice({
            key = "settings",
            default = { music = true },
            migrations = {
                {
                    reads = { settng = "retired" },
                    move = function(_, sources)
                        return sources.settng
                    end,
                },
            },
        })
        local refused = expect.fails(function()
            misspelt.loadAsync(USER + 2)
        end)
        expectQuoted(expect, string.match(quoted(refused), "^(.-) %(declared at") or quoted(refused))
    end)

    spec.test("2, 8: an operation that waits, and one that is not pure", function(expect)
        local world, playerData, coins = start(true)
        local slow = coins.operation({
            name = "Coins.slow",
            run = function(data, _: nil)
                coroutine.yield()
                return data, nil
            end,
        })
        local runs = 0
        local roll = coins.operation({
            name = "Coins.roll",
            run = function(_data, _: nil)
                runs += 1
                return { balance = runs }, nil
            end,
        })
        local waited = playerData.apply(USER, slow, nil)
        expect.equal(if waited.ok then nil else waited.reason, "Yielded")
        expectQuoted(expect, quoted(world.failures[1] or ""))
        local impure = expect.fails(function()
            playerData.apply(USER, roll, nil)
        end)
        expectQuoted(expect, quoted(impure))
    end)

    spec.test("4: an unknown option, a misspelt field and a value of the wrong kind", function(expect)
        local world, playerData = start(false)
        -- The casts below hand over declarations the types refuse: the instance checks them at run
        -- time, which is what this test is about.
        local unknown = expect.fails(function()
            local config: { [string]: unknown } =
                { services = world.server("b"), game = "docs", dataVersion = 1, freezeValue = true }
            PlayerData.createPlayerData((config :: unknown) :: PlayerData.Config)
        end)
        expectQuoted(expect, quoted(unknown))
        local misspelt = expect.fails(function()
            local definition: { [string]: unknown } = { kye = "x", default = 1 }
            playerData.slice((definition :: unknown) :: PlayerData.SliceDefinition<number>)
        end)
        expectQuoted(expect, string.match(quoted(misspelt), "^(.-);") or misspelt)
        local kind = expect.fails(function()
            local definition: { [string]: unknown } = { key = "x", default = 1, writes = "cloned" }
            playerData.slice((definition :: unknown) :: PlayerData.SliceDefinition<number>)
        end)
        expectQuoted(expect, quoted(kind))
    end)

    spec.test("5, 6, 9: too large, not loaded, and a module created after a load", function(expect)
        local _, playerData, coins = start(false)
        local bag = playerData.slice({ key = "bag", default = { text = "" }, maxBytes = 40 })
        local nobody = coins.update(USER, function(data)
            return data
        end)
        expect.equal(if nobody.ok then nil else nobody.reason, "NotLoaded")
        expect.truthy(playerData.loadAsync(USER).ok)
        local big = bag.update(USER, function()
            return { text = string.rep("a", 100) }
        end)
        expect.equal(if big.ok then nil else big.reason, "TooLarge")
        expectQuoted(expect, tostring(if big.ok then nil else big.detail))
        local late = expect.fails(function()
            PlayerData.createReceipts(playerData)
        end)
        expectQuoted(expect, quoted(late))
    end)

    spec.test("10: with the data stores down a load times out and nothing is printed", function(expect)
        local world, playerData = start(false)
        world.setOutage(true)
        local reason: PlayerData.Reason? = nil
        coroutine.wrap(function()
            local loaded = playerData.loadAsync(USER)
            if not loaded.ok then
                reason = loaded.reason
            end
        end)()
        world.advance(120)
        expect.equal(reason, "Timeout")
        expect.equal(world.warnings, {})
        expect.equal(world.failures, {})
    end)

    spec.test("the other messages that raise", function(expect)
        local world, playerData, coins = start(false)
        local function declaredTwice(declare: () -> ()): string
            local message = expect.fails(declare)
            return string.match(quoted(message), "^(.- is declared twice)") or message
        end
        expectQuoted(
            expect,
            declaredTwice(function()
                playerData.slice({ key = "coins", default = { balance = 0 } })
            end)
        )
        local function declareEarn()
            coins.operation({
                name = "Coins.earn",
                run = function(data, _: nil)
                    return data, nil
                end,
            })
        end
        declareEarn()
        expectQuoted(expect, declaredTwice(declareEarn))
        local elsewhere = PlayerData.createPlayerData({ services = world.server("b"), game = "docs", dataVersion = 1 })
        local foreign = expect.fails(function()
            elsewhere.read(USER, coins)
            assert(elsewhere.loadAsync(USER + 1).ok, "loaded")
            elsewhere.read(USER + 1, coins)
        end)
        expectQuoted(expect, quoted(foreign))
        expect.truthy(playerData.loadAsync(USER).ok)
        expectQuoted(
            expect,
            quoted(expect.fails(function()
                coins.total("late", function()
                    return 0
                end)
            end))
        )
        local lateSlice = expect.fails(function()
            playerData.slice({ key = "pets", default = { count = 0 } })
        end)
        expectQuoted(expect, string.match(lateSlice, '(late slice: "pets" at )') or lateSlice)
        expectQuoted(expect, string.match(lateSlice, "( is declared after the first load, of %d+ at )") or lateSlice)
        local negative = expect.fails(function()
            playerData.loadAsync(-1)
        end)
        expectQuoted(expect, quoted(negative))
        local studio = world.server("c")
        studio.server.isStudio = true
        local production = expect.fails(function()
            PlayerData.createPlayerData({
                services = studio,
                game = "docs",
                dataVersion = 1,
                environment = "production",
            })
        end)
        expectQuoted(expect, string.match(quoted(production), "^(.-):") or production)
    end)
end
