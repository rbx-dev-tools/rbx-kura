-- The traps of a draft in Luau, one by one: what raises, and what stays silent.
local DraftFormat = require("./DraftFormat")
local SpecTypes = require("../../spec/SpecTypes")
local deepFreeze = require("../../../src/libraries/deepFreeze")
local insert = require("./insert")
local produce = require("./produce")
local remove = require("./remove")

type Bag = { list: { number }, map: { [string]: number }, nested: { deep: { value: number } } }

local function makeBag(): Bag
    local bag: Bag = { list = { 1, 2, 3 }, map = { a = 1, b = 2 }, nested = { deep = { value = 1 } } }
    deepFreeze(bag)
    return bag
end

local function contains(text: string, part: string): boolean
    return string.find(text, part, 1, true) ~= nil
end

return function(spec: SpecTypes.Spec)
    spec.test("writes reach a new value; untouched tables and an unchanged value keep their identity", function(expect)
        local bag = makeBag()
        local new = produce(bag, function(draft: Bag): Bag?
            draft.nested.deep.value = 2
            return nil
        end)
        expect.equal(new.nested.deep.value, 2, "written")
        expect.equal(bag.nested.deep.value, 1, "old value")
        expect.truthy(new.list == bag.list and new.map == bag.map, "untouched tables shared")
        local same = produce(bag, function(draft: Bag): Bag?
            draft.map.a = 1
            local _ = draft.nested.deep.value
            return nil
        end)
        expect.truthy(same == bag, "the same value written back, and reads, change nothing")
    end)

    spec.test("generalized iteration and # go through the draft", function(expect)
        local bag = makeBag()
        local seen, length = 0, 0
        produce(bag, function(draft: Bag): Bag?
            for _, value in draft.map do
                seen += value
            end
            length = #draft.list
            return nil
        end)
        expect.equal(seen, 3, "for k, v in draft")
        expect.equal(length, 3, "#draft")
    end)

    spec.test("pairs on a draft raises once a value is read; next(draft) is never nil", function(expect)
        local bag = makeBag()
        local problem = expect.fails(function()
            produce(bag, function(draft: Bag): Bag?
                for _, value in pairs(draft.map) do
                    local _ = (value :: any).count
                end
                return nil
            end)
        end)
        expect.truthy(contains(problem, DraftFormat.MISUSE), problem)
        local empty = { list = {} :: { number } }
        deepFreeze(empty)
        local found: unknown = nil
        produce(empty, function(draft)
            found = next(draft.list)
            return nil
        end)
        expect.truthy(found ~= nil, "an empty list looks non-empty to next: silent")
    end)

    spec.test("ipairs, table.find and table.concat see an empty table, silently", function(expect)
        local bag = makeBag()
        local count, index, text = 0, nil :: number?, "unset"
        produce(bag, function(draft: Bag): Bag?
            for _, _ in ipairs(draft.list) do
                count += 1
            end
            index = table.find(draft.list, 2)
            text = table.concat(draft.list, ",")
            return nil
        end)
        expect.equal(count, 0, "ipairs")
        expect.equal(index, nil, "table.find")
        expect.equal(text, "", "table.concat")
    end)

    spec.test("table.insert raises; table.remove removes nothing, silently; the draft's own work", function(expect)
        local bag = makeBag()
        local problem = expect.fails(function()
            produce(bag, function(draft: Bag): Bag?
                table.insert(draft.list, 4)
                return nil
            end)
        end)
        expect.truthy(contains(problem, "readonly"), problem)
        local removed: number? = 0
        local untouched = produce(bag, function(draft: Bag): Bag?
            removed = table.remove(draft.list)
            return nil
        end)
        expect.equal(removed, nil, "table.remove gives nothing")
        expect.truthy(untouched == bag, "and the value did not change")
        local new = produce(bag, function(draft: Bag): Bag?
            insert(draft.list, 4)
            remove(draft.list, 1)
            return nil
        end)
        expect.equal(new.list, { 2, 3, 4 }, "insert and remove of the draft")
    end)

    spec.test("table.clone of a draft raises at the first use of the clone", function(expect)
        local bag = makeBag()
        local problem = expect.fails(function()
            produce(bag, function(draft: Bag): Bag?
                local copy = table.clone(draft.nested.deep)
                copy.value = 5
                return nil
            end)
        end)
        expect.truthy(contains(problem, DraftFormat.CLONED), problem)
    end)

    spec.test("a draft kept after the operation raises when used", function(expect)
        local bag = makeBag()
        local kept: Bag? = nil
        produce(bag, function(draft: Bag): Bag?
            kept = draft
            return nil
        end)
        local problem = expect.fails(function()
            local _ = (kept :: Bag).map
        end)
        expect.truthy(contains(problem, DraftFormat.REVOKED), problem)
    end)

    spec.test("changing the draft and returning a new value raises", function(expect)
        local bag = makeBag()
        local problem = expect.fails(function()
            produce(bag, function(draft: Bag): Bag?
                draft.map.a = 9
                return makeBag()
            end)
        end)
        expect.truthy(contains(problem, DraftFormat.RETURNED), problem)
    end)

    spec.test("a draft placed in a new table is replaced by its value", function(expect)
        local bag = makeBag()
        local new = produce(bag, function(draft: Bag): Bag?
            draft.map = { a = draft.nested.deep.value } :: any
            draft.nested = { deep = draft.nested.deep }
            return nil
        end)
        expect.truthy(new.nested.deep == bag.nested.deep, "the old table, not a draft")
    end)
end
