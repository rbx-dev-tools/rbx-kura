-- What a developer must see at each mark of the completion fixtures (requirement A16), under both
-- type solvers unless a case says otherwise for one of them. A case for one solver alone records a
-- gap of that solver that the library cannot close; the docs say what the developer writes there
-- (design 9.4). When Luau closes one, its case fails, and the docs can drop the workaround.
local CompletionTypes = require("./CompletionTypes")
local DocsFormat = require("../examples/docs/DocsFormat")
local listFixtures = require("../examples/docs/listFixtures")

local COINS = { "balance", "history" }
local COINS_TYPE = "{ balance: number, history: {number} }"
local INVENTORY = "{ items: { [string]: { kind: string, level: number } } }"
local BAG = { "gold", "swords" }

local cases: { CompletionTypes.Fixture } = {
    {
        path = "bench/completion/fixtures/shopFeature.luau",
        cases = {
            {
                marker = "store",
                what = "the calls of the instance",
                expect = {
                    items = {
                        "allow",
                        "apply",
                        "applyAll",
                        "beforeSave",
                        "canMoveValue",
                        "checkManifestAsync",
                        "closing",
                        "edit",
                        "eraseAsync",
                        "exportAsync",
                        "forPlayer",
                        "health",
                        "createRecordAsync",
                        "deleteRecordAsync",
                        "host",
                        "idOf",
                        "info",
                        "listMembers",
                        "listRecords",
                        "listVersionsAsync",
                        "loadAsync",
                        "nameOf",
                        "observe",
                        "read",
                        "readQuarantineAsync",
                        "releaseAsync",
                        "repairCorruptAsync",
                        "resetAsync",
                        "restoreAsync",
                        "retiredSlice",
                        "saveAsync",
                        "saveInfo",
                        "schema",
                        "sessionOf",
                        "setDebug",
                        "signals",
                        "slice",
                        "state",
                        "step",
                        "storage",
                        "subjectOf",
                        "teleportAsync",
                        "viewAsync",
                        "waitForLoadAsync",
                    },
                    exact = true,
                },
            },
            {
                marker = "slice.options",
                what = "the options of `slice({ ... })` not written yet",
                expect = {
                    items = { "studio", "validate", "migrations", "serializer", "maxBytes", "writes", "freezeValues" },
                },
                -- The old solver's autocomplete gives no expected type to a table inside a generic
                -- call: no option is offered. A misspelt option is refused at declaration.
                old = {},
            },
            {
                marker = "slice.handle",
                what = "the calls of a slice handle",
                expect = {
                    items = {
                        "action",
                        "allow",
                        "beforeSave",
                        "changed",
                        "default",
                        "key",
                        "observe",
                        "operation",
                        "update",
                    },
                    exact = true,
                },
            },
            {
                marker = "valuables.amount",
                what = "`data` in a valuable that gives an amount, the slice typed by `slice<<Bag>>`",
                expect = { items = BAG, exact = true, hover = "gold: number" },
            },
            {
                marker = "valuables.set",
                what = "`data` in a valuable that gives a set of ids, the slice typed by `slice<<Bag>>`",
                expect = { items = BAG, exact = true, hover = "swords:" },
            },
            {
                marker = "valuables.named",
                what = "named functions typed `-> number` and `-> { [string]: boolean }` as valuables",
                expect = { noError = true },
            },
            {
                marker = "valuables.untyped",
                what = "valuables in `slice({ ... })` with no type named",
                expect = { noError = true },
            },
            {
                marker = "gear.optional",
                what = "`slice<<Gear>>` takes a default that gives the optional field",
                expect = { noError = true },
            },
            {
                marker = "gear.wrong",
                what = "`slice<<Gear>>` with a field of the wrong type in its default is a type error",
                expect = { error = "string" },
            },
            {
                marker = "gear.missing",
                what = "`slice<<Gear>>` with a default that lacks a required field is a type error",
                expect = { error = "slots" },
            },
            {
                marker = "gear.data",
                what = "`data` of a slice typed by `slice<<Gear>>`, its default without the optional field",
                expect = { items = { "equipped", "slots" }, exact = true, hover = "equipped: string?" },
            },
            {
                marker = "operation.options",
                what = "the options of `operation({ ... })` not written yet",
                expect = { items = { "category", "once", "writes" } },
                -- As for `slice.options`.
                old = {},
            },
            {
                marker = "earn.data",
                what = "`data` in `run`, not annotated",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "spend.bare",
                what = "a `run` that refuses in one branch, its results not annotated",
                expect = { noError = true },
                -- LuauSolverV2 types the results of a function from its first `return` when the
                -- expected results hold a generic (R): `nil` there, then a table, is an error. The
                -- developer writes the results, `): (Coins?, number)`.
                new = { error = "Expected this to be 'nil'" },
            },
            {
                marker = "history",
                what = "`data.history`, a list of numbers",
                expect = { hover = "{number}" },
            },
            {
                marker = "typo.data",
                what = "`data.balanse` in `run` is a type error",
                expect = { error = "balanse" },
            },
            {
                marker = "spend.data",
                what = "`data` in `run` with its results annotated",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "addItem.data",
                what = "`data` in `run` of a slice typed by its default alone",
                expect = { items = { "items" }, exact = true, hover = INVENTORY },
            },
            {
                marker = "read",
                what = "the value of `read` after a nil check",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "typo.read",
                what = "a misspelt field of what `read` gave is a type error",
                expect = { error = "balanse" },
            },
            {
                marker = "home.read",
                what = "the value of a slice stored through a record serializer",
                expect = {
                    items = { "lamps", "spawn" },
                    exact = true,
                    hover = "spawn: { x: number, y: number, z: number }",
                },
            },
            {
                marker = "view.read",
                what = "the value a view gives of a slice, after a nil check (A17)",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "migration.old",
                what = "`old.` in a step annotated with the game's type of the old format",
                expect = { items = { "blades", "coins" }, exact = true, hover = "coins: number" },
            },
            {
                marker = "typo.old",
                what = "a misspelt field of the old format in a step is a type error",
                expect = { error = "blade" },
            },
            {
                marker = "info",
                what = "what a game knows of a record it holds (A31)",
                expect = {
                    items = {
                        "awaySeconds",
                        "serializers",
                        "created",
                        "format",
                        "holder",
                        "isNew",
                        "lastOwnerWrite",
                        "loaded",
                        "metadata",
                        "sessions",
                        "updated",
                        "userIds",
                        "versions",
                    },
                    exact = true,
                },
            },
            {
                marker = "info.away",
                what = "the time away of a record, a number that may be absent (A20)",
                expect = { hover = "awaySeconds: number?" },
            },
            {
                marker = "view.holder",
                what = "the holder of a record a view reads, read only (A31)",
                expect = { items = { "place", "server", "since" }, exact = true },
            },
            {
                marker = "result",
                what = "`result.` after `apply`: only `ok` until it is checked, and `data` typed by the slice",
                expect = {
                    items = { "ok" },
                    exact = true,
                    hover = "data: { balance: number, history: {number} }, ok: true, value: number }",
                },
            },
            {
                marker = "result.ok",
                what = "`result.` once `result.ok` is checked",
                expect = { items = { "data", "ok", "value" }, exact = true },
            },
            {
                marker = "apply.data",
                what = "`result.data.`: the value `apply` left in the slice (A22)",
                expect = { items = COINS, exact = true, hover = "balance: number" },
            },
            {
                marker = "forPlayer",
                what = "the calls bound to one player (A24)",
                expect = {
                    items = { "apply", "applyAll", "edit", "read", "step", "userId", "waitForLoadAsync" },
                    exact = true,
                },
            },
            {
                marker = "forPlayer.read",
                what = "what `forPlayer(player).read` gives, after a nil check",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "forPlayer.data",
                what = "the value `forPlayer(player).apply` left, typed by the slice",
                expect = { items = COINS, exact = true, hover = "balance: number" },
            },
            {
                marker = "steps.refusal",
                what = "the step a refusal of `applyAll` names (A19)",
                expect = { items = { "cause", "index", "operation", "slice" }, exact = true },
            },
            {
                marker = "steps.failure",
                what = "the failure of a step that raised, once `cause.kind` is checked",
                expect = { items = { "kind", "message", "traceback" }, exact = true },
            },
            {
                marker = "observe.value",
                what = "the value in an `observe` watcher of a slice, not annotated (A22)",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "result.refused",
                what = "`result.` in the `else` of that check",
                expect = { items = { "detail", "ok", "reason" }, exact = true },
            },
            {
                marker = "result.value",
                what = "`result.value.` of an operation that gives a record",
                expect = { items = { "kind", "level" }, exact = true, hover = "{ kind: string, level: number }" },
            },
            {
                marker = "action.data",
                what = "`data` in the `run` of an operation with no arguments (A25)",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "action.result",
                what = "the value an operation with no arguments left, from `apply(id, action)`",
                expect = { items = COINS, exact = true, hover = "balance: number" },
            },
            {
                marker = "marker.type",
                what = "a marker that is not a name is a type error (A26)",
                expect = { error = "Expected this to be 'string', but got 'number'" },
            },
            {
                marker = "action.args",
                what = "an argument given to an operation that takes none is a type error",
                expect = { error = "Expected this to be 'nil', but got 'number'" },
            },
            {
                marker = "wrong.args",
                what = "arguments of the wrong type to `apply` are a type error",
                expect = { error = "Expected this to be 'number', but got 'string'" },
            },
            {
                marker = "config.options",
                what = "the options of `createStore({ services = services, ... })` not written yet",
                expect = {
                    items = {
                        "mode",
                        "freezeValues",
                        "strictUpdates",
                        "writes",
                        "maxBytes",
                        "debug",
                        "detectYields",
                        "freshOnJoin",
                    },
                },
                -- The old solver's autocomplete offers no field of the options table, though the
                -- call is not generic. A misspelt option is refused when the instance is created.
                old = {},
            },
            {
                marker = "reason.typo",
                what = "a reason compared with a text that is no reason is a type error",
                expect = { error = "NotConfirmd" },
                -- LuauSolverV2 lets a union of literals be compared with any text. A match on the
                -- reasons ends with `exhaustiveMatch`, which both solvers check.
                new = { noError = true },
            },
            {
                marker = "reason.unknown",
                what = "a text that is no reason is not a `Reason`",
                expect = { error = "NotConfirmd" },
            },
            {
                marker = "saveInfo",
                what = "what `saveInfo` tells of the saves of a record, after a nil check (A32)",
                expect = { items = { "bytes", "dirty", "outcome", "savedAt" }, exact = true },
            },
            {
                marker = "health.known",
                what = "`health()` and each of its three states are a `Health` (A32)",
                expect = { noError = true },
            },
            {
                marker = "health.unknown",
                what = "a text that is no state of the health is not a `Health`",
                expect = { error = "Healty" },
            },
            {
                marker = "teleport.refused",
                what = "`result.` of a teleport that did not happen",
                expect = { items = { "detail", "ok", "reason" }, exact = true },
            },
            {
                marker = "teleport.wrong",
                what = "a place id given to `teleportAsync` instead of the function that sends is a type error",
                expect = { error = "string" },
            },
            {
                marker = "receipt.info",
                what = "the receipt in `receipts.handle`, not annotated",
                expect = {
                    items = { "CurrencySpent", "PlaceIdWherePurchased", "PlayerId", "ProductId", "PurchaseId" },
                    exact = true,
                },
            },
            {
                marker = "receipt.wrong",
                what = "arguments of the wrong type for the operation a product grants are a type error",
                expect = { error = "string" },
            },
            {
                marker = "receipts",
                what = "the calls of the receipts module",
                expect = {
                    items = { "handle", "handleWith", "processAsync", "processBoundAsync", "products" },
                    exact = true,
                },
            },
            {
                marker = "inbox",
                what = "the calls of the transfers module, `withdraw` among them (design 32.5)",
                expect = { items = { "outgoing", "parked", "send", "transfer", "withdraw" }, exact = true },
            },
            {
                marker = "withdraw.refused",
                what = "a refused `withdraw` answers a reason of the one union",
                expect = { items = { "detail", "ok", "reason" }, exact = true },
            },
            {
                marker = "passes",
                what = "the calls of the game-pass module, `observe` among them (design 32.5)",
                expect = { items = { "active", "observe", "onOwned", "owns", "refreshAsync", "status" }, exact = true },
            },
            {
                marker = "gifts",
                what = "the calls of the gifts module",
                expect = { items = { "intended", "prepareAsync", "product" }, exact = true },
            },
            {
                marker = "gifts.wrong",
                what = "a product id that is not a number is a type error in `gifts.prepareAsync`",
                expect = { error = "string" },
            },
            {
                marker = "gifts.refused",
                what = "`result.` of a refused `gifts.prepareAsync`",
                expect = { items = { "detail", "ok", "reason" }, exact = true },
            },
            {
                marker = "orders",
                what = "the calls of the orders module (design 33.1)",
                expect = {
                    items = { "applyAsync", "holdAsync", "liftAsync", "listAsync", "refundAsync" },
                    exact = true,
                },
            },
            {
                marker = "orders.refused",
                what = "`result.` of a refused `orders.applyAsync`",
                expect = { items = { "detail", "ok", "reason" }, exact = true },
            },
            {
                marker = "orders.args",
                what = "arguments of the wrong type to `orders.applyAsync` are a type error",
                expect = { error = "Expected this to be 'number', but got 'string'" },
            },
            {
                marker = "orders.from",
                what = "a sender with no `by` is a type error",
                expect = { error = "by" },
            },
            {
                marker = "orders.view",
                what = "what a tool reads of a record's orders",
                expect = { items = { "hold", "pending", "refused" }, exact = true },
            },
            {
                marker = "shared.options",
                what = "the options of `createShared` (design 34.2)",
                expect = {
                    items = {
                        "flushSeconds",
                        "maxBytes",
                        "maxIntents",
                        "maxPending",
                        "maxWriters",
                        "readSeconds",
                    },
                },
                -- As for `slice.options`: a table inside a generic call. A misspelt option is refused
                -- by `createShared`.
                old = {},
            },
            {
                marker = "shared.run",
                what = "the shared value in `run`, not annotated",
                expect = { items = { "bank", "members" }, exact = true },
            },
            {
                marker = "shared.side",
                what = "the player's side of a shared operation",
                expect = { items = { "give", "giveBack" } },
                -- As for `slice.options`: a table inside a generic call.
                old = {},
            },
            {
                marker = "shared",
                what = "the calls of a shared kind (design 34.2)",
                expect = {
                    items = {
                        "apply",
                        "applyFor",
                        "default",
                        "eraseAsync",
                        "forget",
                        "forgetAsync",
                        "kind",
                        "operation",
                        "read",
                        "readAsync",
                        "withPlayer",
                    },
                    exact = true,
                },
            },
            {
                marker = "shared.wrong",
                what = "arguments of the wrong type for a shared operation are a type error",
                expect = { error = "string" },
            },
            {
                marker = "shared.read",
                what = "the value `read` gives, after a nil check",
                expect = { items = { "bank", "members" }, exact = true },
            },
            {
                marker = "shared.refused",
                what = "`result.` of a refused shared operation",
                expect = { items = { "detail", "ok", "reason" }, exact = true },
            },
            {
                marker = "update.data",
                what = "`data` in `update`, not annotated",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "update.value",
                what = "the value of a successful `update`",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "changed.new",
                what = "the new value in a `changed` listener, not annotated",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "beforeSave.data",
                what = "`data` in a `beforeSave` collector, not annotated",
                expect = { items = COINS, exact = true, hover = COINS_TYPE },
            },
            {
                marker = "allow.request",
                what = "`request` in the `allow` hook of a slice, not annotated",
                expect = {
                    items = { "args", "counterpart", "id", "operation", "origin", "record", "slice" },
                    exact = true,
                },
            },
            {
                marker = "signals",
                what = "the signals of the instance, the shutdown among them (E4)",
                expect = {
                    items = {
                        "applied",
                        "beforeSaveRefused",
                        "canMoveValueChanged",
                        "closing",
                        "corrupt",
                        "healthChanged",
                        "loaded",
                        "released",
                        "saveResolved",
                        "saved",
                        "sessionLost",
                    },
                    exact = true,
                },
            },
            {
                marker = "end.typo",
                what = "the reason `released` gives, compared with a text that is no reason (A30)",
                expect = { error = "Leftt" },
                new = { noError = true },
            },
            {
                marker = "release.wrong",
                what = "a reason of the library's own given to `releaseAsync` is a type error (A30)",
                expect = { error = "Shutdown" },
            },
            {
                marker = "state.typo",
                what = "a state of a record compared with a text that is no state is a type error (A29)",
                expect = { error = "Loadin" },
                -- LuauSolverV2 lets a union of literals be compared with any text, as for reasons.
                new = { noError = true },
            },
            {
                marker = "phase.typo",
                what = "a phase of a load compared with a text that is no phase is a type error (A29)",
                expect = { error = "Wait" },
                new = { noError = true },
            },
        },
    },
    {
        path = "bench/completion/fixtures/tradeFeature.luau",
        cases = {
            {
                marker = "transactions",
                what = "the calls of the transactions module",
                expect = { items = { "busy", "outcomeAsync", "step", "transact" }, exact = true },
            },
            {
                marker = "step.wrong",
                what = "a step given what its operation does not take is a type error",
                expect = { error = "string" },
            },
            {
                marker = "trade.result",
                what = "`result.` in `settled` of a trade: `ok` until it is checked",
                expect = { items = { "ok" } },
            },
            {
                marker = "drops",
                what = "the calls of the dropped items",
                expect = { items = { "drop", "kind", "onGround", "pickUp", "takeBack" }, exact = true },
            },
            {
                marker = "drop.wrong",
                what = "a drop given what the operations of its kind do not take is a type error",
                expect = { error = "number" },
            },
        },
    },
    -- The example game of the getting started page: no mark, it must analyse clean as it is.
    { path = "bench/examples/docs/game/exampleGame.luau", cases = {} },
    {
        path = "bench/completion/fixtures/solverFacts.luau",
        cases = {
            {
                marker = "sibling.bare",
                what = "fact: `data` in a field of the table that also holds the slice, not annotated",
                expect = { noError = true },
                -- LuauSolverV2 infers `data` from the body alone and cannot solve the generic.
                new = { error = "No valid instantiation could be inferred for generic type parameter T" },
            },
            {
                marker = "sibling.field",
                with = "sibling.bare",
                what = "fact: completion on that `data` while it is typed",
                -- LuauSolverV2 offers nothing. The old solver offers the fields but loses their types
                -- where the body uses them (`balance: any`, section 0): reported, not checked.
                expect = { items = {}, exact = true },
                old = {},
            },
            {
                marker = "sibling.argument",
                what = "fact: `data` in a function given beside the slice, as a separate argument",
                expect = { items = { "balance", "history" }, exact = true },
                -- LuauSolverV2 does not type it while the developer types.
                new = { hover = "{ read balance: unknown }" },
            },
            {
                marker = "optional.sample",
                what = "fact: wrong arguments to an operation whose `sample` is optional",
                expect = { error = "Expected this to be 'number', but got 'string'" },
                -- The old solver binds no generic through an optional function type.
                old = { noError = true },
            },
            {
                marker = "free.args",
                what = "fact: an operation whose `run` takes the data alone, applied with no argument",
                expect = { noError = true },
                -- The old solver leaves the arguments a free type until a call fixes them (A25).
                old = { error = "expects 2 arguments, but only 1 is specified" },
            },
        },
    },
}

-- Every example of the user documentation (`bench/examples/docs`): no mark, each must analyse
-- clean as it is, so a change of the API is seen where the pages show it.
for _, name in listFixtures() do
    local fixture: CompletionTypes.Fixture = { path = `{DocsFormat.FOLDER}/{name}.luau`, cases = {} }
    table.insert(cases, fixture)
end

return cases
