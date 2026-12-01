-- E8 on histories made by hand: what a server holds when its announced restart comes.
local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")

return function(spec: SpecTypes.Spec)
    -- The naive adapter keeps no lock in the key: the holder is the last server that loaded.
    local naive = adapterFactories.naive()

    local function event(kind: string, server: string, amount: number?): SimTypes.EventFields
        return { kind = kind, server = server, user = if kind == "loaded" then 1001 else nil, amount = amount }
    end

    -- A player loaded on A, a restart of A announced `notice` seconds ahead, and the close.
    local function restart(notice: number?, movedOn: boolean)
        return checkSynthetic(naive, false, function(world)
            world.history.record(event("loaded", "A"))
            if notice ~= nil then
                world.history.record(event("restartAnnounced", "A", notice))
            end
            world.sleep(notice or 300)
            if movedOn then
                world.history.record(event("loaded", "B"))
            end
            world.history.record(event("shutdownStart", "A"))
        end)
    end

    spec.test("a server that still holds a record when its announced restart comes breaches E8", function(expect)
        expect.equal(countViolations(restart(600, false), "E8", "still held a record"), 1)
    end)

    spec.test("a record its player took to another server before the restart breaches nothing", function(expect)
        expect.equal(countViolations(restart(600, true), "E8"), 0)
    end)

    spec.test("a close nobody announced, or announced too late to act, is not judged by E8", function(expect)
        expect.equal(countViolations(restart(nil, false), "E8"), 0)
        expect.equal(countViolations(restart(30, false), "E8"), 0)
    end)
end
