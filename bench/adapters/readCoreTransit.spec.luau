local InboxFormat = require("../../src/modules/inbox/InboxFormat")
local SpecTypes = require("../spec/SpecTypes")
local readCoreTransit = require("./readCoreTransit")

-- An entry of a zone of the transfers module, carrying the arguments the test game gave.
local function entry(seq: number, args: unknown): { [string]: unknown }
    return {
        from = "player/u1234567890",
        to = "world/wchest1",
        seq = seq,
        operation = "chestCoins",
        args = args,
        amounts = {},
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("the ids of the outbox, the inbox and the parked entries are in transit", function(expect)
        local zones: { [string]: unknown } = {
            [InboxFormat.ZONE_OUTBOX] = { ["world/wchest1#1"] = entry(1, { id = "deposit1", amount = 3 }) },
            [InboxFormat.ZONE_INBOX] = { ["player/u1234567890#2"] = entry(2, { id = "gift2", amount = 1 }) },
            [InboxFormat.ZONE_PARKED] = { ["player/u1234567890#3"] = entry(3, { id = "item3" }) },
            [InboxFormat.ZONE_APPLIED] = { ["player/u1234567890"] = 3 },
        }
        expect.equal(readCoreTransit(zones), { deposit1 = true, gift2 = true, item3 = true })
    end)

    spec.test("an entry that is not a delivery, or carries no id, is not counted", function(expect)
        local zones: { [string]: unknown } = {
            [InboxFormat.ZONE_OUTBOX] = { ["world/wchest1#1"] = { seq = "one" } },
            [InboxFormat.ZONE_INBOX] = { ["player/u1234567890#2"] = entry(2, { amount = 1 }) },
        }
        expect.equal(readCoreTransit(zones), {})
        expect.equal(readCoreTransit({}), {})
    end)
end
