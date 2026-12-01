local SpecTypes = require("../../../spec/SpecTypes")
local createDecisionStore = require("./decisionStore")

return function(spec: SpecTypes.Spec)
    spec.test("the adapter writes, reads and removes a key of the Studio store", function(expect)
        local keys: { [string]: unknown } = {}
        local opened: { string } = {}
        local store = {
            UpdateAsync = function(_: unknown, key: string, transform: (stored: unknown) -> unknown)
                local value = transform(keys[key])
                if value ~= nil then
                    keys[key] = value
                end
            end,
            RemoveAsync = function(_: unknown, key: string)
                keys[key] = nil
            end,
            GetAsync = function(_: unknown, key: string, _: unknown): unknown
                return keys[key]
            end,
        }
        local game = {
            GetService = function(_: unknown, _: string)
                return {
                    IsStudio = function(_: unknown): boolean
                        return true
                    end,
                    GetDataStore = function(_: unknown, name: string)
                        table.insert(opened, name)
                        return store
                    end,
                }
            end,
        }
        local instance = {
            new = function(_: string)
                return { UseCache = true }
            end,
        }
        local decisions = createDecisionStore(game, instance)
        decisions.update("a.1", function(_: unknown): unknown
            return "committed"
        end)
        decisions.update("a.1", function(_: unknown): unknown
            return nil
        end)
        expect.equal(decisions.read("a.1"), "committed")
        decisions.remove("a.1")
        expect.equal(decisions.read("a.1"), nil)
        expect.equal(opened, { "mygame.decisions.studio.v1" })
    end)
end
