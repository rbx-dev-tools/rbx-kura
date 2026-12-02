-- Module page: the plug-in `rateLimit` on the signs a player writes.
local PlayerData = require("../../../../src")

--- page
local createRateLimit = require("../../../../plugins/rateLimit/createRateLimit") -- shown: local createRateLimit = require(game:GetService("ServerStorage").RateLimit.createRateLimit)

type Sign = { text: string }

-- Before any player is loaded.
return function(playerData: PlayerData.PlayerData)
    local sign = playerData.slice<<Sign>>({ key = "sign", default = { text = "" } })
    local write = sign.operation({
        name = "Signs.write",
        run = function(_data, text: string)
            return { text = text }, nil
        end,
    })
    -- Three writes at once, then one every ten seconds: a fourth in a burst is refused with
    -- "Limited" before it runs, and changes nothing.
    local limit = createRateLimit(playerData, { operations = { "Signs.write" }, perMinute = 6, burst = 3 })

    -- Never yields. Answers why the write was refused, or nil.
    local function writeSign(userId: number, text: string): PlayerData.Reason?
        local written = playerData.apply(userId, write, text)
        return if written.ok then nil else written.reason
    end

    return { writeSign = writeSign, limit = limit }
end
