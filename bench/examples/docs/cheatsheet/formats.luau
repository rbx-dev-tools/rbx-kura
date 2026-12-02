-- Cheat sheet: the calls that change how data is stored, and the options of a test place. Run by
-- its spec on a server of the memory world.
local DocsTypes = require("../DocsTypes")

type Vector3 = DocsTypes.Vector3

return function(
    Kura: DocsTypes.Library,
    Vector3: DocsTypes.Vector3Class,
    isStudio: boolean,
    isTestPlace: boolean,
    userId: number
)
    --- page
    --- piece options
    local store = Kura.createStore({
        storeName = "mygame",
        storage = if isStudio then "readOnly" else "auto", -- Studio reads the live data and never writes it
        freshOnJoin = isTestPlace, -- on a test place, every player starts from the defaults
    })
    --- end piece
    --- piece formats
    type Spawn = { position: Vector3 }
    local spawn = store.slice<<Spawn>>({
        key = "spawn",
        default = { position = Vector3.new(0, 5, 0) },
        serializer = { -- a Roblox type in a slice: how to save it and load it back
            serialize = function(value: Spawn): unknown
                return { value.position.X, value.position.Y, value.position.Z }
            end,
            deserialize = function(stored: unknown): Spawn
                local p = stored :: { number }
                return { position = Vector3.new(p[1], p[2], p[3]) }
            end,
        },
    })

    type Coins = { balance: number }
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        migrations = { -- run once per player, at their first load with this build
            {
                label = "goldIsBalance",
                up = function(old: { gold: number })
                    return { balance = old.gold }
                end,
            },
        },
    })
    --- end piece
    --- end
    store.loadAsync(userId)
    --- page
    --- piece options

    local where = store.storage() -- "roblox", or "memory" in Studio without access
    local reset = store.resetAsync(userId) -- this player back to the defaults: { ok = true, value = "Saved" }
    --- end piece
    --- end
    return { store = store, spawn = spawn, coins = coins, where = where, reset = reset }
end
