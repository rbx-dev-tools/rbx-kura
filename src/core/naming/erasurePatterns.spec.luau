-- Requirement N6, generation check: every key written for a player matches a pattern generated
-- from the manifest, in every environment and data version it lists, testers included; a key no
-- player owns alone matches none.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local PlayerData = require("../..")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local Testing = require("../../testing")

local PLAYER, TESTER = 1234567890, 1234567891

type Coins = { balance: number }

-- Whether a key name matches a declared pattern, where `{UserId}` stands for a user id.
local function matches(pattern: NamingTypes.Name, name: NamingTypes.Name): boolean
    if pattern.store ~= name.store then
        return false
    end
    local escaped = string.gsub(pattern.key, "[%-%.%+%[%]%(%)%$%^%%%?%*]", "%%%0")
    local lua = "^" .. string.gsub(escaped, "{UserId}", "%%d+") .. "$"
    return string.match(name.key, lua) ~= nil
end

local function matchesAny(patterns: { NamingTypes.Name }, name: NamingTypes.Name): boolean
    for _, pattern in patterns do
        if matches(pattern, name) then
            return true
        end
    end
    return false
end

return function(spec: SpecTypes.Spec)
    spec.test("every key written for a player matches a generated pattern", function(expect)
        local world = Testing.createMemoryWorld()
        local written: { NamingTypes.Name } = {}
        for version = 1, 2 do
            local testers: { [number]: NamingTypes.Override } = { [TESTER] = { tester = "fresh" } }
            local playerData = PlayerData.createPlayerData({
                services = world.server(`server-{version}`),
                game = "mygame",
                dataVersion = version,
                environment = "test",
                testers = testers,
            })
            local noCoins: Coins = { balance = 0 }
            playerData.slice({ key = "coins", default = noCoins })
            expect.equal(playerData.checkManifestAsync().outcome, "Added")
            for _, userId in { PLAYER, TESTER } do
                expect.truthy(playerData.loadAsync(userId).ok)
                expect.equal(playerData.saveAsync(userId), "Saved")
                local name = playerData.nameOf(userId)
                expect.truthy(world.stored(name.store, name.key) ~= nil, "written")
                table.insert(written, name)
            end
        end

        local manifest = world.stored("mygame." .. NamingFormat.MANIFEST_KIND, NamingFormat.MANIFEST_KEY)
        local patterns = PlayerData.erasurePatterns(manifest, { "fresh" })
        expect.equal(patterns, {
            { store = "mygame.player.test.v1", key = "u{UserId}" },
            { store = "mygame.player.test.v1", key = "u{UserId}.tfresh" },
            { store = "mygame.player.test.v2", key = "u{UserId}" },
            { store = "mygame.player.test.v2", key = "u{UserId}.tfresh" },
        })
        expect.equal(#written, 4)
        for _, name in written do
            expect.truthy(matchesAny(patterns, name), `{name.store} {name.key} has a pattern`)
        end
        local decision = { store = "mygame.tx.test.v1", key = "tx-8f14e45f" }
        expect.equal(matchesAny(patterns, decision), false, "a transaction decision has no pattern")
        expect.equal(matchesAny(patterns, { store = "mygame.player.test.v1", key = "u12x" }), false)
    end)

    spec.test("a manifest that cannot be read gives no pattern, and a tester name is checked", function(expect)
        expect.equal(PlayerData.erasurePatterns(nil), {})
        expect.equal(PlayerData.erasurePatterns("not a manifest"), {})
        expect.fails(function()
            PlayerData.erasurePatterns({ format = 1, names = {} }, { "has.dot" })
        end)
    end)
end
