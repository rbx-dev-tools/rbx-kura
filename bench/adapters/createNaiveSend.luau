-- The transfers of the naive adapter: the debit is saved with an outbox entry, then the credit is
-- written straight into the target's key, tried again when the call raises. There is no sequence
-- number and no inbox, so a write that landed and raised is credited twice, and a credit written
-- under a server that holds the target is overwritten by that server's next save. It exists to
-- prove that the transfer invariants bite.
local AdapterTypes = require("./AdapterTypes")
local GameFormat = require("../game/GameFormat")
local GameTypes = require("../game/GameTypes")
local NaiveTypes = require("./NaiveTypes")
local WorldTypes = require("../sim/WorldTypes")
local createTemplate = require("../game/createTemplate")
local gameOperations = require("../game/gameOperations")
local gameTransfers = require("../game/gameTransfers")
local readGameData = require("../game/readGameData")

local ATTEMPTS = 3

type Send = (
    session: AdapterTypes.Session,
    target: AdapterTypes.Target,
    transfer: string,
    args: GameTypes.OperationArgs
) -> boolean

local function createNaiveSend(
    server: WorldTypes.Server,
    profileStore: string,
    held: { [AdapterTypes.Session]: NaiveTypes.Held },
    byUser: { [number]: NaiveTypes.Held }
): Send
    local function credit(
        store: string,
        key: string,
        operation: GameTypes.Operation,
        args: GameTypes.OperationArgs,
        isChest: boolean
    ): boolean
        for attempt = 1, ATTEMPTS do
            local ok = pcall(function()
                server.getDataStore(store):UpdateAsync(key, function(value: unknown): unknown
                    local data = readGameData(value) or createTemplate()
                    operation(data, args)
                    if isChest then
                        return { deposits = data.deposits, items = data.items }
                    end
                    return data
                end)
            end)
            if ok then
                return true
            end
            server.sleep(attempt)
        end
        return false
    end

    return function(session, target, name, args): boolean
        local source = held[session]
        local transfer = gameTransfers[name]
        local id = args.id
        if source == nil or transfer == nil or id == nil or not session.apply(transfer.debit, args) then
            return false
        end
        source.outbox[id] = true
        source.write()
        local operation = gameOperations[transfer.credit]
        local delivered = false
        if target.userId ~= nil then
            local other = byUser[target.userId]
            if other ~= nil and other.active then
                delivered = other.session.apply(transfer.credit, args)
            else
                delivered = credit(profileStore, tostring(target.userId), operation, args, false)
            end
        elseif target.world ~= nil then
            delivered = credit(GameFormat.WORLD_STORE, target.world, operation, args, true)
        end
        if delivered then
            source.outbox[id] = nil
        end
        return true
    end
end

return createNaiveSend
