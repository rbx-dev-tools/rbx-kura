-- API reference page, using the store: load, read, change, save, view, teleport, release. Each
-- piece is shown under the heading of its call; the spec runs the whole file, in this order.
local Kura = require("../../../../src")

type Coins = { balance: number }
type Settings = { music: boolean }
type Player = { UserId: number }
type Teleporter = { TeleportAsync: (self: unknown, placeId: number, players: { Player }) -> () }

return function(store: Kura.Store, player: Player, otherId: number, TeleportService: Teleporter, placeId: number)
    local userId = player.UserId
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local settings = store.slice<<Settings>>({ key = "settings", default = { music = true } })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })
    local answers: { [string]: unknown } = {}
    --- page
    --- piece loadAsync
    local loaded = store.loadAsync(userId) -- what bindPlayersAsync does when a player joins
    if not loaded.ok then
        print("not loaded:", loaded.reason) -- "Held", "NewerData", "Corrupt"...
    end
    --- end piece
    --- piece waitForLoadAsync
    local waited = store.waitForLoadAsync(userId, 30) -- yields until loaded, 30 seconds at most
    if waited.ok then
        print("ready:", waited.value.sessionId)
    end
    --- end piece
    --- piece read
    local now = store.read(userId, coins) -- { balance = 0 }, or nil when not loaded here
    --- end piece
    --- piece apply
    local earned = store.apply(userId, earn, 10) -- { ok = true, data = { balance = 10 } }
    --- end piece
    --- piece applyAll
    local both = store.applyAll({ -- all the steps, or none
        store.step(userId, earn, 5),
        store.edit(userId, settings, function(data: Settings)
            data.music = false
            return data
        end),
    })
    --- end piece
    --- piece saveAsync
    local saved = store.saveAsync(userId) -- "Saved", "NotOwned", "Failed" or "Unknown"
    --- end piece
    --- piece viewAsync
    local view = store.viewAsync(otherId) -- one read of their key, no session: a profile card
    if view.ok and view.value.exists then
        local theirs = view.value.read(coins) -- frozen, what their server last saved
        print(if theirs then theirs.balance else 0)
    end
    --- end piece
    --- piece teleportAsync
    local sent = store.teleportAsync(userId, function() -- called once the record is saved and free
        TeleportService:TeleportAsync(placeId, { player })
    end)
    if not sent.ok then
        print("stays here:", sent.reason) -- the player keeps a session on this server
    end
    --- end piece
    --- end
    answers.loaded, answers.waited, answers.now, answers.earned = loaded.ok, waited.ok, now, earned
    answers.both, answers.saved, answers.sent = both.ok, saved, sent
    store.loadAsync(userId)
    --- page
    --- piece releaseAsync
    local session = store.sessionOf(userId) -- nil when this server does not hold the record
    if session ~= nil then
        print(store.releaseAsync(session, "Left")) -- saves, then frees the record: "Saved"
    end
    --- end piece
    --- end
    answers.released = store.sessionOf(userId) == nil
    return { answers = answers, view = view, coins = coins, settings = settings }
end
