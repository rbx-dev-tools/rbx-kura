-- The three rules of `checkViews` (requirement A17) on histories written by hand, since the core
-- breaks none of them by itself.
local GameTypes = require("../game/GameTypes")
local InvariantFormat = require("./InvariantFormat")
local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local createTemplate = require("../game/createTemplate")

local USER = 1001

local function withCoins(coins: number): GameTypes.GameData
    local data = createTemplate()
    data.coins = coins
    return data
end

return function(spec: SpecTypes.Spec)
    local naive = adapterFactories.naive()

    local function commit(history: SimTypes.History, server: string, user: number, coins: number)
        history.record({
            kind = "commit",
            server = server,
            store = naive.store,
            key = naive.keyOf(user),
            detail = "SetAsync",
            value = withCoins(coins),
        })
    end

    local function view(history: SimTypes.History, id: string, user: number, coins: number?)
        history.record({ kind = "viewStart", server = "V", user = user, id = id })
        history.record({
            kind = "view",
            server = "V",
            user = user,
            id = id,
            result = "ok",
            detail = if coins ~= nil then "free" else "absent",
            value = if coins ~= nil then withCoins(coins) else nil,
        })
    end

    spec.test("a view of a state the key held within the bound breaches nothing", function(expect)
        local report = checkSynthetic(naive, false, function(world)
            view(world.history, "1", USER, nil)
            world.history.record({ kind = "loadStart", server = "A", user = USER })
            commit(world.history, "A", USER, 5)
            world.sleep(InvariantFormat.VIEW_STALE_SECONDS - 1)
            commit(world.history, "A", USER, 9)
            view(world.history, "2", USER, 5)
            view(world.history, "3", USER, 9)
        end)
        expect.equal(countViolations(report, "A17"), 0)
    end)

    spec.test("a view of a state the key never held, or held too long ago, breaches A17", function(expect)
        local report = checkSynthetic(naive, false, function(world)
            world.history.record({ kind = "loadStart", server = "A", user = USER })
            commit(world.history, "A", USER, 5)
            view(world.history, "1", USER, 6)
            world.sleep(1)
            commit(world.history, "A", USER, 9)
            world.sleep(InvariantFormat.VIEW_STALE_SECONDS + 1)
            view(world.history, "2", USER, 5)
            view(world.history, "3", USER, nil)
        end)
        expect.equal(countViolations(report, "A17", "did not hold"), 3)
    end)

    spec.test("a write to a record only ever viewed breaches A17, one that is played does not", function(expect)
        local report = checkSynthetic(naive, false, function(world)
            view(world.history, "1", USER, nil)
            commit(world.history, "V", USER, 0)
            view(world.history, "2", USER + 1, nil)
            world.history.record({ kind = "loadStart", server = "A", user = USER + 1 })
            commit(world.history, "B", USER + 1, 0)
        end)
        expect.equal(countViolations(report, "A17", "only ever viewed"), 1)
    end)

    spec.test("a read that waits for the budget on a server that views breaches A17", function(expect)
        local report = checkSynthetic(naive, false, function(world)
            world.history.record({ kind = "queued", server = "A", id = "GetAsync", amount = 2 })
            view(world.history, "1", USER, nil)
            world.history.record({ kind = "queued", server = "V", id = "GetAsync", amount = 2 })
            world.history.record({ kind = "queued", server = "V", id = "UpdateAsync", amount = 2 })
        end)
        expect.equal(countViolations(report, "A17", "waited for the budget"), 1)
    end)
end
