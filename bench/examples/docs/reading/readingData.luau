-- Reading data page: every way a server reads a player's data, each a piece the page shows. The
-- spec runs them on the memory world.
local Kura = require("../../../../src")
local ReadingTypes = require("./ReadingTypes")

type Coins = { balance: number }

return function(
    store: Kura.Store,
    coins: Kura.Slice<Coins>,
    show: (userId: number, balance: number) -> (),
    log: (text: string) -> ()
): ReadingTypes.Reads
    --- page
    --- piece read
    -- At once, from memory: nil when this server does not hold the player.
    local function balanceOf(player): number?
        local data = store.read(player.UserId, coins)
        return if data ~= nil then data.balance else nil
    end
    --- end piece

    --- piece observe
    -- Called with the coins of every player held now, of every player loaded later, and after
    -- every change. What it returns stops it.
    local stop = coins.observe(function(userId, data)
        if type(userId) == "number" then
            show(userId, data.balance)
        end
    end)
    --- end piece

    --- piece changed
    -- Every change, with the value before it and the name of the operation that made it.
    coins.changed(function(userId, new, old, operation)
        if new.balance < old.balance then
            log(`{userId} spent {old.balance - new.balance} coins ({operation or "update"})`)
        end
    end)
    --- end piece

    --- piece wait
    -- Yields until this server holds the player, or 10 seconds pass.
    local function balanceWhenLoaded(player): number?
        local loaded = store.waitForLoad(player.UserId, 10)
        if not loaded.ok then
            return nil -- loaded.reason says why: "Timeout", "Left", ...
        end
        return balanceOf(player)
    end
    --- end piece

    --- piece view
    -- Any player, online elsewhere or offline: one read of the saved data, never a write. Yields.
    local function balanceOfAnyone(userId: number): number?
        local view = store.viewAsync(userId)
        if not view.ok or not view.value.exists then
            return nil
        end
        local data = view.value.read(coins)
        return if data ~= nil then data.balance else nil
    end
    --- end piece
    --- end

    return {
        balanceOf = balanceOf,
        balanceWhenLoaded = balanceWhenLoaded,
        balanceOfAnyone = balanceOfAnyone,
        stop = stop,
    }
end
