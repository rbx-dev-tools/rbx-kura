-- The property "what I write, I read back" over `ReadBackFormat.SPEC_RUNS` seeds (requirement A2,
-- the invariant of the 1.0 promise); `lune run readback` runs `SWEEP_RUNS` of them in the background.
local ReadBackFormat = require("./ReadBackFormat")
local ReadBackTypes = require("./ReadBackTypes")
local SpecTypes = require("../spec/SpecTypes")
local applyChange = require("./applyChange")
local describeBreach = require("./describeBreach")
local expectedLoad = require("./expectedLoad")
local runReadBack = require("./runReadBack")

return function(spec: SpecTypes.Spec)
    spec.test("random slices and changes read back on another server as the game left them", function(expect)
        for seed = 1, ReadBackFormat.SPEC_RUNS do
            local breach = runReadBack(seed)
            expect.equal(if breach ~= nil then describeBreach(breach) else nil, nil, `seed {seed}`)
        end
    end)

    spec.test("a change is applied to a copy, and one that does not fit is refused", function(expect)
        local value = { owned = { starter = true }, list = { 1 }, coins = 3 }
        expect.equal(
            applyChange(value, { kind = "remove", path = { "owned", "starter" }, value = nil }),
            { owned = {}, list = { 1 }, coins = 3 }
        )
        expect.equal(value.owned.starter, true, "the value given is not changed")
        expect.equal(applyChange(value, { kind = "add", path = { "coins" }, value = 2 }), {
            owned = { starter = true },
            list = { 1 },
            coins = 5,
        })
        expect.equal(applyChange(value, { kind = "add", path = { "owned" }, value = 2 }), nil, "not a number")
        expect.equal(applyChange(value, { kind = "pop", path = { "list" }, value = nil }), {
            owned = { starter = true },
            list = {},
            coins = 3,
        })
    end)

    spec.test("the model fills only what the default adds that the value lacks", function(expect)
        local default: { [string]: unknown } = { coins = 0, owned = { starter = true }, settings = { music = true } }
        local sold = { coins = 5, owned = {} }
        local shape: ReadBackTypes.SliceShape =
            { key = "s", default = default, reconcile = false, ownValidator = true, migrated = false }
        expect.equal(
            expectedLoad(sold, shape),
            { coins = 5, owned = {}, settings = { music = true } },
            "a top-level field the value lacks is filled, a sold item is not"
        )
        shape.reconcile = true
        expect.equal(
            expectedLoad({ coins = 5, owned = {}, settings = {} }, shape),
            { coins = 5, owned = { starter = true }, settings = { music = true } },
            "with reconcile, every level"
        )
    end)
end
