local SpecTypes = require("../../../spec/SpecTypes")
local clientScript = require("./clientScript")

return function(spec: SpecTypes.Spec)
    spec.test("the label shows what the server sends, and the client asks once", function(expect)
        local label = { Text = "" }
        local asked = 0
        local received: ((balance: number) -> ())? = nil
        local remote = {
            OnClientEvent = {
                Connect = function(_: unknown, listener: (balance: number) -> ())
                    received = listener
                end,
            },
            FireServer = function(_: unknown)
                asked += 1
            end,
        }
        local game = {
            GetService = function(_: unknown, _: string)
                return {
                    WaitForChild = function(_: unknown, _: string)
                        return remote
                    end,
                }
            end,
        }
        clientScript(game, { Parent = label })
        if received ~= nil then
            received(42)
        end
        expect.equal(label.Text, "42")
        expect.equal(asked, 1)
    end)
end
