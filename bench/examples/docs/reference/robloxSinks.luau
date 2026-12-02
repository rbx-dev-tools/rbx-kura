-- API reference page: an instance whose events go to the game's own logger. The library is a
-- parameter so the spec can stand in for the engine `createRobloxServices` finds on Roblox.
local Library = require("../../../../src")
local TutorialTypes = require("../tutorial/TutorialTypes")

return function(Kura: TutorialTypes.Library, sendToMyLogger: (event: Library.LogEvent) -> ()): Library.Store
    --- page
    local store = Kura.createStore({
        services = Kura.createRobloxServices({ log = sendToMyLogger }),
        storeName = "mygame",
    })
    --- end
    return store
end
