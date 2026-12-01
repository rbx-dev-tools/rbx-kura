# Player text

For any game that saves text a player wrote: a name, a sign, a message left for others. It keeps the promise of requirement E11: **text a player wrote is shown to others only through the filter of the moment, and a stored record never holds filtered text.**

!!! warning "Still hardening, and not measured on Roblox"
    The module has its specs; no game runs on it yet. Whether `TextService:FilterStringAsync` accepts an author who is not in the server, and which `Enum.TextFilterContext` stored public text needs, is not measured yet. Until it is, the module filters in `PublicChat` by default; the option `context` changes it.

## What a game writes

`PlayerData` is the module, `playerData` your instance, and `game` and `Enum` the engine's.

<!-- example: modules/playerText -->
```luau
local playerText = PlayerData.createPlayerText(playerData, {
    filter = PlayerData.createRobloxTextFilter(game:GetService("TextService"), Enum.TextFilterContext),
    maxLength = 80,
})
-- The slice stores the raw text and its author.
local sign = playerData.slice({
    key = "sign",
    default = { text = "", author = 1 },
    validate = playerText.isEntry,
})

-- When the player writes. Never yields. Answers why the text was refused, or nil.
local function write(userId: number, message: string): PlayerData.Reason?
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
    local held = playerData.read(ownerId, sign)
    if held == nil or held.text == "" then
        return ""
    end
    return playerText.showAsync(held, viewerId) or ""
end
```

## The calls

`createPlayerText(playerData, config)`, at any time: the module registers nothing in the record. `config.filter` is required (`createRobloxTextFilter(textService, Enum.TextFilterContext)` in a game); `context` (`"PublicChat"` or `"PrivateChat"`), `maxLength` (200 characters), `cacheSeconds` (300) and `maxEntries` (1,000 texts) have defaults.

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

Filtering yields, and the core never does (A1): that is why it is a module, outside the core.

## Limits

- The module guards what is shown through it. Code that reads the slice and shows `held.text` itself shows unfiltered text.
- The cache is per server: each server filters a text again.
