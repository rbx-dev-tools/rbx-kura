-- The plans the runner prints: every scenario starts a playtest, configures the run and stops,
-- every phase it names exists, and the eval calls reach the harness where the place puts it.
local NamingFormat = require("../../src/core/naming/NamingFormat")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local SpecTypes = require("../spec/SpecTypes")
local StudioFormat = require("./StudioFormat")
local buildName = require("../../src/core/naming/buildName")
local findVerdictLine = require("./findVerdictLine")
local planScenario = require("./planScenario")
local studioScenarios = require("./studioScenarios")

return function(spec: SpecTypes.Spec)
    spec.test("every plan starts, configures, runs declared phases and stops", function(expect)
        for _, scenario in studioScenarios do
            local plan = scenario.plan
            expect.truthy(plan[1].kind == "start" or plan[1].kind == "solo", scenario.name)
            expect.equal(plan[2].kind, "configure", scenario.name)
            local stopped = false
            for _, action in plan do
                if action.kind == "phase" then
                    expect.truthy(scenario.phases[action.phase], `{scenario.name}/{action.phase}`)
                elseif action.kind == "stop" or action.kind == "soloStop" then
                    stopped = true
                end
            end
            expect.truthy(stopped, `{scenario.name} stops its playtest`)
        end
    end)

    spec.test("a phase is one eval that starts and waits, and one that reads the verdict", function(expect)
        local rejoin = studioScenarios[1]
        local calls = planScenario(rejoin, "abc123")
        expect.equal(calls[1].tool, "multiplayer_playtest")
        expect.equal(calls[1].arguments.numPlayers, 2)
        local configure = calls[2].arguments.code
        expect.truthy(type(configure) == "string" and string.find(configure, '"abc123-rejoin"', 1, true), "the run id")
        expect.truthy(
            type(configure) == "string" and string.find(configure, StudioFormat.LIVE_PATH, 1, true),
            "the harness"
        )
        expect.equal(calls[3].tool, "eval_server_runtime")
        expect.equal(
            calls[3].arguments.wait_until,
            `require({StudioFormat.LIVE_PATH}).harness.finished("rejoin", "change")`
        )
        expect.equal(
            calls[4].arguments.code,
            `return require({StudioFormat.LIVE_PATH}).harness.result("rejoin", "change")`
        )
    end)

    spec.test("the longest run id keeps every store name of every scenario within the limit", function(expect)
        local runId = string.rep("x", StudioFormat.MAX_RUN_ID_LENGTH)
        for _, scenario in studioScenarios do
            local context: NamingTypes.Context = {
                game = StudioFormat.GAME,
                environment = "studio",
                dataVersion = StudioFormat.DATA_VERSION,
                testRun = `{runId}-{scenario.name}`,
            }
            for _, kind in { NamingFormat.PLAYER_KIND, NamingFormat.WORLD_KIND, NamingFormat.QUARANTINE_KIND } do
                local name = buildName(context, kind, nil, true)
                expect.truthy(#name.store <= NamingFormat.MAX_STORE_LENGTH, name.store)
            end
        end
    end)

    spec.test("the verdict of a closing server is found in the sink's log", function(expect)
        local log = table.concat({
            "noise",
            `{StudioFormat.LOG_PREFIX} abc123 closeSaves close \{"ok":false\}`,
            `{StudioFormat.LOG_PREFIX} other closeSaves close \{"ok":false\}`,
            `{StudioFormat.LOG_PREFIX} abc123 closeSaves close \{"ok":true\}\r`,
        }, "\n")
        expect.equal(findVerdictLine(log, "abc123", "closeSaves", "close"), '{"ok":true}')
        expect.equal(findVerdictLine(log, "abc123", "crowd", "load"), nil)
    end)
end
