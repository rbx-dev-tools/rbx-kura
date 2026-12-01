-- `send` on the real core, through the transfer stage of the bench: what one write carries, and
-- the refusals that change nothing.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TransferFormat = require("../../../bench/transfers/TransferFormat")
local TransferTypes = require("../../../bench/transfers/TransferTypes")
local bufferOf = require("../../../bench/spec/bufferOf")
local findStored = require("../../../bench/transfers/findStored")
local readBalance = require("../../../bench/transfers/readBalance")
local runOnStage = require("../../../bench/transfers/runOnStage")
local shaped = require("../../../bench/transfers/shaped")
local startPair = require("../../../bench/transfers/startPair")

local COINS = TransferFormat.COINS_SAMPLE

return function(spec: SpecTypes.Spec)
    spec.test("the debit, the sequence number and the outbox entry are one write", function(expect)
        runOnStage(5, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            local commits = 0
            stage.world.watchCommits(function(commit)
                local source = if commit.key == "u1001" then findStored(stage.world, "player/u1001") else nil
                if source ~= nil then
                    commits += 1
                    local gifts = 0
                    for _ in shaped(COINS, source.record.data.coins or COINS).sent do
                        gifts += 1
                    end
                    expect.equal(source.sent["player/u1002"] or 0, gifts, "sent follows the debits")
                end
            end)
            startPair(stage, a, b)
            for _ = 1, 5 do
                stage.gift(a, 1001, 1002, 5)
                stage.sleep(stage.random.range(0, 3))
            end
            stage.sleep(15)
            expect.truthy(commits > 5, "the source was written")
        end)
    end)

    spec.test("a transfer is refused before anything changes", function(expect)
        runOnStage(6, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            startPair(stage, a, b)
            local function reason(pending: TransferTypes.Pending?): string?
                local result = pending and pending.result()
                return if result ~= nil and not result.ok then result.reason else nil
            end
            expect.equal(reason(stage.gift(a, 1001, 1001, 5)), "SameRecord")
            expect.equal(reason(stage.gift(a, 1003, 1002, 5)), "NotLoaded")
            expect.equal(reason(stage.gift(a, 1001, 1002, 500)), "Refused", "the debit said no")
            expect.equal(reason(a.inbox.send(1001, 1002, a.gift, { id = "g", amount = 0 / 0 })), "Invalid")
            local blob = { id = "g", amount = 1, note = bufferOf(1) }
            expect.equal(
                reason(a.inbox.send(1001, 1002, a.gift, blob)),
                "Invalid",
                "a buffer, refused before the debit"
            )
            local allow = a.core.host.allow
            a.core.host.allow = function(_, channel: string): PlayerDataTypes.Reason?
                return if channel == "gifts" then "Closed" else nil
            end
            expect.equal(reason(stage.gift(a, 1001, 1002, 5)), "Closed", "the switch of the channel")
            expect.equal(reason(stage.letter(a, 1001, 1002)), nil, "another channel is open")
            a.core.host.allow = allow
            expect.equal(readBalance(a, 1001), 100, "no refusal took a coin")
            expect.fails(function()
                a.inbox.send(1001, 1002, b.gift, { id = "g", amount = 1 })
            end, "a transfer of another instance")
        end, { outboxMaxEntries = 2 })

        runOnStage(7, function(stage)
            local a = stage.node("A")
            startPair(stage, a, nil)
            local heal = stage.world.faults.add({ kind = "error", op = "UpdateAsync", key = "u1002" })
            local first, second = stage.gift(a, 1001, 1002, 5), stage.gift(a, 1001, 1002, 5)
            expect.equal(first and first.status(), "pending")
            expect.equal(second and second.status(), "pending")
            local third = stage.gift(a, 1001, 1002, 5)
            expect.equal(third and third.result(), { ok = false, reason = "OutboxFull" })
            heal()
        end, { outboxMaxEntries = 2 })
    end)
end
