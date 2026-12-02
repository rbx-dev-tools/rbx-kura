-- Recipes page: a player's data exported for a data-access request.
local PlayerData = require("../../../../src")

--- page
-- Yields. `encode` is `HttpService:JSONEncode` in a game: every slice comes in its stored form,
-- plain tables that JSON holds, whatever its codec decodes to.
local function exportPlayer(playerData: PlayerData.PlayerData, userId: number, encode: (unknown) -> string): string
    local exported = playerData.exportAsync(userId)
    if not exported.ok then
        return `Not exported: {exported.reason}, try again later.` -- "Closing": the server is stopping
    end
    for _, record in exported.value.records do
        if record.status == "refused" then
            -- A record that could not be read: say which, rather than hand over part of the data.
            return `Not exported: {record.id} gave {record.reason}, try again later.`
        end
    end
    return encode(exported.value)
end
--- end

return { exportPlayer = exportPlayer }
