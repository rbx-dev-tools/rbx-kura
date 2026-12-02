local SpecTypes = require("../../../spec/SpecTypes")
local loadingMessage = require("./loadingMessage")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a player held by another server shows the message, a held one does not", function(expect)
        local a = openStore()
        a.store.slice({ key = "coins", default = { balance = 0 } })
        expect.truthy(a.store.loadAsync(USER).ok)

        local b = openStore(a.world, "server-b")
        b.store.slice({ key = "coins", default = { balance = 0 } })
        local told: { string } = {}
        local function show(_player: { UserId: number }, text: string)
            table.insert(told, text)
        end
        coroutine.wrap(function()
            b.store.loadAsync(USER)
        end)()
        a.world.advance(1)
        local state, phase = loadingMessage(b.store, { UserId = USER }, show)
        expect.equal(state, "Loading")
        expect.equal(phase, "Waiting")
        expect.equal(told, { "Saving your data on your previous server..." })

        a.world.advance(30)
        expect.equal(b.store.state(USER), "Held", "server A let go at its next save")
        loadingMessage(b.store, { UserId = USER }, show)
        expect.equal(#told, 1, "nothing more once the data is held")
    end)
end
