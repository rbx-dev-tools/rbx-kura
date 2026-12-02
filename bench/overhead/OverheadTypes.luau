-- Types of the record overhead measure (docs/bench.md, "What the library stores in a record"): what
-- the library keeps in a player's record besides the game's slices, and the same for ProfileStore.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local OrdersTypes = require("../../src/modules/orders/OrdersTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ReceiptTypes = require("../../src/modules/receipts/ReceiptTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TestingTypes = require("../../src/testing/TestingTypes")

-- Who writes a field of the record: the core, or the module a game turns on.
export type Owner =
    "core"
    | "markers"
    | "records"
    | "receipts"
    | "inbox"
    | "orders"
    | "transactions"
    | "gifts"
    | "gamePasses"
    | "drops"
    | "shared"

-- One field the library writes into a stored record, with what keeps it there. `path` is
-- "format", "meta.<name>" or "meta.<zone>". Every field is a string for people: the table of the
-- docs is printed from these.
export type Field = {
    path: string,
    owner: Owner,
    -- What it holds.
    holds: string,
    -- How many entries at most, and what bounds the bytes of one.
    bound: string,
    -- The requirement that needs it.
    requirement: string,
    -- When it is absent from the record.
    empty: string,
}

-- The three cases measured for each library.
export type CaseName = "fresh" | "typical" | "worst"
export type Library = "playerdata" | "profilestore"

-- The bytes of one field of a stored record: its name, its colon, its value and its comma.
export type Part = { path: string, bytes: number }

-- A stored record measured with the JSON length a data store counts.
export type Measure = {
    library: Library,
    case: CaseName,
    -- The whole value.
    total: number,
    -- What the game's own slices take, keys included.
    game: number,
    -- Everything else: `total - game`.
    overhead: number,
    -- The fields of the overhead, largest first. Their sum and `structure` make `overhead`.
    parts: { Part },
    -- Braces and the names of the wrapping fields (`data`, `meta`): what no part holds.
    structure: number,
}

-- How to read one library's record: the field holding the game's data, the field holding the
-- library's own metadata (broken down one level), and the keys inside the data field the library,
-- or the pattern its guide asks a game to follow, puts there.
export type Layout = {
    library: Library,
    dataField: string,
    metaField: string,
    libraryKeys: { [string]: boolean },
}

-- The game the measure plays: coins that are value, earned, bought and given. The modules are
-- nil when the game uses the core only.
export type Coins = { balance: number }
export type Amount = { amount: number }
export type Game = {
    world: TestingTypes.MemoryWorld,
    services: ServiceTypes.Services,
    playerData: PlayerDataTypes.PlayerData,
    receipts: ReceiptTypes.Receipts?,
    inbox: InboxTypes.Inbox?,
    orders: OrdersTypes.Orders?,
    gift: InboxTypes.Transfer?,
    -- Runs `fn` in a thread of the server, then moves the world's clock one second.
    run: (fn: () -> ()) -> (),
    -- What the key of a player holds now.
    stored: (userId: number) -> unknown,
}

return nil
