-- An amount counted per item, with its cache (requirement A10, design 19.3, 35.4): `items` gives
-- the item table of a value of the slice, `count` what one item adds to the amount. The result is
-- a function a slice gives among its valuables:
--
--   valuables = { materials = perItem(function(data: Bag) return data.items end, function(item: Item)
--       return if item.kind == "material" then item.count else 0
--   end) }
--
-- Kept for its cost alone: each frozen item keeps its count in a weak cache, and a frozen item
-- table its sum: a value is immutable and an item a change did not touch keeps its identity (copy
-- mode restores it), so only the new items are counted. On an inventory of 2,000 items the full
-- pass of an amount costs 235 us on a live server and the cached one 36 us (requirements, section
-- 0). A set of unique ids has no such helper: it is built whole at each call. A table that is not
-- frozen whole by the library (`deepFrozen`: a slice whose freeze a live game turned off, an item
-- an operation just made, a table the game froze itself with `table.freeze`, which is shallow) is
-- counted every time, so the cache can never hold a count that changed. `items` and `count` must
-- be pure.
local LibraryFormat = require("../../libraries/LibraryFormat")
local asTable = require("../../libraries/asTable")
local deepFrozen = require("../../libraries/deepFrozen")

local function perItem<T, K, I>(items: (data: T) -> { [K]: I }, count: (item: I) -> number): (data: T) -> number
    local perTable: { [unknown]: number } = {}
    setmetatable(perTable, LibraryFormat.WEAK_KEYS)
    local perList: { [unknown]: number } = {}
    setmetatable(perList, LibraryFormat.WEAK_KEYS)
    return function(data: T): number
        local list = items(data)
        local frozenList = deepFrozen[list] == true
        local known = if frozenList then perList[list] else nil
        if known ~= nil then
            return known
        end
        local sum = 0
        for _, item in list do
            local fields = asTable(item)
            local frozen = fields ~= nil and deepFrozen[fields] == true
            local cached = if frozen then perTable[fields] else nil
            if cached ~= nil then
                sum += cached
            else
                local amount = count(item)
                if frozen then
                    perTable[fields] = amount
                end
                sum += amount
            end
        end
        if frozenList then
            perList[list] = sum
        end
        return sum
    end
end

return perItem
