local ResultTypes = require("../ResultTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local narrowResult = require("./narrowResult")

type Small = "Busy" | "Closed"

return function(spec: SpecTypes.Spec)
    spec.test("a success keeps its value, a refusal its reason and its detail", function(expect)
        local allowed: { Small } = { "Busy", "Closed" }
        local told: { string } = {}
        local function tell(message: string)
            table.insert(told, message)
        end
        local done: ResultTypes.Result<number> = { ok = true, value = 3 }
        local refused: ResultTypes.Result<number> = { ok = false, reason = "Closed", detail = "why" }
        expect.equal(narrowResult(done, allowed, "call", tell), { ok = true, value = 3 })
        expect.equal(narrowResult(refused, allowed, "call", tell), { ok = false, reason = "Closed", detail = "why" })
        expect.equal(#told, 0)
    end)

    spec.test("a refusal with an unlisted reason is told and keeps its detail", function(expect)
        local allowed: { Small } = { "Busy", "Closed" }
        local told: { string } = {}
        local refused: ResultTypes.Result<number> = { ok = false, reason = "Corrupt", detail = "why" }
        local answer = narrowResult(refused, allowed, "call", function(message: string)
            table.insert(told, message)
        end)
        expect.equal(answer, { ok = false, reason = "Busy", detail = "why" })
        expect.equal(#told, 1)
    end)
end
