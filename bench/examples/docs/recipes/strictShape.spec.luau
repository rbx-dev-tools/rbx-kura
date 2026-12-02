local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local strictShape = require("./strictShape")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the optional fields load, and a field the type lacks is refused, never reset", function(expect)
        local world = Testing.createMemoryWorld()
        local function build(job: string): PlayerData.PlayerData
            return PlayerData.createPlayerData({ services = world.server(job), game = "docs", dataVersion = 1 })
        end

        -- A build that does not check the shape saves a field the strict build does not know.
        local loose = build("loose")
        local looseProfile = loose.slice({
            key = "profile",
            default = { balance = 0, mute = false, pet = { name = "" } },
        })
        local first = loose.loadAsync(USER)
        expect.truthy(first.ok)
        looseProfile.update(USER, function(data)
            return { balance = 5, mute = true, pet = data.pet }
        end)
        if first.ok then
            expect.equal(loose.releaseAsync(first.value), "Saved")
        end
        local before = world.stored(loose.nameOf(USER).store, loose.nameOf(USER).key)

        local strict = build("strict")
        strictShape(strict)
        local refused = strict.loadAsync(USER)
        expect.equal(refused.ok, false)
        expect.equal(if refused.ok then "Loaded" else refused.reason, "Corrupt")
        expect.equal(world.stored(strict.nameOf(USER).store, strict.nameOf(USER).key), before, "nothing was reset")

        -- A fresh player, with the optional fields set and then read back on another server.
        local other = 1234567891
        local a = build("a")
        local profile = strictShape(a)
        local loaded = a.loadAsync(other)
        expect.truthy(loaded.ok)
        profile.update(other, function()
            return { balance = 2, lastDaily = 9, pet = { name = "rex", nickname = "r" } }
        end)
        if loaded.ok then
            expect.equal(a.releaseAsync(loaded.value), "Saved")
        end
        local b = build("b")
        local again = strictShape(b)
        expect.truthy(b.loadAsync(other).ok)
        expect.equal(b.read(other, again), { balance = 2, lastDaily = 9, pet = { name = "rex", nickname = "r" } })
        expect.equal(world.failures, {})
    end)
end
