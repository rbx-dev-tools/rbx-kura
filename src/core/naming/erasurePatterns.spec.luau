-- Requirement N6, generation check: every key written for a player matches a pattern generated
-- from the store names the game has used; a key no player owns alone matches none.
local Kura = require("../..")
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local Testing = require("../../testing")

local PLAYER, OTHER = 1234567890, 1234567891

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
            local store = Kura.createStore({
                services = world.server(`server-{version}`),
                storeName = if version == 1 then "mygame" else `mygame-v{version}`,
            })
            local noCoins: Coins = { balance = 0 }
            store.slice({ key = "coins", default = noCoins })
            for _, userId in { PLAYER, OTHER } do
                expect.truthy(store.loadAsync(userId).ok)
                expect.equal(store.saveAsync(userId), "Saved")
                local name = store.nameOf(userId)
                expect.truthy(world.stored(name.store, name.key) ~= nil, "written")
                table.insert(written, name)
            end
        end

        local patterns = Kura.erasurePatterns({ "mygame-v2", "mygame", "mygame" })
        expect.equal(patterns, {
            { store = "mygame", key = "u{UserId}" },
            { store = "mygame-v2", key = "u{UserId}" },
        })
        expect.equal(#written, 4)
        for _, name in written do
            expect.truthy(matchesAny(patterns, name), `{name.store} {name.key} has a pattern`)
        end
        local decision = { store = "mygame.tx", key = "tx-8f14e45f" }
        expect.equal(matchesAny(patterns, decision), false, "a transaction decision has no pattern")
        expect.equal(matchesAny(patterns, { store = "mygame", key = "u12x" }), false)
    end)

    spec.test("no store name gives no pattern, and a store name is checked", function(expect)
        expect.equal(Kura.erasurePatterns({}), {})
        expect.fails(function()
            Kura.erasurePatterns({ "has.dot" })
        end)
    end)
end
