-- Getting started, step 3: the LocalScript that shows what the shop says.
-- `game` is `any`: the standard platform the analysis runs on knows no Roblox global.
return function(game: any)
    --- page
    local ShopMessage = game:GetService("ReplicatedStorage"):WaitForChild("ShopMessage")

    ShopMessage.OnClientEvent:Connect(function(text: string)
        game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Shop", Text = text })
    end)
    --- end
end
