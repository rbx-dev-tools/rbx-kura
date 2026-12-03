# Player text

For any game that saves text a player wrote: a name, a sign, a message left for others. Its promise: **text a player wrote is shown to others only through the filter of the moment, and saved data never holds filtered text.**

## The smallest use

A sign each player writes and others read (install the package first, [below](#installing-it)). `store` is your store:

<!-- example: modules/playerText -->
```luau
-- Filters with TextService, at display.
local playerText = PlayerText.create(store, { maxLength = 80 })
-- The slice stores the raw text and its author.
local sign = store.slice({
    key = "sign",
    default = { text = "", author = 1 },
    validate = playerText.isEntry,
})

-- When the player writes. Never yields. Answers why the text was refused, or nil.
local function write(userId: number, message: string): Kura.Reason?
    local written = playerText.entry(message, userId) -- checked, never filtered here
    if not written.ok then
        return written.reason -- "TooLarge" or "Invalid"
    end
    local entry = written.value
    local kept = sign.update(userId, function()
        return entry
    end)
    return if kept.ok then nil else kept.reason
end

-- When someone looks at it. Yields. Empty on a failure: never the raw text.
local function showTo(ownerId: number, viewerId: number): string
    local held = store.read(ownerId, sign)
    if held == nil or held.text == "" then
        return ""
    end
    return playerText.showAsync(held, viewerId) or ""
end
```

### What it answers, what it stores

=== "Answer"

    ```lua
    write(1234567890, "hello") --> nil: kept
    -- playerText.entry answered { ok = true, value = { text = "hello", author = 1234567890 } }
    write(1234567890, string.rep("a", 81)) --> "TooLarge": over maxLength (80 here), nothing kept
    showTo(1234567890, 1234567891) --> the text as Roblox's filter shows it to that viewer now,
    -- for example "hello" or "#####"; "" while the filter fails, never the raw text
    ```

The writer's record after `write`: the raw text and its author, never the filtered text:

=== "Stored after"

    ```json
    { "data": { "sign": { "text": "hello", "author": 1234567890 } }, "meta": {} }
    ```

The filter changes over time, so a filtered result saved today would be wrong tomorrow: the module filters each time the text is shown, with a cache of 5 minutes.

## Installing it

The module is a package of its own ([Installation](../installation.md)). Add it to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
PlayerText = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/playerText" }
```

and require it beside the core: `local PlayerText = require(ServerStorage.Packages.PlayerText)`.

!!! note "One fact still to measure"
    Whether `TextService:FilterStringAsync` accepts an author who is not in the server, and which `Enum.TextFilterContext` stored public text needs, is measured by the conformance case `filterAbsentAuthor` (a Luau execution task has no player); its result is not in the requirements yet. Until it is, the module filters in `PublicChat` by default; the option `context` changes it.

## The calls

`PlayerText.create(store, config?)`, at any time: the module registers nothing in the record. It filters with `config.filter` when given (a fake in a test), else with the `TextService` of the engine the script runs on, and raises when there is neither (a spec in Lune, with no engine, gives `filter`); `context` (`"PublicChat"` or `"PrivateChat"`), `maxLength` (200 characters), `cacheSeconds` (300) and `maxEntries` (1,000 texts) have defaults.

| Call | Yields | What it does |
|---|---|---|
| `entry(text, author)` | no | The entry to store, `{ text, author }`, or a refusal: `Invalid` (not UTF-8, not a user id), `TooLarge` (over `maxLength` characters). |
| `isEntry(value)` | no | Whether a value is an entry, for the `validate` of a slice. |
| `show(entry, viewer?)` | no | The filtered text from the cache of the server, or `nil`; a text not filtered yet starts its filter, and a later call finds it. Without `viewer`, the text as everyone may see it. |
| `showAsync(entry, viewer?)` | yes | The same, waiting for the filter. `nil` after a failure. |

## What is guaranteed

- The record holds the raw text and the author's id. Filtered text is never written: the filter changes, and a stored result would be wrong for ever.
- `FilterStringAsync` is called once per text and author, then `GetNonChatStringForBroadcastAsync` for everyone or `GetNonChatStringForUserAsync` once per viewer. Results are kept in a cache of the server for 5 minutes, so a change of the filter reaches a long-lived server.
- On a failure nothing is shown, the count `playerText.filterFailed` goes up, and the filter is not asked again for that text for 30 seconds.

Filtering yields, and the core never does: that is why it is a module, outside the core.

## Limits

- The module guards what is shown through it. Code that reads the slice and shows `held.text` itself shows unfiltered text.
- The cache is per server: each server filters a text again.
