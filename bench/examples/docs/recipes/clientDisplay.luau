-- Recipes page, the server half of a client display fed by `changed`.
local PlayerData = require("../../../../src")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(playerData: PlayerData.PlayerData, coins: PlayerData.Slice<{ balance: number }>, game: any)
    --- page
    local Players = game:GetService("Players")
    local remote = game:GetService("ReplicatedStorage").CoinsChanged -- a RemoteEvent

    local function show(userId: PlayerData.Id, balance: number)
        local player = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
        if player ~= nil then
            remote:FireClient(player, balance)
        end
    end

    -- Every change after the load.
    coins.changed(function(userId, new)
        show(userId, new.balance)
    end)
    -- The value at the load, which fires no `changed`.
    playerData.observe(function(userId)
        local held = playerData.read(userId, coins)
        if held ~= nil then
            show(userId, held.balance)
        end
        return nil
    end)
    -- A client whose scripts started after the load asks for the value once.
    remote.OnServerEvent:Connect(function(player)
        local held = playerData.read(player.UserId, coins)
        if held ~= nil then
            show(player.UserId, held.balance)
        end
    end)
    --- end
end
