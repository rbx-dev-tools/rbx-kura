-- Requirement A18, Studio without access to the data stores (design 29.2), through
-- `createPlayerData`: a refused probe in Studio selects memory stores and says so once; the same
-- answer on a live server selects nothing; an outage in Studio is no fallback; `roblox` and
-- `memory` are obeyed; the choice never changes afterwards, and a load waits for it.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("./ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")
local createStoragePort = require("./createStoragePort")

type Coins = { balance: number }

local USER = 1234567890
-- The text a read raises in Studio with Studio API access off (requirements, section 0).
local REFUSED =
    "502: API Services rejected request with error. Error code: 7 Reason: Studio access to APIs is not allowed."
local OUTAGE = "502: API Services rejected request with error. HTTP 500 (Internal Server Error)"

-- What the data stores of one server answer: every call raises `refusing` while it is set, and
-- the reads are counted. A read may be held `holdSeconds` before it answers.
type Port = {
    services: ServiceTypes.Services,
    refusing: string?,
    reads: number,
    holdSeconds: number,
}

local function serverOf(world: TestingTypes.MemoryWorld, jobId: string, where: "studio" | "live"): Port
    local services = world.server(jobId)
    local inner = services.dataStores
    local port: Port = { services = services, refusing = REFUSED, reads = 0, holdSeconds = 0 }
    local function check()
        local refusing = port.refusing
        if refusing ~= nil then
            error(refusing, 0)
        end
    end
    services.dataStores = {
        get = function(name: string): ServiceTypes.DataStore
            local store = inner.get(name)
            return {
                UpdateAsync = function(
                    _,
                    key: string,
                    transform: ServiceTypes.Transform
                ): (unknown, ServiceTypes.KeyInfo?)
                    check()
                    return store:UpdateAsync(key, transform)
                end,
                SetAsync = function(_, key: string, value: unknown): string
                    check()
                    return store:SetAsync(key, value)
                end,
            }
        end,
        getFresh = function(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
            port.reads += 1
            if port.holdSeconds > 0 then
                services.tasks.wait(port.holdSeconds)
            end
            check()
            return inner.getFresh(name, key)
        end,
    }
    if where == "studio" then
        services.server.isStudio = true
    else
        services.server.testWorld = nil
    end
    return port
end

local function start(
    port: Port,
    storage: ("auto" | "roblox" | "memory")?
): (PlayerDataTypes.PlayerData, PlayerDataTypes.Slice<Coins>)
    local playerData = createPlayerData({ services = port.services, game = "spec", dataVersion = 1, storage = storage })
    return playerData, playerData.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
end

local function memoryWarnings(world: TestingTypes.MemoryWorld): number
    local count = 0
    for _, warning in world.warnings do
        if string.find(warning, "memory stores in use", 1, true) ~= nil then
            count += 1
        end
    end
    return count
end

local function storageEvents(world: TestingTypes.MemoryWorld): { ServiceTypes.LogEvent }
    local events: { ServiceTypes.LogEvent } = {}
    for _, event in world.logs do
        if event.step == "storage" then
            table.insert(events, event)
        end
    end
    return events
end

return function(spec: SpecTypes.Spec)
    spec.test("in Studio, a probe that says there is no access selects memory, once and for good", function(expect)
        local world = createMemoryWorld()
        local port = serverOf(world, "studio-1", "studio")
        local playerData, coins = start(port, nil)
        expect.equal(port.reads, 1, "one probing read")
        expect.equal(playerData.storage(), "memory")
        expect.equal(memoryWarnings(world), 1, "announced once")
        expect.truthy(
            string.find(world.warnings[#world.warnings], "Studio API access is off", 1, true) ~= nil,
            "the warning names the cause"
        )
        world.advance(0)
        local events = storageEvents(world)
        expect.equal(#events, 1, "one event of the log")
        expect.equal(events[1] and events[1].level, "info")

        expect.truthy(playerData.loadAsync(USER).ok, "the load runs on memory stores")
        expect.truthy(coins.update(USER, function(data)
            return { balance = data.balance + 5 }
        end).ok)
        expect.equal(playerData.saveAsync(USER), "Saved")
        local name = playerData.nameOf(USER)
        expect.equal(world.stored(name.store, name.key), nil, "nothing reached Roblox's data stores")

        -- Access comes back: the choice does not change, and the record stays in memory.
        port.refusing = nil
        expect.equal(playerData.storage(), "memory")
        expect.equal(playerData.saveAsync(USER), "Saved")
        expect.equal(world.stored(name.store, name.key), nil, "still nothing written there")
        expect.equal(port.reads, 1, "no second probe")
        expect.equal(memoryWarnings(world), 1)
    end)

    spec.test("on a live server the same answer selects nothing, and the load fails", function(expect)
        local world = createMemoryWorld()
        local port = serverOf(world, "live-1", "live")
        local playerData = start(port, nil)
        expect.equal(port.reads, 0, "no probe")
        expect.equal(playerData.storage(), "roblox")
        local result: PlayerDataTypes.Result<PlayerDataTypes.Session>? = nil
        port.services.tasks.spawn(function()
            result = playerData.loadAsync(USER)
        end)
        world.advance(200)
        local answered = result
        expect.truthy(answered ~= nil and not answered.ok, "the load failed")
        expect.equal(memoryWarnings(world), 0)
        expect.equal(#storageEvents(world), 0)
    end)

    spec.test("in Studio an outage or a throttle is no fallback", function(expect)
        for _, text in { OUTAGE, "502: DataStore request was added to queue. Throttled" } do
            local world = createMemoryWorld()
            local port = serverOf(world, "studio-1", "studio")
            port.refusing = text
            local playerData = start(port, nil)
            expect.equal(port.reads, 1)
            expect.equal(playerData.storage(), "roblox", text)
            expect.equal(memoryWarnings(world), 0, text)
            port.refusing = nil
            expect.truthy(playerData.loadAsync(USER).ok, "the data stores are used once they answer")
            local name = playerData.nameOf(USER)
            expect.truthy(world.stored(name.store, name.key) ~= nil)
        end
    end)

    spec.test("storage = roblox and storage = memory are obeyed, and memory never runs live", function(expect)
        local world = createMemoryWorld()
        local studio = serverOf(world, "studio-1", "studio")
        local roblox = start(studio, "roblox")
        expect.equal(studio.reads, 0, "no probe")
        expect.equal(roblox.storage(), "roblox")
        expect.equal(memoryWarnings(world), 0)

        local asked = serverOf(world, "studio-2", "studio")
        local memory = start(asked, "memory")
        expect.equal(asked.reads, 0, "no probe")
        expect.equal(memory.storage(), "memory")
        expect.equal(memoryWarnings(world), 1)
        expect.truthy(memory.loadAsync(USER).ok)

        local live = serverOf(world, "live-1", "live")
        local ok, problem = pcall(function()
            start(live, "memory")
        end)
        expect.equal(ok, false)
        expect.truthy(string.find(tostring(problem), "live server", 1, true) ~= nil, "it says why")
    end)

    spec.test("while the probe reads, the instance says so, and a load waits for its answer", function(expect)
        local world = createMemoryWorld()
        local port = serverOf(world, "studio-1", "studio")
        port.holdSeconds = 2
        local playerData = start(port, nil)
        expect.equal(playerData.storage(), "probing")
        local result: PlayerDataTypes.Result<PlayerDataTypes.Session>? = nil
        port.services.tasks.spawn(function()
            result = playerData.loadAsync(USER)
        end)
        expect.equal(result, nil, "the load waits")
        port.holdSeconds = 0
        world.advance(3)
        expect.equal(playerData.storage(), "memory")
        local answered = result
        expect.truthy(answered ~= nil and answered.ok, "then runs on memory stores")
        expect.equal(port.reads, 1, "the load sent no read of its own to Roblox's data stores")
        for name, count in world.counts do
            expect.truthy(string.find(name, "fail", 1, true) == nil, `no call of the load failed: {name} {count}`)
        end
    end)

    spec.test("two instances of one server share its memory stores", function(expect)
        local world = createMemoryWorld()
        local port = serverOf(world, "studio-1", "studio")
        local first, coins = start(port, nil)
        expect.truthy(first.loadAsync(USER).ok)
        expect.truthy(coins.update(USER, function(data)
            return { balance = data.balance + 7 }
        end).ok)
        local held = first.sessionOf(USER)
        expect.truthy(held ~= nil)
        if held ~= nil then
            expect.equal(first.releaseAsync(held), "Saved")
        end
        local second, again = start(port, nil)
        expect.equal(second.storage(), "memory")
        expect.truthy(second.loadAsync(USER).ok)
        expect.equal(second.read(USER, again), { balance = 7 })
    end)

    spec.test("a call made while the probe reads waits for its answer, then goes to that storage", function(expect)
        local world = createMemoryWorld()
        local port = serverOf(world, "studio-1", "studio")
        port.holdSeconds = 2
        local storage =
            createStoragePort(port.services, "auto", "studio", { store = "spec.manifest", key = "manifest" })
        local store = storage.dataStores.get("spec.player")
        local wrote: string? = nil
        local read: unknown = "waiting"
        port.services.tasks.spawn(function()
            wrote = store:SetAsync("u1234567890", { balance = 3 })
            read = storage.dataStores.getFresh("spec.player", "u1234567890")
        end)
        expect.equal(wrote, nil, "the write waits for the probe")
        expect.equal(storage.state(), "probing")
        world.advance(3)
        expect.equal(storage.state(), "memory")
        expect.equal(wrote, "1", "then lands in the memory stores")
        expect.equal(read, { balance = 3 })
        expect.equal(world.stored("spec.player", "u1234567890"), nil, "and nowhere else")
        expect.equal(port.reads, 1, "the read after the choice went to memory")
    end)
end
