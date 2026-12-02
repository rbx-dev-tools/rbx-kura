-- Recipes page, the server half of a client display fed by `changed`.
local Kura = require("../../../../src")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(store: Kura.Store, coins: Kura.Slice<{ balance: number }>, game: any)
    --- page
    local Players = game:GetService("Players")
    local remote = game:GetService("ReplicatedStorage").CoinsChanged -- a RemoteEvent

    local function show(id: Kura.Id, balance: number)
        local player = if type(id) == "number" then Players:GetPlayerByUserId(id) else nil
        if player ~= nil then
            remote:FireClient(player, balance)
        end
    end

    -- Every change after the load.
    coins.changed(function(id, new)
        show(id, new.balance)
    end)
    -- The value at the load, which fires no `changed`.
    store.observe(function(id)
        local held = store.read(id, coins)
        if held ~= nil then
            show(id, held.balance)
        end
        return nil
    end)
    -- A client whose scripts started after the load asks for the value once.
    remote.OnServerEvent:Connect(function(player)
        local held = store.read(player.UserId, coins)
        if held ~= nil then
            show(player.UserId, held.balance)
        end
    end)
    --- end
end
