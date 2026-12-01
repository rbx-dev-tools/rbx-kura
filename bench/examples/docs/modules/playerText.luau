-- Player text page: a sign a player writes and others read.
local PlayerData = require("../../../../src")

-- `game` and `Enum` are `any` here: the standard platform the analysis runs on knows no Roblox
-- global.
return function(playerData: PlayerData.PlayerData, game: any, Enum: any)
    --- page
    local playerText = PlayerData.createPlayerText(playerData, {
        filter = PlayerData.createRobloxTextFilter(game:GetService("TextService"), Enum.TextFilterContext),
        maxLength = 80,
    })
    -- The slice stores the raw text and its author.
    local sign = playerData.slice({
        key = "sign",
        default = { text = "", author = 1 },
        validate = playerText.isEntry,
    })

    -- When the player writes. Never yields. Answers why the text was refused, or nil.
    local function write(userId: number, message: string): PlayerData.Reason?
        local written = playerText.entry(message, userId) -- checked, never filtered here
        if not written.ok then
            return written.reason -- "TooLarge" or "Invalid"
        end
        local entry = written.value
        local kept = sign.update(userId, function()
            return entry
        end)
        return if kept.ok then nil else kept.reason
    end

    -- When someone looks at it. Yields. Empty on a failure: never the raw text.
    local function showTo(ownerId: number, viewerId: number): string
        local held = playerData.read(ownerId, sign)
        if held == nil or held.text == "" then
            return ""
        end
        return playerText.showAsync(held, viewerId) or ""
    end
    --- end
    return { write = write, showTo = showTo, sign = sign }
end
