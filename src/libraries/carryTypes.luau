-- The `sample` of an operation handle: a function that only carries the types of the arguments and
-- of the result, and raises if anything calls it. Being generic, it fits the `sample` of any
-- operation. The field is required, not optional, because the old type solver infers no generic
-- through an optional function type: with `sample` optional, `apply` checked neither the arguments
-- nor the result of an operation (requirement A16).
local function carryTypes<A, R>(_args: A): R
    error("the sample of an operation only carries its types: it is never called", 2)
end

return carryTypes
