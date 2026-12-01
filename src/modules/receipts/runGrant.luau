-- Runs the grant of a purchase (design 11.2, requirements T5, A12): the game's function, as a
-- `receipt` for the core, so no `allow` hook refuses a purchase already paid (A14), in a coroutine
-- made for the call. A grant must put the purchase in memory at once: `processReceipt` records the
-- purchase id right after it, and the two must be one change of memory. A grant that yields would
-- let a save take the grant without its id, and the receipt, asked again after a crash, would
-- grant twice. So a coroutine that is not dead after its first resume is closed where it stands,
-- as the `noYield` of the owner's games does: whatever came after the yield never runs. The
-- answer is then a `Yielded` failure with the stack of the suspended thread; what the grant
-- raises is caught with its stack.
--
-- The check is always on, whatever the option `detectYields` says: it guards a purchase, not a
-- development habit. It is the same check as `callGame`, with the thread closed; kept here until
-- `callGame` closes its own.
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ReceiptTypes = require("./ReceiptTypes")
local safeCall = require("../../libraries/safeCall")

local function runGrant(
    host: PlayerDataTypes.Host,
    grant: ReceiptTypes.Grant,
    receipt: ReceiptTypes.ReceiptInfo
): LibraryTypes.Caught<boolean>
    local caught: LibraryTypes.Caught<boolean>? = nil
    local thread = coroutine.create(function()
        caught = safeCall(function(): boolean
            local given = false
            host.within("receipt", function()
                given = grant(receipt)
            end)
            return given
        end)
    end)
    coroutine.resume(thread)
    if coroutine.status(thread) ~= "dead" or caught == nil then
        local message = "the grant yielded: it must put the purchase in memory at once (A12)"
        local failure: LibraryTypes.Failure =
            { kind = "Yielded", message = message, traceback = debug.traceback(thread, message) }
        if coroutine.status(thread) == "suspended" then
            coroutine.close(thread)
        end
        return { ok = false, failure = failure }
    end
    return caught
end

return runGrant
