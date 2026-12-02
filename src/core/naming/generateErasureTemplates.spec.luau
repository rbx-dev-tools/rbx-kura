-- Requirement N6 for the records of version 8 (N7): every key written for a player, the profile,
-- a slot and a member record, matches one of the generated templates, a key template or a data
-- store template; a world record matches none; past 100 templates the generation is refused.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local generateErasureTemplates = require("./generateErasureTemplates")
local nameRecord = require("./nameRecord")

local PLAYER, TESTER = 1234567890, 1234567891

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

local function manifestOf(stores: { string }): unknown
    local listed: { [string]: boolean } = {}
    for _, store in stores do
        listed[store] = true
    end
    return { format = NamingFormat.MANIFEST_FORMAT, names = { test = listed } }
end

return function(spec: SpecTypes.Spec)
    spec.test("every record of a player matches a template, a world record none", function(expect)
        local context: NamingTypes.Context = {
            storeName = "mygame",
            testers = { [TESTER] = { tester = "fresh" } },
        }
        local manifest = manifestOf({ "mygame", "mygame-v2", "mygame-v2.world" })
        local templates = generateErasureTemplates(manifest, { "fresh" })
        expect.equal(templates.stores, {
            "mygame-v2.own.tfresh.u{UserId}",
            "mygame-v2.own.u{UserId}",
            "mygame.own.tfresh.u{UserId}",
            "mygame.own.u{UserId}",
        })
        expect.equal(#templates.keys, 4, "two profile stores, with and without the tester")
        for _, userId in { PLAYER, TESTER } do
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
        local context: NamingTypes.Context = {
            storeName = "mygame",
            names = names,
            testers = { [TESTER] = { tester = "fresh" } },
        }
        -- An old store name of the manifest kept the default names.
        local manifest = manifestOf({ "mygame", "mygame-v0" })
        local templates = generateErasureTemplates(manifest, { "fresh" }, { mygame = names })
        expect.equal(templates.stores, {
            "mg-o.tfresh.u{UserId}",
            "mg-o.u{UserId}",
            "mygame-v0.own.tfresh.u{UserId}",
            "mygame-v0.own.u{UserId}",
        })
        for _, userId in { PLAYER, TESTER } do
            for _, id in { `slot/u{userId}.s1`, `member/u{userId}.wplot-17` } do
                local name = nameRecord(context, id, false)
                expect.equal(string.sub(name.store, 1, 5), "mg-o.", name.store)
                expect.truthy(erased(templates, name), `{name.store}/{name.key}`)
            end
        end
    end)

    spec.test("past the 100 templates of an experience the generation is refused", function(expect)
        local stores: { string } = {}
        for version = 1, 33 do
            table.insert(stores, `mygame-v{version}`)
        end
        -- 33 store names: 33 key templates and 33 store templates, 66.
        expect.equal(#generateErasureTemplates(manifestOf(stores), nil).stores, 33)
        local message = expect.fails(function()
            generateErasureTemplates(manifestOf(stores), { "fresh" })
        end)
        expect.truthy(string.find(message, "132", 1, true) ~= nil, message)
    end)
end
