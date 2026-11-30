local CoreAdapterFormat = require("./CoreAdapterFormat")
local InboxFormat = require("../../src/modules/inbox/InboxFormat")
local SpecTypes = require("../spec/SpecTypes")
local createRecord = require("../../src/core/record/createRecord")
local createTemplate = require("../game/createTemplate")
local readCoreWorld = require("./readCoreWorld")
local writeRecord = require("../../src/core/record/writeRecord")

-- A stored chest of the core: the template in the game's slice once a server credited it, and one
-- deposit waiting in its inbox.
local function chest(credited: boolean): { [string]: unknown }
    local record = createRecord("job-1234567890:1", { build = "bench", server = "A", place = 1234567890, at = 0 })
    if credited then
        local data = createTemplate()
        data.deposits.deposit1 = 4
        data.items.item2 = true
        record.data[CoreAdapterFormat.SLICE_KEY] = data
    end
    record.zones[InboxFormat.ZONE_INBOX] = {
        ["player/u1234567890#2"] = {
            from = "player/u1234567890",
            to = "world/wchest1",
            seq = 2,
            operation = "chestCoins",
            args = { id = "deposit3", amount = 2 },
            amounts = {},
        },
    }
    return writeRecord(record)
end

return function(spec: SpecTypes.Spec)
    spec.test("a chest no server credited holds nothing, and its deposit is in transit", function(expect)
        local read = readCoreWorld(chest(false))
        expect.equal(read.chest, nil, "chest")
        expect.equal(read.inTransit, { deposit3 = true }, "in transit")
    end)

    spec.test("a credited chest holds the deposits and items of the game's slice", function(expect)
        local read = readCoreWorld(chest(true))
        expect.equal(read.chest, { deposits = { deposit1 = 4 }, items = { item2 = true } }, "chest")
        expect.equal(read.inTransit, { deposit3 = true }, "in transit")
    end)

    spec.test("a value that is not a record is no chest", function(expect)
        expect.equal(readCoreWorld("text"), {})
    end)
end
