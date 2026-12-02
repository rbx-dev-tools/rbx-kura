-- Control at the level of an instance (requirements C2 to C4): unknown names refused where they
-- are given, the development checks still firing in Studio and tests when an option turns them
-- off, and a slice that declares value refused in an `unlocked` instance.
local ControlTypes = require("../control/ControlTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("./createPlayerData")
local startInstance = require("../../../bench/spec/startInstance")

type Coins = { balance: number }

local USER = 1234567890

local function balanceOf(data: Coins): number
    return data.balance
end

return function(spec: SpecTypes.Spec)
    spec.test("each development check turned off still fires in Studio and in the test world", function(expect)
        local environments: { ControlTypes.Environment } = { "studio", "test", "live" }
        for _, environment in environments do
            local world = createMemoryWorld()
            local services = world.server(`job-{environment}`)
            services.server.isStudio = environment == "studio"
            services.server.testWorld = if environment == "test" then true else nil
            local playerData = createPlayerData({
                services = services,
                game = "spec",
                dataVersion = 1,
                environment = "test",
                freezeValues = false,
                strictUpdates = false,
            })
            local empty: Coins = { balance = 0 }
            local coins = playerData.slice({ key = "coins", default = empty })
            coins.total("coins", balanceOf)
            local earn = coins.operation({
                name = "Coins.earn",
                run = function(data: Coins, amount: number): (Coins?, number)
                    return { balance = data.balance + amount }, amount
                end,
            })
            playerData.loadAsync(USER)
            playerData.apply(USER, earn, 10)
            local held = playerData.read(USER, coins)
            local changedInPlace = pcall(function()
                if held ~= nil then
                    held.balance = 99
                end
            end)
            local lowered = pcall(coins.update, USER, function(_: Coins): Coins?
                return { balance = 1 }
            end)
            local checked = environment ~= "live"
            expect.equal(changedInPlace, not checked, `{environment}: a read value changed in place`)
            expect.equal(lowered, not checked, `{environment}: an update that lowers a total`)
            -- Live: no option warning, but the update that lowered a total is warned of (A3).
            expect.equal(#world.warnings, if checked then 2 else 1, `{environment}: one warning per option`)
        end
    end)

    spec.test("an unknown name is refused on the instance, a slice and an operation", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job-a")
        local config: { [string]: unknown } =
            { services = services, game = "spec", dataVersion = 1, freezeValue = false }
        local wrong = expect.fails(function()
            createPlayerData((config :: unknown) :: any) -- any: a typo the type of Config refuses
        end)
        expect.truthy(string.find(wrong, '"freezeValue"', 1, true) ~= nil, wrong)
        local playerData = createPlayerData({ services = services, game = "spec", dataVersion = 1 })
        local slice: { [string]: unknown } = { key = "coins", default = { balance = 0 }, maxbytes = 10 }
        local refused = expect.fails(function()
            playerData.slice((slice :: unknown) :: any) -- any: a typo the type of a slice refuses
        end)
        expect.truthy(string.find(refused, '"maxbytes"', 1, true) ~= nil, refused)
    end)

    spec.test("an unlocked instance refuses a total or uniques declared on a slice", function(expect)
        local world = createMemoryWorld()
        local playerData =
            createPlayerData({ services = world.server("job-a"), game = "spec", dataVersion = 1, mode = "unlocked" })
        local empty: Coins = { balance = 0 }
        local coins = playerData.slice({ key = "coins", default = empty })
        local message = expect.fails(function()
            coins.total("coins", balanceOf)
        end)
        expect.truthy(string.find(message, "unlocked", 1, true) ~= nil, message)
        local unique = expect.fails(function()
            coins.uniques(function(_)
                return {}
            end)
        end)
        expect.truthy(string.find(unique, "unlocked", 1, true) ~= nil, unique)
        local settings = playerData.slice({ key = "settings", default = { music = true } })
        expect.equal(settings.key, "settings", "a slice with no value is accepted")
    end)

    spec.test("a slice and the zone of a plug-in never share a name, in either order", function(expect)
        local world = createMemoryWorld()
        local playerData = createPlayerData({ services = world.server("job-a"), game = "spec", dataVersion = 1 })
        playerData.host.register({
            name = "spec-mail",
            zones = { "mail" },
            merge = function(_: string, stored: unknown, _: unknown, _: PlayerDataTypes.SaveContext): unknown
                return stored
            end,
        })
        local slice = expect.fails(function()
            playerData.slice({ key = "mail", default = { count = 0 } })
        end)
        expect.truthy(string.find(slice, 'zone "mail" of the plug-in "spec-mail"', 1, true) ~= nil, slice)
        playerData.slice({ key = "notes", default = { count = 0 } })
        local zone = expect.fails(function()
            playerData.host.register({
                name = "spec-notes",
                zones = { "notes" },
                merge = function(_: string, stored: unknown, _: unknown, _: PlayerDataTypes.SaveContext): unknown
                    return stored
                end,
            })
        end)
        expect.truthy(string.find(zone, "is the key of the slice declared at", 1, true) ~= nil, zone)
    end)

    spec.test(
        "the double run, the replay check and yield detection turned off still fire in Studio and tests",
        function(expect)
            local environments: { ControlTypes.Environment } = { "studio", "test", "live" }
            for _, environment in environments do
                local options: { [string]: unknown } = { doubleRun = false, replayCheck = false, detectYields = false }
                -- Rebuilt as a literal: the old solver widens the loop variable to a string.
                local where: ControlTypes.Environment = if environment == "studio"
                    then "studio"
                    elseif environment == "test" then "test"
                    else "live"
                local started = startInstance(where, options)
                local playerData = started.playerData
                local empty: Coins = { balance = 0 }
                local coins = playerData.slice({ key = "coins", default = empty })
                local calls, bonus = 0, 1
                local impure = coins.operation({
                    name = "Coins.impure",
                    run = function(data: Coins, amount: number): (Coins?, nil)
                        calls += 1
                        return { balance = data.balance + amount + calls }, nil
                    end,
                })
                local outside = coins.operation({
                    name = "Coins.outside",
                    run = function(data: Coins, amount: number): (Coins?, nil)
                        return { balance = data.balance + amount * bonus }, nil
                    end,
                })
                playerData.loadAsync(USER)
                local checked = environment ~= "live"

                local doubleRan = not pcall(playerData.apply, USER, impure, 1)
                expect.equal(doubleRan, checked, `{environment}: the double run`)

                playerData.saveAsync(USER)
                local before = #started.world.failures
                playerData.apply(USER, outside, 10)
                bonus = 2
                playerData.saveAsync(USER)
                local replayed = #started.world.failures > before
                expect.equal(replayed, checked, `{environment}: the replay check`)

                if checked then
                    -- In production the yield is not checked: the edit would suspend this test.
                    local yielded = coins.update(USER, function(data: Coins): Coins?
                        coroutine.yield()
                        return { balance = data.balance + 1 }
                    end)
                    expect.equal(
                        if yielded.ok then nil else yielded.reason,
                        "Yielded",
                        `{environment}: yield detection`
                    )
                end
                expect.equal(#started.world.warnings, if checked then 3 else 0, `{environment}: one warning per option`)
            end
        end
    )

    spec.test(
        "a plain update that lowers a total on a live server is applied, counted and warned once",
        function(expect)
            local started = startInstance("live", nil)
            local playerData = started.playerData
            local start: Coins = { balance = 50 }
            local coins = playerData.slice({ key = "coins", default = start })
            coins.total("coins", balanceOf)
            playerData.loadAsync(USER)
            for round = 1, 2 do
                local lowered = coins.update(USER, function(data: Coins): Coins?
                    return { balance = data.balance - 10 }
                end)
                expect.equal(lowered.ok, true, `round {round}: applied in production`)
                expect.equal(started.world.counts["update.loweredTotal"], round, "counted each time")
            end
            expect.equal(playerData.read(USER, coins), { balance = 30 })
            local warned = 0
            for _, warning in started.world.warnings do
                if string.find(warning, 'slice "coins" lowered the total "coins"', 1, true) ~= nil then
                    warned += 1
                end
            end
            expect.equal(warned, 1, "warned once per slice")
        end
    )
end
