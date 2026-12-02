-- Requirement N3 for the stores of modules (`host.storeName`): a module's store takes the name
-- the game chose in the module's configuration, or `<storeName>.<kind>`, and a chosen name that
-- another store of the instance already has is refused when the module is created.
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local claimStoreName = require("./claimStoreName")

local function context(): NamingTypes.Context
    return { storeName = "mygame", names = { quarantine = "q" } }
end

return function(spec: SpecTypes.Spec)
    spec.test("a module's store is the chosen name, or <storeName>.<kind>", function(expect)
        local claimed: { [string]: string } = {}
        expect.equal(claimStoreName(context(), claimed, "decisions", nil, false), "mygame.decisions")
        expect.equal(claimStoreName(context(), claimed, "switches", "sw", false), "sw")
        expect.equal(claimStoreName(context(), claimed, "switches", "sw", false), "sw", "the same kind again")
    end)

    spec.test("a chosen name another store has is refused", function(expect)
        local claimed: { [string]: string } = {}
        claimStoreName(context(), claimed, "switches", "sw", false)
        local cases: { { kind: string, chosen: string, owner: string } } = {
            { kind = "decisions", chosen = "sw", owner = "of switches" },
            { kind = "decisions", chosen = "mygame", owner = "of storeName" },
            { kind = "decisions", chosen = "q", owner = "of storeNames.quarantine" },
        }
        for _, case in cases do
            local message = expect.fails(function()
                claimStoreName(context(), claimed, case.kind, case.chosen, false)
            end, case.chosen)
            expect.truthy(string.find(message, case.owner, 1, true) ~= nil, message)
        end
        expect.fails(function()
            claimStoreName(context(), claimed, "decisions", "my.decisions", false)
        end, "a separator")
        expect.fails(function()
            claimStoreName(context(), claimed, "decisions", string.rep("d", 51), false)
        end, "over 50 characters")
    end)
end
