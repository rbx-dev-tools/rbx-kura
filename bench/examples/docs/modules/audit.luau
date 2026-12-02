-- Audit and switches page: the audit, posting its batches to a collector of the game.
local Audit = require("../../../../modules/audit")
local Kura = require("../../../../src")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(store: Kura.Store, game: any)
    --- page
    local HttpService = game:GetService("HttpService")
    local collector: Audit.Sink = {
        -- May yield and may raise. A batch that raises, or is not answered for in 30 seconds, is
        -- counted as lost and never sent again.
        send = function(batch)
            HttpService:PostAsync("https://collector.example.com/economy", HttpService:JSONEncode(batch))
        end,
    }
    -- Before any player is loaded. The category and the id of one application of an operation
    -- are settings of the audit, by operation name.
    local audit = Audit.create(store, collector, {
        category = { ["Coins.earn"] = "Gameplay", ["Shop.buy"] = "Shop" },
        once = {
            ["Shop.buy"] = function(args: { receipt: string }): string
                return args.receipt
            end,
        },
    })
    --- end
    return audit
end
