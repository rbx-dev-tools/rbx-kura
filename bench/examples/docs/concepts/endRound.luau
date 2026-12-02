-- Sessions page: a `beforeSave` hook that closes a round on the last save of a session, unless the
-- player is teleporting to another place of the game.
local Kura = require("../../../../src")

return function<R, T>(store: Kura.Store, endRound: Kura.Operation<nil, R, T>)
    --- page
    store.beforeSave(function(id, last, reason)
        if last and reason ~= "Teleported" then
            store.apply(id, endRound) -- saved by this same last save
        end
    end)
    --- end
end
