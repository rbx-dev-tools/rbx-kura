-- The rules of `checkAwayTimes` (requirement A20) on histories written by hand: the core breaks
-- none of them by itself.
local InvariantFormat = require("./InvariantFormat")
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local WorldTypes = require("../sim/WorldTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local writeRecord = require("../../src/core/record/writeRecord")

local USER = 1001

return function(spec: SpecTypes.Spec)
    local core = adapterFactories.playerdata()

    -- A write of the record: held by `holder` (nil when free), at `epoch`, last saved by `saved`.
    local function commit(history: SimTypes.History, epoch: number, holder: string?, saved: number?)
        history.record({
            kind = "commit",
            server = "A",
            store = core.store,
            key = core.keyOf(USER),
            detail = "UpdateAsync",
            value = writeRecord({
                format = 2,
                data = {},
                meta = {
                    owner = { sessionId = holder, epoch = epoch, renewCount = saved or 0 },
                    lastSession = if saved ~= nil then { session = `job-a#{epoch}`, revision = saved } else nil,
                },
                zones = {},
            }),
        })
    end

    local function loaded(world: WorldTypes.World, away: number?)
        world.history.record({
            kind = "loaded",
            server = "B",
            user = USER,
            value = { awaySeconds = away, loaded = SimFormat.EPOCH_SECONDS + world.scheduler.now() },
        })
    end

    -- A first session that saves twice and leaves at 30 s, then a load at 130 s.
    local function played(world: WorldTypes.World)
        world.history.record({ kind = "awayWatch" })
        commit(world.history, 1, "job-a#1", nil)
        world.sleep(10)
        commit(world.history, 1, "job-a#1", 1)
        world.sleep(20)
        commit(world.history, 1, nil, 2)
        world.sleep(50)
        -- A deposit: no owner write.
        commit(world.history, 1, nil, 2)
        world.sleep(50)
        commit(world.history, 2, "job-b#1", 2)
    end

    spec.test("the gap between the service's stamps breaches nothing, and a first session needs none", function(expect)
        local report = checkSynthetic(core, false, function(world)
            world.history.record({ kind = "awayWatch" })
            commit(world.history, 1, "job-a#1", nil)
            loaded(world, nil)
            world.sleep(1)
            played(world)
            loaded(world, 100)
        end)
        expect.equal(countViolations(report, "A20"), 0)
    end)

    spec.test("a time away under the gap, over it by more than a renewal, or absent breaches A20", function(expect)
        local told: { { away: number? } } =
            { { away = 99 }, { away = 100 + InvariantFormat.AWAY_OVER_SECONDS + 1 }, {} }
        for _, case in told do
            local away = case.away
            local report = checkSynthetic(core, false, function(world)
                played(world)
                loaded(world, away)
            end)
            expect.equal(countViolations(report, "A20"), 1, `told {away}`)
        end
    end)

    spec.test("nothing is judged without the scenario's watch", function(expect)
        local report = checkSynthetic(core, false, function(world)
            commit(world.history, 1, "job-a#1", nil)
            world.sleep(10)
            commit(world.history, 1, nil, 1)
            world.sleep(10)
            commit(world.history, 2, "job-b#1", 1)
            loaded(world, 3600)
        end)
        expect.equal(countViolations(report, "A20"), 0)
    end)
end
