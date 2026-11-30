-- Types of the tiny spec runner. The assertion helper is plain Luau with no runtime API, so the
-- conformance cases that take it can run on a Roblox server as well as in Lune.

export type Expect = {
    -- Deep equality of two storable values.
    equal: (actual: unknown, expected: unknown, what: string?) -> (),
    truthy: (value: unknown, what: string?) -> (),
    near: (actual: number, expected: number, tolerance: number, what: string?) -> (),
    -- `fn` must throw; returns the error text.
    fails: (fn: () -> (), what: string?) -> string,
}

export type Spec = {
    test: (name: string, body: (expect: Expect) -> ()) -> (),
}

export type Result = {
    name: string,
    ok: boolean,
    message: string?,
}

return nil
