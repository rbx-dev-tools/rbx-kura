-- One instance of a server for the specs of trades across instances (design 36): a store of its
-- own name with one slice of unique items, and the operations that put an item in and take one
-- out. They are named after the store ("<storeName>.put", "<storeName>.take"), as a game names
-- the operations of distinct features; `operationPrefix` gives them another prefix, so that two
-- instances can declare the same names (a slice declared in two stores).
local KuraTypes = require("../../src/KuraTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TradeTypes = require("./TradeTypes")
local createStore = require("../../src/core/store/createStore")

type Items = TradeTypes.Items

local function createItemStore(
    services: ServiceTypes.Services,
    storeName: string,
    operationPrefix: string?
): TradeTypes.ItemStore
    local store = createStore({ services = services, storeName = storeName })
    local slice = store.slice<<Items>>({ key = "items", default = { items = {} } })
    local prefix = operationPrefix or storeName
    local put = slice.operation({
        name = `{prefix}.put`,
        run = function(data, item: string): (Items?, nil)
            if data.items[item] then
                return nil, nil
            end
            local items = table.clone(data.items)
            items[item] = true
            return { items = items }, nil
        end,
    })
    local take = slice.operation({
        name = `{prefix}.take`,
        run = function(data, item: string): (Items?, nil)
            if not data.items[item] then
                return nil, nil
            end
            local items = table.clone(data.items)
            items[item] = nil
            return { items = items }, nil
        end,
    })
    return {
        store = store,
        slice = slice,
        put = put,
        take = take,
        holds = function(id: KuraTypes.Id, item: string): boolean?
            local held = store.read(id, slice)
            return if held ~= nil then held.items[item] == true else nil
        end,
    }
end

return createItemStore
