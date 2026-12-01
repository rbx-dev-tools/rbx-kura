-- The replay check (requirement A11, design 20.2): at each save the writes applied since the last
-- confirmed save run again on the value saved then, and a difference is reported, naming the first
-- write that differs. Each case below passes the double run and is found by the replay alone:
-- state outside the operation that changed before the save, an argument written in place after
-- the call, and a total the game keeps outside the library. The log is bounded and starts again at
-- each confirmed save.
local ControlFormat = require("../control/ControlFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local startInstance = require("../../../bench/spec/startInstance")

type Wallet = { balance: number, note: string }

local USER = 1234567890
local EMPTY: Wallet = { balance = 0, note = "" }

local function failuresAbout(failures: { string }, text: string): number
    local count = 0
    for _, failure in failures do
        if string.find(failure, text, 1, true) ~= nil then
            count += 1
        end
    end
    return count
end

return function(spec: SpecTypes.Spec)
    spec.test("an operation that reads outside state changed before the save is reported", function(expect)
        local started = startInstance("test", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "wallet", default = EMPTY })
        local bonus = 1
        local earn = playerData.operation({
            name = "Wallet.earn",
            slice = slice,
            run = function(data: Wallet, amount: number): (Wallet?, nil)
                return { balance = data.balance + amount * bonus, note = data.note }, nil
            end,
        })
        playerData.loadAsync(USER)
        expect.truthy(playerData.apply(USER, earn, 10).ok, "the double run sees nothing")
        expect.equal(started.world.failures, {})
        bonus = 2
        playerData.saveAsync(USER)
        local failures = started.world.failures
        expect.equal(#failures, 1)
        local message = failures[1] or ""
        expect.truthy(string.find(message, 'the operation "Wallet.earn"', 1, true) ~= nil, message)
        expect.truthy(string.find(message, "at balance", 1, true) ~= nil, message)
        -- The save went out, and the log starts again from it: the next save finds nothing.
        playerData.saveAsync(USER)
        expect.equal(#started.world.failures, 1, "nothing new after the confirmed save")
    end)

    spec.test("a buffer argument written in place after the call is reported", function(expect)
        local started = startInstance("test", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "wallet", default = EMPTY })
        local sign = playerData.operation({
            name = "Wallet.sign",
            slice = slice,
            run = function(data: Wallet, bytes: buffer): (Wallet?, nil)
                return { balance = data.balance, note = buffer.tostring(bytes) }, nil
            end,
        })
        playerData.loadAsync(USER)
        local bytes = buffer.fromstring("abc")
        expect.truthy(playerData.apply(USER, sign, bytes).ok)
        buffer.writeu8(bytes, 0, (string.byte("z")))
        playerData.saveAsync(USER)
        expect.equal(failuresAbout(started.world.failures, 'the operation "Wallet.sign"'), 1)
    end)

    spec.test("a total the game keeps outside the library is reported", function(expect)
        local started = startInstance("test", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "wallet", default = EMPTY })
        -- The game counts kills itself, and copies its counter into the slice now and then.
        local kills = 3
        playerData.loadAsync(USER)
        expect.truthy(playerData.update(USER, slice, function(data: Wallet): Wallet?
            return { balance = kills, note = data.note }
        end).ok)
        kills += 1
        playerData.saveAsync(USER)
        expect.equal(failuresAbout(started.world.failures, "an update on slice"), 1)
    end)

    spec.test("pure writes and a collector that brings outside state report nothing", function(expect)
        local started = startInstance("test", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "wallet", default = EMPTY })
        local earn = playerData.operation({
            name = "Wallet.earn",
            slice = slice,
            run = function(data: Wallet, amount: number): (Wallet?, nil)
                data.balance += amount
                return data, nil
            end,
        })
        local outside = "from outside"
        playerData.beforeSave(slice, function(_: number | string, data: Wallet): Wallet?
            return { balance = data.balance, note = outside }
        end)
        playerData.loadAsync(USER)
        for amount = 1, 5 do
            playerData.apply(USER, earn, amount)
        end
        playerData.saveAsync(USER)
        outside = "changed since"
        playerData.apply(USER, earn, 1)
        playerData.saveAsync(USER)
        expect.equal(started.world.failures, {})
        expect.equal(playerData.read(USER, slice), { balance = 16, note = "changed since" })
    end)

    spec.test("past its bound the log is not replayed, with a warning, then starts again", function(expect)
        local started = startInstance("test", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "wallet", default = EMPTY })
        local earn = playerData.operation({
            name = "Wallet.earn",
            slice = slice,
            run = function(data: Wallet, amount: number): (Wallet?, nil)
                return { balance = data.balance + amount, note = data.note }, nil
            end,
        })
        playerData.loadAsync(USER)
        for _ = 1, ControlFormat.REPLAY_MAX_ENTRIES + 1 do
            playerData.apply(USER, earn, 1)
        end
        playerData.saveAsync(USER)
        local skipped = 0
        for _, warning in started.world.warnings do
            if string.find(warning, "replay check", 1, true) ~= nil then
                skipped += 1
            end
        end
        expect.equal(skipped, 1)
        playerData.apply(USER, earn, 1)
        playerData.saveAsync(USER)
        expect.equal(#started.world.warnings, 1, "the log started again from the confirmed save")
        expect.equal(started.world.failures, {})
    end)
end
