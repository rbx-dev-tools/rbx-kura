local AdapterTypes = require("../../adapters/AdapterTypes")
local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")

local NAMES = { "A", "B", "V" }
-- The players, who hold, change and release their records, then the ids that were never played:
-- their keys hold nothing, and each view of one is a read the cache does not save.
local FIRST_PLAYER, LAST_PLAYER = 1001, 1010
local LAST_VIEWED = 1300
local VIEW_SECONDS = 300
-- A view every this long on V, and ten times less often on A and B.
local VIEW_GAP_SECONDS = 0.1
-- The views of the scenario are limited by the read floor of the loads, not by their own rate.
local VIEW_READS_PER_MINUTE = 100000

-- Each server runs, beside its game, an instance of the library that only views: it holds no
-- record, so every view goes to the key, on the request budget of the server its game loads on.
local scenario: ScenarioTypes.Scenario = {
    name = "viewWhileHeld",
    summary = "Servers view records others hold, change, move and release, under read errors, a "
        .. "freeze and failed saves, fast enough to drain a server's read budget.",
    proves = { "A17" },
    needs = { "view" },
    lossless = false,
    run = function(stage)
        local history = stage.world.history
        for _, name in NAMES do
            stage.server(name)
        end
        joinMany(stage, "A", FIRST_PLAYER, 5)
        joinMany(stage, "B", FIRST_PLAYER + 5, 3)
        joinMany(stage, "V", FIRST_PLAYER + 8, 2)
        local viewers: { [string]: AdapterTypes.Library } = {}
        for _, name in NAMES do
            local server = stage.world.findServer(name)
            assert(server, `no server named {name}`)
            stage.onServer(name, function()
                viewers[name] =
                    stage.adapter.boot(server, { build = createBuild(), viewReadsPerMinute = VIEW_READS_PER_MINUTE })
            end)
        end

        local views = 0
        local function view(name: string)
            local server = stage.world.findServer(name)
            local viewer = viewers[name]
            local look = if viewer ~= nil then viewer.view else nil
            if server == nil or look == nil or server.status() ~= "running" then
                return
            end
            local userId = if stage.random.chance(0.5)
                then stage.random.integer(FIRST_PLAYER, LAST_PLAYER)
                else stage.random.integer(LAST_PLAYER + 1, LAST_VIEWED)
            views += 1
            local id = tostring(views)
            server.spawn(function()
                history.record({ kind = "viewStart", server = name, user = userId, id = id })
                local answer = look(userId)
                local state = if not answer.exists then "absent" elseif answer.held then "held" else "free"
                history.record({
                    kind = "view",
                    server = name,
                    user = userId,
                    id = id,
                    result = answer.reason or "ok",
                    detail = state,
                    value = answer.data,
                })
            end)
        end

        -- The rules of the failure in force, and whether it is over.
        local failing: { () -> () }? = nil
        local failed = false
        local frozen = false
        local gone: { number } = {}
        local elapsed = 0
        while elapsed < VIEW_SECONDS do
            stage.sleep(VIEW_GAP_SECONDS)
            elapsed += VIEW_GAP_SECONDS
            view("V")
            if stage.random.chance(0.1) then
                view(NAMES[stage.random.integer(1, 2)])
            end
            -- A player changes server now and then: their record is released and taken again.
            if stage.random.chance(0.004) then
                local userId = stage.random.integer(FIRST_PLAYER, LAST_PLAYER)
                if stage.platform.whereIs(userId) ~= nil then
                    stage.platform.leave(userId)
                end
                stage.platform.join(userId, NAMES[stage.random.integer(1, #NAMES)])
            end
            -- The failures of the core: reads that fail on the viewing server, saves that fail on
            -- A, and B frozen with its players gone elsewhere.
            if failing == nil and not failed and elapsed >= 60 then
                failing = {
                    stage.world.faults.add({ kind = "error", server = "V", op = "GetAsync", chance = 0.3 }),
                    stage.world.faults.add({ kind = "error", server = "A", op = "UpdateAsync", chance = 0.3 }),
                }
            elseif failing ~= nil and elapsed >= 120 then
                for _, restore in failing do
                    restore()
                end
                failing, failed = nil, true
            end
            local b = stage.world.findServer("B")
            if b ~= nil and not frozen and elapsed >= 150 then
                frozen = true
                b.freeze()
                for userId = FIRST_PLAYER, LAST_PLAYER do
                    if stage.platform.whereIs(userId) == "B" then
                        stage.platform.leave(userId, true)
                        stage.platform.join(userId, "V")
                        table.insert(gone, userId)
                    end
                end
            elseif b ~= nil and b.status() == "frozen" and elapsed >= 200 then
                b.thaw()
                for _, userId in gone do
                    stage.platform.notice(userId, "B")
                end
            end
        end
        stage.sleep(120)
    end,
}

return scenario
