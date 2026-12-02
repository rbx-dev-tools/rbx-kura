-- The example game page: the server Script that hands the engine to the game module and starts
-- it. Its spec runs it over a fake of the Roblox globals (`createFakeRoblox`).
local TutorialTypes = require("../tutorial/TutorialTypes")
local createExampleGame = require("./exampleGame")

-- The Roblox globals are parameters, `any`: see `TutorialTypes.Script`.
return function(
    game: any,
    task: any,
    Instance: any,
    Enum: any,
    warn: (message: string) -> (),
    _workspace: any,
    library: TutorialTypes.Library
)
    --- page
    local MarketplaceService = game:GetService("MarketplaceService")
    local _storage = game:GetService("ServerStorage") -- shown: local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = library -- shown: local PlayerData = require(ServerStorage.PlayerData)
    local createGame = createExampleGame -- shown: local createExampleGame = require(ServerStorage.Game.exampleGame)

    local services =
        PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
    local exampleGame = createGame(services) -- shown: local exampleGame = createExampleGame(services)

    exampleGame.start()
    MarketplaceService.ProcessReceipt = function(receipt)
        return Enum.ProductPurchaseDecision[exampleGame.processReceipt(receipt)]
    end
    --- end
end
