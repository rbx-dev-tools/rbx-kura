-- Asks the platform for one pass of one player, through the check the game gives (T7). Yields.
-- A check that raises or answers something else than two booleans is tried again
-- (`CHECK_RETRY_SECONDS`); after the last try the status is `Unknown`. A failed check is never
-- read as "not owned", which would take a bought pass away for the rest of a session.
local GamePassFormat = require("./GamePassFormat")
local GamePassTypes = require("./GamePassTypes")
local Kura = require("./roblox_packages/Kura")
local statusOf = require("./statusOf")
local asTable = Kura.plugin.asTable
local nextBackoff = Kura.plugin.nextBackoff
local safeCall = Kura.plugin.safeCall

local function checkPass(
    services: Kura.Services,
    check: GamePassTypes.Check,
    userId: number,
    passId: number
): GamePassTypes.Status
    local tries = #GamePassFormat.CHECK_RETRY_SECONDS + 1
    for attempt = 1, tries do
        local failure, answered = safeCall(check, userId, passId)
        local fields = if failure == nil then asTable(answered) else nil
        local owned, active = fields and fields.owned, fields and fields.active
        if type(owned) == "boolean" and type(active) == "boolean" then
            return statusOf({ owned = owned, active = active })
        end
        services.report.count(GamePassFormat.COUNT_CHECK_FAILED, 1)
        if failure ~= nil then
            services.report.warn(`gamePasses: the check of the pass {passId} raised: {failure.traceback}`)
        else
            services.report.warn(`gamePasses: the check of the pass {passId} answered no owned and active booleans`)
        end
        if attempt < tries then
            services.tasks.wait(
                nextBackoff(
                    GamePassFormat.CHECK_RETRY_SECONDS,
                    GamePassFormat.CHECK_RETRY_LAST_SECONDS,
                    attempt,
                    GamePassFormat.CHECK_RETRY_JITTER,
                    services.random.next()
                )
            )
        end
    end
    services.report.count(GamePassFormat.COUNT_UNKNOWN, 1)
    return "Unknown"
end

return checkPass
