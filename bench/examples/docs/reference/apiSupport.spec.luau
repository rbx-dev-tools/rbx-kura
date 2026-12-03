local SpecTypes = require("../../../spec/SpecTypes")
local apiSupport = require("./apiSupport")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the support tools work on a record no server holds", function(expect)
        local opened = openStore()
        local store = opened.store
        local coins = store.slice({ key = "coins", default = { balance = 0 } })
        local loaded = store.loadAsync(USER)
        assert(loaded.ok, "loaded")
        coins.update(USER, function()
            return { balance = 40 }
        end)
        expect.equal(store.releaseAsync(loaded.value), "Saved")
        local answers = apiSupport(store, USER, { coins = { balance = 1 } })
        expect.equal(answers.reset, { ok = true, value = "Saved" })
        expect.equal(answers.exported, true)
        expect.equal(answers.versions, true)
        expect.equal(answers.copy, { ok = true })
        local repaired = answers.repaired
        expect.equal(if repaired.ok then nil else repaired.reason, "Invalid", "the record was not corrupt")
        expect.equal(answers.erased, { ok = true })
        expect.equal(opened.world.failures, {})
    end)
end
