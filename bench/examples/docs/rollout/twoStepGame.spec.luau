-- The Deploying a format change page, played on the memory world: the build before the rename is
-- live and its pairs are switched on; the new build is published and writes the older pair, which
-- the older build still reads; once the tool switches on the pairs of the new build, it writes
-- its own.
local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local switchOnBuild = require("./switchOnBuild")
local twoStepGame = require("./twoStepGame")

local USER = 1234567890

type Gold = { gold: number }

-- A game object with the two services the tool asks for, over the world's stores.
local function fakeGame(world: Testing.MemoryWorld): unknown
    return {
        GetService = function(_: unknown, service: string): unknown
            if service == "RunService" then
                return {
                    IsStudio = function(_: unknown): boolean
                        return true
                    end,
                }
            end
            return {
                GetDataStore = function(_: unknown, store: string)
                    return {
                        UpdateAsync = function(_: unknown, key: string, transform: (unknown) -> unknown)
                            world.put(store, key, transform(world.stored(store, key)))
                        end,
                    }
                end,
            }
        end,
    }
end

-- The stored inventory of the player and its migration version.
local function field(value: unknown, name: string): unknown
    local fields = asTable(value)
    return if fields then fields[name] else nil
end

type Stored = { inventory: unknown, version: unknown }

local function stored(world: Testing.MemoryWorld, playerData: PlayerData.PlayerData): Stored
    local name = playerData.nameOf(USER)
    local record = world.stored(name.store, name.key)
    return {
        inventory = field(field(record, "data"), "inventory"),
        version = field(field(field(record, "meta"), "versions"), "inventory"),
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("the new build writes the older pair until the tool switches its own on", function(expect)
        local world = Testing.createMemoryWorld()
        local game = fakeGame(world)
        -- The build before the rename: the same instance and switches, the slice without its step.
        local previousServices = world.server("previous")
        previousServices.server.isStudio = true
        local previous = PlayerData.createPlayerData({
            services = previousServices,
            game = "mygame",
            dataVersion = 1,
            rollout = "twoStep",
        })
        local name =
            PlayerData.buildName({ game = "mygame", environment = "studio", dataVersion = 1 }, "switches", nil, true)
        PlayerData.createSwitches(previous, {
            read = function(): unknown
                return (previousServices.dataStores.getFresh(name.store, "switches"))
            end,
            clock = previousServices.clocks.clock,
            time = previousServices.clocks.time,
            spawn = previousServices.tasks.spawn,
            wait = previousServices.tasks.wait,
            warn = previousServices.report.warn,
            count = previousServices.report.count,
        })
        local gold = previous.slice<<Gold>>({ key = "inventory", default = { gold = 0 } })

        -- 1. The previous build is live: its pairs are switched on before the new build is published.
        switchOnBuild(game, previous)
        world.advance(31)
        local first = previous.loadAsync(USER)
        gold.update(USER, function(data)
            return { gold = data.gold + 5 }
        end)
        expect.equal(if first.ok then previous.releaseAsync(first.value) else "refused", "Saved")

        -- 2. The new build is published: it writes the pair of the previous build.
        local newServices = world.server("new")
        newServices.server.isStudio = true
        local new = twoStepGame(newServices)
        expect.equal(new.playerData.schema().inventory.switch, "schema.inventory.codec0.v1")
        local loaded = new.playerData.loadAsync(USER)
        new.inventory.update(USER, function(data)
            return { coins = data.coins + 1 }
        end)
        expect.equal(if loaded.ok then new.playerData.releaseAsync(loaded.value) else "refused", "Saved")
        expect.equal(stored(world, new.playerData), { inventory = { gold = 6 } }, "version 0, through the way back")
        local back = previous.loadAsync(USER)
        expect.equal(previous.read(USER, gold), { gold = 6 })
        expect.equal(if back.ok then previous.releaseAsync(back.value) else "refused", "Saved")

        -- 3. Every server runs the new build: the tool switches its pairs on, and it writes its own.
        switchOnBuild(game, new.playerData)
        world.advance(31)
        local again = new.playerData.loadAsync(USER)
        expect.equal(if again.ok then new.playerData.releaseAsync(again.value) else "refused", "Saved")
        expect.equal(stored(world, new.playerData), { inventory = { coins = 6 }, version = 1 })
        expect.equal(world.failures, {})
    end)
end
