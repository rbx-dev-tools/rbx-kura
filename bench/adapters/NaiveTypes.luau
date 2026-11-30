-- Types the pieces of the naive adapter share.
local AdapterTypes = require("./AdapterTypes")
local GameTypes = require("../game/GameTypes")

-- `plain` is the save module alone. `transact` offers its two-write "transaction" as a transaction
-- across keys. `modules` adds a naive version of everything else a scenario can ask for: transfers
-- with no sequence number, an audit, and tools that write the key with no regard for its holder.
export type Variant = "plain" | "transact" | "modules"

-- One profile the module holds on a server.
export type Held = {
    userId: number,
    key: string,
    active: boolean,
    data: GameTypes.GameData,
    -- Ids of the transfers debited here and not seen delivered yet. Saved with the profile.
    outbox: { [string]: boolean },
    session: AdapterTypes.Session,
    -- Writes the whole profile with SetAsync. Returns whether the call succeeded.
    write: () -> boolean,
}

return nil
