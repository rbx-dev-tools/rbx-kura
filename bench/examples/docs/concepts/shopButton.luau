-- When value can move page: grey out a shop button while value cannot move, and know when that
-- changes. Neither call yields.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

return function(store: Kura.Store, player: DocsTypes.Player, setShopEnabled: (id: Kura.Id, enabled: boolean) -> ())
    --- page
    -- Now: true while this server is sure it holds the player's data.
    setShopEnabled(player.UserId, store.canMoveValue(player.UserId))

    -- Later: called each time the answer changes, for any player of this server.
    store.signals.canMoveValueChanged.connect(function(id, can)
        setShopEnabled(id, can)
    end)
    --- end
end
