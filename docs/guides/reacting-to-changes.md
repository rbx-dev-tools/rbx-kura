# Reacting to changes

The store has signals and hooks, and you write what you want around them. This is ordinary game code: a function that takes the store, listens or refuses, and returns how to stop. It keeps nothing in the record: game data always goes in a [slice](../concepts/operations.md).

| To | Use |
|---|---|
| hear what changed, after it changed | `store.signals.applied` |
| refuse a change before it happens | `store.allow` |
| do something for each player held, and undo it when they leave | `store.observe` |

## A coin log

A line for every coin that moves:

<!-- example: reacting/coinLog -->
```luau
-- Takes the store, listens, and returns how to stop listening.
local function createCoinLog(store: Kura.Store, log: (line: string) -> ()): () -> ()
    -- After every operation that changed something.
    return store.signals.applied.connect(function(event)
        local moved = event.deltas.coins -- what moved under the valuable named `coins`
        if moved ~= nil then
            log(`{event.operation}: {moved} coins for {event.id}, {event.balances.coins} now`)
        end
    end)
end

-- In the game, before any player is loaded.
local stopLog = createCoinLog(store, print)
```

=== "Answer"

    ```lua
    store.apply(1234567890, earn, 10) -- `earn` adds coins
    -- logs "Coins.earn: 10 coins for 1234567890, 10 now"
    stopLog()
    store.apply(1234567890, earn, 5)
    -- logs nothing: the listener is gone
    ```

## A cooldown

`store.allow(hook)` is asked before every operation: the hook returns `nil` to let it through, or a [reason](../reference/reasons.md) to refuse it. Here a player waits between two of the operations you name:

<!-- example: reacting/cooldown -->
```luau
type Config = {
    -- The operations that wait, by name.
    operations: { string },
    -- How long a player waits between two of them.
    seconds: number,
    -- Seconds that only go forward: `os.clock` in a game, the clock of the test world in a spec.
    clock: () -> number,
}

local function createCooldown(store: Kura.Store, config: Config): () -> ()
    local counted: { [string]: boolean } = {}
    for _, name in config.operations do
        counted[name] = true
    end
    local last: { [Kura.Id]: number } = {}

    -- Before an operation: returning a reason refuses it.
    local stopAllow = store.allow(function(request)
        if request.operation == nil or not counted[request.operation] or request.origin ~= "game" then
            return nil
        end
        local now = config.clock()
        local before = last[request.id]
        if before ~= nil and now - before < config.seconds then
            return "Limited"
        end
        last[request.id] = now
        return nil
    end)
    -- `observe` calls this for every player held, and what it returns when their session ends.
    local stopObserve = store.observe(function(id)
        return function()
            last[id] = nil
        end
    end)

    return function()
        stopAllow()
        stopObserve()
        table.clear(last)
    end
end
```

A game turns it on with one call, before any player is loaded: `createCooldown(store, { operations = { "Emotes.wave" }, seconds = 5, clock = os.clock })`.

=== "Answer"

    ```lua
    store.apply(1234567890, wave, nil) -- { ok = true, ... }
    store.apply(1234567890, wave, nil) -- 2 seconds later: { ok = false, reason = "Limited" }
    store.apply(1234567890, wave, nil) -- 6 seconds after the first: { ok = true, ... }
    ```

The [Rate limit](../modules/rate-limit.md) module is the same idea packaged, with a bucket of tokens instead of a delay.

## Cleaning up

What you keep per player must go when their session ends. `store.observe` calls your function for every player held, now and later, and calls what it returns when that session ends. In the cooldown above:

<!-- example: reacting/cooldown.cleanup -->
```luau
-- `observe` calls this for every player held, and what it returns when their session ends.
local stopObserve = store.observe(function(id)
    return function()
        last[id] = nil
    end
end)
```

## The rules

- **Never wait.** A hook runs inside the change it judges: no `task.wait`, web request or data store call.
- **Clean up.** Drop what you keep per player when their session ends, and give a way to remove your hooks.
- **Take the clock as an argument** to measure time: `os.clock` in a game, the clock of the test world in a spec ([Testing and resetting](studio-and-testing.md)).

A rule about one slice is `coins.allow`, shown with the [operations](../concepts/operations.md#a-rule-in-your-game). Code you reuse across games goes in a folder of its own, like any shared code.
