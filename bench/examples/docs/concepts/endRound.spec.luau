local SpecTypes = require("../../../spec/SpecTypes")
local endRound = require("./endRound")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a player who leaves has their round closed in the last save", function(expect)
        local opened = openStore()
        local round = opened.store.slice({ key = "round", default = { open = true } })
        local close = round.action({
            name = "Round.close",
            run = function()
                return { open = false }, nil
            end,
        })
        endRound(opened.store, close)
        expect.truthy(opened.store.loadAsync(USER).ok)
        expect.equal(opened.store.saveAsync(USER), "Saved")
        expect.equal(opened.stored(USER).data, { round = { open = true } }, "not on an ordinary save")
        local session = opened.store.sessionOf(USER)
        expect.equal(if session then opened.store.releaseAsync(session, "Left") else nil, "Saved")
        expect.equal(opened.stored(USER).data, { round = { open = false } })
    end)
end
