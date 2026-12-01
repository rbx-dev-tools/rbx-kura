-- The settings in force (requirements C1, C2, C4): the defaults of a game that sets nothing, each
-- option at each of its scopes, and the development checks that stay on in Studio and tests.
local ControlFormat = require("./ControlFormat")
local ControlTypes = require("./ControlTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local resolveOptions = require("./resolveOptions")

local function resolve(
    instance: unknown,
    slice: unknown?,
    environment: ControlTypes.Environment
): (ControlTypes.Settings, { string })
    local warnings: { string } = {}
    local settings = resolveOptions(instance, slice, environment, {}, function(message: string)
        table.insert(warnings, message)
    end)
    return settings, warnings
end

return function(spec: SpecTypes.Spec)
    spec.test("an instance that sets nothing has the defaults of the table on a live server", function(expect)
        local settings, warnings = resolve({}, nil, "live")
        for name, option in ControlFormat.OPTIONS do
            -- The settings are a typed table; each field is read by its name here.
            local fields: { [string]: unknown } = (settings :: unknown) :: { [string]: unknown }
            expect.equal(fields[name], option.default, name)
        end
        expect.equal(warnings, {})
    end)

    spec.test("each option is taken at each of its scopes, the slice over the instance", function(expect)
        local settings = resolve({
            mode = "unlocked",
            freshReadBeforeWrite = true,
            freezeValues = false,
            strictUpdates = true,
            maxBytes = 1000,
            refuseBuffers = true,
            debug = true,
        }, nil, "live")
        expect.equal(settings, {
            mode = "unlocked",
            freshReadBeforeWrite = true,
            freezeValues = false,
            strictUpdates = true,
            maxBytes = 1000,
            refuseBuffers = true,
            debug = true,
        })
        local slice = resolve({ maxBytes = 1000 }, { maxBytes = 50 }, "live")
        expect.equal(slice.maxBytes, 50, "the slice's own limit")
        local inherited = resolve({ maxBytes = 1000 }, {}, "live")
        expect.equal(inherited.maxBytes, 1000, "the instance's limit")
        local ignored = resolve({}, { freezeValues = false }, "live")
        expect.equal(ignored.freezeValues, true, "an option of the instance only is not read from a slice")
    end)

    spec.test("a value of the wrong kind raises", function(expect)
        local wrong: { { [string]: unknown } } = { { freezeValues = "no" }, { maxBytes = -1 }, { mode = "shared" } }
        for _, instance in wrong do
            local name = next(instance)
            local message = expect.fails(function()
                resolve(instance, nil, "live")
            end)
            expect.truthy(string.find(message, `"{name}"`, 1, true) ~= nil, message)
        end
    end)

    spec.test("in Studio and tests a forced check stays on, with one warning per name", function(expect)
        for _, environment in { "studio", "test" } do
            local where: ControlTypes.Environment = if environment == "studio" then "studio" else "test"
            local settings, warnings = resolve({ freezeValues = false, strictUpdates = false }, nil, where)
            expect.equal(settings.freezeValues, true, where)
            expect.equal(settings.strictUpdates, true, where)
            expect.equal(#warnings, 2, where)
            local quiet, none = resolve({}, nil, where)
            expect.equal(quiet.strictUpdates, true, "on without being asked")
            expect.equal(none, {}, "nothing to warn about")
        end
        local warned: { [string]: boolean } = {}
        local count = 0
        for _ = 1, 3 do
            resolveOptions({ freezeValues = false }, nil, "test", warned, function()
                count += 1
            end)
        end
        expect.equal(count, 1, "once per name and instance")
        local live = resolve({ freezeValues = false, freshReadBeforeWrite = true }, nil, "studio")
        expect.equal(live.freshReadBeforeWrite, true, "an option that is not a check is taken as set")
    end)
end
