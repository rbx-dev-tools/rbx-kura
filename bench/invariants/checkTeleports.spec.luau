local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkHistory = require("./checkHistory")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local createBuild = require("../game/createBuild")
local runScenario = require("../scenarios/runScenario")
local scenarios = require("../scenarios/scenarios")

return function(spec: SpecTypes.Spec)
    local naive = adapterFactories.naive()

    local function event(kind: string, server: string, result: string?, detail: string?): SimTypes.EventFields
        return { kind = kind, server = server, user = 1001, result = result, detail = detail }
    end

    spec.test("a player sent and loaded at once by the destination breaches nothing", function(expect)
        local report = checkSynthetic(naive, false, function(world)
            world.history.record(event("teleportStart", "A"))
            world.history.record(event("teleport", "A", "arrive", "B"))
            world.history.record(event("teleportEnd", "A", "Sent"))
            world.sleep(0.5)
            world.history.record(event("loaded", "B"))
        end)
        expect.equal(countViolations(report, "E9"), 0)
    end)

    spec.test("a destination that waits for the record breaches E9", function(expect)
        local report = checkSynthetic(naive, false, function(world)
            world.history.record(event("teleportStart", "A"))
            world.history.record(event("teleport", "A", "arrive", "B"))
            world.history.record(event("teleportEnd", "A", "Sent"))
            world.sleep(36)
            world.history.record(event("loaded", "B"))
        end)
        expect.equal(countViolations(report, "E9", "waited for the record"), 1)
    end)

    spec.test("a player sent in a teleport the library cancelled breaches E9", function(expect)
        for _, reason in { "SaveFailed", "SaveUnknown" } do
            local report = checkSynthetic(naive, false, function(world)
                world.history.record(event("teleportStart", "A"))
                world.history.record(event("teleport", "A", "arrive", "B"))
                world.history.record(event("teleportEnd", "A", reason))
                world.history.record(event("loaded", "B"))
            end)
            expect.equal(countViolations(report, "E9", "not confirmed"), 1, reason)
        end
    end)

    spec.test("a player who was not sent after all and gets no session again breaches E9", function(expect)
        local function stays(loadedAgain: boolean)
            return checkSynthetic(naive, false, function(world)
                world.history.record(event("teleportStart", "A"))
                world.history.record(event("teleport", "A", "initFailed", "B"))
                world.history.record(event("teleportEnd", "A", "Sent"))
                world.sleep(2)
                if loadedAgain then
                    world.history.record(event("loaded", "A"))
                end
                world.sleep(120)
            end)
        end
        expect.equal(countViolations(stays(true), "E9"), 0)
        expect.equal(countViolations(stays(false), "E9", "never got a session"), 1)
    end)

    spec.test("a player sent while the server still holds their record breaches E9", function(expect)
        local adapter = adapterFactories.playerdata()
        local report = checkSynthetic(adapter, false, function(world)
            local server = world.addServer("A")
            local done = false
            server.spawn(function()
                local library = adapter.boot(server, { build = createBuild() })
                world.history.record(event("loadStart", "A"))
                library.load(1001, {
                    onSave = function() end,
                    onSessionLost = function() end,
                    cancelled = function(): boolean
                        return false
                    end,
                })
                world.history.record(event("loaded", "A"))
                -- A game that calls TeleportService itself, with the record still held.
                world.history.record(event("teleport", "A", "arrive", "B"))
                done = true
            end)
            while not done do
                world.sleep(0.1)
            end
            server.crash()
        end)
        expect.equal(countViolations(report, "E9", "still held their record"), 1)
    end)

    spec.test("the teleport scenarios do not run on a library that cannot teleport", function(expect)
        local found = 0
        for _, scenario in scenarios do
            if string.sub(scenario.name, 1, 8) == "teleport" then
                found += 1
                local result = runScenario(scenario, adapterFactories.profilestore(), 1)
                expect.equal(result.applicable, false, scenario.name)
                expect.equal(result.missing, "teleport")
            end
        end
        expect.equal(found, 4)
    end)

    spec.test("each teleport scenario plays its case on the core, and breaches nothing", function(expect)
        local adapter = adapterFactories.playerdata()
        -- What each story must have gone through at least once in its first seeds.
        local expected: { [string]: string } = {
            teleportSaved = "Sent",
            teleportSaveFailed = "SaveFailed",
            teleportSaveUnknown = "SaveUnknown",
            teleportInitFailed = "SendFailed",
        }
        for _, scenario in scenarios do
            local wanted = expected[scenario.name]
            if wanted ~= nil then
                local seen = 0
                for seed = 1, 3 do
                    local result = runScenario(scenario, adapter, seed)
                    local report = checkHistory(result)
                    expect.equal(report.violations, {}, `{scenario.name}, seed {seed}`)
                    for _, recorded in result.world.history.events do
                        if recorded.kind == "teleportEnd" and recorded.result == wanted then
                            seen += 1
                        end
                    end
                end
                expect.truthy(seen > 0, `{scenario.name} never answered {wanted}`)
            end
        end
    end)
end
