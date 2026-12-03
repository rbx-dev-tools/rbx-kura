local SpecTypes = require("../../../spec/SpecTypes")
local shopClient = require("./shopClient")

return function(spec: SpecTypes.Spec)
    spec.test("what the shop says is shown as a notification", function(expect)
        local shown: { string } = {}
        local listener: ((text: string) -> ())? = nil
        local remote = {
            OnClientEvent = {
                Connect = function(_: unknown, fn: (text: string) -> ())
                    listener = fn
                end,
            },
        }
        local services = {
            ReplicatedStorage = {
                WaitForChild = function(_: unknown, _: string): unknown
                    return remote
                end,
            },
            StarterGui = {
                SetCore = function(_: unknown, _: string, options: { Text: string })
                    table.insert(shown, options.Text)
                end,
            },
        }
        shopClient({
            GetService = function(_: unknown, name: string): unknown
                return services[name]
            end,
        })
        assert(listener, "connected")("You bought a sword!")
        expect.equal(shown, { "You bought a sword!" })
    end)
end
