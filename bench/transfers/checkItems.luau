-- Unique items across the stored records (requirement I1, and T1 for the dropped ones): every
-- item whose creation is durable is in exactly one place, a bag or an entry on its way.
--
--   I1  an item is in two places, or in none
--   T1  an item is in a bag while no record created it, or the list of what a record has on the
--       ground disagrees with the marks in its bag, or (at rest) an item is still on the ground
--   T3  an item was received more or fewer times than it was given
local DropFormat = require("../../src/modules/drops/DropFormat")
local TransferGameTypes = require("./TransferGameTypes")
local TransferTypes = require("./TransferTypes")
local readGround = require("../../src/modules/drops/readGround")
local shaped = require("./shaped")

local SAMPLE: TransferGameTypes.Bag = { items = {}, minted = {}, gave = {}, got = {} }

local function add(counts: { [string]: number }, id: string, amount: number)
    counts[id] = (counts[id] or 0) + amount
end

local function checkItems(
    stored: { TransferTypes.Stored },
    transit: { [string]: TransferTypes.InTransit },
    rested: boolean,
    violations: { TransferTypes.Violation }
)
    local places: { [string]: number } = {}
    local minted: { [string]: boolean } = {}
    local gave: { [string]: number } = {}
    local got: { [string]: number } = {}
    for _, one in stored do
        local listed = readGround(one.record.zones[DropFormat.ZONE_GROUND])
        local data = one.record.data.bag
        local bag = if data ~= nil then shaped(SAMPLE, data) else SAMPLE
        for id, state in bag.items do
            add(places, id, 1)
            if (state == "ground") ~= (listed[id] ~= nil) then
                table.insert(violations, {
                    id = "T1",
                    rule = "the ground list of a record and the marks of its bag disagree",
                    detail = `{one.name}: {id} is "{state}" in the bag`,
                })
            elseif state == "ground" and rested then
                table.insert(violations, {
                    id = "T1",
                    rule = "a dropped item did not go back to its owner",
                    detail = `{one.name}: {id} is still on the ground after its owner came back`,
                })
            end
        end
        for id in listed do
            if bag.items[id] == nil then
                table.insert(violations, {
                    id = "T1",
                    rule = "the ground list of a record and the marks of its bag disagree",
                    detail = `{one.name}: {id} is listed on the ground and is not in the bag`,
                })
            end
        end
        for id in bag.minted do
            minted[id] = true
        end
        for id, times in bag.gave do
            add(gave, id, times)
        end
        for id, times in bag.got do
            add(got, id, times)
        end
    end
    local moving: { [string]: number } = {}
    for _, onWay in transit do
        local carried: { string } = onWay.entry.uniques or {}
        for _, id in carried do
            add(places, id, 1)
            add(moving, id, 1)
        end
    end

    for id, count in places do
        if not minted[id] then
            table.insert(violations, {
                id = "T1",
                rule = "a credit is durable without its debit",
                detail = `{id} is held, and no record created it`,
            })
        elseif count > 1 then
            table.insert(violations, { id = "I1", rule = "a unique item is in two places", detail = `{id}: {count}` })
        end
    end
    for id in minted do
        if places[id] == nil then
            table.insert(violations, { id = "I1", rule = "a unique item is in no place", detail = id })
        end
        local given, taken = gave[id] or 0, (got[id] or 0) + (moving[id] or 0)
        if given ~= taken then
            table.insert(violations, {
                id = "T3",
                rule = "an item was not received as many times as it was given",
                detail = `{id}: given {given}, received or on its way {taken}`,
            })
        end
    end
end

return checkItems
