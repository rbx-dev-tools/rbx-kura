-- E8: a restart announced ahead of time loses nothing and makes nobody wait. When a server whose
-- restart was announced with more notice than `RESTART_MARGIN_SECONDS` starts to close, it must
-- hold no record any more: each was saved and released as the restart neared, so the next server
-- of each player finds it free and BindToClose has nothing left to write. A restart announced
-- with less notice gives no time for that, and is judged as a shutdown (E4).
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

local checkRestart: InvariantTypes.Check = function(facts, report)
    -- The servers told of a restart in time, and the players each one has loaded.
    local announced: { [string]: boolean } = {}
    local loaded: { [string]: { [number]: boolean } } = {}
    for _, event in facts.events do
        local server, user = event.server, event.user
        if server == nil then
            continue
        end
        if event.kind == "restartAnnounced" then
            announced[server] = (event.amount or 0) > InvariantFormat.RESTART_MARGIN_SECONDS
        elseif event.kind == "loaded" and user ~= nil then
            loaded[server] = loaded[server] or {}
            loaded[server][user] = true
        elseif event.kind == "shutdownStart" and announced[server] then
            for _, player in sortedKeys(loaded[server] or {}) do
                if facts.holderAt(player, event.seq) == server then
                    table.insert(report.violations, {
                        id = "E8",
                        rule = "a server still held a record when its announced restart came",
                        t = event.t,
                        server = server,
                        user = player,
                        detail = "not released before the restart: the next server waits for the close or a takeover",
                    })
                end
            end
        end
    end
end

return checkRestart
