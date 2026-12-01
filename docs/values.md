# Values: buffers, codecs, the compact form and freezing

What the library can store, copy and freeze, and the measures behind each choice. The figures come
from `lune run values` (the files of `bench/values/`); sizes are exact and the same on every
machine, times are CPU time on the machine that ran them.

## 1. Buffers

### How a buffer is stored

A data store value goes through `HttpService:JSONEncode`, and `JSONEncode` writes a buffer as an
object around its bytes: `{"m":null,"t":"buffer","base64":"..."}`, or
`{"m":null,"t":"buffer","zbase64":"..."}`, where the payload is a zstd frame of the bytes, in
base64. Everything happens inside `JSONEncode` and `JSONDecode`. Run gh-46513061746-1 of the
conformance case `storesBuffers` measured it on the real engine and service (four contents: zeros,
a repeated text, packed game records, strong pseudo-random bytes):

- **The level is 1.** Every compressed buffer, from 1 KB to 3 MB, was exactly the frame of
  `EncodingService:CompressBuffer` at level 1 (`DataStoreFormat.ZSTD_LEVEL`).
- **The rule.** `JSONEncode` writes `zbase64` when the level 1 frame is at least **2 bytes
  shorter** than the bytes, and `base64` otherwise (`DataStoreFormat.ZSTD_MIN_GAIN`). Every size
  from 0 to 200 bytes of each content was measured: zeros switch at 19 bytes (frame 17), the
  repeated text at 37 (frame 35), random bytes never compress, and packed records go back and forth
  between 121 and 150 bytes as their frame does. Of the rules tried (the frame shorter by 1 to 17
  bytes, the base64 lengths of the frame and of the bytes compared with a margin of 0 to 16, the
  JSON lengths compared), this one alone gives all 804 forms; the base64 and JSON comparisons miss
  6 sizes each. `bench/fakes/encodeBufferJson.spec.luau` checks every one.
- **The frame.** Up to 512 KiB (the window of level 1) the frame is a single segment that declares
  its size; above, it declares the size after a window descriptor (`28b52ffd8048...`). There is no
  checksum.
- **The limit is on the `JSONEncode` length, and strict.** A value whose JSON is 4,194,303 bytes
  was accepted, one of 4,194,304 refused (`105: Serialized value exceeds 4MB limit.`), and 6 MiB of
  zeros, whose JSON is 320 bytes, accepted. A buffer of 3,145,701 random bytes (JSON 4,194,303) is
  the largest that fits; compressible data fits far more.

The bench reproduces it (`bench/fakes/compressZstd.luau`, `encodeBufferJson.luau`): Lune's zstd at
level 1, the header rewritten as Roblox writes it, and the empty last block Lune adds to a long
frame dropped. Every JSON length the run noted comes out exactly (24 contents and sizes, the 5
writes around the limit), except one: 100 KB of packed records, which Lune writes 324 bytes shorter
(0.3%). Between 16 KiB and 256 KiB Roblox tunes zstd to the size it is told, which Lune's API
cannot, so for data that compresses only partly the bench's figure in that band is a fraction of a
percent low. Near the limit of a key, sizes are above that band and exact. The fake data store
refuses a value from a JSON of 4,194,304 bytes, as the service does.

### What the library does

| Library | Before | Now |
|---|---|---|
| `isStorable` | refused | accepted, unless `{ refuseBuffers = true }` |
| `deepCopy` | shared the buffer (a mutable reference: a default's buffer would have been shared by every profile made from it, the defect Scribe fixed in ProfileStore) | copies it into a new buffer |
| `measureBytes` | counted 4 bytes, then the base64 object | the length of `JSONEncode` itself, through the services (`services.json`) |
| `estimateBytes` (no encoder) | | the base64 object, plus 1 byte when `JSONEncode` could compress it, so never less than the encoder |
| `deepFreeze` | | cannot freeze a buffer: Luau has no frozen buffer |
| `checkSlice` | | refuses a buffer in the live value of a slice (below) |

`measureBytes` reimplements nothing: `createRobloxServices` hands the core
`HttpService:JSONEncode`, so the size a slice is checked against (`maxBytes`, E7) is the size
Roblox computes. The bench hands it the emulation above, and the fake data store refuses a value
at the same length, so the library and the fake agree by construction. A memory world with no
encoder (`createMemoryWorld()` with no argument) estimates the size (`estimateBytes`): standard
JSON for strings (a backslash or a quote counts 2 bytes, a newline or a tab 2, another control
character 6) and the base64 object for a buffer, one byte more when the buffer is 12 bytes or more.
Under the measured rule a compressed buffer takes at most one byte more than its base64 object (the
`zbase64` key), so the estimate is never below what Roblox counts.

### A buffer is never in a live value

A buffer is a mutable reference, and `table.freeze` cannot freeze one (freeze is shallow and a
buffer is not a table; Sleitnick, "Luau immutability", 2026). With buffers allowed in live values,
`deepFreeze` would leave each one writable in place, and a change in place escapes everything the
core checks on a new value: the totals of A3 (compared before and after an update), the old value
`changed` hands its listeners, and the snapshot a save takes, which shares the buffer with the live
value. `src/libraries/containsBuffer.spec.luau` shows the hole: a deep-frozen table whose buffer is
written in place.

The options, and the one taken:

- **Copy each buffer on every read, and compare at the save.** A frozen table cannot take a new
  buffer, so every read would rebuild the tables on the path to each buffer, and a check at the save
  only finds a change after the fact. In production, where the cost would matter, it would have to
  be off, and the hole would be open where it hurts.
- **Refuse buffers in live values, and store bytes through a codec.** Taken. `checkSlice` refuses a
  live value that holds a buffer, at the edit, in every environment and for every slice (a slice
  with no codec stores its live value as it is, so the rule covers it too). A load whose live value
  would hold one is refused as `Corrupt`, after the migrations, so a game can ship a migration that
  turns the buffer into a string. A default that holds a buffer is refused when the slice is
  declared, so no profile can share the default's buffer. The cost is one walk of the value per
  edit: 2.3, 40 and 386 microseconds on the profiles of section 3, 4.5% of the check every edit
  already pays.

Binary data still reaches the data store as a buffer. In the live value it is a **string**, which
is immutable and holds any bytes; `codecs.bytes` stores it as a buffer, so `JSONEncode` compresses
it when that pays, and bytes that are not UTF-8, which a data store refuses in a string, are kept
whole. The compact codec (section 3) packs a whole slice into a buffer the same way: in the stored
form only. `refuseBuffers = true` on a slice also refuses buffers in the stored form, for a slice
whose stored JSON must stay readable by tools that do not decode base64 and zstd.

The walk visits each table once, so a value that contains itself ends it and `isStorable` then
refuses the cycle as `Invalid`; it no longer overflows the stack at the edit.

The arguments of a transfer (`inbox.send`) and of a dropped item (`drops.drop`) are refused as
`Invalid` when they hold a buffer, before the debit. The credit writes them into a live value of
the target, which refuses a buffer, and that refusal would come on the target after the source's
debit was saved, leaving the entry parked. They are not a live value of a codec either: an
argument is stored as it is in the outbox, so a raw string of bytes is refused when it is not
UTF-8. Binary data travels encoded as text (base64, for one) and the operation of the target
decodes it into the string a slice with `codecs.bytes` holds.

### Strings that are not UTF-8

A data store refuses a string that is not valid UTF-8. `isStorable` checks every string and key
with `utf8.len`, and `checkSlice` runs it on every new value, so a bad string is refused **at the
edit**, where the game sees the refusal and the value is unchanged, never at the save. The order
matters for value that moves: if the edit were accepted and the save then failed on the string, the
other side of a trade, which saved, would keep its gain while this side lost its edit, a
duplication. Duplications from invalid strings have been seen in a published game.

Measured in Lune 0.10.4 by the coordinator: `utf8.len` returns nil for a lone continuation byte, a
truncated sequence, overlong forms, encoded surrogates (`ED A0 80`, `ED BF BF`), code points above
U+10FFFF, 5-byte forms and the byte `FF`, and accepts a NUL byte inside a string; Lune's JSON
encoder refuses exactly the same set. So the check is as strict as a validator by table 3-7 of the
Unicode standard (kikito's `utf8_validator`), and much faster.

Measured on the real service by run gh-46517916898-1 (requirements, section 0): the engine's
`utf8.len` refuses the same set; `JSONEncode` raises `Can't convert to JSON` on each; `SetAsync`
and `UpdateAsync` raise `104: Cannot store string in data store. Data stores can only accept valid
UTF-8 characters.` and store nothing, so no string is ever kept altered. A NUL byte is valid
(written `\u0000`, read back the same), and an e acute and an emoji are written raw. The escapes
are standard JSON: a quote, a backslash, a newline and a tab take two bytes, the byte `01` six
(`\u0001`), and a slash is not escaped; `estimateBytes` counts exactly these. The conformance case
`refusesInvalidUtf8` now checks all of it at every run, on the fake (which refuses with its own
text under the same code 104) and on the real service.

### The conformance case, and how to read its notes

`bench/conformance/cases/storesBuffers.luau` runs on the fake and on the real service. It checks
that a buffer reads back with the same bytes (alone, in a table, through `SetAsync` and
`UpdateAsync`, each read its own copy), that the form is one of the two objects and decodes to the
same bytes, and what the fakes now rely on: `JSONEncode` compresses at `ZSTD_LEVEL`, chooses the
form by the rule above at every size from 0 to 200 bytes, and the service refuses a value exactly
from a JSON of 4,194,304 bytes. A change of any of them on Roblox's side fails the case. Every
measure is still a note, listed in the report under "Notes of the cases" whether the case passed or
not:

1. **The level.** One note per content and size: the form, the lengths, the frame header in
   hexadecimal, and the levels of `CompressBuffer` (1 to 22) whose frame is **exactly** the one
   `JSONEncode` wrote, or has the **same blocks** under another header; then
   `levels matching every compressed buffer: ...`. If it stops including 1, set
   `DataStoreFormat.ZSTD_LEVEL` to what it says; "same blocks" only means the header changed, and
   `compressZstd` must write the new one.
2. **When it compresses.** `forms of <content> by size: ...`, then `not as the rule ... at K
   sizes`. K > 0 lists the first sizes that break the rule of `encodeBufferJson`.
3. **The limit.** `limit 4194304: <content> <bytes> bytes, json <length>: accepted|refused`, one
   per write, and `random: largest accepted A bytes, smallest refused R bytes`. A refusal below a
   JSON of 4,194,304 bytes, or an acceptance at it or above, means the limit moved: change
   `valueBytes`.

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
| EnumItem | `codecs.enum(Enum.Material:GetEnumItems(), fallback?)` | its name |
| DateTime | `codecs.dateTime(DateTime.fromUnixTimestampMillis)` | Unix time in milliseconds |
| NumberRange | `codecs.numberRange(NumberRange.new)` | `{ min, max }` |
| BrickColor | `codecs.brickColor(BrickColor.new)` | its number |
| Binary data (a string in the live value) | `codecs.bytes` | a buffer (section 1) |

They compose: `codecs.array(item)`, `codecs.map(item)` (string keys) and
`codecs.record(shape, fields)`, where the fields named go through their codec and the others are
kept as they are. Every decoder raises on a malformed stored value, with the path of the field
(`rooms: [2]: door: ...`), and the core turns that into a `Corrupt` load, never a reset.

An enum item is stored by name, so a change of its numeric value in a later engine version does not
move it. An item Roblox **removes** or renames is another matter: its name no longer decodes, and
without more every profile that saved it would fail to load as `Corrupt` until the game shipped a
migration. `codecs.enum(items, fallback)` takes an optional fallback, one of the items, which such a
name decodes as; the profile loads and its next save stores the fallback's name. It suits enums
whose items come and go (materials, fonts) where any item will do; where a wrong item would be
worse than a refused load, leave it out. A stored value that is not a name is still refused.

The typing, from Luau without type functions:

- `codecs.record(shape, fields)` takes the default of what it encodes as its **shape** (the slice's
  default, or one item of a list) and returns a `Codec<T>` of the shape's type. A game writes no
  annotation: `playerData.slice({ key = "home", default = DEFAULT_HOME, codec =
  codecs.record(DEFAULT_HOME, {...}) })` reads back typed, and `codecs.array(roomCodec)` is a
  `Codec<{ Room }>`. `codecs.plain(shape)` does the same for the compact codec. Checked under both
  solvers on a game-like file: reading a string field into a number, assigning the codec to a
  `Codec<number>`, a list of rooms to a `Codec<{ number }>`, and declaring a slice whose default does
  not match its codec are each an error, and the correct lines are not. Before, `record` returned
  `Codec<any>`, which spread `any` into the game wherever it was not annotated.
- That each field's codec matches the field's type is not computed (it would take type functions):
  `any` is left only in `AnyCodec`, the element type of the fields, and the game's round-trip spec
  checks the fields.
- Reading a property of a datatype is one explained cast, in `readField.luau` and
  `readComponents.luau`; every value read is checked before use.

## 3. The compact form

`codecs.compact(inner)` packs the stored form of a slice into one buffer of its own format
(`src/modules/codecs/compact/`): a version byte, a tag per value, integers below 246 in the tag
itself, other integers as varints, a number in 4 bytes when a 32-bit float holds it exactly, and
every string of 3 bytes or more written once and then referred to by its number, so the keys of a
list of records cost one byte each. `inner` is `codecs.plain(DEFAULT)` for a slice of plain
values, or a codec of datatypes. The decoder refuses anything the encoder cannot have written (a
cut buffer, a byte left over, an unknown tag or version, a key twice, a string that is not UTF-8, a
number that is not finite, in 4 bytes or in 8), and accepts a stored value that is not a buffer as
the plain form, so a slice turns it on with no migration.

`JSONEncode` writes the buffer in base64, 4 bytes for 3, or compresses it with zstd at level 1 when
the frame is 2 bytes shorter or more (section 1); plain JSON is never compressed. Measured on
game-like profiles (`bench/values/gameProfile.luau`: counters, settings, quests, receipts and a
list of items, each a record of seven fields) and on the profiles the bench's own game saved in a
run of `soup` (seed 1), the largest, the median and the smallest. "JSON" and "Packed as stored" are
lengths through the bench's emulation of `JSONEncode`, as run gh-46513061746-1 measured it (for
packed buffers between 16 KiB and 256 KiB, the veteran one here, Roblox's frame can be a
fraction of a percent longer, section 1); "Packed in base64" is the buffer uncompressed, the figure
this table gave before compression was known:

| Profile | Source | JSON | Packed | Packed in base64 | Packed as stored | Stored / JSON |
|---|---|---|---|---|---|---|
| new player | game profile, 5 items | 1092 | 568 | 795 | 704 | 0.64 |
| regular | game profile, 150 items | 18231 | 6448 | 8635 | 4648 | 0.25 |
| veteran | game profile, 1500 items | 178462 | 60771 | 81063 | 35212 | 0.20 |
| u1004 | bench game, soup seed 1 | 5493 | 3913 | 5255 | 2108 | 0.38 |
| u1010 | bench game, soup seed 1 | 4289 | 3122 | 4199 | 1724 | 0.40 |
| u1001 | bench game, soup seed 1 | 800 | 593 | 827 | 492 | 0.61 |

Uncompressed, a list of records with repeated keys stored in less than half its JSON size, and a
slice of maps from unique ids to numbers (what the bench's game saves) gained nothing. Compressed,
every profile stores in 0.20 to 0.64 of its JSON size, the bench's own ones included: zstd finds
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
the old default as `--adapter playerdata-unfrozen`. Since requirement C4 forces the freeze in the
test world, where the bench runs, that adapter is frozen too: its option is ignored with a warning,
and comparing the two needs a server that is not marked as a test world.

A finding on the side: the check of an edit walked the whole slice, 10 ms per edit on the 178 KB
veteran profile. That, not the freeze, was the cost to watch on large slices; the check now walks
only the tables new since the last value (section 5).

## 5. Writing modes and development checks

What version 7 of the core adds around a write (design 19 and 20), measured by `lune run
devchecks` (`bench/values/measureCallGame.luau`, `measureCheck.luau`, `measureDevChecks.luau`),
in Lune 0.10.4 on the development machine, CPU shared with other jobs, on 2026-12-01. Lune
interprets bytecode as a live server does; its absolute times are higher than the live server's of
the immutability study, so read the ratios.

**One call of game code** (100,000 calls of a function that adds two numbers):

| Call | µs per call |
|---|---|
| direct | 0.02 |
| `safeCall` | 0.49 |
| `callGame`, yield check off | 0.57 |
| `callGame`, yield check on | 2.31 |

**The check of one edit** (`checkSlice`, 100 rounds; the edit of section 4, frozen as the library
freezes it; the encoder is the bench's `JSONEncode`):

| Profile | Bytes | Whole value, µs | New tables only, µs |
|---|---|---|---|
| regular (150 items) | 18,231 | 2,011 | 206 |
| veteran (1,500 items) | 178,462 | 24,696 | 689 |

The check of new tables still looks once at each entry of a new list (the item list here) and
not inside the entries it knows: 36 times less on the veteran profile.

**One operation on the inventory of 2,000 items** of the immutability study, through a whole
instance on a live server of the memory world (20 rounds of 20 operations, each round ending
with a save). The operation wears a tool: cloned along its path in clone mode, changed in place in
copy mode. The slice declares the materials with `perItem` and the relics as uniques. "Save"
is the save's time divided by the operations it covers, which is where the replay runs:

| Configuration | `apply`, µs | Save, µs per operation |
|---|---|---|
| clone, no check | 1,869 | 1,420 |
| clone, yield check (the default) | 1,806 | 1,576 |
| clone, yield check and double run | 4,091 | 1,422 |
| clone, yield check and replay | 1,796 | 3,957 |
| clone, every check (Studio and tests) | 4,408 | 3,578 |
| copy, no check | 21,749 | 1,535 |
| copy, every check (Studio and tests) | 42,226 | 22,761 |

**Defaults they justify.**

- **Yield detection stays on in production** (requirement A12). It costs about 2 µs per
  operation, one coroutine for the whole step, which is under the noise of an operation on a big
  slice and a few percent of one on a small slice; what it prevents is a yield in game code
  suspending a write half way.
- **The double run and the replay stay off in production** (A11) and forced in Studio and tests
  (C4): each one roughly doubles what it covers, the double run the `apply` and the replay the
  save, and what they find is a defect of the game's code that a test or a play session in Studio
  meets as well. A game may turn them on for one slice in production, where its data is small.
- **Clone mode for a big slice.** Copy mode costs a deep copy of the whole slice at every write:
  22 ms per operation on 2,000 items here, 4.5 to 6.4 ms on a live server. The Studio warning
  above 1 ms tells the developer which slice to switch.
