-- Not a data store case: the Luau facts the immutability study (docs/immutability.md) rests on,
-- checked here so that they run on the real engine too. Freezing, cloning, and which functions go
-- through a table's metamethods and which read or write it raw.
local ConformanceTypes = require("../ConformanceTypes")

-- `any`, not a table type: the case calls the table functions on a proxy on purpose, which no
-- precise type allows.
local function proxyOver(backing: { number }, writes: { unknown }): any
    local proxy = setmetatable({}, {
        __index = backing,
        __newindex = function(_, key: unknown, _value: unknown)
            table.insert(writes, key)
        end,
        __len = function()
            return #backing
        end,
        __iter = function()
            return next, backing
        end,
    })
    table.freeze(proxy)
    return proxy
end

-- `hasText` of the bench's libraries, written again here: a case runs on a Roblox server, in a
-- place that does not hold `bench/libraries`.
local function contains(text: string, part: string): boolean
    return string.find(text, part, 1, true) ~= nil
end

local case: ConformanceTypes.Case = {
    name = "Luau: freeze, clone and the raw table functions behave as the immutability study says",
    needs = {},
    slow = false,
    run = function(_harness, expect)
        local frozen: { any } = table.freeze({ 1, 2, { 3 } } :: { any }) -- mixed on purpose
        expect.truthy(
            contains(
                expect.fails(function()
                    table.freeze(frozen)
                end, "freeze twice"),
                "already frozen"
            ),
            "freezing a frozen table raises"
        )
        local copy = table.clone(frozen)
        expect.equal(table.isfrozen(copy), false, "a clone of a frozen table is not frozen")
        expect.equal(table.isfrozen(copy[3]), false, "freeze is shallow")
        expect.fails(function()
            table.insert(frozen, 4)
        end, "table.insert into a frozen table")

        local locked = setmetatable({}, { __metatable = "locked" })
        expect.fails(function()
            table.freeze(locked)
        end, "freezing a table whose metatable is locked")
        expect.fails(function()
            local _ = table.clone(locked)
        end, "cloning a table whose metatable is locked")
        expect.fails(function()
            setmetatable(table.freeze({}), {})
        end, "setmetatable on a frozen table")

        local writes: { unknown } = {}
        local proxy = proxyOver({ 10, 20, 30 }, writes)
        proxy[4] = 40
        expect.equal(writes, { 4 }, "a frozen proxy still calls __newindex for an absent key")
        expect.fails(function()
            rawset(proxy, 5, 50)
        end, "rawset on a frozen proxy")
        expect.fails(function()
            table.insert(proxy, 50)
        end, "table.insert on a frozen proxy")
        expect.fails(function()
            table.sort(proxy)
        end, "table.sort on a frozen proxy")
        expect.equal(table.remove(proxy), nil, "table.remove on a frozen proxy removes nothing")
        expect.equal(#proxy, 3, "# goes through __len")
        expect.equal(rawlen(proxy), 0, "rawlen does not")

        local generalized, viaPairs, viaIpairs = 0, 0, 0
        for _ in proxy do
            generalized += 1
        end
        for _ in pairs(proxy) do
            viaPairs += 1
        end
        for _, _ in ipairs(proxy) do
            viaIpairs += 1
        end
        expect.equal(generalized, 3, "for k, v in t goes through __iter")
        expect.equal(viaPairs, 0, "pairs does not")
        expect.equal(viaIpairs, 0, "ipairs does not")
        expect.equal(next(proxy), nil, "next does not")
        expect.equal(table.find(proxy, 20), nil, "table.find does not")
        expect.equal(table.concat(proxy, ","), "", "table.concat does not")
        expect.equal(rawget(proxy, 1), nil, "rawget does not")
        expect.equal(select("#", table.unpack(proxy)), 0, "table.unpack does not")
        local cloned: any = table.clone(proxy) -- a proxy: see proxyOver
        expect.equal(table.isfrozen(cloned), false, "a clone of a frozen proxy is not frozen")
        expect.truthy(getmetatable(cloned) == getmetatable(proxy), "and keeps its metatable")
    end,
}

return case
