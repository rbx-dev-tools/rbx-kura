-- The modules of the library that move value, as a game in the session mode turns them on: one
-- inbox (`src/modules/inbox`) for the transfers of `gameTransfers` and for the pick-ups of dropped
-- items (`src/modules/drops`), and the transactions (`src/modules/transactions`) for the trades.
-- The unlocked mode holds no value and refuses all of them (C3): the adapter does not call this
-- there.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterTypes = require("./CoreAdapterTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local createCoreDrops = require("./createCoreDrops")
local createCoreSend = require("./createCoreSend")
local createCoreTransact = require("./createCoreTransact")
local createInbox = require("../../src/modules/inbox/createInbox")

type CoreOperations = CoreAdapterTypes.CoreOperations
type CoreModules = CoreAdapterTypes.CoreModules

local function createCoreModules(
    playerData: PlayerDataTypes.PlayerData,
    operations: CoreOperations,
    userOf: (session: AdapterTypes.Session) -> number?
): CoreModules
    local inbox = createInbox(playerData)
    return {
        send = createCoreSend(inbox, operations, userOf),
        transact = createCoreTransact(playerData, operations, userOf),
        drops = createCoreDrops(playerData, inbox, operations, userOf),
    }
end

return createCoreModules
