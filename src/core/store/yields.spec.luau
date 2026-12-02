-- Yield detection (requirement A12, design 20.3), one case per kind of game function the library
-- calls: a yield in `run`, an edit, a validator, a codec, a total, a unique list, `once` or a
-- migration refuses the call with `Yielded` and leaves the slice as it was; a yielding collector
-- leaves its slice as it was and is reported; a yielding listener, `applied` or `allow` hook is
-- reported and refuses nothing. The game function yields with `coroutine.yield`, which is what
-- `task.wait` does to the thread that calls it.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local anyHasText = require("../../../bench/libraries/anyHasText")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("./createPlayerData")
local startInstance = require("../../../bench/spec/startInstance")

type Wallet = { balance: number }

local USER = 1234567890
local EMPTY: Wallet = { balance = 0 }

local function reasonOf<R>(result: PlayerDataTypes.Result<R>): PlayerDataTypes.Reason?
    return if result.ok then nil else result.reason
end

-- A slice whose game functions yield once `armed.on` is set: the declaration checks the default
-- with them before that.
local function yieldingSlice(armed: { on: boolean, part: string }): PlayerDataTypes.SliceDefinition<Wallet>
    local function pause(part: string)
        if armed.on and armed.part == part then
            coroutine.yield()
        end
    end
    return {
        key = "wallet",
        default = EMPTY,
        validate = function(value: unknown): boolean
            pause("validate")
            return type(value) == "table"
        end,
        codec = {
            encode = function(value: Wallet): unknown
                pause("encode")
                return value
            end,
            decode = function(stored: unknown): Wallet
                pause("decode")
                return stored :: Wallet -- the stored form of this codec is the value itself
            end,
        },
    }
end

-- The total and the unique list of that slice, declared on its handle, which yield the same way.
local function declareValue(slice: PlayerDataTypes.Slice<Wallet>, armed: { on: boolean, part: string })
    slice.total("coins", function(data)
        if armed.on and armed.part == "totals" then
            coroutine.yield()
        end
        return data.balance
    end)
    slice.uniques(function(_)
        if armed.on and armed.part == "uniques" then
            coroutine.yield()
        end
        return {}
    end)
end

return function(spec: SpecTypes.Spec)
    spec.test("a yield in run, an edit, a validator, a codec, a total, a unique list or once refuses", function(expect)
        for _, part in { "run", "edit", "validate", "encode", "totals", "uniques", "once" } do
            local armed = { on = false, part = part }
            local started = startInstance("live", nil)
            local playerData = started.playerData
            local slice = playerData.slice(yieldingSlice(armed))
            declareValue(slice, armed)
            local earn = slice.operation({
                name = "Wallet.earn",
                run = function(data: Wallet, amount: number): (Wallet?, nil)
                    if armed.on and part == "run" then
                        coroutine.yield()
                    end
                    return { balance = data.balance + amount }, nil
                end,
                once = function(amount: number): string
                    if armed.on and part == "once" then
                        coroutine.yield()
                    end
                    return `earn-{amount}`
                end,
            })
            playerData.loadAsync(USER)
            armed.on = true
            local reason = if part == "edit"
                then reasonOf(slice.update(USER, function(data: Wallet): Wallet?
                    coroutine.yield()
                    return { balance = data.balance + 1 }
                end))
                else reasonOf(playerData.apply(USER, earn, 5))
            expect.equal(reason, "Yielded", part)
            expect.equal(playerData.read(USER, slice), EMPTY, `{part}: the slice is unchanged`)
            expect.truthy(anyHasText(started.world.failures, "yielded"), `{part}: reported`)
            if part ~= "run" and part ~= "edit" and part ~= "once" then
                local updated = slice.update(USER, function(data: Wallet): Wallet?
                    return { balance = data.balance + 1 }
                end)
                expect.equal(reasonOf(updated), "Yielded", `{part}: an update too`)
            end
        end
    end)

    spec.test("a yield in a codec, a migration or a validator at load refuses the load", function(expect)
        for _, part in { "decode", "migration", "validate" } do
            local world = createMemoryWorld()
            local first = createPlayerData({ services = world.server("job-a"), game = "spec", dataVersion = 1 })
            -- The same codec, never armed here: the record is stored at codec version 1.
            local plain = first.slice(yieldingSlice({ on = false, part = part }))
            local loaded = first.loadAsync(USER)
            plain.update(USER, function(_: Wallet): Wallet?
                return { balance = 7 }
            end)
            if loaded.ok then
                first.releaseAsync(loaded.value)
            end
            local armed = { on = false, part = part }
            local second = createPlayerData({ services = world.server("job-b"), game = "spec", dataVersion = 1 })
            local definition = yieldingSlice(armed)
            definition.migrations = {
                {
                    label = "rename",
                    up = function(old: unknown): unknown
                        if armed.on and part == "migration" then
                            coroutine.yield()
                        end
                        return old
                    end,
                },
            }
            second.slice(definition)
            armed.on = true
            local result = second.loadAsync(USER)
            expect.equal(reasonOf(result), "Yielded", part)
        end
    end)

    spec.test("a yielding collector leaves its slice as it was and is reported", function(expect)
        local started = startInstance("live", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "wallet", default = EMPTY })
        slice.beforeSave(function(_: number | string, _: Wallet): Wallet?
            coroutine.yield()
            return { balance = 99 }
        end)
        playerData.loadAsync(USER)
        expect.equal(playerData.saveAsync(USER), "Saved")
        expect.equal(playerData.read(USER, slice), EMPTY)
        expect.truthy(anyHasText(started.world.failures, "beforeSave"), "reported")
    end)

    spec.test("a yielding listener, applied hook or allow hook is reported and refuses nothing", function(expect)
        local started = startInstance("live", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "wallet", default = EMPTY })
        local earn = slice.operation({
            name = "Wallet.earn",
            run = function(data: Wallet, amount: number): (Wallet?, nil)
                return { balance = data.balance + amount }, nil
            end,
        })
        slice.changed(function()
            coroutine.yield()
        end)
        playerData.signals.applied.connect(function(_: PlayerDataTypes.Applied)
            coroutine.yield()
        end)
        playerData.allow(function(_: PlayerDataTypes.Request): PlayerDataTypes.Reason?
            coroutine.yield()
            return "Limited"
        end)
        playerData.loadAsync(USER)
        expect.truthy(playerData.apply(USER, earn, 5).ok, "nothing refused")
        expect.equal(playerData.read(USER, slice), { balance = 5 })
        local failures = started.world.failures
        expect.truthy(anyHasText(failures, "a listener of changed"), "the listener")
        expect.truthy(anyHasText(failures, "a listener yielded"), "applied")
        expect.truthy(anyHasText(failures, "an allow hook yielded"), "allow")
    end)

    spec.test("a yielding listener of loaded or saved, binder or afterSave is reported and stopped", function(expect)
        local started = startInstance("live", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "wallet", default = EMPTY })
        local rest: { string } = {}
        local function pause(name: string)
            coroutine.yield()
            table.insert(rest, name)
        end
        playerData.host.register({
            name = "spec-after-save",
            zones = {},
            afterSave = function()
                pause("afterSave")
            end,
        })
        playerData.signals.loaded.connect(function()
            pause("loaded")
        end)
        playerData.signals.saved.connect(function()
            pause("saved")
        end)
        playerData.observe(function(_: PlayerDataTypes.Id): PlayerDataTypes.Cleanup?
            pause("observe")
            return nil
        end)
        -- How many listeners of a signal were reported so far.
        local function listenersReported(): number
            local count = 0
            for _, failure in started.world.failures do
                if string.find(failure, "a listener yielded", 1, true) ~= nil then
                    count += 1
                end
            end
            return count
        end
        expect.truthy(playerData.loadAsync(USER).ok, "the load is not stopped")
        expect.equal(listenersReported(), 1, "the listener of loaded, before any save")
        expect.equal(
            slice.update(USER, function(data: Wallet): Wallet?
                return { balance = data.balance + 1 }
            end).ok,
            true
        )
        expect.equal(playerData.saveAsync(USER), "Saved", "the save is not stopped")
        started.world.advance(60)
        expect.equal(rest, {}, "the rest of a yielding function never runs, whoever resumes it")
        local failures = started.world.failures
        expect.truthy(anyHasText(failures, "a binder of observe yielded"), "observe")
        expect.truthy(anyHasText(failures, 'afterSave of the plug-in "spec-after-save" yielded'), "afterSave")
        expect.truthy(listenersReported() >= 2, `loaded and saved: {listenersReported()}`)
    end)
end
