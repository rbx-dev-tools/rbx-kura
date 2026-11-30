# Values: buffers, codecs, the compact form and freezing

What the library can store, copy and freeze, and the measures behind each choice. The figures come
from `lune run values` (the files of `bench/values/`); sizes are exact and the same on every
machine, times are CPU time on the machine that ran them.

## 1. Buffers

A data store keeps a buffer: the service writes it in the JSON of the key as an object around its
bytes in base64, `{"m":null,"t":"buffer","base64":"..."}` (it may store the bytes compressed
instead, in a `zbase64` field, which is never larger). The page of the Roblox documentation that
should describe this is missing, so the bench pins it with a conformance case,
`bench/conformance/cases/storesBuffers.luau`, that runs against the fake and the real service:

- a buffer reads back with the same bytes, alone or inside a table, through `SetAsync` and
  `UpdateAsync`, and each read is its own copy;
- its stored size is that object: a buffer whose object is exactly the value limit (4 MiB) is
  accepted, and one base64 quantum more (3 bytes) is refused. The bytes are pseudo-random, so a
  service that compresses them cannot make them smaller and the boundary is the uncompressed one.

The case has run against the fake; it runs on the real service with the next conformance run
(the workflow starts when `bench/conformance` changes on `main`). Until then, the format is the one
the fake and the library assume, in `DataStoreFormat` and `LibraryFormat`.

What the library does with a buffer:

| Library | Before | Now |
|---|---|---|
| `isStorable` | refused | accepted, unless `{ refuseBuffers = true }` |
| `deepCopy` | shared the buffer (a mutable reference: a default's buffer would have been shared by every profile made from it, the defect Scribe fixed in ProfileStore) | copies it into a new buffer |
| `measureBytes` | counted 4 bytes | counts the base64 object, 35 bytes plus 4 per started group of 3 |
| `deepFreeze` | | cannot freeze a buffer: Luau has no frozen buffer |

A slice refuses buffers with `refuseBuffers = true` in its declaration, for a slice whose stored
JSON must stay readable by tools that do not decode base64. Because a buffer cannot be frozen, a
buffer held in a live value can be changed in place even where values are frozen. A buffer belongs
in the stored form of a slice, made by its codec at the save (the compact codec does exactly
that), rather than in the live value.

## 2. Codecs of Roblox datatypes

`src/modules/codecs/` builds a codec for each datatype a game saves most, from the constructor the
game hands in, so the library names no Roblox type (it is analysed on the standard platform and
runs in Lune) and the game still gets a typed codec: `codecs.vector3(Vector3.new)` is a
`Codec<Vector3>` under both solvers, checked against the real Roblox definitions.

| Datatype | Builder | Stored as |
|---|---|---|
| Vector2 | `codecs.vector2(Vector2.new)` | `{ x, y }` |
| Vector3 | `codecs.vector3(Vector3.new)` | `{ x, y, z }` |
| CFrame | `codecs.cframe(CFrame.new)` | `{ x, y, z }` with no rotation, else its 12 components |
| Color3 | `codecs.color3(Color3.new)` | `{ r, g, b }` |
| UDim | `codecs.udim(UDim.new)` | `{ scale, offset }` |
| UDim2 | `codecs.udim2(UDim2.new)` | `{ xScale, xOffset, yScale, yOffset }` |
| EnumItem | `codecs.enum(Enum.Material:GetEnumItems())` | its name |
| DateTime | `codecs.dateTime(DateTime.fromUnixTimestampMillis)` | Unix time in milliseconds |
| NumberRange | `codecs.numberRange(NumberRange.new)` | `{ min, max }` |
| BrickColor | `codecs.brickColor(BrickColor.new)` | its number |

They compose: `codecs.array(item)`, `codecs.map(item)` (string keys) and `codecs.record(fields)`,
where the fields named go through their codec and the others are kept as they are. Every decoder
raises on a malformed stored value, with the path of the field (`rooms: [2]: door: ...`), and the
core turns that into a `Corrupt` load, never a reset. An enum item is stored by name, so a change
of its numeric value in a later engine version does not move it.

Two limits of the typing, both from Luau without type functions:

- `codecs.record` returns `Codec<any>`: the type of a record cannot be computed from the codecs of
  its fields, and the new solver does not infer a type parameter that only appears in a result. The
  game states the type by annotation (`local homeCodec: Codec<Home> = codecs.record({...})`), and
  both solvers then hold it to that type; that each field's codec matches the field's type is
  checked by the round-trip spec of the game, not by the analysis.
- Reading a property of a datatype is one explained cast, in `readField.luau` and
  `readComponents.luau`; every value read is checked before use.

## 3. The compact form

`codecs.compact(inner)` packs the stored form of a slice into one buffer of its own format
(`src/modules/codecs/compact/`): a version byte, a tag per value, integers below 246 in the tag
itself, other integers as varints, a number in 4 bytes when a 32-bit float holds it exactly, and
every string of 3 bytes or more written once and then referred to by its number, so the keys of a
list of records cost one byte each. `inner` is `codecs.plain` for a slice of plain values, or a
codec of datatypes. The decoder refuses anything the encoder cannot have written (a cut buffer, a
byte left over, an unknown tag or version, a key twice, a string that is not UTF-8), and accepts a
stored value that is not a buffer as the plain form, so a slice turns it on with no migration.

The data store stores the buffer in base64, 4 bytes for 3, so packing pays only below three
quarters of the JSON size. Measured on game-like profiles (`bench/values/gameProfile.luau`: counters,
settings, quests, receipts and a list of items, each a record of seven fields) and on the profiles
the bench's own game saved in a run of `soup` (seed 1), the largest, the median and the smallest:

| Profile | Source | JSON | Packed | Packed as stored | Stored / JSON |
|---|---|---|---|---|---|
| new player | game profile, 5 items | 1095 | 568 | 795 | 0.73 |
| regular | game profile, 150 items | 18233 | 6448 | 8635 | 0.47 |
| veteran | game profile, 1500 items | 178463 | 60771 | 81063 | 0.45 |
| u1004 | bench game, soup seed 1 | 5493 | 3913 | 5255 | 0.96 |
| u1010 | bench game, soup seed 1 | 4289 | 3122 | 4199 | 0.98 |
| u1001 | bench game, soup seed 1 | 800 | 593 | 827 | 1.03 |

A list of records with repeated keys stores in less than half its JSON size; a slice made of maps
from unique ids to numbers, which is what the bench's game saves, gains nothing, and a small one
grows. If the service compresses the buffer (`zbase64`), the compact form can only shrink further;
that is not measured yet. The default stays plain JSON (requirement S4): readable by any tool, and
a slice turns the compact codec on once its own data is measured to gain from it, which matters
for slices that approach their `maxBytes` or the 4 MiB of a key.

## 4. Freezing in production

Until now `freezeValues` was on in Studio and in tests and off elsewhere. Without it a game that
changes a value in place, in a path its tests never ran, corrupts what the core relies on: the old
value that `changed` hands out, the snapshot of a save, and the totals compared before and after an
operation, so a value exit made in place escapes requirement A3 unseen. With it, the same mistake
raises at the line that makes it. The question is only what it costs.

`deepFreeze` freezes a table and walks into its children, and stops at a table already frozen. A
value handed out is frozen once at the load; after that an immutable update makes new tables only
along the path it changed, and the freeze only walks those (plus one look at each of their
children). Measured on the game-like profiles of section 3 (`bench/values/measureFreeze.luau`,
200 rounds, microseconds of CPU per call). The edit raises the level of one item: a new root, a new
item list and a new item. "Check" is what `checkSlice` already spends on that edit (validator,
`isStorable` and `measureBytes`, which walk the whole value):

| Profile | Tables | Freeze all (once, at the load) | Freeze one edit | Check of that edit | The edit itself |
|---|---|---|---|---|---|
| new player | 22 | 2.55 | 0.82 | 49.26 | 0.40 |
| regular | 310 | 45.24 | 4.99 | 674 | 1.27 |
| veteran | 3012 | 422 | 47.08 | 10093 | 10.40 |

The freeze of an edit is 1.7%, 0.7% and 0.5% of the check every edit already pays, and the freeze
of a whole 178 KB profile at its load costs less than half a millisecond, once per session.

Two whole-run measures say the same within their noise:

- **Sessions** (`bench/values/measureSessions.luau`): 20 players, 200 edits each with a read before
  each edit and a save every 50, freezing off then on, best of 5 alternated rounds. CPU seconds,
  off against on: new player 0.253 / 0.250, regular 3.996 / 3.955, veteran 37.0 / 39.8. A
  shorter rerun of the veteran case on the same machine gave +15.6%, +1.0% and -8.2% in three
  rounds: CPU slots are shared with other jobs, so differences of this size are noise here, and the
  per-edit figures above are the precise ones.
- **The whole bench** (`lune run bench -- sweep --seeds 20`, every scenario, `--adapter playerdata`
  then the same with values frozen): the two summaries are identical line for line (the same
  violations, the same seeds, the same losses, no thread error), so freezing changes nothing the
  bench sees, and the bench's game never changes a frozen value. CPU: 264 s unfrozen, 215 s
  frozen, again noise.

**Decision.** `freezeValues` is now on by default everywhere; a game turns it off with
`freezeValues = false`. The cost is under 2% of what an edit already costs and invisible in whole
runs, and the gain is that a change in place raises in production instead of corrupting an old
value, a snapshot or a total. The bench runs the core frozen (`--adapter playerdata`) and keeps
the old default as `--adapter playerdata-unfrozen`.

A finding on the side: the check of an edit walks the whole slice, 10 ms per edit on the 178 KB
veteran profile. That, not the freeze, is the cost to watch on large slices; a slice that large is
better split, or checked on the changed path only, which is work for later.
