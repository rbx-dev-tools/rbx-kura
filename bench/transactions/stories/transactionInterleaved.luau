local TradeFormat = require("../TradeFormat")
local TradeTypes = require("../TradeTypes")
local TransferFormat = require("../../transfers/TransferFormat")
local openMarket = require("../openMarket")

-- A write that changes nothing and moves the key on.
local function identity(value: unknown): (unknown, { number }?, { [string]: unknown }?)
    return value, nil, nil
end

-- What is thrown at the trade, at the write the seed picks.
local INJECTIONS = { "crash", "writer", "freeze", "leave" }

local scenario: TradeTypes.Scenario = {
    name = "transactionInterleaved",
    summary = "A trade between two players of one server while, at the write the seed picks, the "
        .. "server crashes or freezes, another server writes one of the keys, or a participant "
        .. "leaves for another server. The trade must be whole or absent.",
    proves = { "T2", "P1" },
    patterns = { "CommitBeforeAllPrepared", "LiftWithoutAbort" },
    run = function(stage)
        local world, random = stage.world, stage.random
        local a, c = stage.node("A"), stage.node("C")
        local items = openMarket(stage, a, { 1001, 1002 }, 100)

        local injection = INJECTIONS[random.integer(1, #INJECTIONS)]
        -- The injection fires at the `step`-th write of A after the trade starts, in any store:
        -- prepares, decision, resolves, removal. Step 0 fires before the first one.
        local step = random.integer(0, 6)
        local target = random.integer(1001, 1002)
        local fired = false

        local function inject()
            if fired then
                return
            end
            fired = true
            world.history.record({ kind = "injection", detail = injection, amount = step, user = target })
            if injection == "crash" then
                a.server.crash()
            elseif injection == "freeze" then
                a.server.freeze()
            elseif injection == "leave" then
                stage.leave(a, target)
                stage.join(c, target)
            else
                -- Writes that leave the values as they are and move the keys on: a deposit or a
                -- release request would do the same to a compare and set in progress.
                c.server.spawn(function()
                    pcall(function()
                        c.server.getDataStore(TransferFormat.PLAYER_STORE):UpdateAsync(`u{target}`, identity)
                    end)
                    for _, key in world.backend.keys(TradeFormat.DECISION_STORE) do
                        pcall(function()
                            c.server.getDataStore(TradeFormat.DECISION_STORE):UpdateAsync(key, identity)
                        end)
                    end
                end)
            end
        end

        local stop = stage.watchWrites("A", function(count: number)
            if count == step then
                inject()
            end
        end)
        local item = items[1001]
        if item ~= nil then
            stage.trade(a, 1001, 1002, item, random.integer(1, 100))
        end
        if step == 0 then
            inject()
        end
        stage.sleep(random.range(45, 120))
        stop()
        if a.server.status() == "frozen" then
            a.server.thaw()
        end
        -- Both players end on the other server, whatever happened to the first.
        stage.leave(a, 1001)
        stage.leave(a, 1002)
        stage.join(c, 1001)
        stage.join(c, 1002)
        stage.sleep(120)
    end,
}

return scenario
