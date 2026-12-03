-- The rules of `checkWorlds` (requirement T4) on histories written by hand, since the core breaks
-- none of them by itself (scenario `worldRecord`).
local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")

type Event = SimTypes.EventFields

local function play(history: SimTypes.History, events: { Event })
    for _, fields in events do
        fields.id = "w-1234"
        history.record(fields)
    end
end

return function(spec: SpecTypes.Spec)
    local kura = adapterFactories.kura()

    local function report(events: { Event })
        return checkSynthetic(kura, false, function(world)
            play(world.history, events)
        end)
    end

    spec.test("a clean handover and a crash bounded by the last save breach nothing", function(expect)
        local found = report({
            { kind = "worldLoad", server = "W1", result = "ok", amount = 0 },
            { kind = "worldTick", server = "W1", amount = 1 },
            { kind = "worldTick", server = "W1", amount = 2 },
            { kind = "worldEnded", server = "W1", result = "released" },
            { kind = "worldClose", server = "W1", result = "finished", amount = 0.3 },
            { kind = "worldLoad", server = "W2", result = "ok", amount = 2 },
            { kind = "worldTick", server = "W2", amount = 3 },
            { kind = "worldSaved", server = "W2", amount = 3 },
            { kind = "worldTick", server = "W2", amount = 4 },
            { kind = "worldLoad", server = "W3", result = "ok", amount = 3 },
        })
        expect.equal(#found.violations, 0)
    end)

    spec.test("a load that lost a confirmed save, or an operation after the release, breaches", function(expect)
        local found = report({
            { kind = "worldLoad", server = "W1", result = "ok", amount = 0 },
            { kind = "worldTick", server = "W1", amount = 1 },
            { kind = "worldSaved", server = "W1", amount = 1 },
            { kind = "worldTick", server = "W1", amount = 2 },
            { kind = "worldEnded", server = "W1", result = "released" },
            { kind = "worldTick", server = "W1", amount = 3 },
            { kind = "worldLoad", server = "W2", result = "ok", amount = 0 },
            { kind = "worldTick", server = "W1", amount = 4 },
            { kind = "worldClose", server = "W1", result = "late", amount = 31 },
            { kind = "worldLoad", server = "W3", result = "Locked" },
        })
        expect.equal(countViolations(found, "E3", "saveKept"), 1)
        expect.equal(countViolations(found, "T4", "handover"), 1)
        expect.equal(countViolations(found, "P1", "oneHolder"), 2, "the tick after the release, and after W2 loaded")
        expect.equal(countViolations(found, "E4", "closedInTime"), 1)
        expect.equal(countViolations(found, "T4", "readBack"), 1)
    end)

    spec.test("a load of more than any holder reached breaches T4", function(expect)
        local found = report({
            { kind = "worldLoad", server = "W1", result = "ok", amount = 0 },
            { kind = "worldTick", server = "W1", amount = 1 },
            { kind = "worldLoad", server = "W2", result = "ok", amount = 5 },
        })
        expect.equal(countViolations(found, "T4", "noInvention"), 1)
    end)
end
