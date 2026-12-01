-- What the two type solvers do with the shapes the library could have taken (requirement A16,
-- section 0 of the requirements), on local types alone. Each mark records a fact that decided the
-- shape of the public types; when a version of Luau changes one, its case fails, and the design
-- can be looked at again. Marks as in `shopFeature.luau`; analysed, never run.
type Coins = { balance: number, history: { number } }
type Result<R> = { ok: true, value: R } | { ok: false, reason: string }
type Body<T, A, R> = { name: string, run: (data: T, args: A) -> (T?, R) }
type Handle<T> = { key: string, default: T }
type Optional<A, R> = { name: string, sample: ((args: A) -> R)? }

-- The shapes the library does not take: a generic the same call fixes through another argument
-- or another field of the table, and a handle whose `sample` is optional.
local function operation<T, A, R>(_definition: { slice: Handle<T>, run: (data: T, args: A) -> (T?, R) }): Optional<A, R>
    return { name = "" }
end
local function update<T>(_slice: Handle<T>, _edit: (data: T) -> T?) end
local function apply<A, R>(_operation: Optional<A, R>, _args: A): Result<R>
    return { ok = false, reason = "NotLoaded" }
end
local function declare<A, R>(_definition: Body<Coins, A, R>): Optional<A, R>
    return { name = "" }
end

-- The same table given to a function of the slice's type alone, as a handle's method is: on disk.
local function coinsOperation<A, R>(_definition: { slice: Handle<Coins>, run: (data: Coins, args: A) -> (Coins?, R) }): Optional<A, R>
    return { name = "" }
end

local coins: Handle<Coins> = { key = "coins", default = { balance = 0, history = {} } }
local _generic, _plain = operation, coinsOperation

-- In a field of the table that also holds the slice: the variant calls the generic `operation`.
-- Neither solver types `data` then, and LuauSolverV2 cannot solve T: it failed in one analysis
-- out of six even with `data` annotated, so the file on disk calls `coinsOperation`.
local _sibling = --[[@sibling.bare=operation({]]coinsOperation({
    slice = coins,
    run = function(data, amount: number)
        local _ = data.--[[@sibling.field]]balance
        return nil, amount
    end,
})

-- As a separate argument: the old solver types `data`, LuauSolverV2 does not while it is typed.
update(coins, function(data)
    local _ = data.--[[@sibling.argument]]balance
    return nil
end)

-- An optional `sample`: the old solver binds no generic through it, so wrong arguments pass.
local optional = declare({
    name = "Coins.earn",
    run = function(data, amount: number)
        return { balance = data.balance + amount, history = data.history }, amount
    end,
})
local _wrong = apply(optional, --[[@optional.sample="ten")]]1)

-- An operation whose `run` takes the data alone: the old solver leaves its arguments a free type,
-- so a call with none fails there until another call fixes them; LuauSolverV2 accepts it.
type Required<A, R> = { name: string, sample: (args: A) -> R }
local function coinsNoArgs<A, R>(_definition: { run: (data: Coins, args: A) -> (Coins?, R) }): Required<A, R>
    return (nil :: any) :: Required<A, R>
end
local function applyRequired<A, R>(_operation: Required<A, R>, _args: A): Result<R>
    return { ok = false, reason = "NotLoaded" }
end
local claim = coinsNoArgs({
    run = function(data)
        return data, 1
    end,
})
local _claimed = applyRequired(claim--[[@free.args=)]], nil)
