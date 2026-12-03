-- Operations page: turning a feature off with an `allow` hook.
local Kura = require("../../../../src")

return function(store: Kura.Store, isOpen: () -> boolean)
    --- page
    -- The operations your trades are made of.
    local tradeOperations = { ["Bag.take"] = true, ["Bag.receive"] = true }

    store.allow(function(request)
        if request.operation ~= nil and tradeOperations[request.operation] and not isOpen() then
            return "Closed"
        end
        return nil
    end)
    --- end
end
