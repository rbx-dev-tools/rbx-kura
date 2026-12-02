-- The settings in force (requirements C1, C2, C4): the defaults of a game that sets nothing, each
-- option at each of its scopes, and the development checks that stay on in Studio and tests.
local ControlFormat = require("./ControlFormat")
local ControlTypes = require("./ControlTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local resolveOptions = require("./resolveOptions")

local function resolve(
    instance: unknown,
    slice: unknown?,
    environment: ControlTypes.Environment,
    operation: unknown?
): (ControlTypes.Settings, { string })
    local warnings: { string } = {}
    local settings = resolveOptions(instance, slice, operation, environment, {}, function(message: string)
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

    spec.test("each option is taken at each of its scopes, the narrowest scope winning", function(expect)
        local settings = resolve({
            mode = "unlocked",
            freshReadBeforeWrite = true,
            freezeValues = false,
            strictUpdates = true,
            maxBytes = 1000,
            budgetReserve = 0.25,
            renewSeconds = 20,
            refuseBuffers = true,
            debug = true,
            writes = "clone",
            doubleRun = true,
            replayCheck = true,
            detectYields = false,
            viewSeconds = 10,
            viewEntries = 50,
            viewReadsPerMinute = 20,
            storage = "roblox",
            rollout = "atOnce",
            unknownSlices = "refuse",
            unknownFields = "refuse",
        }, nil, "live")
        expect.equal(settings, {
            mode = "unlocked",
            freshReadBeforeWrite = true,
            freezeValues = false,
            strictUpdates = true,
            maxBytes = 1000,
            budgetReserve = 0.25,
            renewSeconds = 20,
            refuseBuffers = true,
            debug = true,
            writes = "clone",
            doubleRun = true,
            replayCheck = true,
            detectYields = false,
            rollout = "atOnce",
            validateEveryWrite = false,
            viewSeconds = 10,
            viewEntries = 50,
            viewReadsPerMinute = 20,
            storage = "roblox",
            unknownSlices = "refuse",
            unknownFields = "refuse",
        })
        local slice = resolve({ maxBytes = 1000 }, { maxBytes = 50 }, "live")
        expect.equal(slice.maxBytes, 50, "the slice's own limit")
        local inherited = resolve({ maxBytes = 1000 }, {}, "live")
        expect.equal(inherited.maxBytes, 1000, "the instance's limit")
        local ignored = resolve({}, { detectYields = false }, "live")
        expect.equal(ignored.detectYields, true, "an option of the instance only is not read from a slice")
        -- Every option that takes the slice scope, set on the slice over the instance (C2).
        local perSlice = resolve(
            { freezeValues = true, writes = "copy", doubleRun = false, replayCheck = false, refuseBuffers = false },
            { freezeValues = false, writes = "clone", doubleRun = true, replayCheck = true, refuseBuffers = true },
            "live"
        )
        expect.equal(perSlice.freezeValues, false, "the slice's freeze")
        expect.equal(perSlice.writes, "clone", "the slice's writing mode")
        expect.equal(perSlice.doubleRun, true, "the slice's double run")
        expect.equal(perSlice.replayCheck, true, "the slice's replay check")
        expect.equal(perSlice.refuseBuffers, true, "the slice's buffers")
        local fields = resolve({ unknownFields = "refuse" }, { unknownFields = "keep" }, "live")
        expect.equal(fields.unknownFields, "keep", "the slice's own unknownFields wins")
        expect.equal(resolve({ unknownSlices = "refuse" }, {}, "live").unknownSlices, "refuse")
        -- The writing mode of an operation over its slice's and the instance's.
        local operation = resolve({ writes = "copy" }, { writes = "clone" }, "live", { writes = "copy" })
        expect.equal(operation.writes, "copy", "the operation's own mode")
        local fromSlice = resolve({ writes = "copy" }, { writes = "clone" }, "live", {})
        expect.equal(fromSlice.writes, "clone", "the slice's mode when the operation sets none")
        local notPerOperation = resolve({}, {}, "live", { doubleRun = true })
        expect.equal(notPerOperation.doubleRun, false, "an option of the slice is not read from an operation")
    end)

    spec.test("a value of the wrong kind raises", function(expect)
        local wrong: { { [string]: unknown } } = {
            { freezeValues = "no" },
            { maxBytes = -1 },
            { mode = "shared" },
            { writes = "draft" },
            { rollout = "oneStep" },
            { unknownSlices = "drop" },
            { unknownFields = true },
            { budgetReserve = 1 },
            { renewSeconds = 9 },
            { renewSeconds = 31 },
            { renewSeconds = "10" },
        }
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
            local settings, warnings = resolve({
                freezeValues = false,
                strictUpdates = false,
                doubleRun = false,
                replayCheck = false,
                detectYields = false,
            }, nil, where)
            expect.equal(settings.freezeValues, true, where)
            expect.equal(settings.strictUpdates, true, where)
            expect.equal(settings.doubleRun, true, where)
            expect.equal(settings.replayCheck, true, where)
            expect.equal(settings.detectYields, true, where)
            expect.equal(#warnings, 5, where)
            local slice = resolve({}, { freezeValues = false, doubleRun = false, replayCheck = false }, where)
            expect.equal(slice.freezeValues, true, `a slice turns no check off in {where}`)
            expect.equal(slice.doubleRun, true, `a slice turns no check off in {where}`)
            expect.equal(slice.replayCheck, true, `a slice turns no check off in {where}`)
            local quiet, none = resolve({}, nil, where)
            expect.equal(quiet.strictUpdates, true, "on without being asked")
            expect.equal(none, {}, "nothing to warn about")
        end
        local warned: { [string]: boolean } = {}
        local count = 0
        for _ = 1, 3 do
            resolveOptions({ freezeValues = false }, nil, nil, "test", warned, function()
                count += 1
            end)
        end
        expect.equal(count, 1, "once per name and instance")
        local live = resolve({ freezeValues = false, freshReadBeforeWrite = true }, nil, "studio")
        expect.equal(live.freshReadBeforeWrite, true, "an option that is not a check is taken as set")
    end)
end
