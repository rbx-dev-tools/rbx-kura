-- SetAsync then GetAsync: the value comes back equal, by copy, with its key info.
local ConformanceTypes = require("../ConformanceTypes")
local asTable = require("../../../src/libraries/asTable")

local case: ConformanceTypes.Case = {
    name = "SetAsync then GetAsync returns the value, by copy, with its key info",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local key = harness.key("setThenGet")
        local value = { coins = 5, items = { sword = true }, name = "ada" }

        local absent, absentInfo = store:GetAsync(key)
        expect.equal(absent, nil, "a key never written")
        expect.equal(absentInfo, nil, "key info of a key never written")

        local version = store:SetAsync(key, value)
        expect.equal(type(version), "string", "SetAsync returns the version")
        value.coins = 999

        local stored, info = store:GetAsync(key)
        expect.equal(stored, { coins = 5, items = { sword = true }, name = "ada" }, "stored value")
        expect.truthy(info, "key info")
        if info then
            expect.equal(info.Version, version, "key info version")
        end

        local again = store:GetAsync(key)
        local held = asTable(stored)
        if held then
            held.coins = 0
        end
        expect.equal(again, { coins = 5, items = { sword = true }, name = "ada" }, "each read is its own copy")
    end,
}

return case
