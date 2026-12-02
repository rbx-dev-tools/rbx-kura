-- Requirement N3 with names a game chose (`storeNames`): every store the core derives takes the
-- chosen name, a short one included, and the inverse reads the kind back from the names of the
-- context, never from a fixed suffix.
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local buildName = require("./buildName")
local locateRecord = require("./locateRecord")
local nameQuarantine = require("./nameQuarantine")
local nameRecord = require("./nameRecord")
local parseName = require("./parseName")
local storeOf = require("./storeOf")

local USER = 1234567890

local function chosen(): NamingTypes.Context
    return { storeName = "mygame", names = { world = "w", quarantine = "q", own = "o" } }
end

return function(spec: SpecTypes.Spec)
    spec.test("a kind left out keeps <storeName>.<kind>, a chosen one its name as is", function(expect)
        local partial: NamingTypes.Context = { storeName = "mygame", names = { quarantine = "q" } }
        expect.equal(storeOf(partial, "player"), "mygame")
        expect.equal(storeOf(partial, "quarantine"), "q")
        expect.equal(storeOf(partial, "world"), "mygame.world")
        expect.equal(storeOf(partial, "own"), "mygame.own")
        expect.equal(storeOf(partial, "decisions"), "mygame.decisions", "a module's store")
    end)

    spec.test("a short quarantine name holds the copy of every kind of record", function(expect)
        local context = chosen()
        expect.equal(nameQuarantine(context, USER, false), { store = "q", key = "u1234567890" })
        expect.equal(nameQuarantine(context, "plot-17", false), { store = "q", key = "wplot-17" })
        expect.equal(nameQuarantine(context, `slot/u{USER}.s2`, false), { store = "q", key = "u1234567890.s2" })
    end)

    spec.test("every record is named with the chosen stores and read back with them", function(expect)
        local context = chosen()
        local tester: NamingTypes.Context = { storeName = "mygame", names = context.names, tester = "qa" }
        local cases: { { context: NamingTypes.Context, kind: string, subject: NamingTypes.Subject, store: string } } = {
            { context = context, kind = "player", subject = { kind = "player", userId = USER }, store = "mygame" },
            { context = context, kind = "world", subject = { kind = "world", id = "plot-17" }, store = "w" },
            {
                context = context,
                kind = "own",
                subject = { kind = "slot", userId = USER, slot = "main" },
                store = "o.u1234567890",
            },
            {
                context = tester,
                kind = "own",
                subject = { kind = "member", userId = USER, world = "plot-17" },
                store = "o.tqa.u1234567890",
            },
            { context = context, kind = "quarantine", subject = { kind = "world", id = "plot-17" }, store = "q" },
        }
        for _, case in cases do
            local name = buildName(case.context, case.kind, case.subject, false)
            expect.equal(name.store, case.store)
            local read, kind, subject = parseName(name, context)
            expect.equal(kind, case.kind, case.store)
            expect.equal(subject, case.subject, case.store)
            expect.equal(read and read.tester, case.context.tester, case.store)
            expect.equal(read and read.names, context.names, case.store)
        end
    end)

    spec.test("with chosen names a default name of those kinds is not a store of the game", function(expect)
        local context = chosen()
        expect.equal((parseName({ store = "mygame.quarantine", key = "u1" }, context)), nil)
        expect.equal((parseName({ store = "mygame.world", key = "w1" }, context)), nil)
        expect.equal((parseName({ store = "mygame.own.u1", key = "s1" }, context)), nil)
        expect.equal((parseName({ store = "other", key = "u1" }, context)), nil, "another game's store")
        expect.equal((parseName({ store = "o", key = "s1" }, context)), nil, "an own store with no user id")
        local _, kind = parseName({ store = "mygame.decisions", key = "" }, context)
        expect.equal(kind, "decisions", "a module's store keeps its default name")
    end)

    spec.test("a record name is found in the chosen stores", function(expect)
        local context = chosen()
        expect.equal(locateRecord(context, "world/wplot-17", false), { store = "w", key = "wplot-17" })
        expect.equal(locateRecord(context, "player/u1234567890", false), { store = "mygame", key = "u1234567890" })
        expect.equal(locateRecord(context, `slot/u{USER}.s1`, false), nameRecord(context, `slot/u{USER}.s1`, false))
        expect.equal(locateRecord(context, "world/u1234567890", false), nil, "a key of another kind")
    end)
end
