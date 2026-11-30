-- The opening of most stories: players join one server, each gets coins and one unique item, and
-- everything is saved once. Returns the item of each player, by user id.
local TradeTypes = require("./TradeTypes")

local function openMarket(
    stage: TradeTypes.Stage,
    node: TradeTypes.Node,
    users: { number },
    coins: number
): { [number]: string }
    for _, userId in users do
        stage.join(node, userId)
    end
    local items: { [number]: string } = {}
    for _, userId in users do
        if stage.joined(node, userId, 30) then
            stage.mint(node, userId, coins)
            local item = stage.mintItem(node, userId)
            if item ~= nil then
                items[userId] = item
            end
        end
    end
    stage.sleep(stage.random.range(11, 14))
    return items
end

return openMarket
