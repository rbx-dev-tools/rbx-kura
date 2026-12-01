-- Control at the level of an instance (requirements C2 to C4): unknown names refused where they
-- are given, the development checks still firing in Studio and tests when an option turns them
-- off, and a slice that declares value refused in an `unlocked` instance.
local ControlTypes = require("../control/ControlTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("./createPlayerData")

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
            local playerData = createPlayerData(services, {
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
            expect.equal(#world.warnings, if checked then 2 else 0, `{environment}: one warning per option`)
        end
    end)

    spec.test("an unknown name is refused on the instance, a slice and an operation", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job-a")
        local config: { [string]: unknown } = { game = "spec", dataVersion = 1, freezeValue = false }
        local wrong = expect.fails(function()
            createPlayerData(services, (config :: unknown) :: any) -- any: a typo the type of Config refuses
        end)
        expect.truthy(string.find(wrong, '"freezeValue"', 1, true) ~= nil, wrong)
        local playerData = createPlayerData(services, { game = "spec", dataVersion = 1 })
        local slice: { [string]: unknown } = { key = "coins", default = { balance = 0 }, maxbytes = 10 }
        local refused = expect.fails(function()
            playerData.slice((slice :: unknown) :: any) -- any: a typo the type of a slice refuses
        end)
        expect.truthy(string.find(refused, '"maxbytes"', 1, true) ~= nil, refused)
    end)

    spec.test("an unlocked instance refuses a total or uniques declared on a slice", function(expect)
        local world = createMemoryWorld()
        local playerData =
            createPlayerData(world.server("job-a"), { game = "spec", dataVersion = 1, mode = "unlocked" })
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
        local playerData = createPlayerData(world.server("job-a"), { game = "spec", dataVersion = 1 })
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
end
