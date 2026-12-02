-- Types of the scripts of the getting started page: each step is one server Script, written as a
-- function of the Roblox globals it uses so that the analysis and the specs can run it.
local Receipts = require("../../../../modules/receipts")

-- The library, as a script requires it from ServerStorage.
export type Library = typeof(require("../../../../src"))

-- One step of the tutorial. The globals are `any`, as the standard platform the analysis runs on
-- knows none, except `Enum`, shaped as the Roblox one (`.lune/definitions`). `library` is what the
-- script requires from ServerStorage.
export type Script = (
    game: any,
    task: any,
    Instance: any,
    Enum: RobloxEnums,
    warn: (message: string) -> (),
    workspace: any,
    library: Library
) -> ()

-- One server of the memory world seen as a Roblox server, for the specs of the steps
-- (`createFakeRoblox`).
export type FakeServer = {
    -- Starts a script; it runs until it waits for the next minute.
    run: (script: Script) -> (),
    -- One minute passes: the script waiting in `task.wait` goes on until it waits again.
    minute: () -> (),
    -- A player arrives (PlayerAdded) or leaves (PlayerRemoving).
    join: (userId: number) -> (),
    leave: (userId: number) -> (),
    -- What the leaderboard of a player shows for a stat; nil when it shows nothing.
    stat: (userId: number, name: string) -> number?,
    -- How many leaderstats folders exist under the Player of a user, gone or not: one while the
    -- session is held, none once it ended.
    leaderstatsOf: (userId: number) -> number,
    -- The player triggers the shop's ProximityPrompt.
    prompt: (userId: number) -> (),
    -- The client of a player fires a RemoteEvent of ReplicatedStorage.
    fire: (userId: number, event: string, ...unknown) -> (),
    -- What the server answers when the client of a player invokes a RemoteFunction of
    -- ReplicatedStorage.
    invoke: (userId: number, name: string, ...unknown) -> unknown,
    -- What MarketplaceService.ProcessReceipt answers for a receipt.
    purchase: (receipt: Receipts.ReceiptInfo) -> unknown,
    -- Every text the server sent a player through the RemoteEvent `ShopMessage`, in order.
    told: (userId: number) -> { string },
}

return nil
