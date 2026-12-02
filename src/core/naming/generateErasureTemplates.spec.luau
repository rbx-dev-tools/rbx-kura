-- Requirement N6 for the records of version 8 (N7): every key written for a player, the profile,
-- a slot and a member record, matches one of the generated templates, a key template or a data
-- store template; a world record matches none; past 100 templates the generation is refused.
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local generateErasureTemplates = require("./generateErasureTemplates")
local nameRecord = require("./nameRecord")

local PLAYER, OTHER = 1234567890, 1234567891

-- A template with `{UserId}` standing for any user id, as a Lua pattern.
local function patternOf(template: string): string
    local escaped = string.gsub(template, "[%-%.%+%[%]%(%)%$%^%%%?%*]", "%%%0")
    return "^" .. string.gsub(escaped, "{UserId}", "%%d+") .. "$"
end

local function erased(templates: NamingTypes.ErasureTemplates, name: NamingTypes.Name): boolean
    for _, template in templates.stores do
        if string.match(name.store, patternOf(template)) ~= nil then
            return true
        end
    end
    for _, template in templates.keys do
        if template.store == name.store and string.match(name.key, patternOf(template.key)) ~= nil then
            return true
        end
    end
    return false
end

return function(spec: SpecTypes.Spec)
    spec.test("every record of a player matches a template, a world record none", function(expect)
        local context: NamingTypes.Context = { storeName = "mygame" }
        local templates = generateErasureTemplates({ "mygame", "mygame-v2" })
        expect.equal(templates.stores, { "mygame-v2.own.u{UserId}", "mygame.own.u{UserId}" })
        expect.equal(#templates.keys, 2, "two profile stores")
        for _, userId in { PLAYER, OTHER } do
            local ids: { number | string } = {
                userId,
                `slot/u{userId}.s1`,
                `slot/u{userId}.screative`,
                `member/u{userId}.wplot-17`,
            }
            for _, id in ids do
                local name = nameRecord(context, id, false)
                expect.truthy(erased(templates, name), `{name.store}/{name.key}`)
            end
        end
        expect.truthy(not erased(templates, nameRecord(context, "plot-17", false)), "a world record")
    end)

    spec.test("a store name with a chosen own store gets the template of that name", function(expect)
        local names: NamingTypes.StoreNames = { own = "mg-o", quarantine = "mg-q" }
        local context: NamingTypes.Context = { storeName = "mygame", names = names }
        -- An old store name kept the default names.
        local templates = generateErasureTemplates({ "mygame", "mygame-v0" }, { mygame = names })
        expect.equal(templates.stores, { "mg-o.u{UserId}", "mygame-v0.own.u{UserId}" })
        for _, userId in { PLAYER, OTHER } do
            for _, id in { `slot/u{userId}.s1`, `member/u{userId}.wplot-17` } do
                local name = nameRecord(context, id, false)
                expect.equal(string.sub(name.store, 1, 5), "mg-o.", name.store)
                expect.truthy(erased(templates, name), `{name.store}/{name.key}`)
            end
        end
    end)

    spec.test("past the 100 templates of an experience the generation is refused", function(expect)
        local stores: { string } = {}
        for version = 1, 51 do
            table.insert(stores, `mygame-v{version}`)
        end
        -- 50 store names: 50 key templates and 50 store templates, 100.
        expect.equal(#generateErasureTemplates({ table.unpack(stores, 1, 50) }).stores, 50)
        local message = expect.fails(function()
            generateErasureTemplates(stores)
        end)
        expect.truthy(string.find(message, "102", 1, true) ~= nil, message)
    end)
end
