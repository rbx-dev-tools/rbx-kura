-- The rules of `checkSharedAnswers` (requirement P6) on histories written by hand: the events
-- `useShared` records, and what the shared keys hold at rest, written straight to the store.
local SharedFormat = require("../../modules/shared/SharedFormat")
local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")

type Event = SimTypes.EventFields

local ANSWERS = "fits no order"

return function(spec: SpecTypes.Spec)
    local kura = adapterFactories.kura()
    local layout = kura.shared
    assert(layout ~= nil, "the core has a shared layout")

    -- Plays the events, then leaves the guild and the counter as given.
    local function report(events: { Event }, guild: unknown?, count: number?)
        return checkSynthetic(kura, false, function(world)
            for _, fields in events do
                fields.server = fields.server or "A"
                world.history.record(fields)
            end
            local function keep(where: { store: string, key: string }, data: unknown)
                local stored = { shared = SharedFormat.FORMAT, version = 1, data = data, writers = {}, floor = 0 }
                world.backend.write(where.store, where.key, stored, nil, "A", "UpdateAsync")
            end
            if guild ~= nil then
                keep(layout.guild, guild)
            end
            if count ~= nil then
                keep(layout.eggs, { count = count })
            end
        end)
    end
    local function deposit(id: string, amount: number): Event
        return { kind = "bankDeposit", user = 1001, id = id, amount = amount, detail = "deposit" }
    end
    local function shared(what: string, id: string, user: number, amount: number?): Event
        return { kind = "shared", user = user, id = id, amount = amount or 1, detail = what }
    end
    local function ended(id: string, user: number, result: string): Event
        return { kind = "sharedEnd", user = user, id = id, result = result, detail = "-" }
    end

    spec.test("answers one copy of the bank could give breach nothing", function(expect)
        local found = report({
            deposit("d1", 10),
            ended("d1", 1001, "done"),
            shared("withdraw", "w1", 1002, 4),
            shared("withdraw", "w2", 1003, 8),
            ended("w2", 1003, "failed:Refused"),
            ended("w1", 1002, "done"),
        }, { bank = 6, ledger = { d1 = 10, w1 = -4 }, members = {} })
        expect.equal(countViolations(found, "P6", ANSWERS), 0)
    end)

    spec.test("a withdrawal refused while every order had the coins breaches", function(expect)
        local found = report({
            deposit("d1", 10),
            ended("d1", 1001, "done"),
            shared("withdraw", "w1", 1002, 5),
            ended("w1", 1002, "failed:Refused"),
        }, { bank = 10, ledger = { d1 = 10 }, members = {} })
        expect.equal(countViolations(found, "P6", ANSWERS), 1)
        local detail = found.violations[1].detail
        expect.truthy(string.find(detail, "withdraw w1 of 5 by 1002", 1, true) ~= nil, detail)
        expect.truthy(string.find(detail, "refused in: bank 10", 1, true) ~= nil, detail)
    end)

    spec.test("a move of unknown outcome counts as the ledger says", function(expect)
        local events: { Event } = {
            deposit("d1", 10),
            shared("withdraw", "w1", 1002, 10),
            ended("w1", 1002, "done"),
            deposit("d2", 3),
            ended("d2", 1001, "unresolved:SessionEnded"),
        }
        -- The deposit never settled, the withdrawal needed it: it applied, as the ledger says.
        local applied = report(events, { bank = 3, ledger = { d1 = 10, w1 = -10, d2 = 3 }, members = {} })
        expect.equal(countViolations(applied, "P6", ANSWERS), 0)
        -- The same with a ledger that says the deposit never applied: the withdrawal had no coins.
        local missing = report(events, { bank = 3, ledger = { w1 = -10, d2 = 3 }, members = {} })
        expect.equal(countViolations(missing, "P6", ANSWERS), 1)
    end)

    spec.test("a join refused while the guild had room breaches, where the settled state sees nothing", function(expect)
        local found = report({
            shared("join", "j1", 1001),
            ended("j1", 1001, "done"),
            shared("join", "j2", 1002),
            ended("j2", 1002, "failed:Refused"),
        }, { bank = 0, ledger = {}, members = { ["1001"] = true } })
        expect.equal(countViolations(found, "P6", ANSWERS), 1)
        expect.equal(countViolations(found, "P6") - countViolations(found, "P6", ANSWERS), 0, "checkShared")
    end)

    spec.test("a join or leave of unknown outcome may have applied or not", function(expect)
        local events: { Event } = {
            shared("join", "j1", 1001),
            shared("join", "j2", 1002),
            ended("j2", 1002, "done"),
        }
        for _, members in { { ["1002"] = true }, { ["1001"] = true, ["1002"] = true } } do
            local found = report(events, { bank = 0, ledger = {}, members = members })
            expect.equal(countViolations(found, "P6", ANSWERS), 0)
        end
        local stranger = report(events, { bank = 0, ledger = {}, members = { ["1003"] = true } })
        expect.equal(countViolations(stranger, "P6", ANSWERS), 1, "a member no join listed")
    end)

    spec.test("the counter holds the hatches done and some of those of unknown outcome", function(expect)
        local events: { Event } = {
            shared("hatch", "h1", 1001),
            ended("h1", 1001, "done"),
            shared("hatch", "h2", 1002),
            shared("hatch", "h3", 1003),
            ended("h3", 1003, "unresolved:SessionEnded"),
        }
        for count = 1, 3 do
            expect.equal(countViolations(report(events, nil, count), "P6", ANSWERS), 0, `count {count}`)
        end
        expect.equal(countViolations(report(events, nil, 0), "P6", ANSWERS), 1, "a hatch done is missing")
        expect.equal(countViolations(report(events, nil, 4), "P6", ANSWERS), 1, "one hatch too many")
    end)
end
