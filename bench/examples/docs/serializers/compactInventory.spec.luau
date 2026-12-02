local SpecTypes = require("../../../spec/SpecTypes")
local compactInventory = require("./compactInventory")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the key holds one buffer, the game a plain table", function(expect)
        local opened = openStore()
        local inventory = compactInventory(opened.store)
        expect.truthy(opened.store.loadAsync(USER).ok)
        inventory.update(USER, function()
            return { items = { "sword", "shield" } }
        end)
        expect.equal(opened.store.saveAsync(USER), "Saved")
        local stored = opened.stored(USER).data :: { inventory: unknown } -- the shape just saved
        expect.equal(type(stored.inventory), "buffer")
        expect.equal(opened.store.read(USER, inventory), { items = { "sword", "shield" } })
    end)
end
