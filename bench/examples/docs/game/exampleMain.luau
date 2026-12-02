-- The example game page: the server Script that starts the game module. Its spec runs it over a
-- fake of the Roblox globals (`createFakeRoblox`), whose library answers `createRobloxServices`
-- with the memory world's services: the page shows `createExampleGame()`, which on Roblox builds
-- the same services over the engine the library finds itself.
local TutorialTypes = require("../tutorial/TutorialTypes")
local createExampleGame = require("./exampleGame")

-- The Roblox globals are parameters: see `TutorialTypes.Script`.
return function(
    game: any,
    task: any,
    Instance: any,
    Enum: RobloxEnums,
    warn: (message: string) -> (),
    _workspace: any,
    library: TutorialTypes.Library
)
    --- page
    local MarketplaceService = game:GetService("MarketplaceService")
    local _storage = game:GetService("ServerStorage") -- shown: local ServerStorage = game:GetService("ServerStorage")
    local createGame = createExampleGame -- shown: local createExampleGame = require(ServerStorage.Game.exampleGame)

    local exampleGame = createGame(library.createRobloxServices()) -- shown: local exampleGame = createExampleGame()

    exampleGame.start()
    MarketplaceService.ProcessReceipt = function(receipt)
        return if exampleGame.processReceipt(receipt) == "PurchaseGranted"
            then Enum.ProductPurchaseDecision.PurchaseGranted
            else Enum.ProductPurchaseDecision.NotProcessedYet
    end
    --- end
end
