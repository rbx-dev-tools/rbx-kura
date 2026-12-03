-- A `run` that builds a new table and forgets a field is told which one and what to write.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("./createStore")

local USER = 1234567890

type Coins = { balance: number, level: number, options: { sfx: boolean }, items: { [string]: number } }

return function(spec: SpecTypes.Spec)
    spec.test("an operation and an update that drop a field are refused with the fix", function(expect)
        local world = createMemoryWorld()
        local store = createStore({ services = world.server("a"), storeName = "spec" })
        local coins = store.slice<<Coins>>({
            key = "coins",
            default = { balance = 0, level = 1, options = { sfx = true }, items = {} },
        })
        local rebuild = coins.operation({
            name = "Coins.earn",
            run = function(data, amount: number): (Coins?, nil)
                local new = { balance = data.balance + amount, options = data.options, items = data.items }
                return new :: any, nil -- the mistake under test: a table without `level`
            end,
        })
        assert(store.loadAsync(USER).ok, "loaded")
        local refused = store.apply(USER, rebuild, 5)
        assert(not refused.ok, "refused")
        expect.equal(refused.reason, "Invalid")
        expect.equal(
            refused.detail,
            "Coins.earn returned a table without level: change the table you received and return it, "
                .. "instead of building a new one"
        )

        local updated: KuraTypes.Result<nil> = coins.update(USER, function(data): Coins?
            data.options = {} :: any -- the mistake under test: `sfx` is gone
            return data
        end) :: any -- only the reason and the detail are read
        assert(not updated.ok, "refused")
        expect.equal(
            updated.detail,
            'an update of slice "coins" returned a table without options.sfx: change the table you received '
                .. "and return it, instead of building a new one"
        )

        local wrong = coins.update(USER, function(data): Coins?
            data.level = "two" :: any -- a wrong type keeps the detail of the check
            return data
        end)
        assert(not wrong.ok, "refused")
        expect.truthy((string.find(tostring(wrong.detail), "level: a number expected, got a string", 1, true)))
    end)
end
