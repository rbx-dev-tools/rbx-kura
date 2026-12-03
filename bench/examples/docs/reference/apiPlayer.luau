-- API reference page, a player handle: the calls of the store bound to one player's profile. Each
-- piece is shown under the heading of its call; the spec runs the whole file.
local Kura = require("../../../../src")

type Coins = { balance: number }
type Settings = { music: boolean }
type Player = { UserId: number }

return function(store: Kura.Store, player: Player)
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local settings = store.slice<<Settings>>({ key = "settings", default = { music = true } })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })
    store.loadAsync(player.UserId)
    --- page
    --- piece forPlayer
    local me = store.forPlayer(player) -- a Player, or any table with a numeric UserId
    --- end piece
    --- piece userId
    print(me.userId) -- player.UserId
    --- end piece
    --- piece waitForLoadAsync
    local ready = me.waitForLoadAsync(30) -- store.waitForLoadAsync(me.userId, 30)
    --- end piece
    --- piece read
    local mine = me.read(coins) -- store.read(me.userId, coins)
    --- end piece
    --- piece apply
    local earned = me.apply(earn, 10) -- store.apply(me.userId, earn, 10)
    --- end piece
    --- piece applyAll
    local both = me.applyAll({ -- all or nothing, on this player's profile
        me.step(earn, 5),
        me.edit(settings, function(data: Settings)
            data.music = false
            return data
        end),
    })
    --- end piece
    --- end
    return { ready = ready.ok, mine = mine, earned = earned, both = both.ok, now = me.read(coins) }
end
