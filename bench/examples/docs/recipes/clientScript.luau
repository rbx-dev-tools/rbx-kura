-- Recipes page, the client half of a client display. It calls nothing of the library: it is
-- here so that every block of the page is analysed.
-- `game` and `script` are `any` here: the standard platform knows no Roblox global.
return function(game: any, script: any)
    --- page
    local remote = game:GetService("ReplicatedStorage"):WaitForChild("CoinsChanged")
    local label = script.Parent -- a TextLabel

    remote.OnClientEvent:Connect(function(balance: number)
        label.Text = tostring(balance)
    end)
    remote:FireServer() -- ask for the current value
    --- end
end
