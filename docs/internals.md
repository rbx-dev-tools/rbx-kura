# Internals

These pages are for people who work on the library itself, or who want to check how a promise is kept. Nothing here is needed to write a game, and the search of the site leaves the longest of them out.

| Page | What it holds |
|---|---|
| [Requirements](requirements.md) | Every guarantee, how it is kept, the test that proves it and the games it applies to. The source of truth. |
| [Design of the core](design.md) | How the core is built, section by section, with the decisions and the reasons behind them. |
| [The fault-injection bench](bench.md) | The simulation of Roblox servers and data stores that every guarantee is tested on. |
| [Bench baseline: ProfileStore](bench-baseline.md) | The full tables of the bench run against ProfileStore, with the seeds to replay. |
| [Proof of the transfers module](transfers.md) | The scenarios, the invariants and the results of gifts and dropped items. |
| [Proof of the transactions module](transactions.md) | The same for trades: all or nothing across records. |
| [Study: immutability](immutability.md) | Why every value handed to the game is frozen, and what it costs. |
| [Study: values, buffers and serializers](values.md) | What a data store keeps, and how the library measures and stores it. |
| [The Studio test layer](studio.md) | How the library is tested inside Roblox Studio, on real engines. |

## How the modules of this library plug in

This interface (`store.host`, `Kura.plugin`, the types of `src/HostTypes.luau`) is for the modules of this repository, not for game code, and it is **outside the 1.0 promise**: it may change in any 1.x version, and the modules of the same release follow. A game reacts to changes with the [signals and hooks](guides/reacting-to-changes.md) and keeps its data in slices.

[Receipts](modules/receipts.md) shows why it exists. Roblox asks the game to grant a purchase, and asks again until it is answered `PurchaseGranted`. The purchase id must therefore be saved **in the same write** as the coins it granted, and the answer given only after that write. Two writes, and a crash between them grants twice or loses the purchase.

| Step | What receipts does | Through |
|---|---|---|
| Before any load | registers itself and the zone `receipts`, a field of `meta` | `host.register` |
| At load | reads the ids the key holds, before the player is announced | `resolveOnLoad` |
| A purchase | runs the grant and records the id with no save in between | `host.within`, `host.zone`, `host.setZone` |
| Each save | answers what the zone becomes: the ids of the key and of memory together | `merge` |
| After the save | marks the ids that landed | `afterSave` |
| The answer | asks a save and waits; `PurchaseGranted` only when it is `Saved` and carried the id | `host.saveAsync` |

=== "Answer"

    ```lua
    receipts.processAsync(receiptInfo) -- "PurchaseGranted", after the save
    receipts.processAsync(receiptInfo) -- again: "PurchaseGranted", grants nothing
    ```

=== "Stored before"

    ```json
    { "data": { "coins": { "balance": 0 } }, "meta": {} }
    ```

=== "Stored after"

    ```json
    { "data": { "coins": { "balance": 100 } }, "meta": { "receipts": { "a1b2c3": 1 } } }
    ```

The code is `modules/receipts`. The rules every module follows:

- **Register before any player is loaded.** A record loaded earlier never met the module, and `register` raises.
- **A zone is replaced as a whole** with `host.setZone`, never changed in place.
- **`merge` is pure and never waits.** It runs inside the save, and the data store may run it again. `nil` removes the zone.
- **A zone and a slice never share a name**, and a zone never takes a name of the core.
- **A server that does not load the module keeps its zones as they are.**
- **A module that moves value says so** (`movesValue = true`): a store with `mode = "unlocked"` refuses it.

The other points a module can answer (before the server closes, to block moves of value or changes) are in the type `Plugin` of `src/HostTypes.luau`.

## Fields of a saved record

A player's record, with one slice `coins`, after a few saves (the session ids are shortened):

```json
{
  "format": 2,
  "data": { "coins": { "balance": 250 } },
  "meta": {
    "owner": { "sessionId": "a#1", "epoch": 1, "renewCount": 3, "lease": 30 },
    "lastSession": { "session": "a#1", "revision": 3 },
    "written": { "owner": true },
    "clock": {
      "sessions": 1,
      "holder": { "session": "a#1", "place": 1234567890, "since": 1800000000 },
      "ownerWrite": 1800000009
    }
  }
}
```

`data` holds the slices of the game, each by its key, in its stored form. Everything else is the library's: the guide pages show only `data` and the field of `meta` a call touches.

Every field the library writes beside the slices of a game, who writes it, and the requirement that needs it. A field is absent while it is empty, so a record pays only for what it uses. The list is the one in `bench/overhead/RecordFieldsFormat.luau`: a spec fails when the code writes a field this table does not have. How much room it takes in all is on the page [Sessions](concepts/sessions.md).

| Field | Written by | What it holds | Bound | Needed by | Absent |
|---|---|---|---|---|---|
| `format` | core | the record format, 2 | one number | S1, S2 | never |
| `meta.owner` | core | the session that holds the record, the epoch, the renewal counter | one entry, about 90 bytes | P1, P3, P4 | never (no `sessionId` while nobody holds it) |
| `meta.lastSession` | core | the session and revision of the owner's last write | one entry, about 80 bytes | E1 | before the first owner write |
| `meta.written` | core | whether the last write was the owner's | one entry, about 25 bytes | A20 | never |
| `meta.clock` | core | the count of sessions, the holder, the service's stamp of the last owner write | one entry, about 160 bytes | A31, A20 | never once a player loaded it |
| `meta.fresh` | core | the visit the slices started from their defaults in, under `freshOnJoin` | one entry, about 50 bytes | A34 (a slot follows the visit of its profile) | unless `freshOnJoin` cleared the record |
| `meta.release` | core | a request to the holder to save and release | one entry, about 125 bytes | P4 | while no server asks |
| `meta.versions` | core | the migration version of each slice | one number per slice | S2, S3 | while no slice has a migration |
| `meta.serializers` | core | the serializer version of each slice | one number per slice | S4 | while no slice has a serializer |
| `meta.erased` | core | when the record was erased | one number | X5 | unless erased |
| `meta.index` | core, with `kinds` | the player's slots, with state and order | `maxSlots`, 5 by default | N7, N8 | while no slot |
| `meta.members` | core, with `kinds` | in a world record only: its members | `maxRecords`, 50 by default | N7, N8 | always in a profile |
| `meta.receipts` | receipts | purchase ids granted, with their order of arrival | 500, about 39 bytes each | T5, T6 | before the first purchase |
| `meta.sent` | inbox | per target record, the last sequence number sent | the targets of the outbox and the 20 most recent others, about 37 bytes each | T1, T3 | before the first transfer |
| `meta.sentFloor` | inbox | the highest number `sent` forgot | one number | T3 | while `sent` forgot nothing |
| `meta.applied` | inbox | per source record, the last sequence number applied | 200 sources heard from in the last 30 days, about 37 bytes each | T1, T3 | before the first transfer |
| `meta.appliedFloor` | inbox | the highest number `applied` forgot: a forgotten source's entry at or below it is refused | one number | T3 | while `applied` forgot nothing |
| `meta.outbox` | inbox | transfers debited, not yet acknowledged | 20, about 90 bytes plus the arguments | T1, T3 | while nothing is on its way |
| `meta.inbox` | inbox | transfers deposited by other servers, not yet applied | 100, 10 per sender, about 90 bytes plus the arguments | T3 | while nothing waits |
| `meta.parked` | inbox | transfers whose credit refused, kept for support | 50; past it a refused credit waits in the inbox | T3 | while no credit refused |
| `meta.orders` | orders | orders placed by tools, not yet applied | 100, 10 per sender, 500 bytes each | X4, T3, T6 | while no order waits |
| `meta.ordersDone` | orders | ids of the orders done | 500, about 43 bytes each | T3 | before the first order |
| `meta.ordersRefused` | orders | a summary of each refused order: kind, sender, operation, reason, time | 50, about 140 bytes each | X4 | while none refused |
| `meta.hold` | orders | the order that holds the record | one entry | X4 | while no hold |
| `meta.tx` | transactions | the prepared transaction, the last outcomes, their count | one transaction, 20 outcomes | T2 | before the first transaction |
| `meta.giftIntents` | gifts | per gift product, the receiver chosen before the prompt | one per gift product | A33 | while no gift is being bought |
| `meta.passes` | game passes | the passes whose good was granted | one per pass | T7 | before the first pass |
| `meta.ground` | drops | the record's items lying on the ground | 50, one more refused with `TooMany`; each back after 300 s | T1, I1 | while nothing is on the ground |
| `meta["shared.<kind>"]` | shared | per shared kind, the writer id, the next sequence number and the intents | one per kind, 20 intents | P6 | before the first `applyFor` on the kind |
