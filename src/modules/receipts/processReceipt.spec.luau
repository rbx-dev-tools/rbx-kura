local PluginTypes = require("../PluginTypes")
local ReceiptTypes = require("./ReceiptTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local processReceipt = require("./processReceipt")

local USER = 1234567890

type Bench = {
    context: ReceiptTypes.Context,
    state: ReceiptTypes.SessionState,
    grants: () -> number,
    saves: () -> number,
    -- What the next saves answer, and whether value may leave.
    outcome: (outcome: PluginTypes.SaveOutcome) -> (),
    exits: (open: boolean) -> (),
    shop: (open: boolean) -> (),
    closing: (closing: boolean) -> (),
    -- Called by every save, before it answers.
    duringSave: (fn: () -> ()) -> (),
}

local function apply<A, R>(_id: ReceiptTypes.Id, _operation: ReceiptTypes.Operation<A, R>, _args: A): ReceiptTypes.Result<R>
    return { ok = false, reason = "NotLoaded" }
end

local function createBench(kept: number?): Bench
    local grants, saves = 0, 0
    local outcome: PluginTypes.SaveOutcome = "Saved"
    local exits, shop, closing = true, true, false
    local duringSave = function() end
    local state: ReceiptTypes.SessionState = { sessionId = "job#1", memory = {}, saved = {}, next = 1 }
    local context: ReceiptTypes.Context = {
        host = {
            plug = function(_plugin: PluginTypes.Plugin) end,
            apply = apply,
            exitsOpen = function(_id: ReceiptTypes.Id): boolean
                return exits
            end,
            saveAsync = function(_id: ReceiptTypes.Id): PluginTypes.SaveOutcome
                saves += 1
                duringSave()
                return outcome
            end,
            observe = function(_bind: (id: ReceiptTypes.Id) -> ReceiptTypes.Cleanup?): ReceiptTypes.Cleanup
                return function() end
            end,
        },
        states = { [USER] = state },
        grants = {
            [501] = function(_receipt: ReceiptTypes.ReceiptInfo): boolean
                grants += 1
                return true
            end,
            [502] = function(_receipt: ReceiptTypes.ReceiptInfo): boolean
                return false
            end,
            [503] = function(_receipt: ReceiptTypes.ReceiptInfo): boolean
                error("the grant is broken")
            end,
        },
        shopOpen = function(): boolean
            return shop
        end,
        isClosing = function(): boolean
            return closing
        end,
        warn = function(_message: string) end,
        count = function(_name: string, _amount: number) end,
        kept = kept or 500,
    }
    return {
        context = context,
        state = state,
        grants = function(): number
            return grants
        end,
        saves = function(): number
            return saves
        end,
        outcome = function(value: PluginTypes.SaveOutcome)
            outcome = value
        end,
        exits = function(open: boolean)
            exits = open
        end,
        shop = function(open: boolean)
            shop = open
        end,
        closing = function(value: boolean)
            closing = value
        end,
        duringSave = function(fn: () -> ())
            duringSave = fn
        end,
    }
end

local function receiptOf(purchaseId: string, productId: number?): ReceiptTypes.ReceiptInfo
    return { PurchaseId = purchaseId, PlayerId = USER, ProductId = productId or 501 }
end

return function(spec: SpecTypes.Spec)
    spec.test("a purchase is granted, recorded and acknowledged after a Saved", function(expect)
        local bench = createBench()
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "PurchaseGranted")
        expect.equal(bench.grants(), 1)
        expect.equal(bench.saves(), 1)
        expect.equal(bench.state.memory, { r1 = 1 })
        expect.equal(bench.state.saved, { r1 = true })
    end)

    spec.test("the receipt is in memory before the save is asked for", function(expect)
        local bench = createBench()
        local seen: unknown = nil
        bench.duringSave(function()
            seen = table.clone(bench.state.memory)
        end)
        processReceipt(bench.context, receiptOf("r1"))
        expect.equal(seen, { r1 = 1 })
    end)

    spec.test("a save that is not Saved is never acknowledged", function(expect)
        local function check(outcome: PluginTypes.SaveOutcome)
            local bench = createBench()
            bench.outcome(outcome)
            expect.equal(processReceipt(bench.context, receiptOf("r1")), "NotProcessedYet", outcome)
            expect.equal(bench.state.saved, {}, outcome)
        end
        check("Failed")
        check("Unknown")
        check("NotOwned")
    end)

    spec.test("a replay of a purchase still in memory saves again and does not grant again", function(expect)
        local bench = createBench()
        bench.outcome("Unknown")
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "NotProcessedYet")
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "NotProcessedYet")
        bench.outcome("Saved")
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "PurchaseGranted")
        expect.equal(bench.grants(), 1)
        expect.equal(bench.saves(), 3)
    end)

    spec.test("a replay of a saved purchase is acknowledged with no grant and no save", function(expect)
        local bench = createBench()
        processReceipt(bench.context, receiptOf("r1"))
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "PurchaseGranted")
        expect.equal(bench.grants(), 1)
        expect.equal(bench.saves(), 1)
    end)

    spec.test("nothing is granted while the shop is closed, value is frozen or the server closes", function(expect)
        local bench = createBench()
        bench.shop(false)
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "NotProcessedYet", "shop off")
        bench.shop(true)
        bench.exits(false)
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "NotProcessedYet", "frozen")
        bench.exits(true)
        bench.closing(true)
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "NotProcessedYet", "closing")
        bench.closing(false)
        bench.context.states[USER] = nil
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "NotProcessedYet", "no session")
        expect.equal(bench.grants(), 0)
        expect.equal(bench.saves(), 0)
    end)

    spec.test("a saved purchase is not acknowledged either while value is frozen", function(expect)
        local bench = createBench()
        processReceipt(bench.context, receiptOf("r1"))
        bench.exits(false)
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "NotProcessedYet")
    end)

    spec.test("a product with no handler, a refused grant and a grant that raises record nothing", function(expect)
        local bench = createBench()
        expect.equal(processReceipt(bench.context, receiptOf("r1", 999)), "NotProcessedYet", "no handler")
        expect.equal(processReceipt(bench.context, receiptOf("r2", 502)), "NotProcessedYet", "refused")
        expect.equal(processReceipt(bench.context, receiptOf("r3", 503)), "NotProcessedYet", "raised")
        expect.equal(bench.state.memory, {})
        expect.equal(bench.saves(), 0)
    end)

    spec.test("a Saved that belongs to another session of the same player is not acknowledged", function(expect)
        local bench = createBench()
        bench.duringSave(function()
            -- The session was lost while the save ran, and the player loaded again here.
            bench.context.states[USER] = { sessionId = "job#2", memory = {}, saved = {}, next = 1 }
        end)
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "NotProcessedYet")
        bench.duringSave(function() end)
        expect.equal(processReceipt(bench.context, receiptOf("r1")), "PurchaseGranted")
        expect.equal(bench.grants(), 2, "the new session grants for itself")
    end)

    spec.test("memory keeps the most recent purchase ids only", function(expect)
        local bench = createBench(2)
        for index = 1, 4 do
            processReceipt(bench.context, receiptOf(`r{index}`))
        end
        expect.equal(bench.state.memory, { r3 = 3, r4 = 4 })
    end)
end
