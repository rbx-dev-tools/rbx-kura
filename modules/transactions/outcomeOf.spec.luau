-- What the records of a transaction hold about it: a held record answers from its memory, with
-- no call to the service; any other is read from its key.
local KuraTypes = require("../../src/KuraTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local createTransactionBench = require("../../bench/modules/createTransactionBench")

local PAYER, PAYEE, STRANGER = 1001, 1002, 1003

return function(spec: SpecTypes.Spec)
    spec.test("a held record answers from memory, a released one from its key", function(expect)
        local reads = 0
        local bench = createTransactionBench(function(host: KuraTypes.Host)
            local services = table.clone(host.services)
            local stores = services.dataStores
            services.dataStores = {
                get = stores.get,
                getFresh = function(storeName: string, key: string): (unknown, ServiceTypes.KeyInfo?)
                    reads += 1
                    return stores.getFresh(storeName, key)
                end,
            }
            host.services = services
        end)
        local payer = bench.load(PAYER)
        bench.load(PAYEE)
        bench.host.apply(payer, "Coins.earn", 50, nil, "game")
        local trade = bench.transactions.transact({ bench.spend(PAYER, 20), bench.earn(PAYEE, 20) })
        expect.equal(trade.result(), { ok = true })
        expect.equal(bench.transactions.outcomeAsync(trade.id, { PAYER, PAYEE }), "applied")
        expect.equal(reads, 0, "no read for a record this server holds")
        expect.equal(bench.transactions.outcomeAsync("another", { PAYER, PAYEE }), nil)
        expect.equal(reads, 0)

        bench.store.releaseAsync(payer)
        expect.equal(bench.transactions.outcomeAsync(trade.id, { PAYER }), "applied")
        expect.equal(reads, 1, "the key of a record nobody holds here is read")
        expect.equal(bench.transactions.outcomeAsync(trade.id, { STRANGER }), nil, "a record that was never written")
        bench.world.failNext("GetAsync", "u1001", "before")
        expect.equal(bench.transactions.outcomeAsync(trade.id, { PAYER }), nil, "a read that fails says nothing")
    end)
end
