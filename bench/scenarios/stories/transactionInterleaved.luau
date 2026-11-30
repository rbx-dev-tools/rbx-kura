local DataStoreTypes = require("../../fakes/DataStoreTypes")
local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

-- What is thrown at the transaction, at the commit the seed picks.
local INJECTIONS = { "crash", "writer", "contender" }

local scenario: ScenarioTypes.Scenario = {
    name = "transactionInterleaved",
    summary = "A trade goes through the library's transaction across two keys while, at a step the "
        .. "seed picks, the server crashes, another server writes one of the keys, or another "
        .. "server asks for one of the profiles. The trade must be whole or absent.",
    proves = { "T2" },
    needs = { "transactions" },
    lossless = false,
    run = function(stage)
        local world, random = stage.world, stage.random
        local a = stage.server("A")
        local c = stage.server("C")
        joinMany(stage, "A", 1001, 2)
        stage.sleep(random.range(20, 120))
        -- The seller needs an item to sell, and the buyer coins to pay with.
        stage.act("A", 1002, "mint")
        stage.act("A", 1001, "earn")
        stage.sleep(0.1)

        -- The injection fires at the `step`-th profile write of A after the trade starts; step 0
        -- fires before the first one.
        local injection = INJECTIONS[random.integer(1, #INJECTIONS)]
        local step = random.integer(0, 3)
        local target = stage.adapter.keyOf(random.integer(1001, 1002))
        local seen = 0
        local stop: (() -> ())? = nil

        local function inject()
            if stop then
                stop()
            end
            world.history.record({ kind = "injection", detail = injection, amount = step, key = target })
            if injection == "crash" then
                a.crash()
            elseif injection == "writer" then
                -- A write that leaves the value as it is but moves the key on: an inbox delivery
                -- or a release request would do the same to a compare-and-set in progress.
                c.spawn(function()
                    pcall(function()
                        c.getDataStore(stage.adapter.store):UpdateAsync(target, function(value)
                            return value
                        end)
                    end)
                end)
            else
                stage.platform.leave(1002, true)
                stage.platform.join(1002, "C")
            end
        end

        stop = world.watchCommits(function(commit: DataStoreTypes.Commit)
            if commit.writer == "A" and commit.store == stage.adapter.store then
                seen += 1
                if seen == step then
                    inject()
                end
            end
        end)
        stage.act("A", 1001, "trade", { other = 1002 })
        if step == 0 then
            inject()
        end
        stage.sleep(random.range(60, 120))
        if stop then
            stop()
        end
        stage.platform.notice(1002, "A")
        stage.sleep(120)
    end,
}

return scenario
