-- API reference page, what the store says of a record and of itself: none of these calls yields.
-- Each piece is shown under the heading of its call; the spec runs the whole file.
local Kura = require("../../../../src")

return function(store: Kura.Store, userId: number)
    local said: { [string]: unknown } = {}
    --- page
    --- piece sessionOf
    local session = store.sessionOf(userId) -- nil when this server does not hold the record
    --- end piece
    --- piece state
    local state: Kura.RecordState, phase: Kura.LoadPhase? = store.state(userId) -- "Held", nil
    --- end piece
    --- piece info
    local info = store.info(userId) -- nil when this server does not hold the record
    if info ~= nil and info.isNew then
        print("first visit") -- also: sessions, awaySeconds, created, updated...
    end
    --- end piece
    --- piece saveInfo
    local saves = store.saveInfo(userId) -- { savedAt, outcome, dirty, bytes }
    --- end piece
    --- piece canMoveValue
    if store.canMoveValue(userId) then
        print("trades open") -- false for a moment while saves fail
    end
    --- end piece
    --- piece closing
    local function startRound()
        if store.closing() then
            return -- the server is shutting down: loads and teleports are refused
        end
        print("round starts")
    end
    --- end piece
    --- piece health
    local health = store.health() -- "Healthy", "Degraded" or "Outage"
    --- end piece
    --- piece storage
    local where = store.storage() -- "roblox"; "memory" in Studio without API access
    --- end piece
    --- piece nameOf
    local name = store.nameOf(userId) -- { store = "mygame", key = "u1234567890" }
    --- end piece
    --- piece setDebug
    store.setDebug(true) -- the debug events of the protocol, live, on this server
    store.setDebug(true, { userId }) -- only those of this player's record
    --- end piece
    --- end
    startRound()
    said.session, said.state, said.phase, said.info, said.saves = session, state, phase, info, saves
    said.health, said.where, said.name, said.can = health, where, name, store.canMoveValue(userId)
    store.setDebug(false)
    return said
end
