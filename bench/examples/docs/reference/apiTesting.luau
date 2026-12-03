-- API reference page, the entry `testing`, for a game's own specs in Lune. Each piece is shown
-- under the heading of its call; the spec runs the whole file. The files and the JSON the snapshot
-- test takes are kept in memory here; a game hands in Lune's `fs` and `serde`.
local Kura = require("../../../../src") -- shown: local Kura = require("../roblox_packages/Kura")
local serde = require("@lune/serde")

type Coins = { balance: number }

return function(userId: number)
    local written: { [string]: string } = {}
    local files: Kura.SnapshotFiles = {
        read = function(path: string): string?
            return written[path]
        end,
        write = function(path: string, contents: string)
            written[path] = contents
        end,
        list = function(folder: string): { string }
            local names: { string } = {}
            for path in written do
                local name = string.match(path, `^{folder}/([^/]+)`)
                if name ~= nil and not table.find(names, name) then
                    table.insert(names, name)
                end
            end
            return names
        end,
    }
    local json: Kura.SnapshotJson = {
        encode = function(value: unknown): string
            return serde.encode("json", value, true)
        end,
        decode = function(text: string): unknown
            return serde.decode("json", text)
        end,
    }
    local function declareCoins(store: Kura.Store)
        store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    end
    --- page
    --- piece loadTesting
    local Testing = Kura.loadTesting() -- in a Lune spec; the main entry never loads it
    --- end piece
    --- piece createMemoryWorld
    local world = Testing.createMemoryWorld() -- several servers over one set of stores, one clock
    local store = Kura.createStore({ services = world.server("server-a"), storeName = "mygame" })
    declareCoins(store)
    store.loadAsync(userId)
    world.failNext("UpdateAsync", store.nameOf(userId).key, "after") -- the next save lands unanswered
    local outcome = store.saveAsync(userId) -- "Unknown"
    --- end piece
    --- piece checkDeclarations
    Testing.checkDeclarations(declareCoins) -- raises on a collision, naming both declarations
    --- end piece
    --- piece checkGameCode
    Testing.checkGameCode(declareCoins) -- raises with each function that yields or raises
    --- end piece
    --- piece snapshot
    Testing.snapshot({ declare = declareCoins, folder = "snapshots", files = files, json = json, writeMissing = true })
    Testing.checkMigrations({ declare = declareCoins, folder = "snapshots", files = files, json = json })
    --- end piece
    --- end
    return { outcome = outcome, failures = world.failures, written = written }
end
