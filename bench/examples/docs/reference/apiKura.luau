-- API reference page, the `Kura` entry: what a game calls on the library itself. Each piece is
-- shown under the heading of its call; the spec runs the whole file as one server script.
local DocsTypes = require("../DocsTypes")

type Item = { kind: string, count: number }
type Bag = { items: { Item } }

return function(Kura: DocsTypes.Library)
    --- page
    --- piece createStore
    local store = Kura.createStore({ storeName = "mygame" }) -- one per game, in a server Script
    --- end piece
    --- piece serializers
    local DEFAULT_PLOT = { name = "My plot", thumbnail = "" } -- `thumbnail`: any bytes
    local plot = store.slice({
        key = "plot",
        default = DEFAULT_PLOT,
        serializer = Kura.serializers.record(DEFAULT_PLOT, { thumbnail = Kura.serializers.bytes }),
    })
    --- end piece
    --- piece perItem
    local bag = store.slice<<Bag>>({
        key = "bag",
        default = { items = {} },
        valuables = { -- each frozen item keeps what it adds: a save counts only new items
            materials = Kura.perItem(function(data: Bag)
                return data.items
            end, function(item: Item)
                return item.count
            end),
        },
    })
    --- end piece
    --- piece containsBuffer
    local notes = store.slice({
        key = "notes",
        default = { text = "" },
        validate = function(value)
            return not Kura.containsBuffer(value) -- no buffer in this slice, at any depth
        end,
    })
    --- end piece
    --- piece bindPlayers
    Kura.bindPlayersAsync(store, { -- load on join, save and release on leave
        loadFailed = "Your data could not be loaded. Please rejoin.", -- the kick messages
        sessionLost = "You joined another server.",
    })
    --- end piece
    --- piece erasurePatterns
    for _, template in Kura.erasurePatterns({ "mygame" }) do
        print(template.store, template.key) -- mygame u{UserId}: declare it once in the Creator Hub
    end
    --- end piece
    --- end
    return {
        store = store,
        plot = plot,
        bag = bag,
        notes = notes,
        templates = Kura.erasurePatterns({ "mygame" }),
    }
end
