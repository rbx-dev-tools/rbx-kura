-- Whether a server of the run crashed or froze while a trade, a drop or a pick-up it made was not
-- yet written to the record of a player it involved: the case a regression seed of the modules is
-- there for. A spec that pins such a run checks this too, so a run that stops crossing (any change
-- to what draws on the random streams moves the crash) fails loudly instead of passing for nothing.
local AdapterTypes = require("../adapters/AdapterTypes")
local SimTypes = require("../sim/SimTypes")

local MOVES: { [string]: boolean } = { trade = true, drop = true, pickUp = true }

local function movedAcrossStop(events: { SimTypes.Event }, adapter: AdapterTypes.Adapter): boolean
    -- By server, the players with a move of that server not written yet.
    local unwritten: { [string]: { [number]: boolean } } = {}
    for _, event in events do
        local server = event.server
        if server == nil then
            continue
        end
        local open = unwritten[server] or {}
        unwritten[server] = open
        if event.kind == "commit" and event.store == adapter.store and event.key ~= nil then
            local user = adapter.userOf(event.key)
            if user ~= nil then
                open[user] = nil
            end
        elseif MOVES[event.kind] and event.user ~= nil then
            open[event.user] = true
            if event.other ~= nil then
                open[event.other] = true
            end
        elseif (event.kind == "crash" or event.kind == "freeze") and next(open) ~= nil then
            return true
        end
    end
    return false
end

return movedAcrossStop
