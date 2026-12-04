------------------------------ MODULE Transfer ------------------------------
(***************************************************************************)
(* Value moving between keys (requirements T1 to T4, E2): a gift from a    *)
(* source A to a target B, and a trade over two or three keys.  DataStore  *)
(* has no transaction across keys, so the spec models the two mechanisms   *)
(* that replace one:                                                       *)
(*                                                                         *)
(*  1. Outbox and inbox (a gift).  The debit and a pending outgoing entry  *)
(*     go in ONE write of the source, numbered by a sequence per pair of   *)
(*     source and target.  The entry is then deposited in the inbox of the *)
(*     target, as often as needed, by the sender or by a sweeper, in the   *)
(*     order of the sequence.  The owner of the target merges the inbox:   *)
(*     it credits and advances `applied` in one write.  The source drops   *)
(*     its entry after a confirmed deposit.                                *)
(*                                                                         *)
(*  2. Two-phase transaction (a trade over every key: A and B, or A, B     *)
(*     and C).  Prepare: each participant stores its future state beside   *)
(*     the current one.  Decide: one conditional write in a decision key   *)
(*     creates the marker, commit or abort.                                *)
(*     Whoever lifts the lock of an undecided transaction writes the abort *)
(*     first.  Resolve: each participant applies or drops its future state *)
(*     and keeps the outcome under the transaction id.  Acknowledgements   *)
(*     are written in the decision key, and the marker is removed after    *)
(*     all of them.                                                        *)
(*                                                                         *)
(* Every remote write is a message that may land late, land after its      *)
(* caller got an error, land several times (retries), or never land.  The  *)
(* reply may be lost.  The coordinator may stop for ever at any step, or   *)
(* just be slow.  Other servers (lifters) act on any key with a pending    *)
(* transaction at any time: that is the concurrent writer at every step.   *)
(*                                                                         *)
(* Session ownership is abstracted away: Session.tla shows that owned data *)
(* has one writer.  Here the owner's own writes are atomic steps, and a    *)
(* lifter does not need to take the session first, which only gives the    *)
(* adversary more moves.                                                   *)
(***************************************************************************)
EXTENDS Integers, FiniteSets, TLC

CONSTANTS
    NGifts,     \* number of outbox transfers; each moves 1 from A to B
    NParts,     \* participants of every transaction: 2 (A, B) or 3 (A, B, C)
    Txs,        \* ids of the transactions; each adds Delta(k) to every key k
    NoTx,       \* no pending transaction (model value)
    MaxFlight,  \* copies of one message that may be in flight together
    StartBal,   \* initial balance of each key
    InMemory,   \* TRUE: the coordinators hold every key and resolve them in memory first
    Bug         \* "none", or the name of a deliberately broken variant

ASSUME /\ NGifts \in Nat /\ NParts \in {2, 3} /\ MaxFlight \in Nat \ {0}
       /\ StartBal \in Nat /\ InMemory \in BOOLEAN
       /\ Bug \in {"none", "ForgetApplied", "AckBeforeConfirm", "MergeDuringPending",
                   "DepositOutOfOrder", "CreditBeforeDebit", "LiftWithoutAbort",
                   "RemoveBeforeAcks", "PrepareIgnoresOutcome", "CommitBeforeAllPrepared",
                   "ReportFromMarker", "StepsSavedWithoutOutcome", "SavedCountsAsWritten",
                   "CommitOnMajority", "RemoveOnMajority"}

Gifts == 1..NGifts          \* a gift is its sequence number for the pair (A, B)
\* The keys, all of them participants of every transaction.  The gifts use A
\* and B only.  A trade moves 1 from A to B; with three keys C pays 1 more to
\* B.  The deltas sum to zero, so Conservation keeps its meaning, and every
\* delta is nonzero, so a participant applied or dropped alone changes Total.
Keys == IF NParts = 2 THEN {"A", "B"} ELSE {"A", "B", "C"}
Delta(k) == CASE k = "A" -> -1 [] k = "B" -> NParts - 1 [] k = "C" -> -1

\* More than half of the keys: the same as all of them when there are two.
Majority(S) == 2 * Cardinality(S) > NParts

VARIABLES
    bal,       \* per key: the balance, owned data
    outbox,    \* at A: gifts debited, deposit not yet acknowledged
    inbox,     \* at B: gifts deposited, not yet merged (third-party zone)
    applied,   \* at B: the last sequence number credited
    pend,      \* per key: the transaction whose future state is stored, or NoTx
    fut,       \* per key: that future balance
    outcome,   \* per key and transaction: none, applied, aborted (kept in the key)
    mark,      \* per transaction: the marker in the decision key
    ackd,      \* per transaction: participants acknowledged in the decision key
    cs,        \* per transaction: the step of its coordinator
    want,      \* per transaction: the decision its coordinator asks for
    belief,    \* per transaction: the decision its coordinator was told
    report,    \* per transaction: the outcome its coordinator reports to the game
    prepOk,    \* per transaction: participants whose prepare was confirmed
    clean,     \* per transaction: participants some server saw resolved by a confirmed write
    confirmed, \* gifts whose deposit some sender saw confirmed
    started,   \* gifts already debited
    net,       \* messages in flight: message -> number of copies
    credits,   \* history: times each gift was credited
    applies,   \* history: times each transaction was applied on each key
    own,       \* per key: the server of the coordinators still holds its session
    inMem      \* per key and transaction: the decision that session put in its memory

vars == <<bal, outbox, inbox, applied, pend, fut, outcome, mark, ackd, cs, want,
          belief, report, prepOk, clean, confirmed, started, net, credits, applies,
          own, inMem>>

giftVars == <<outbox, inbox, applied, confirmed, started, credits>>
keyTxVars == <<pend, fut, outcome, applies>>
coordVars == <<cs, want, belief, report, prepOk>>
memVars == <<own, inMem>>

M(type, id, k, d) == [type |-> type, id |-> id, k |-> k, d |-> d]

MsgSpace ==
    {M("deposit", g, "B", "-") : g \in Gifts}
    \cup {M("prep", t, k, "-") : t \in Txs, k \in Keys}
    \cup {M("decide", t, "-", d) : t \in Txs, d \in {"commit", "abort"}}
    \cup {M("resolve", t, k, d) : t \in Txs, k \in Keys, d \in {"commit", "abort"}}
    \cup {M("ack", t, k, "-") : t \in Txs, k \in Keys}
    \cup {M("remove", t, "-", "-") : t \in Txs}

Init ==
    /\ bal = [k \in Keys |-> StartBal]
    /\ outbox = {} /\ inbox = {} /\ applied = 0
    /\ pend = [k \in Keys |-> NoTx]
    /\ fut = [k \in Keys |-> 0]
    /\ outcome = [k \in Keys |-> [t \in Txs |-> "none"]]
    /\ mark = [t \in Txs |-> "absent"]
    /\ ackd = [t \in Txs |-> {}]
    /\ cs = [t \in Txs |-> "idle"]
    /\ want = [t \in Txs |-> "none"]
    /\ belief = [t \in Txs |-> "none"]
    /\ report = [t \in Txs |-> "none"]
    /\ prepOk = [t \in Txs |-> {}]
    /\ clean = [t \in Txs |-> {}]
    /\ confirmed = {} /\ started = {}
    /\ net = [m \in MsgSpace |-> 0]
    /\ credits = [g \in Gifts |-> 0]
    /\ applies = [t \in Txs |-> [k \in Keys |-> 0]]
    /\ own = [k \in Keys |-> InMemory]
    /\ inMem = [k \in Keys |-> [t \in Txs |-> "none"]]

Send(m) == net[m] < MaxFlight /\ net' = [net EXCEPT ![m] = net[m] + 1]
Take(m) == net[m] > 0 /\ net' = [net EXCEPT ![m] = net[m] - 1]

\* An owned write changes owned data only while no future state is stored
\* beside it: the future state is a whole state and would erase the change.
Unlocked(k) == pend[k] = NoTx

----------------------------------------------------------------------------
(* 1. Outbox and inbox.                                                    *)

\* T1.  The debit and the pending outgoing entry, in one write of A.  The
\* sequence numbers of a pair are given in order.
Debit(g) ==
    /\ g \notin started /\ \A h \in Gifts : h < g => h \in started
    /\ Unlocked("A")
    /\ started' = started \cup {g}
    /\ bal' = [bal EXCEPT !["A"] = bal["A"] - 1]
    /\ outbox' = outbox \cup {g}
    /\ UNCHANGED <<inbox, applied, confirmed, credits, net, mark, ackd, clean>>
    /\ UNCHANGED <<keyTxVars, coordVars>>
    /\ UNCHANGED memVars

\* The sender, a retry, or the sweeper: anyone who reads the outbox deposits,
\* one entry at a time and in order: an entry is sent only once every entry
\* before it was confirmed.
SendDeposit(g) ==
    /\ \/ /\ g \in outbox
          /\ \/ \A h \in outbox : h < g => h \in confirmed
             \/ Bug = "DepositOutOfOrder"
       \/ Bug = "CreditBeforeDebit" /\ g \notin started
    /\ Send(M("deposit", g, "B", "-"))
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

\* The deposit lands in the inbox of B.  Already applied and already there
\* both count as delivered.
LandDeposit(g, ok) ==
    /\ Take(M("deposit", g, "B", "-"))
    /\ inbox' = IF g <= applied \/ g \in inbox THEN inbox ELSE inbox \cup {g}
    /\ confirmed' = IF ok THEN confirmed \cup {g} ELSE confirmed
    /\ UNCHANGED <<bal, outbox, applied, started, credits, keyTxVars, coordVars,
                   mark, ackd, clean>>
    /\ UNCHANGED memVars

\* T3.  The owner of B merges the lowest inbox entry above `applied`:
\* credit, mark and removal in one write.
Merge ==
    /\ Unlocked("B") \/ Bug = "MergeDuringPending"
    /\ \E g \in inbox :
        /\ \A h \in inbox : h >= g
        /\ bal' = [bal EXCEPT !["B"] = bal["B"] + 1]
        /\ inbox' = inbox \ {g}
        /\ applied' = IF Bug = "ForgetApplied" THEN applied ELSE g
        /\ credits' = [credits EXCEPT ![g] = credits[g] + 1]
    /\ UNCHANGED <<outbox, confirmed, started, net, keyTxVars, coordVars,
                   mark, ackd, clean>>
    /\ UNCHANGED memVars

\* The source drops its entry once a deposit was confirmed.
Ack(g) ==
    /\ g \in outbox /\ Unlocked("A")
    /\ g \in confirmed \/ Bug = "AckBeforeConfirm"
    /\ outbox' = outbox \ {g}
    /\ UNCHANGED <<bal, inbox, applied, confirmed, started, credits, net,
                   keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

----------------------------------------------------------------------------
(* 2. Two-phase transaction: the coordinator.                              *)

Begin(t) ==
    /\ cs[t] = "idle"
    /\ InMemory => \A k \in Keys : own[k]
    /\ cs' = [cs EXCEPT ![t] = "prepare"]
    /\ UNCHANGED <<bal, giftVars, keyTxVars, want, belief, report, prepOk, mark, ackd, clean, net>>
    /\ UNCHANGED memVars

SendPrep(t, k) ==
    /\ cs[t] = "prepare" /\ k \notin prepOk[t]
    /\ InMemory => own[k]
    /\ Send(M("prep", t, k, "-"))
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

\* Prepare lands on k.  Refused when another transaction is pending (one at
\* a time per profile) or when k already holds an outcome for t (a late copy).
LandPrep(t, k, ok) ==
    /\ Take(M("prep", t, k, "-"))
    /\ LET already == pend[k] = t
           accept == /\ pend[k] = NoTx
                     /\ outcome[k][t] = "none" \/ Bug = "PrepareIgnoresOutcome"
       IN /\ pend' = IF accept THEN [pend EXCEPT ![k] = t] ELSE pend
          /\ fut' = IF accept THEN [fut EXCEPT ![k] = bal[k] + Delta(k)] ELSE fut
          /\ IF ok /\ cs[t] = "prepare"
             THEN IF accept \/ already
                  THEN /\ prepOk' = [prepOk EXCEPT ![t] = prepOk[t] \cup {k}]
                       /\ UNCHANGED <<cs, want>>
                  ELSE /\ cs' = [cs EXCEPT ![t] = "decide"]
                       /\ want' = [want EXCEPT ![t] = "abort"]
                       /\ UNCHANGED prepOk
             ELSE UNCHANGED <<cs, want, prepOk>>
    /\ UNCHANGED <<bal, giftVars, outcome, applies, belief, report, mark, ackd, clean>>
    /\ UNCHANGED memVars

\* Every prepare was confirmed: ask for the commit.
PrepDone(t) ==
    /\ cs[t] = "prepare"
    /\ \/ prepOk[t] = Keys
       \/ Bug = "CommitBeforeAllPrepared" /\ prepOk[t] # {}
       \/ Bug = "CommitOnMajority" /\ Majority(prepOk[t])
    /\ cs' = [cs EXCEPT ![t] = "decide"]
    /\ want' = [want EXCEPT ![t] = "commit"]
    /\ UNCHANGED <<bal, giftVars, keyTxVars, belief, report, prepOk, mark, ackd, clean, net>>
    /\ UNCHANGED memVars

\* The coordinator gives up (timeout, refused prepare, shutdown).
GiveUp(t) ==
    /\ cs[t] = "prepare"
    /\ cs' = [cs EXCEPT ![t] = "decide"]
    /\ want' = [want EXCEPT ![t] = "abort"]
    /\ UNCHANGED <<bal, giftVars, keyTxVars, belief, report, prepOk, mark, ackd, clean, net>>
    /\ UNCHANGED memVars

SendDecide(t) ==
    /\ cs[t] = "decide"
    /\ Send(M("decide", t, "-", want[t]))
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

\* The decision key: the first decision written wins, later ones read it.
LandDecide(t, d, ok) ==
    /\ Take(M("decide", t, "-", d))
    /\ LET now == IF mark[t] = "absent" THEN d ELSE mark[t] IN
        /\ mark' = [mark EXCEPT ![t] = now]
        /\ IF ok /\ cs[t] = "decide" /\ want[t] = d
           THEN /\ belief' = [belief EXCEPT ![t] = now]
                /\ cs' = [cs EXCEPT ![t] = "resolve"]
                /\ report' = IF Bug = "ReportFromMarker"
                             THEN [report EXCEPT ![t] = now] ELSE report
           ELSE UNCHANGED <<belief, cs, report>>
    /\ UNCHANGED <<bal, giftVars, keyTxVars, want, prepOk, ackd, clean>>
    /\ UNCHANGED memVars

\* With InMemory the coordinator sends no resolve: it resolves in memory.
SendResolve(t, k) ==
    /\ ~InMemory /\ cs[t] = "resolve" /\ k \notin clean[t]
    /\ Send(M("resolve", t, k, belief[t]))
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

\* What a resolve does to k: apply or drop the future state, keep the outcome.
\* Without a pending t on k it changes nothing.  With InMemory the future state
\* is the list of steps, applied to the balance as it is, as the code does.
\* add: the write adds the steps to the balance.  A lifter always does; the
\* write of a session puts its memory in the key, which holds the steps once.
KeyResolve(t, k, d, add) ==
    IF pend[k] = t
    THEN /\ pend' = [pend EXCEPT ![k] = NoTx]
         /\ fut' = [fut EXCEPT ![k] = 0]
         /\ bal' = IF d = "commit" /\ add
                   THEN [bal EXCEPT ![k] = IF InMemory THEN bal[k] + Delta(k) ELSE fut[k]]
                   ELSE bal
         /\ outcome' = [outcome EXCEPT ![k][t] = IF d = "commit" THEN "applied" ELSE "aborted"]
         /\ applies' = IF d = "commit" /\ add
                       THEN [applies EXCEPT ![t][k] = applies[t][k] + 1] ELSE applies
    ELSE UNCHANGED <<pend, fut, bal, outcome, applies>>

\* What a confirmed resolve tells: k is clean, and the coordinator reports
\* what its own resolve found in the participant, the outcome kept in the
\* key, never the decision key alone.
Told(t, k, d, ok) ==
    /\ clean' = IF ok THEN [clean EXCEPT ![t] = clean[t] \cup {k}] ELSE clean
    /\ report' = IF ok /\ cs[t] = "resolve" /\ belief[t] = d /\ report[t] = "none"
                 THEN [report EXCEPT ![t] =
                         IF outcome'[k][t] = "applied" THEN "commit" ELSE "abort"]
                 ELSE report

\* Resolve lands on k.  Either way k is then clean.
LandResolve(t, k, d, ok) ==
    /\ Take(M("resolve", t, k, d))
    /\ KeyResolve(t, k, d, TRUE)
    /\ Told(t, k, d, ok)
    /\ UNCHANGED <<giftVars, cs, want, belief, prepOk, mark, ackd>>
    /\ UNCHANGED memVars

----------------------------------------------------------------------------
(* 2. Two-phase transaction: the resolve in memory (transactions module).  *)
(* One server holds every key and coordinates.  It puts the decision in    *)
(* the memory of each session it still holds, the steps and the outcome to *)
(* record together, then an owned write of that session carries both.  A   *)
(* late copy of an owned write cannot land (Session.tla), so that write is *)
(* an atomic step here and not a message.                                  *)

ApplyInMemory(t, k) ==
    /\ InMemory /\ cs[t] = "resolve" /\ own[k]
    /\ inMem[k][t] = "none" /\ k \notin clean[t]
    /\ inMem' = [inMem EXCEPT ![k][t] = belief[t]]
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean, net, own>>

\* A save of the session of k, with the resolution its memory asks for.
OwnerSave(t, k, ok) ==
    /\ InMemory /\ own[k] /\ inMem[k][t] # "none"
    /\ KeyResolve(t, k, inMem[k][t], applies[t][k] = 0)
    /\ Told(t, k, inMem[k][t], ok)
    /\ UNCHANGED <<giftVars, cs, want, belief, prepOk, mark, ackd, net, memVars>>

\* Broken: the steps reach the data of a write that does not carry their
\* outcome (the resolution asked after the steps, a save started in between).
SaveStepsAlone(t, k) ==
    /\ Bug = "StepsSavedWithoutOutcome"
    /\ InMemory /\ own[k] /\ inMem[k][t] = "commit" /\ pend[k] = t
    /\ applies[t][k] = 0
    /\ bal' = [bal EXCEPT ![k] = bal[k] + Delta(k)]
    /\ applies' = [applies EXCEPT ![t][k] = 1]
    /\ UNCHANGED <<giftVars, pend, fut, outcome, coordVars, mark, ackd, clean, net, memVars>>

\* Broken: the session of k is gone, its save is answered "saved" with
\* nothing written (its release is in the key), and the coordinator counts
\* the outcome it asked for as recorded.
SaveBelieved(t, k) ==
    /\ Bug = "SavedCountsAsWritten"
    /\ InMemory /\ ~own[k] /\ cs[t] = "resolve" /\ k \notin clean[t]
    /\ clean' = [clean EXCEPT ![t] = clean[t] \cup {k}]
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, net, memVars>>

\* The server loses the session of k: released, taken over, or crashed.  Its
\* memory goes with it; whoever loads k next resolves it from the keys.
Lose(k) ==
    /\ InMemory /\ own[k]
    /\ own' = [own EXCEPT ![k] = FALSE]
    /\ inMem' = [inMem EXCEPT ![k] = [t \in Txs |-> "none"]]
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean, net>>

\* A server whose clean write of k was confirmed acknowledges in the decision key.
SendAck(t, k) ==
    /\ k \in clean[t] /\ k \notin ackd[t] /\ mark[t] # "absent"
    /\ Send(M("ack", t, k, "-"))
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

LandAck(t, k) ==
    /\ Take(M("ack", t, k, "-"))
    /\ ackd' = IF mark[t] # "absent" THEN [ackd EXCEPT ![t] = ackd[t] \cup {k}] ELSE ackd
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, clean>>
    /\ UNCHANGED memVars

\* Every participant acknowledged: whoever completes the set removes the
\* marker, commit or abort.  After that an absent marker is ambiguous
\* (undecided, or finished and removed), and a decision that lands late
\* creates a marker again: this is why the coordinator never reports from
\* the decision key alone (see LandResolve).
SendRemove(t) ==
    /\ mark[t] # "absent"
    /\ \/ ackd[t] = Keys
       \/ Bug = "RemoveBeforeAcks" /\ ackd[t] # {}
       \/ Bug = "RemoveOnMajority" /\ Majority(ackd[t])
    /\ Send(M("remove", t, "-", "-"))
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

LandRemove(t) ==
    /\ Take(M("remove", t, "-", "-"))
    /\ mark' = [mark EXCEPT ![t] = "absent"]
    /\ ackd' = [ackd EXCEPT ![t] = {}]
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, clean>>
    /\ UNCHANGED memVars

\* The coordinator stops for ever.  Its messages in flight stay in flight.
CrashCoordinator(t) ==
    /\ cs[t] \in {"prepare", "decide", "resolve"}
    /\ cs' = [cs EXCEPT ![t] = "crashed"]
    /\ UNCHANGED <<bal, giftVars, keyTxVars, want, belief, report, prepOk, mark, ackd, clean, net>>
    /\ UNCHANGED memVars

----------------------------------------------------------------------------
(* 2. Two-phase transaction: any other server (the concurrent writer).     *)

\* A server finds a pending t and no marker.  It writes the abort in the
\* decision key BEFORE it touches the participant.
LiftAbort(t) ==
    /\ \E k \in Keys : pend[k] = t
    /\ mark[t] = "absent"
    /\ IF Bug = "LiftWithoutAbort"
       THEN \E k \in Keys : pend[k] = t /\ Send(M("resolve", t, k, "abort"))
       ELSE Send(M("decide", t, "-", "abort"))
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

\* A server finds a pending t and a marker: it resolves by the marker.
LiftResolve(t, k) ==
    /\ pend[k] = t /\ mark[t] # "absent"
    /\ ~own[k]  \* an owned write: the lifter loaded k, so the coordinators lost it
    /\ Send(M("resolve", t, k, mark[t]))
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

\* A message is lost.
Drop(m) ==
    /\ Take(m)
    /\ UNCHANGED <<bal, giftVars, keyTxVars, coordVars, mark, ackd, clean>>
    /\ UNCHANGED memVars

----------------------------------------------------------------------------
Next ==
    \/ Merge
    \/ \E g \in Gifts :
        \/ Debit(g) \/ SendDeposit(g) \/ Ack(g)
        \/ \E ok \in BOOLEAN : LandDeposit(g, ok)
    \/ \E t \in Txs :
        \/ Begin(t) \/ PrepDone(t) \/ GiveUp(t) \/ SendDecide(t) \/ SendRemove(t)
        \/ LandRemove(t) \/ CrashCoordinator(t) \/ LiftAbort(t)
        \/ \E k \in Keys :
            \/ SendPrep(t, k) \/ SendResolve(t, k) \/ LiftResolve(t, k)
            \/ SendAck(t, k) \/ LandAck(t, k)
            \/ ApplyInMemory(t, k) \/ SaveStepsAlone(t, k) \/ SaveBelieved(t, k)
            \/ \E ok \in BOOLEAN :
                \/ LandPrep(t, k, ok) \/ OwnerSave(t, k, ok)
                \/ \E d \in {"commit", "abort"} : LandResolve(t, k, d, ok)
        \/ \E d \in {"commit", "abort"}, ok \in BOOLEAN : LandDecide(t, d, ok)
    \/ \E m \in MsgSpace : Drop(m)
    \/ \E k \in Keys : Lose(k)

Spec == Init /\ [][Next]_vars

----------------------------------------------------------------------------
(* Properties.                                                             *)

TypeOK ==
    /\ bal \in [Keys -> Int] /\ fut \in [Keys -> Int]
    /\ outbox \subseteq Gifts /\ inbox \subseteq Gifts /\ applied \in 0..NGifts
    /\ pend \in [Keys -> Txs \cup {NoTx}]
    /\ outcome \in [Keys -> [Txs -> {"none", "applied", "aborted"}]]
    /\ mark \in [Txs -> {"absent", "commit", "abort"}]
    /\ ackd \in [Txs -> SUBSET Keys]
    /\ cs \in [Txs -> {"idle", "prepare", "decide", "resolve", "crashed"}]
    /\ net \in [MsgSpace -> 0..MaxFlight]
    /\ own \in [Keys -> BOOLEAN]
    /\ inMem \in [Keys -> [Txs -> {"none", "commit", "abort"}]]

\* Value in flight: a gift debited and not yet credited, and the part of a
\* committed transaction a participant has not applied yet.
GiftsInFlight == Cardinality({g \in Gifts : (g \in outbox /\ g > applied) \/ g \in inbox})
InDoubt(k) == IF pend[k] # NoTx /\ mark[pend[k]] = "commit" THEN fut[k] - bal[k] ELSE 0

RECURSIVE SumOver(_)
SumOver(S) == IF S = {} THEN 0
              ELSE LET k == CHOOSE j \in S : TRUE IN bal[k] + InDoubt(k) + SumOver(S \ {k})

Total == SumOver(Keys) + GiftsInFlight

\* T1, T2, T3, T4.  The sum over the keys plus the value in flight is constant.
Conservation == Total = NParts * StartBal

\* T3, E2.  A credit is applied at most once per transfer id, and a
\* transaction at most once per participant.
AtMostOnce ==
    /\ \A g \in Gifts : credits[g] <= 1
    /\ \A t \in Txs, k \in Keys : applies[t][k] <= 1

\* T1.  The debit is durable before the credit exists anywhere.
DebitBeforeCredit == \A g \in Gifts : (g \in inbox \/ credits[g] > 0) => g \in started

\* T2.  A transaction applied on one participant is applied on every other,
\* or is still pending there under a commit marker: never aborted, never lost.
AllOrNothing ==
    \A t \in Txs, k \in Keys :
        outcome[k][t] = "applied" =>
            \A j \in Keys : outcome[j][t] = "applied" \/ (pend[j] = t /\ mark[t] = "commit")

\* T2, A6.  What the coordinator reports to the game is what the keys hold.
ReportMatchesKeys ==
    \A t \in Txs :
        /\ report[t] = "commit" =>
              \A k \in Keys : outcome[k][t] = "applied" \/ (pend[k] = t /\ mark[t] = "commit")
        /\ report[t] = "abort" => \A k \in Keys : outcome[k][t] # "applied"

\* T2.  A commit marker outlives every prepared participant.
MarkerOutlivesPending ==
    \A t \in Txs : (\E k \in Keys : outcome[k][t] = "applied") =>
        \A j \in Keys : pend[j] = t => mark[t] = "commit"

\* Sanity (expected to FAIL): these say the good outcomes are unreachable.
\* TLC must give a trace for each, or the model would be vacuous.
NeverTradeDone ==
    ~(\E t \in Txs : (\A k \in Keys : outcome[k][t] = "applied") /\ mark[t] = "absent" /\ report[t] = "commit")
NeverGiftDone == ~(\E g \in Gifts : credits[g] = 1 /\ g \in started /\ g \notin outbox)

\* Sanity for three keys (expected to FAIL): each says that an interleaving
\* which needs three participants is unreachable.  TLC must give a trace.
Prepared(t) == {k \in Keys : pend[k] = t}
Untouched(t) == {k \in Keys : pend[k] # t /\ outcome[k][t] = "none"}
NoResolveFor(t, k) == \A d \in {"commit", "abort"} : net[M("resolve", t, k, d)] = 0

\* The coordinator stopped with two participants prepared and one not.
NeverStopTwoOfThree ==
    ~(\E t \in Txs : cs[t] = "crashed" /\ Cardinality(Prepared(t)) = 2
                     /\ Cardinality(Untouched(t)) = 1)

\* Every participant prepared, the commit on its way, and two aborts of
\* lifters on their way too, with the decision key still empty.  Lifters are
\* not tied to a record here (any pending participant enables LiftAbort), so
\* two lifters of two records are two copies of the same abort.
NeverTwoLiftersRace ==
    ~(\E t \in Txs : /\ cs[t] = "decide" /\ want[t] = "commit" /\ mark[t] = "absent"
                     /\ Prepared(t) = Keys
                     /\ net[M("decide", t, "-", "commit")] > 0
                     /\ net[M("decide", t, "-", "abort")] = 2)

\* The coordinator stopped after its resolve reached one participant: the two
\* others are still prepared and no resolve is on its way to them.
NeverResolveOneOfThree ==
    ~(\E t \in Txs, k \in Keys :
        /\ cs[t] = "crashed" /\ outcome[k][t] = "applied"
        /\ \A j \in Keys \ {k} : pend[j] = t /\ NoResolveFor(t, j)
        /\ Cardinality(Keys) = 3)

\* A prepare is on its way to a participant never prepared while the two
\* others already hold an outcome: it lands after their resolve.
NeverLatePrepareAfterResolve ==
    ~(\E t \in Txs, k \in Keys :
        /\ k \in Untouched(t) /\ net[M("prep", t, k, "-")] > 0
        /\ \A j \in Keys \ {k} : outcome[j][t] # "none"
        /\ Cardinality(Keys) = 3)

Symm == Permutations(Txs)
=============================================================================
