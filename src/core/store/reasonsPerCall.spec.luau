-- The reasons of each call (requirement A13, guard of the 2026-12-03 decision): every call of the
-- store answers the union of what it can return, never all of `Reason`, and the code cannot
-- answer a reason its type lacks. Three locks: the run-time lists of `ReasonFormat` are the types
-- of `ResultTypes.luau` (the analysis checks one way, this spec the other); every public call
-- names its own union and its answer goes through `narrowReason`; and that check raises in tests,
-- so every spec and every sweep that reaches a path answering an unlisted reason fails.
local KuraTypes = require("../../KuraTypes")
local ReasonFormat = require("./ReasonFormat")
local SessionTypes = require("../session/SessionTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local fs = require("@lune/fs")
local narrowReason = require("../../libraries/narrowReason")
local readReasonTypes = require("../../../bench/libraries/readReasonTypes")
local reasonsByCall = require("../../../bench/libraries/reasonsByCall")
local unexpectedReason = require("./unexpectedReason")

local USER = 1234567890

local function read(path: string): string
    return (string.gsub(fs.readFile(path), "\r\n", "\n"))
end

local function sorted(list: { string }): { string }
    local copy = table.clone(list)
    table.sort(copy)
    return copy
end

-- The fields of one table type of `KuraTypes.luau`, as written.
local function typeBlock(source: string, name: string): string
    return string.match(source, "\nexport type " .. name .. "%f[^%w]<?[^=]*= {\n(.-)\n}") or ""
end

return function(spec: SpecTypes.Spec)
    spec.test("each list of ReasonFormat holds exactly the reasons of its type", function(expect)
        local types = readReasonTypes()
        expect.truthy(types.Reason ~= nil and #types.Reason > 40, "the union Reason is read")
        for _, call in ReasonFormat.CALLS do
            local declared = types[call.type]
            expect.truthy(declared ~= nil, `ResultTypes declares {call.type}`)
            local list = call.reasons
            expect.truthy(#list > 0, `ReasonFormat.{call.list} exists`)
            expect.equal(sorted(list), sorted(declared or {}), `ReasonFormat.{call.list} is {call.type}`)
            local seen: { [string]: boolean } = {}
            for _, reason in list do
                expect.truthy(not seen[reason], `{reason} is listed once in {call.list}`)
                seen[reason] = true
            end
        end
    end)

    spec.test("every reason of a call is a reason of the union Reason", function(expect)
        local reasons: { string } = readReasonTypes().Reason or {}
        local all: { [string]: boolean } = {}
        for _, reason in reasons do
            all[reason] = true
        end
        for _, call in ReasonFormat.CALLS do
            for _, reason in call.reasons do
                expect.truthy(all[reason], `{reason} of {call.type} is in Reason`)
            end
        end
    end)

    spec.test("every public call that can be refused names the reasons of that call", function(expect)
        local source = read("src/KuraTypes.luau")
        local named: { [string]: boolean } = {}
        for _, call in ReasonFormat.CALLS do
            named[call.type] = true
        end
        local answers = 0
        for _, name in { "Store", "Slice", "PlayerHandle" } do
            local block = typeBlock(source, name)
            expect.truthy(#block > 0, `KuraTypes declares {name}`)
            -- `Result<R>` answers every reason: a call of the core never does.
            expect.equal(string.match(block, "%->%s*Result<"), nil, `{name} has a call answering a bare Result`)
            for reasons in string.gmatch(block, "%->%s*ResultOf<.-, (%w+)>") do
                answers += 1
                expect.truthy(named[reasons], `{name}: {reasons} is a union of ReasonFormat.CALLS`)
            end
            answers += select(2, string.gsub(block, "%->%s*ApplyResult<", ""))
            answers += select(2, string.gsub(block, "%->%s*StepsResult", ""))
        end
        expect.equal(answers, 19, "the calls of Store, Slice and PlayerHandle that answer a result")
        local results = read("src/ResultTypes.luau")
        expect.truthy(
            string.find(results, "export type ApplyResult<R, T> =[^\n]*reason: ApplyReason") ~= nil,
            "ApplyResult answers ApplyReason"
        )
        expect.truthy(string.find(results, "reason: StepsReason,") ~= nil, "StepsResult answers StepsReason")
        expect.truthy(
            string.find(source, "export type AllowHook = %(request: Request%) %-> AllowReason%?") ~= nil,
            "an allow hook answers an AllowReason"
        )
    end)

    spec.test("every answer of the store goes through the check of its call", function(expect)
        local store = read("src/core/store/createStore.luau") .. read("src/core/store/createCheckedCalls.luau")
        local handle = read("src/core/store/createSliceHandle.luau")
        for _, call in ReasonFormat.CALLS do
            if call.list == "ALLOW" or call.list == "BLOCK" then
                continue
            end
            local name = string.match(call.calls[1], "([%w]+)$") or call.calls[1]
            local text = if call.list == "UPDATE" then handle else store
            local checked = string.find(text, `ReasonFormat.{call.list},%s*"{call.calls[1]}",%s*unexpected`)
            expect.truthy(checked ~= nil, `{call.calls[1]} answers through ReasonFormat.{call.list} ({name})`)
        end
        -- No public call is the plumbing itself, whose reasons are any `Reason`: each is given
        -- through `createCheckedCalls`.
        for _, plumbing in { "admin%.%w+Async,", "tools%.%w+Async,", "records%.%w+Async,", "createViews%(context%)," } do
            expect.equal(string.match(store, `\n        %w+ = {plumbing}`), nil, `a call is given as {plumbing}`)
        end
        -- The hooks of the game and of the plug-ins are asked with the reasons they may give.
        expect.truthy(string.find(read("src/core/store/askAllow.luau"), "ReasonFormat.ALLOW") ~= nil, "askAllow")
        for _, path in
            {
                "src/core/session/moveRefusal.luau",
                "src/core/session/reservationOf.luau",
                "src/core/store/createHost.luau",
            }
        do
            expect.truthy(string.find(read(path), "ReasonFormat.BLOCK") ~= nil, path)
        end
    end)

    spec.test("the reasons page says which calls answer each reason, as the lists do", function(expect)
        local page = read("docs/reference/reasons.md")
        expect.truthy(
            string.find(page, reasonsByCall(), 1, true) ~= nil,
            "the table of reasons by call is the one ReasonFormat gives"
        )
    end)

    spec.test("an unlisted reason raises in tests, and elsewhere is reported and stands in", function(expect)
        local load: { KuraTypes.LoadReason } = ReasonFormat.LOAD
        local failures: { string } = {}
        local function contextIn(environment: string): SessionTypes.Context
            -- Only the two fields `unexpectedReason` reads; the rest of a context is not needed.
            local fields: { [string]: unknown } = {
                environment = environment,
                raise = function(message: string)
                    table.insert(failures, message)
                end,
            }
            return (fields :: unknown) :: SessionTypes.Context
        end
        expect.equal(narrowReason("Corrupt", load, "loadAsync", unexpectedReason(contextIn("test"))), "Corrupt")
        local message = expect.fails(function()
            narrowReason("Refused", load, "loadAsync", unexpectedReason(contextIn("test")))
        end, "a load never answers Refused")
        expect.truthy(string.find(message, 'loadAsync answered the reason "Refused"', 1, true) ~= nil, message)
        expect.equal(#failures, 0, "a test raises, it does not report")
        local live = narrowReason("Refused", load, "loadAsync", unexpectedReason(contextIn("live")))
        expect.equal(live, ReasonFormat.LOAD[1], "the first reason of the list stands in")
        expect.equal(#failures, 1, "reported once on a live server")
    end)

    spec.test("a hook that answers a reason its kind may not give refuses nothing and is reported", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        game.store.loadAsync(USER)
        game.store.allow(function(_: KuraTypes.Request): KuraTypes.AllowReason?
            -- A game whose hook answers a reason of another kind: Luau would refuse it typed.
            local wrong: unknown = "Busy"
            return wrong :: KuraTypes.AllowReason
        end)
        local earned = game.store.apply(USER, game.earn, 5)
        expect.equal(if earned.ok then "ok" else earned.reason, "ok", "the hook refused nothing")
        local reported = false
        for _, failure in world.failures do
            reported = reported or string.find(failure, 'answered "Busy"', 1, true) ~= nil
        end
        expect.truthy(reported, "the wrong answer is reported")
    end)
end
