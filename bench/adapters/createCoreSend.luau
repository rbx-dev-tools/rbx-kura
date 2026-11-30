-- The capability `transfers` of the core's adapter: `Library.send` through `inbox.send` of the
-- transfers module (`src/modules/inbox`, design 11.3). Each transfer of `gameTransfers` is declared
-- on the inbox with the operations of the core that carry its debit and its credit, so a gift or a
-- deposit is a debit and an outbox entry in one write, delivered once by sequence number.
--
-- A send is accepted when its `Pending` is past the refusals, which settle it at once as failed
-- with nothing changed: the debit is then in the source, and the delivery is the module's.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local CoreAdapterTypes = require("./CoreAdapterTypes")
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local createInbox = require("../../src/modules/inbox/createInbox")
local gameTransfers = require("../game/gameTransfers")

type CoreOperations = CoreAdapterTypes.CoreOperations

local function createCoreSend(
    playerData: PlayerDataTypes.PlayerData,
    operations: CoreOperations,
    userOf: (session: AdapterTypes.Session) -> number?
): AdapterTypes.Send
    local inbox = createInbox(playerData)
    local transfers: { [string]: InboxTypes.Transfer } = {}
    for name, transfer in gameTransfers do
        local debit, credit = operations[transfer.debit], operations[transfer.credit]
        if debit == nil or credit == nil then
            error(`the transfer "{name}" names an operation the game does not have`, 0)
        end
        transfers[name] = inbox.transfer({
            name = name,
            debit = debit,
            credit = credit,
            channel = CoreAdapterFormat.CHANNELS[name],
        })
    end

    return function(session, target, name, args): boolean
        local from, transfer = userOf(session), transfers[name]
        local to: PlayerDataTypes.Id? = if target.userId ~= nil then target.userId else target.world
        if from == nil or transfer == nil or to == nil then
            return false
        end
        return inbox.send(from, to, transfer, args).status() ~= "failed"
    end
end

return createCoreSend
