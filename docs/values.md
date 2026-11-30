# Values: buffers, codecs, the compact form and freezing

What the library can store, copy and freeze, and the measures behind each choice. The figures come
from `lune run values` (the files of `bench/values/`); sizes are exact and the same on every
machine, times are CPU time on the machine that ran them.

## 1. Buffers

### How a buffer is stored

A data store value goes through `HttpService:JSONEncode`, and `JSONEncode` writes a buffer as an
object around its bytes: `{"m":null,"t":"buffer","base64":"..."}`, or
`{"m":null,"t":"buffer","zbase64":"..."}`, where the payload is a zstd frame of the bytes, in
base64. Everything happens inside `JSONEncode` and `JSONDecode`. What is known, and from where:

- **Two frames written by Roblox**, quoted in the developer forum (threads "Generating zstd
  compressed data to please JSONDecode" and "Fast & Typed Base64 Encoder/Decoder"): 60 bytes of
  `HelloFromRoblox` and 100 bytes of `1234567890`, both in `zbase64`. Each is a single-segment
  frame that declares its content size, with no checksum, and zstd at any level from 1 to 9 gives
  the same blocks. Lune's zstd writes a window descriptor instead of the content size, so the bench
  rewrites the header (`bench/fakes/compressZstd.luau`); both frames then come out byte for byte
  (`bench/fakes/encodeRobloxJson.spec.luau`).
- **Short buffers stay in base64**, say the same threads, which disagree on the size (about 50 or
  about 100 bytes).
- **Run gh-46508905542-1** of the conformance suite (the case as it was before this one): a buffer of
  3,145,704 pseudo-random bytes was **accepted** by the service. The fake counted it as the base64
  object, 4,194,307 bytes, 3 over the 4 MiB of a key, and refused it: the case diverged.

**Not known yet**, and measured by the case `storesBuffers` at the next run: the zstd level, from
what size and on what rule `JSONEncode` compresses, and what length the 4 MiB limit is checked on.

### What the library does

| Library | Before | Now |
|---|---|---|
| `isStorable` | refused | accepted, unless `{ refuseBuffers = true }` |
| `deepCopy` | shared the buffer (a mutable reference: a default's buffer would have been shared by every profile made from it, the defect Scribe fixed in ProfileStore) | copies it into a new buffer |
| `measureBytes` | counted 4 bytes, then the base64 object | the length of `JSONEncode` itself, through the services (`services.json`) |
| `deepFreeze` | | cannot freeze a buffer: Luau has no frozen buffer |

`measureBytes` reimplements nothing: `createRobloxServices` hands the core
`HttpService:JSONEncode`, so the size a slice is checked against (`maxBytes`, E7) is the size
Roblox computes, buffers and their compression included. The bench hands it the fakes' emulation
(`bench/fakes/encodeRobloxJson.luau`), and the fake data store refuses a value at the same length,
so the library and the fake agree by construction. The emulation is zstd at
`DataStoreFormat.ZSTD_LEVEL` (3, **a guess** until the run says), the header Roblox writes, and the
rule "`zbase64` when the frame is shorter than the bytes" (**a guess** too). A memory world with no
encoder (`createMemoryWorld()` with no argument) estimates the size instead (`estimateBytes`, the
base64 object); a game test in Roblox passes `HttpService` and gets the real figure.

A slice refuses buffers with `refuseBuffers = true` in its declaration, for a slice whose stored
JSON must stay readable by tools that do not decode base64 and zstd. Because a buffer cannot be
frozen, a buffer held in a live value can be changed in place even where values are frozen. A
buffer belongs in the stored form of a slice, made by its codec at the save (the compact codec
does exactly that), rather than in the live value.

### The conformance case, and how to read its notes

`bench/conformance/cases/storesBuffers.luau` runs on the fake and on the real service. It checks
that a buffer reads back with the same bytes (alone, in a table, through `SetAsync` and
`UpdateAsync`, each read its own copy) and what holds whatever the answers below are: the form is
one of the two objects, a `base64` payload is the bytes, a `zbase64` payload is a zstd frame that
declares the right size, `JSONDecode` gives the bytes back, a buffer whose JSON fits is accepted,
and an incompressible buffer is refused before four times the limit. Every measure is a note: the
real run prints it as a record of its own, and the report lists it under "Notes of the cases",
whether the case passed or not. On the real engine, `JSONEncode`, `JSONDecode` and
`EncodingService:CompressBuffer` are the real ones (`bench/cloud/task/main.luau`).

What to read in the notes, and what to change:

1. **The level.** One note per content (zeros, a repeated text, packed game records, strong
   pseudo-random bytes) and size (0, 1 byte, 1 KB, 100 KB, 1 MB, 3 MB): the form, the lengths, the
   frame header in hexadecimal, and the levels of `CompressBuffer` (1 to 22) whose frame is
   **exactly** the one `JSONEncode` wrote, or has the **same blocks** under another header. Then
   `levels matching every compressed buffer: ...`.
   - One level, or several that agree: set `DataStoreFormat.ZSTD_LEVEL` to it (the lowest).
   - None exact but some with the same blocks: the header differs from the one the bench writes
     (read the hexadecimal: a checksum flag, a window descriptor) and `compressZstd` must write it.
   - Neither: Roblox's zstd is not the one in Lune, or `JSONEncode` uses parameters
     `CompressBuffer` does not expose. The emulated length is then approximate; compare the
     `frame` lengths noted with what Lune gives at each level, and keep the closest.
2. **When it compresses.** `forms of <content> by size: base64 0-N; zbase64 ...` for every size
   from 0 to 200 bytes, then `not as the rule ... at K sizes`. K = 0 for every content: the rule of
   `encodeBufferJson` holds. Otherwise the first sizes that break it are listed: a fixed threshold
   shows as the same switch size for every content.
3. **The limit.** `limit 4194304: <content> <bytes> bytes, json <length>: accepted|refused`, one
   per write. For random bytes the search starts at the largest buffer whose JSON fits and the next
   one, keeps going while the service accepts, and halves the gap:
   `random: largest accepted A bytes, smallest refused R bytes`.
   - Accepted up to a JSON length of 4,194,304 and refused above: the limit is on the `JSONEncode`
     length, and the fake is right.
   - The boundary elsewhere: the limit is checked on another length; the difference between the
     JSON lengths noted at A and R and 4,194,304 says by how much (run gh-46508905542-1
     already points there, see above), and `createBackend` must count that length.
   - Zeros of 6 MiB are accepted when the limit applies to the compressed form, refused when it
     applies to the raw bytes; the pair of packed buffers on both sides of the limit once
     compressed says the same for data that compresses partly.

`isStorable` and `deepCopy` stay as they are: nothing measured contradicts them.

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

`JSONEncode` writes the buffer in base64, 4 bytes for 3, and compresses it with zstd, when it gains by
the bench's reading (section 1); plain JSON is never compressed. Measured on game-like profiles
(`bench/values/gameProfile.luau`: counters, settings, quests, receipts and a list of items, each a
record of seven fields) and on the profiles the bench's own game saved in a run of `soup` (seed 1),
the largest, the median and the smallest. "JSON" and "Packed as stored" are lengths through the
bench's emulation of `JSONEncode` (zstd at level 3, which the next real run confirms or corrects);
"Packed in base64" is the buffer uncompressed, the figure this table gave before compression was
known:

| Profile | Source | JSON | Packed | Packed in base64 | Packed as stored | Stored / JSON |
|---|---|---|---|---|---|---|
| new player | game profile, 5 items | 1092 | 568 | 795 | 692 | 0.63 |
| regular | game profile, 150 items | 18231 | 6448 | 8635 | 4388 | 0.24 |
| veteran | game profile, 1500 items | 178462 | 60771 | 81063 | 33940 | 0.19 |
| u1004 | bench game, soup seed 1 | 5493 | 3913 | 5255 | 1932 | 0.35 |
| u1010 | bench game, soup seed 1 | 4289 | 3122 | 4199 | 1580 | 0.37 |
| u1001 | bench game, soup seed 1 | 800 | 593 | 827 | 484 | 0.60 |

Uncompressed, a list of records with repeated keys stored in less than half its JSON size, and a
slice of maps from unique ids to numbers (what the bench's game saves) gained nothing. Compressed,
every profile stores in 0.19 to 0.63 of its JSON size, the bench's own ones included: zstd finds
the repetitions the compact form leaves (ids that follow each other, numbers that recur). The
default stays plain JSON (requirement S4): readable by any tool, and a slice turns the compact
codec on once its own data is measured to gain from it, which matters for slices that approach
their `maxBytes` or the 4 MiB of a key. With compression confirmed on the real service, that gain
is large enough to make the compact codec the first remedy for a large slice.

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
