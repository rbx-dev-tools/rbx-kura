local SpecTypes = require("../../../spec/SpecTypes")
local apiUse = require("./apiUse")
local openStore = require("../openStore")

local USER = 1234567890
local OTHER = 1234567891
local PLACE = 1234567892

return function(spec: SpecTypes.Spec)
    spec.test("each call of the store answers what its comment says", function(expect)
        local opened = openStore()
        local store = opened.store
        local sent: { number } = {}
        local TeleportService = {
            TeleportAsync = function(_: unknown, placeId: number, players: { { UserId: number } })
                expect.equal(store.sessionOf(USER), nil, "released before the send")
                expect.equal(players[1].UserId, USER)
                table.insert(sent, placeId)
            end,
        }
        local shown = apiUse(store, { UserId = USER }, OTHER, TeleportService, PLACE)
        local answers = shown.answers
        expect.equal(answers.loaded, true)
        expect.equal(answers.waited, true)
        expect.equal(answers.now, { balance = 0 })
        expect.equal(answers.earned, { ok = true, data = { balance = 10 } })
        expect.equal(answers.both, true)
        expect.equal(answers.saved, "Saved")
        expect.equal(answers.sent, { ok = true })
        expect.equal(sent, { PLACE })
        expect.equal(answers.released, true)
        local view = shown.view
        expect.equal(view.ok, true)
        expect.equal(view.ok and view.value.exists, false, "nobody saved the other player")
        expect.truthy(store.loadAsync(USER).ok)
        expect.equal(store.read(USER, shown.coins), { balance = 15 })
        expect.equal(store.read(USER, shown.settings), { music = false })
        expect.equal(opened.world.failures, {})
    end)
end
