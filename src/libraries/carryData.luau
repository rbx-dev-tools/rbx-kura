-- The `dataSample` of an operation handle: a function that only carries the type of its slice's
-- data, for the value `apply` answers (requirement A22), and raises if anything calls it. Required,
-- as `sample` is (`carryTypes`): the old type solver infers no generic through an optional field.
local function carryData<T>(): T
    error("the data sample of an operation only carries its type: it is never called", 2)
end

return carryData
