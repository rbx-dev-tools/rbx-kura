-- The modules of the library that move value, as a game in the session mode turns them on: one
-- inbox (`modules/inbox`) for the transfers of `gameTransfers` and for the pick-ups of dropped
-- items (`modules/drops`), and the transactions (`modules/transactions`) for the trades.
-- The unlocked mode holds no value and refuses all of them (C3): the adapter does not call this
-- there.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterTypes = require("./CoreAdapterTypes")
local KuraTypes = require("../../src/KuraTypes")
local createCoreDrops = require("./createCoreDrops")
local createCoreSend = require("./createCoreSend")
local createCoreTransact = require("./createCoreTransact")
local createInbox = require("../../modules/inbox/createInbox")

type CoreOperations = CoreAdapterTypes.CoreOperations
type CoreModules = CoreAdapterTypes.CoreModules

local function createCoreModules(
    store: KuraTypes.Store,
    operations: CoreOperations,
    userOf: (session: AdapterTypes.Session) -> number?
): CoreModules
    local inbox = createInbox(store)
    return {
        send = createCoreSend(inbox, operations, userOf),
        transact = createCoreTransact(store, operations, userOf),
        drops = createCoreDrops(store, inbox, operations, userOf),
    }
end

return createCoreModules
