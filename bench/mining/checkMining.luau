-- What the keys hold at the end of a mining run, read from the service itself (no server, no
-- cache), against the one rule of the scenario: every block the world was made with is in
-- exactly one place, a cell of its committed region or an item of a record (a bag, the chest,
-- the ground), whatever it went through (mined, placed, crafted, given, stored, dropped, taken).
-- A region with no record, or one never generated, counts with the terrain its next load makes.
--
--   T2     a mined block is still in its region and its item exists too (a copy), or a block is
--          in neither (a loss): its change and its item did not move together
--   T6     a record still holds a pending transaction at rest
--   CHECK  a value is not a record, an id that no block had, a thread threw, no rest
--
-- Returns the number of blocks checked.
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local WorldTypes = require("../sim/WorldTypes")
local asTable = require("../../src/libraries/asTable")
local cellBlock = require("./cellBlock")
local initialBlocks = require("./initialBlocks")
local readRecord = require("../../src/core/record/readRecord")
local readZone = require("../../modules/transactions/readZone")
local regionIdOf = require("./regionIdOf")

local function checkMining(world: WorldTypes.World, violations: { MiningTypes.Violation }): number
    local function breach(id: string, rule: string, detail: string)
        table.insert(violations, { id = id, rule = rule, detail = detail })
    end
    local places: { [number]: { string } } = {}
    local function add(id: number, place: string)
        local list = places[id] or {}
        places[id] = list
        table.insert(list, place)
    end

    -- Every record of a store, narrowed, with the pending transactions reported.
    local function records(store: string, visit: (key: string, data: { [string]: unknown }) -> ())
        for _, key in world.backend.keys(store) do
            local record = readRecord((world.backend.read(store, key)))
            if record == nil then
                breach("CHECK", "a stored value is not a record", `{store}/{key}`)
            else
                local pending = readZone(record.zones[TransactionFormat.ZONE]).pending
                if pending ~= nil then
                    breach("T6", "a record still holds a pending transaction at rest", `{store}/{key}: {pending.id}`)
                end
                visit(key, record.data)
            end
        end
    end

    local function items(where: string, value: unknown)
        local fields = asTable(value)
        if fields == nil then
            return
        end
        for _, part in { "blocks", "tools" } do
            local set = asTable(fields[part])
            if set ~= nil then
                for id in set do
                    local number = tonumber(id)
                    if number == nil then
                        breach("CHECK", "an item id that is not a block id", `{where}: {tostring(id)}`)
                    else
                        add(number, `{where}:{part}`)
                    end
                end
            end
        end
    end

    local terrain: { [number]: string } = {}
    records(MiningFormat.REGION_STORE, function(key: string, data: { [string]: unknown })
        local index = tonumber(string.match(key, "%-r(%d+)$"))
        local region = asTable(data.region)
        local blocks = if region ~= nil then region.blocks else nil
        local bytes = if type(blocks) == "buffer"
            then buffer.tostring(blocks)
            elseif type(blocks) == "string" then blocks
            else ""
        if index ~= nil and bytes ~= "" then
            terrain[index] = bytes
        end
    end)
    local universe: { number } = {}
    for index = 1, MiningFormat.REGION_COUNT do
        local made, ids = initialBlocks(index)
        table.move(ids, 1, #ids, #universe + 1, universe)
        local bytes = terrain[index] or made
        for cell = 0, MiningFormat.CELLS - 1 do
            local id = cellBlock(bytes, cell)
            if id ~= 0 then
                add(id, `{regionIdOf(index)}#{cell}`)
            end
        end
    end
    records(MiningFormat.PLAYER_STORE, function(key: string, data: { [string]: unknown })
        items(key, data.bag)
    end)
    records(MiningFormat.WORLD_STORE, function(key: string, data: { [string]: unknown })
        items(`{key}.chest`, data.chest)
        items(`{key}.ground`, data.ground)
    end)

    local known: { [number]: boolean } = {}
    for _, id in universe do
        known[id] = true
        local found = places[id] or {}
        if #found > 1 then
            breach("T2", "a mined block and its item both exist: a copy", `{id} in {table.concat(found, ", ")}`)
        elseif #found == 0 then
            breach("T2", "a block is neither in its region nor an item: a loss", tostring(id))
        end
    end
    for id, found in places do
        if not known[id] then
            breach("CHECK", "an id that no block of the world had", `{id} in {table.concat(found, ", ")}`)
        end
    end
    return #universe
end

return checkMining
