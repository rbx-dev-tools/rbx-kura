-- The memory stores of the Studio fallback (requirement A18): the compare-and-set of
-- `UpdateAsync`, the key info stamped by the clock, the user ids and metadata a write keeps, and
-- values copied in and out.
local ServiceTypes = require("./ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryStores = require("./createMemoryStores")

return function(spec: SpecTypes.Spec)
    spec.test("an update sees the stored value and its key info, and a nil answer writes nothing", function(expect)
        local now = 1000
        local stores = createMemoryStores(function(): number
            return now
        end)
        local store = stores.get("spec.player")
        expect.equal(store, stores.get("spec.player"), "one store per name")
        local value, info = store:UpdateAsync(
            "u1",
            function(old: unknown, oldInfo: ServiceTypes.KeyInfo?): (unknown, { number }?, { [string]: unknown }?)
                expect.equal(old, nil)
                expect.equal(oldInfo, nil)
                local metadata: { [string]: unknown } = { note = "a" }
                return { balance = 1 }, { 1234567890 }, metadata
            end
        )
        expect.equal(value, { balance = 1 })
        expect.equal(info and info.Version, "1")
        expect.equal(info and info.CreatedTime, 1000000)
        expect.equal(info and info:GetUserIds(), { 1234567890 })
        expect.equal(info and info:GetMetadata(), { note = "a" })

        now = 1002
        local cancelled = store:UpdateAsync(
            "u1",
            function(old: unknown, oldInfo: ServiceTypes.KeyInfo?): (unknown, { number }?, { [string]: unknown }?)
                expect.equal(old, { balance = 1 })
                expect.equal(oldInfo and oldInfo.Version, "1")
                return nil, nil, nil
            end
        )
        expect.equal(cancelled, nil)
        local _, kept = stores.getFresh("spec.player", "u1")
        expect.equal(kept and kept.Version, "1", "nothing was written")

        local _, after = store:UpdateAsync("u1", function(old: unknown): (unknown, { number }?, { [string]: unknown }?)
            return old, nil, nil
        end)
        expect.equal(after and after.Version, "2")
        expect.equal(after and after.CreatedTime, 1000000)
        expect.equal(after and after.UpdatedTime, 1002000)
        expect.equal(after and after:GetUserIds(), {}, "an update that names no user clears them")
    end)

    spec.test("values are copied in and out, and a removal empties the key", function(expect)
        local stores = createMemoryStores(function(): number
            return 0
        end)
        local store = stores.get("spec.player")
        local given = { items = { sword = true } }
        expect.equal(store:SetAsync("u1", given), "1")
        given.items.sword = false
        local read = stores.getFresh("spec.player", "u1")
        expect.equal(read, { items = { sword = true } }, "a later change of the given table is not kept")
        expect.equal(stores.getFresh("spec.other", "u1"), nil, "stores are apart")
        local remove = store.RemoveAsync
        expect.truthy(remove ~= nil)
        if remove ~= nil then
            expect.equal(remove(store, "u1"), { items = { sword = true } })
        end
        expect.equal(stores.getFresh("spec.player", "u1"), nil)
    end)
end
