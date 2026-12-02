local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local cheatSheet = require("./cheatSheet")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("each call of the cheat sheet answers what its comment says", function(expect)
        local world = Testing.createMemoryWorld()
        local listened: { { unknown } } = {}
        local answers: { unknown } = {}
        local sheet = cheatSheet(world.server("server-a"), function(...: unknown)
            local values = { ... }
            -- The listeners print the id first; the calls print their answer alone.
            if type(values[1]) == "number" then
                table.insert(listened, values)
            else
                table.insert(answers, values[1])
            end
        end)
        world.players("server-a").join(USER)
        expect.equal(listened, { { USER, 0 } }, "observe: the loaded value")
        sheet.play({ UserId = USER })
        local session = sheet.store.sessionOf(USER)
        local shown: { unknown } = {
            { ok = true, value = session },
            { ok = true, value = 100, data = { balance = 100 } },
            { ok = false, reason = "Refused", detail = 100 },
            { ok = true, value = { 90, 91 }, data = { { balance = 91 }, { balance = 91 } } },
            { balance = 91 },
            "Saved",
        }
        expect.equal(answers, shown)
        local heard: { { unknown } } = {
            { USER, 0 },
            { USER, 100 },
            { USER, 0, "->", 100, "Coins.earn" },
            { USER, 91 },
            { USER, 100, "->", 91, "Coins.earn" },
        }
        expect.equal(listened, heard, "observe and changed")
        expect.equal(world.failures, {})
    end)
end
