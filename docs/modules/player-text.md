# Player text

For any game that saves text a player wrote: a name, a sign, a message left for others. It keeps the promise of requirement E11: **text a player wrote is shown to others only through the filter of the moment, and a stored record never holds filtered text.**

!!! warning "Not measured on Roblox yet"
    Whether `TextService:FilterStringAsync` accepts an author who is not in the server, and which `Enum.TextFilterContext` stored public text needs, is measured by the conformance run (`filterAbsentAuthor`). Until it has run, the module filters in `PublicChat` by default; the option `context` changes it.

## What a game writes

```luau
local createPlayerText = require(ServerStorage.PlayerData.modules.playerText.createPlayerText)
local createRobloxTextFilter = require(ServerStorage.PlayerData.modules.playerText.createRobloxTextFilter)

local playerText = createPlayerText(playerData, {
    filter = createRobloxTextFilter(game:GetService("TextService"), Enum.TextFilterContext),
})

-- The slice stores the raw text and its author.
local SignSlice = playerData.slice({
    key = "sign",
    default = { text = "", author = 1 },
    validate = playerText.isEntry,
})

-- When the player writes: checked for valid UTF-8 and length, never filtered here.
local written = playerText.entry(message, player.UserId)
if written.ok then
    playerData.update(player.UserId, SignSlice, function()
        return written.value
    end)
end

-- When someone looks at it: filtered now, for that viewer.
local shown = playerText.showAsync(sign, viewer.UserId)
label.Text = shown or "" -- nothing on a failure, never the raw text
```

| Call | Yields | What it does |
|---|---|---|
| `entry(text, author)` | no | The entry to store, `{ text, author }`, or a refusal: `Invalid` (not UTF-8, not a user id), `TooLarge` (over `maxLength` characters, 200 by default). |
| `isEntry(value)` | no | Whether a value is an entry, for the `validate` of a slice. |
| `show(entry, viewer?)` | no | The filtered text from the cache of the server, or `nil`; a text not filtered yet starts its filter, and a later call finds it. Without `viewer`, the text as everyone may see it. |
| `showAsync(entry, viewer?)` | yes | The same, waiting for the filter. `nil` after a failure. |

## How it keeps the promise

- The record holds the raw text and the author's id. Filtered text is never written: the filter changes, and a stored result would be wrong for ever.
- `FilterStringAsync` is called once per text and author, then `GetNonChatStringForBroadcastAsync` for everyone or `GetNonChatStringForUserAsync` once per viewer. Results are kept in a cache of the server, at most 1000 texts, for 5 minutes, so a change of the filter reaches a long-lived server.
- On a failure nothing is shown, the count `playerText.filterFailed` goes up, and the filter is not asked again for that text for 30 seconds.
- Filtering yields, and the core never does (A1): that is why it is a module, outside the core.
