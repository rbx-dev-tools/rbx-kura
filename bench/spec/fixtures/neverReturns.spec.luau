-- A fixture of the spec runner: the module suspends its thread while it is being required, with
-- nothing left to resume it, so it never returns its function. Lune then keeps waiting on the
-- `require` for ever: only the spec command run in a process of its own can show this one.
local SpecTypes = require("../SpecTypes")

coroutine.yield()

return function(spec: SpecTypes.Spec)
    spec.test("is never declared", function() end)
end
