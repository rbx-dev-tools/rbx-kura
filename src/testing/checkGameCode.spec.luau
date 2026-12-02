-- The check of a game's code for its Lune specs (requirement A12): a game whose functions end
-- passes, and one whose serializer, total, listener or plug-in yields or raises fails, the function
-- named.
local KuraTypes = require("../KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local checkGameCode = require("./checkGameCode")

type Wallet = { coins: number }

local EMPTY: Wallet = { coins = 0 }

-- A game with a serializer, a total, a migration and a listener; `broken` names the part that fails.
local function game(broken: string?): (store: KuraTypes.Store) -> ()
    local function fault(part: string)
        if broken == `{part} yields` then
            coroutine.yield()
        elseif broken == `{part} raises` then
            error(`{part} is broken`, 0)
        end
    end
    return function(store: KuraTypes.Store)
        local wallet = store.slice({
            key = "wallet",
            default = EMPTY,
            valuables = {
                coins = function(data: Wallet): number
                    fault("total")
                    return data.coins
                end,
            },
            serializer = {
                serialize = function(value: Wallet): unknown
                    fault("encode")
                    return { c = value.coins }
                end,
                deserialize = function(stored: unknown): Wallet
                    fault("decode")
                    local fields: { [string]: unknown } = if type(stored) == "table"
                        then stored :: { [string]: unknown }
                        else {}
                    local coins = fields.c
                    return { coins = if type(coins) == "number" then coins else 0 }
                end,
            },
            migrations = {
                {
                    label = "fromGold",
                    up = function(old: unknown): unknown
                        fault("migration")
                        -- Written for the old shape: it raises on the current one, which is no failure.
                        local fields = old :: { gold: number } -- the shape this migration is for
                        return { coins = fields.gold + 0 }
                    end,
                },
            },
        })
        wallet.changed(function()
            fault("listener")
        end)
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("a game whose functions end passes, a migration that raises on the sample too", function(expect)
        checkGameCode(game(nil))
        expect.truthy(true)
    end)

    spec.test("a function that yields or raises fails the check, named", function(expect)
        local cases = {
            { broken = "encode yields", named = "could not be checked: its code yielded" },
            { broken = "decode raises", named = "serializer decode raised" },
            { broken = "total raises", named = "could not be checked: its code raised" },
            { broken = "total yields", named = "could not be checked: its code yielded" },
            { broken = "migration yields", named = 'step 1 ("fromGold") yielded' },
            { broken = "listener yields", named = "a listener of changed" },
        }
        for _, case in cases do
            local message = expect.fails(function()
                checkGameCode(game(case.broken))
            end)
            expect.truthy(string.find(message, case.named, 1, true) ~= nil, `{case.broken}: {message}`)
        end
    end)

    spec.test("a sample replaces the default of a slice", function(expect)
        local message = expect.fails(function()
            local wrong: { [string]: unknown } = { wallet = { coins = "many" } }
            checkGameCode(game(nil), wrong)
        end)
        expect.truthy(string.find(message, "an update to its sample was refused", 1, true) ~= nil, message)
    end)
end
