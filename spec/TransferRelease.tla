--------------------------- MODULE TransferRelease ---------------------------
(***************************************************************************)
(* The release of a participant while its transaction is being decided     *)
(* (docs/transactions.md, item 15, and "A release that asks the decision   *)
(* key").  Transfer.tla with the resolve in memory, where Lose(k) was the   *)
(* whole end of a session; here the release of the session of a key that  *)
(* the player leaves is spelled out:                                       *)
(*                                                                         *)
(*   asked  the release was asked for: no value leaves, nothing is sent    *)
(*   sent   a try is on its way: one owned write that saves the snapshot   *)
(*          of memory taken when it left, and releases the record          *)
(*                                                                         *)
(* A try fails and writes nothing (the session tries again with a new      *)
(* snapshot), or lands and the session ends: a try that raised and landed  *)
(* is followed by one that finds the release in the key and writes        *)
(* nothing, and the revision guard of Session.tla keeps an older try from  *)
(* landing after a newer one.                                              *)
(*                                                                         *)
(* The collectors of a slice (beforeSave) run at the snapshot of a try,    *)
(* and skip a slice that a transaction reserves; the save that releases    *)
(* is their last call, so a try that lands having skipped them loses what  *)
(* they held.  The reservation lasts until the decision is in the memory   *)
(* of the session.                                                         *)
(*                                                                         *)
(* As built (Asks = FALSE), the coordinator still puts its decision in the *)
(* memory of a releasing session, at any time until the session ends (the  *)
(* release first waits for it, up to a bound the model has no clock for),  *)
(* and a try leaves whenever that wait ends.  Proposed (Asks = TRUE), a    *)
(* try that would skip a reserved slice is sent only after the session     *)
(* asked the decision key itself for the abort, as a load does, and put    *)
(* the decision the key answered in its memory.  The answer may be lost or *)
(* the call fail: the try then leaves as it does today.                    *)
(*                                                                         *)
(* One transaction (Txs has one element): a record holds one pending       *)
(* transaction at a time, and the release carries the resolution of that   *)
(* one.  Leavers are the keys whose player may leave.                      *)
(***************************************************************************)
EXTENDS Transfer

CONSTANTS
    Leavers,  \* the keys whose session may be released during the run
    Asks,     \* TRUE: the proposal; FALSE: the release as built
    RelBug    \* "none", or the name of a broken variant of the release

ASSUME /\ InMemory /\ Cardinality(Txs) = 1
       /\ Leavers \subseteq Keys /\ Asks \in BOOLEAN
       /\ RelBug \in {"none", "TakesAskedAbort", "ReadsWithoutAsking", "StepsWithoutOutcome"}

VARIABLES
    rel,      \* per key: none, asked, sent (a try on its way), done (released)
    carried,  \* per key: the decision the try on its way carries (its snapshot of memory)
    skipped,  \* per key: the try on its way skipped the collectors of a reserved slice
    asked,    \* per key: no, failed, read: the session's own call to the decision key
    dropped   \* history: a release landed without the collectors of a reserved slice,
              \* and its session had not asked the decision key

relVars == <<rel, carried, skipped, asked, dropped>>
varsR == <<vars, relVars>>

TheTx == CHOOSE x \in Txs : TRUE

InitR ==
    /\ Init
    /\ rel = [k \in Keys |-> "none"]
    /\ carried = [k \in Keys |-> "none"]
    /\ skipped = [k \in Keys |-> FALSE]
    /\ asked = [k \in Keys |-> "no"]
    /\ dropped = FALSE

\* The slices of k are reserved in the memory of its session: the
\* transaction began, and that memory does not hold its decision yet.
Reserved(k) == own[k] /\ cs[TheTx] # "idle" /\ inMem[k][TheTx] = "none"

----------------------------------------------------------------------------
(* The release of the session of k.                                       *)

\* The player leaves: the exits close at once, nothing is sent yet.
AskRelease(k) ==
    /\ k \in Leavers /\ own[k] /\ rel[k] = "none"
    /\ rel' = [rel EXCEPT ![k] = "asked"]
    /\ UNCHANGED vars
    /\ UNCHANGED <<carried, skipped, asked, dropped>>

\* The proposal.  The session asks the decision key for the abort, as a load
\* does (resolveLoad), and puts in its memory the decision the key answers:
\* the steps of a commit with the outcome to record, or the abort.  The call
\* is answered, fails and writes nothing, or writes and its reply is lost
\* (a copy that lands later is a LiftAbort of Transfer.tla).
AskDecision(k) ==
    /\ Asks /\ own[k] /\ rel[k] = "asked" /\ Reserved(k) /\ asked[k] = "no"
    /\ LET x == TheTx
           \* What the key holds after the call.
           now == IF mark[x] = "absent" /\ RelBug # "ReadsWithoutAsking"
                  THEN "abort" ELSE mark[x]
           \* What the session puts in its memory.
           got == CASE RelBug = "TakesAskedAbort" -> "abort"
                    [] now = "absent" -> "abort"
                    [] OTHER -> now
       IN \E how \in {"answered", "failed", "lost"} :
           /\ mark' = IF how = "failed" THEN mark ELSE [mark EXCEPT ![x] = now]
           /\ inMem' = IF how = "answered" THEN [inMem EXCEPT ![k][x] = got] ELSE inMem
           /\ asked' = [asked EXCEPT ![k] = IF how = "answered" THEN "read" ELSE "failed"]
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, ackd, clean, net, own>>
    /\ UNCHANGED <<rel, carried, skipped, dropped>>

\* A try leaves with the snapshot of memory.  Its collectors skip a slice
\* reserved now.  Proposed: not before the session asked the decision key.
SendRelease(k) ==
    /\ own[k] /\ rel[k] = "asked"
    /\ (Asks /\ Reserved(k)) => asked[k] # "no"
    /\ rel' = [rel EXCEPT ![k] = "sent"]
    /\ carried' = [carried EXCEPT ![k] = inMem[k][TheTx]]
    /\ skipped' = [skipped EXCEPT ![k] = Reserved(k)]
    /\ UNCHANGED vars
    /\ UNCHANGED <<asked, dropped>>

\* The try fails and wrote nothing: a later try takes a new snapshot, and
\* collects what this one skipped.
ReleaseFails(k) ==
    /\ own[k] /\ rel[k] = "sent"
    /\ rel' = [rel EXCEPT ![k] = "asked"]
    /\ carried' = [carried EXCEPT ![k] = "none"]
    /\ skipped' = [skipped EXCEPT ![k] = FALSE]
    /\ UNCHANGED vars
    /\ UNCHANGED <<asked, dropped>>

\* The try lands: an owned write of k with its snapshot, which releases the
\* record.  It resolves the transaction when the snapshot held its decision
\* (the steps and the outcome together, as OwnerSave does).  The session
\* ends, and its memory with it; the next owner resolves what is left.
ReleaseLands(k, ok) ==
    /\ own[k] /\ rel[k] = "sent"
    /\ LET x == TheTx
           d == carried[k]
       IN CASE d = "none" ->
                 UNCHANGED <<pend, fut, bal, outcome, applies, clean, report>>
            [] RelBug = "StepsWithoutOutcome" /\ d = "commit" /\ pend[k] = x ->
                 \* Broken: the snapshot holds the steps and not their outcome.
                 /\ bal' = [bal EXCEPT ![k] = bal[k] + Delta(k)]
                 /\ applies' = [applies EXCEPT ![x][k] = applies[x][k] + 1]
                 /\ UNCHANGED <<pend, fut, outcome, clean, report>>
            [] OTHER ->
                 /\ KeyResolve(x, k, d, applies[x][k] = 0)
                 /\ Told(x, k, d, ok)
    /\ own' = [own EXCEPT ![k] = FALSE]
    /\ inMem' = [inMem EXCEPT ![k] = [y \in Txs |-> "none"]]
    /\ rel' = [rel EXCEPT ![k] = "done"]
    /\ dropped' = (dropped \/ (skipped[k] /\ asked[k] = "no"))
    /\ UNCHANGED <<giftVars, cs, want, belief, prepOk, mark, ackd, net>>
    /\ UNCHANGED <<carried, skipped, asked>>

----------------------------------------------------------------------------
\* Every step of Transfer.tla, the in-memory resolve of the coordinator
\* included, may happen during a release; Lose(k) is now a takeover or a
\* crash.
NextR ==
    \/ Next /\ UNCHANGED relVars
    \/ \E k \in Keys :
        \/ AskRelease(k) \/ AskDecision(k) \/ SendRelease(k) \/ ReleaseFails(k)
        \/ \E ok \in BOOLEAN : ReleaseLands(k, ok)

SpecR == InitR /\ [][NextR]_varsR

----------------------------------------------------------------------------
(* Properties.  Those of Transfer.tla, and:                                *)

TypeR ==
    /\ rel \in [Keys -> {"none", "asked", "sent", "done"}]
    /\ carried \in [Keys -> {"none", "commit", "abort"}]
    /\ skipped \in [Keys -> BOOLEAN]
    /\ asked \in [Keys -> {"no", "failed", "read"}]
    /\ dropped \in BOOLEAN

\* A5.  A release lands without the collectors of a reserved slice only
\* when its session asked the decision key and got no answer.
CollectorsKept == ~dropped

\* Sanity (expected to FAIL).  The interleaving of the proposal: a try on
\* its way carries a commit that its own session read in the decision key.
NeverReleaseWithReadCommit ==
    ~(\E k \in Keys : rel[k] = "sent" /\ asked[k] = "read" /\ carried[k] = "commit")

\* Sanity (expected to FAIL).  The interleaving as built: the steps of a
\* commit entered memory after the snapshot of the try on its way.
NeverStepsAfterSnapshot ==
    ~(\E k \in Keys : rel[k] = "sent" /\ carried[k] = "none" /\ inMem[k][TheTx] = "commit")
=============================================================================
