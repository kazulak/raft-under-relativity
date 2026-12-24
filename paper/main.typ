// Raft and Relativity
// Build: typst compile paper/main.typ   |   live: typst watch paper/main.typ
// refs.bib is auto-exported by Better BibTeX from the Zotero collection "Raft".
// refs-update.bib holds the entries added in December 2026.

#set document(title: "Raft and Relativity: What Changes and What Does Not", author: "Tomasz Kazulak")
#set page(paper: "a4", margin: (x: 2.4cm, y: 2.6cm), numbering: "1")
#set text(font: "New Computer Modern", size: 10.5pt, lang: "en")
#set par(justify: true, leading: 0.62em, first-line-indent: 1.2em, spacing: 0.62em)
#set heading(numbering: "1.1")
#show heading: set block(above: 1.3em, below: 0.7em)
#show heading.where(level: 1): set text(size: 12pt)
#show heading.where(level: 2): set text(size: 10.5pt, style: "italic", weight: "regular")
#show figure.caption: set text(size: 9pt)
#show figure.where(kind: table): set figure.caption(position: top)
#set table(stroke: (x, y) => (top: if y <= 1 { 0.6pt } else { 0pt }, bottom: 0.6pt), inset: (x: 5pt, y: 4pt))
#show table: set text(size: 9pt)
#set table(align: left)
#set math.equation(numbering: "(1)")
#show ref: it => {
  let el = it.element
  if el != none and el.func() == math.equation {
    link(el.location(), numbering("(1)", ..counter(math.equation).at(el.location())))
  } else { it }
}
#show table: set par(justify: false)

#align(center)[
  #text(size: 16pt, weight: "bold")[Raft and Relativity:\ What Changes and What Does Not]
  #v(0.6em)
  #text(size: 11pt)[Tomasz Kazulak] \
  #text(size: 9.5pt)[Independent, AI-driven study · 24 December 2026 · not peer reviewed]
]

#v(0.6em)
#block(inset: 8pt, stroke: 0.6pt, width: 100%)[
  #set par(first-line-indent: 0em)
  #set text(size: 9.5pt)
  *This is an AI-driven study.* Claude, an AI system made by Anthropic, did the searches, the reading, the
  derivations and the writing. The author asked the question, set the scope and approved the first selection of studies in September. No person has independently checked the
  selection, the data taken from the studies or the proofs. See @sec:trust.
]

#v(0.6em)
#block(inset: (x: 1.8em))[
  #set par(first-line-indent: 0em)
  *Abstract.* Would Raft still work if its servers were far apart and moving relative to each other? For its log,
  yes: Raft's safety uses no clocks, and others have proved that it holds in relativity. The exception is an optional
  shortcut, the lease read, which trusts elapsed time on a clock. With moving servers it can return old data. Dividing
  the lease by the relativistic Doppler factor repairs it, as was already known for a similar protocol. For satellites in low Earth orbit the
  correction is about 0.5 ms on a 10 s lease, no larger than ordinary clock error. We explain this with the standard hierarchy of ordered broadcasts,
  summarise 64 related studies, and give a proof for Raft, whose steps are machine-checked.
]

= The short answer

Raft @ongaro2014a keeps a group of servers in agreement about one log of commands. It is usually explained with
servers in a data centre. Suppose instead that they are far apart and moving, so that signals take real time, clocks run at different
rates, and there is no common "now". What breaks?

+ *The log does not break.* Raft never uses a clock to decide what is safe @ongaro2014. That it stays correct under relativity
  has been proved by others @aeini2026 @jayanti2025.
+ *One optional shortcut can break.* A leader may answer reads alone while it holds a _lease_, a promise by other servers not to elect
  anyone else for some time. This compares clocks at different places, and that is what relativity affects.
+ *The repair is simple and small.* Make the lease slightly shorter (@sec:fix). Or do not use leases: Raft's other fast read, ReadIndex,
  needs no clock.

This is not a problem for today's systems. It is mainly a clean example of which guarantees depend on time and which do not.

= A map of ordering guarantees <sec:map>

Hadzilacos and Toueg describe message delivery guarantees as a small hierarchy @hadzilacos1994. It starts with reliable broadcast,
where all correct servers deliver the same messages, and adds order in two directions:
- _FIFO_, then _causal_ order: a message is delivered after the messages it may depend on.
- _Total_ order: all servers deliver the messages in the same sequence. Reliable broadcast with total order is called atomic broadcast.

Combining them gives six kinds of broadcast (@fig:map, left). In these terms Raft's log is a total order broadcast of commands.

#let cell(x, y, fill, body) = place(dx: x, dy: y, box(width: 3.15cm, height: 1.0cm, stroke: 0.6pt, fill: fill, radius: 2pt, align(center + horizon, text(size: 8.5pt, body))))
#let ok = rgb("#e3efe6")
#let bad = rgb("#f8e3d3")
#let arrow(x1, y1, x2, y2) = {
  place(line(start: (x1, y1), end: (x2, y2), stroke: 0.7pt))
  if x1 == x2 { place(polygon(fill: black, (x2, y2), (x2 - 0.07cm, y2 - 0.16cm), (x2 + 0.07cm, y2 - 0.16cm))) }
  else { place(polygon(fill: black, (x2, y2), (x2 - 0.16cm, y2 - 0.07cm), (x2 - 0.16cm, y2 + 0.07cm))) }
}
#let lab(x, y, body) = place(dx: x, dy: y, text(size: 7.5pt, fill: gray.darken(40%), body))
#figure(
  box(width: 15.6cm, height: 6.1cm, {
    lab(0cm, 0cm)[*Order only.* Same for every observer]
    lab(10.6cm, 0cm)[*Order and time.* Depends on the observer]
    cell(0cm, 0.6cm, ok)[Reliable]
    cell(0cm, 2.6cm, ok)[FIFO]
    cell(0cm, 4.6cm, ok)[Causal]
    cell(5.0cm, 0.6cm, ok)[Atomic]
    cell(5.0cm, 2.6cm, ok)[FIFO atomic]
    cell(5.0cm, 4.6cm, ok)[Causal atomic]
    for y in (1.1cm, 3.1cm, 5.1cm) { arrow(3.15cm, y, 5.0cm, y) }
    for x in (1.575cm, 6.575cm) { arrow(x, 1.6cm, x, 2.6cm); arrow(x, 3.6cm, x, 4.6cm) }
    for y in (0.72cm, 2.72cm, 4.72cm) { lab(3.35cm, y)[total order] }
    for x in (1.7cm, 6.7cm) { lab(x, 1.95cm)[FIFO order]; lab(x, 3.95cm)[causal order] }
    place(line(start: (9.2cm, 0cm), end: (9.2cm, 5.8cm), stroke: (thickness: 0.6pt, dash: "dashed")))
    let wide(y, body) = place(dx: 10.6cm, dy: y, box(width: 5.0cm, height: 1.4cm, stroke: 0.6pt, fill: bad, radius: 2pt, inset: 4pt, align(center + horizon, text(size: 8.5pt, body))))
    wide(0.6cm)[*Real-time order*\ "A ended before B began"]
    wide(2.4cm)[*Bounded delivery time*\ "delivered within Δ"]
    wide(4.2cm)[*Timed promises*\ "my lease has not expired"]
  }),
  placement: auto,
  caption: [Left: the six broadcasts and their relations, redrawn after Figure 1 of Hadzilacos and Toueg @hadzilacos1994. An arrow adds one property. Right: guarantees that also mention time. The split by observer is ours.],
) <fig:map>

*Relativity changes nothing on the left.* Every box and every arrow stays, because none of these definitions mentions time (@tab:map).

#figure(
  table(columns: (auto, 1fr, 1.25fr),
    table.header[Property][What it compares][Under relativity],
    [FIFO], [Two events at one sender], [Same. All observers agree on the order of events at one place],
    [Causal], [Events linked by a chain of messages], [Same. No message outruns light, so all observers agree on this order],
    [Total], [The delivery sequences of the servers], [Same. The sequence is _chosen_ by the protocol. It need not say what "really" happened first],
    [Real-time order], [The end of one operation and the start of another, anywhere], [*Changes.* If no signal can link the two events, observers disagree about their order],
    [Bounded delivery time, leases], [Readings of clocks at different places], [*Changes.* Clocks run at different rates, and comparing them needs a convention],
  ),
  placement: auto,
  caption: [What each guarantee compares, and whether observers can disagree about it.],
) <tab:map>

The right side appears in the same report. A _timed_ broadcast must deliver within a time Δ, measured either in real time, "as measured by an external observer", or by local clocks
@hadzilacos1994. Relativity has no single external observer, so a real-time bound must say whose time it means. Linearizability, the usual
standard for reads and writes, needs real-time order too, and thereby assumes a global clock @gilbert2014.

*What real-time order becomes.* "A ended before B began" keeps a meaning for all observers only if a signal could travel from the end of A to the beginning of B.
So time, as a third direction, folds back into the first: real-time order becomes causal order again, now counting every signal that physics allows and not only the protocol's own messages. If light were infinitely fast, the ordinary notion
would return. How strictly to read this is a choice, and the difference matters below:
- _Weak:_ the result must not contradict anything that a signal could reveal.
- _Strict:_ one order of operations must be acceptable to every observer, however they move. This is called R3 @gilbert2014.

*Solving it still needs timeouts.* Atomic broadcast is equivalent to consensus under crash failures wherever reliable broadcast is possible @hadzilacos1994, and neither can be guaranteed in a fully
asynchronous system @fischer1985. Raft therefore uses timeouts to make progress, though not for safety. We expect relativity to affect progress only through longer delays
and different clock rates; no study we read proves this. A server that flies away forever looks like a server behind a broken link.

= Why the log is safe

An asynchronous protocol must tolerate any message delay. Relativity only restricts which delays can occur, so it adds no new executions. Jayanti proves
a general form of this: an algorithm without clocks satisfies a property in the classical sense exactly when it does so for every observer @jayanti2025. Aeini and Golab
prove for Raft that operations through the log meet the strict standard, with the leader's log as the one order that all observers accept @aeini2026.

So Raft's log gets the strongest version for free. The reason is simple: an operation enters the log only through messages, and messages respect the speed of light.

= Where time gets in: lease reads <sec:leases>

Reading through the log is slow. Raft has two faster ways @ongaro2014:
- _ReadIndex:_ the leader asks a majority "am I still the leader?" and then answers. This costs one round trip and uses no clock.
- _Lease read:_ the leader sends a heartbeat. The servers that answer promise not to elect anyone else for a time $T$. Until then the leader answers reads alone.

A lease turns "$T$ has not passed on my clock" into "nobody else has been elected over there". That compares distant events. Some assumption about time is unavoidable here: without one, no
fault-tolerant linearizable store can have local reads at all @katsarakis2025.

With moving servers a lease read can go wrong in two different ways (@fig:stale).

#let sc = 2.75cm
#let P(ox, x, t) = (ox + x * sc, 4.3cm - t * sc)
#let seg(ox, a, b, st) = place(line(start: P(ox, ..a), end: P(ox, ..b), stroke: st))
#let mark(ox, x, t, c) = { let p = P(ox, x, t); place(dx: p.at(0) - 0.07cm, dy: p.at(1) - 0.07cm, circle(radius: 0.07cm, fill: c)) }
#let note(ox, x, t, body, dx: 0.15cm, dy: -0.13cm) = { let p = P(ox, x, t); place(dx: p.at(0) + dx, dy: p.at(1) + dy, text(size: 7.8pt, body)) }
#let red = rgb("#b5441a")
#let blue = rgb("#24598f")
#figure(
  box(width: 15.6cm, height: 5.0cm, {
    // (a) voter recedes at 0.5c; leader at rest
    let o = 2.6cm
    seg(o, (0, 0), (0, 1.4), 1.2pt + blue)
    seg(o, (0, 0), (0.7, 1.4), 1.2pt + gray.darken(20%))
    seg(o, (0, 0.577), (0, 1.0), 3.5pt + red.lighten(45%))
    seg(o, (0, 0.577), (0.577, 1.155), (paint: rgb("#a07800"), thickness: 0.9pt, dash: "dashed"))
    mark(o, 0, 0, black); mark(o, 0, 0.577, blue); mark(o, 0, 1.0, red); mark(o, 0.577, 1.155, black)
    note(o, 0, 0, [heartbeat], dx: 0.2cm, dy: 0.0cm)
    note(o, 0, 0.577, align(right)[safe until $T\/k$], dx: -2.1cm)
    note(o, 0, 1.0, align(right)[classical limit $T$], dx: -2.5cm)
    note(o, 0.577, 1.155, [voter's promise ends])
    note(o, 0.29, 0.866, [light], dx: -0.55cm, dy: -0.35cm)
    note(o, 0, 1.4, [leader], dx: -0.4cm, dy: -0.4cm)
    note(o, 0.7, 1.4, [voter, 0.5$c$], dx: -0.3cm, dy: -0.4cm)
    place(dx: 0cm, dy: 4.65cm, text(size: 8.5pt)[*(a)* The voter flies away])
    // (b) twin: leader out and back at 0.6c
    let q = 10.0cm
    seg(q, (0, 0), (0, 1.4), 1.2pt + gray.darken(20%))
    seg(q, (0, 0), (0.375, 0.625), 1.2pt + blue)
    seg(q, (0.375, 0.625), (0, 1.25), 1.2pt + blue)
    mark(q, 0, 0, black); mark(q, 0, 1.0, black); mark(q, 0, 1.25, red)
    note(q, 0, 0, [heartbeat], dx: 0.2cm, dy: 0.0cm)
    note(q, 0, 1.0, [promise ends after $T$,\ new leader writes], dx: -3.1cm, dy: -0.25cm)
    note(q, 0, 1.25, [leader returns after $1.25 T$; its own\ clock shows only $T$: it serves old data], dx: 0.25cm, dy: -0.42cm)
    note(q, 0.375, 0.625, [leader, 0.6$c$])
    note(q, 0, 1.4, [voter], dx: -0.35cm, dy: -0.4cm)
    place(dx: 9.0cm, dy: 4.65cm, text(size: 8.5pt)[*(b)* The leader flies out and back])
  }),
  caption: [Time runs upwards, distance to the right, and light travels at 45°. (a) A read in the red part of the leader's line is fresh for some observers and stale for others. (b) The twin paradox: the read is stale for everyone.],
) <fig:stale>

+ *Stale for some observers.* If the servers move apart, the leader may read after another observer would say that the promise has ended and a new write has completed. No signal can prove the read
  wrong, so the weak standard holds. The strict one fails.
+ *Stale for everyone.* If the leader flies out and comes back, less time has passed on its clock than for the servers that stayed. Its lease looks valid, but a new leader has already written. This breaks even the weak standard.

== The repair <sec:fix>

The condition that makes lease reads strictly correct has one line: *a read must happen early enough that a signal from it could still reach each voter before that voter's promise ends.*
It mentions no clock synchronisation and no observer. @sec:lease states it precisely, with a proof.

On the leader's clock, this means dividing the lease by the Doppler factor
#math.equation(block: true, numbering: none, $#[lease] <= T / k(beta), quad k(beta) = sqrt((1 + beta) / (1 - beta)),$)
where $beta$ is the highest speed of a voter relative to a leader that does not accelerate, as a fraction of the speed of light. Trencséni published this factor earlier, for the protocol PaxosLease @trencseni2026b. If the leader accelerates, a
second factor for its own speed is needed. Clock error and gravity add further factors, which Appendix A gives.

For the weak standard alone, a leader that does not accelerate needs no correction, and one that does needs only the time-dilation factor $sqrt(1 - beta^2)$.

== How large is it?

#figure(
  table(columns: (1fr, auto, auto),
    table.header[Effect][Relative size][On a 10 s lease],
    [Doppler factor, two satellites in low Earth orbit meeting head-on], [$5 times 10^(-5)$], [0.5 ms],
    [Time dilation in low Earth orbit], [$3 times 10^(-10)$], [3 ns],
    [GPS satellite clock against the ground (gravity and speed)], [$4.5 times 10^(-10)$ @ashby2003], [4.5 ns],
    [Ordinary quartz clock error], [$10^(-5)$ to $10^(-4)$ (general knowledge)], [0.1 to 1 ms],
    [Clock error that Spanner allows for], [$2 times 10^(-4)$ @corbett2013], [2 ms],
  ),
  caption: [Relativistic effects next to ordinary clock error. Values without a citation are our estimates.],
) <tab:magnitudes>

The largest relativistic effect is about the size of the error of a cheap clock. A lease design that already leaves a margin for clock error can include it by making that margin slightly larger.

= What the literature says

We looked at 64 studies (Appendices B and C). In short:

- *Clocks matter for safety in one place.* In the Raft thesis, timeouts affect only whether the system makes progress. The lease is the exception, and the thesis advises against it unless
  performance requires it @ongaro2014.
- *Networks are the bigger practical risk.* In one experiment with a few failed links in a connected network, plain Raft had a leader for only 42% of the time @zhang2017. Partial partitions can
  cause repeated elections or block progress, and the usual extensions help in some cases and not in others @jensen2021 @ng2023 @liang2024. Implementations have also served stale reads during partitions @alquraan2018.
- *Lease designs almost always assume a common time.* They bound either how fast clocks drift or how far apart they are (@tab:clocks), and then compare distant events on one time axis.
- *Relativity meets leases in one study*, for PaxosLease with servers that do not accelerate @trencseni2026b. We found none about Raft's leases, and none about leases with acceleration or gravity. Scopus and Web of Science were not searched, so such work may exist.
- *Simulations can mislead.* In one study, 15 of 20 runs of a consensus protocol were unstable with one way of advancing simulated time, and none with another @sony2026.

We did not find the hierarchy of @sec:map combined with relativity, but we made only three searches for that. The idea is close to earlier work that orders events by light cones
@lamport1986 @mattern1992 @almeida2024 @landers2026, and we do not present it as new.

= How far to trust this <sec:trust>

- *One AI system did almost everything*: it chose the search terms, selected and read the studies, derived the proofs and wrote the text. A second session of the same system reviewed the work and found real errors, which were
  corrected. That is not peer review.
- *The proofs are checked, the assumptions are not.* Lean confirms that the conclusions follow from the stated assumptions about Raft. A person still has to judge whether those assumptions describe Raft.
- *The gap was suspected before the search*, so the search was aimed at it. An earlier version reported that nobody had studied leases in relativity; a study had appeared four days before we repeated that claim.
- *Reading was uneven.* 28 of the 64 studies were read only in part, and for 34 the depth was not recorded. Twelve studies that might belong could not be obtained.
- *The blind check by a person*, planned for 20 records, has not been done.

The full account of who did what, the search method and the corrections is in the repository (`review/method-and-ai-use.md`).

= Open questions

+ Can the assumptions about Raft be derived from a machine-checked model of the protocol, such as the one in Coq @woos2016?
+ What is the best lease when the paths are known in advance, as for satellites?
+ Do leases held by followers or by quorums @moraru2014 @hu2026bodega follow the same rule?

#counter(heading).update(0)
#set heading(numbering: (..n) => if n.pos().len() == 1 { "Appendix " + numbering("A", ..n) } else { numbering("A.1", ..n) })
#show heading.where(level: 1): set heading(supplement: none)
#show heading.where(level: 1): it => if it.numbering == none { it } else {
  block(above: 1.3em, below: 0.7em, text(size: 12pt, weight: "bold")[#counter(heading).display(it.numbering): #it.body])
}

= The lease condition, precisely <sec:lease>

The AI system derived this appendix, and no person has reviewed it. The causal form of the condition and the factor $k$ follow
the PaxosLease result @trencseni2026b. Added here are Raft, linearizability of whole histories, ReadIndex reads, accelerating servers and static gravity.
We found no earlier statement of those cases and claim no priority. The physics is standard.

*Notation.* Write $p prec.eq q$ if $p = q$ or a signal from event $p$ can reach event $q$, and assume that $prec.eq$ is a
partial order. For an operation $o$, $"inv"(o)$ and $"resp"(o)$ are its invocation and response events. Following Aeini and Golab @aeini2026,
a history is R2-linearizable if it is linearizable under every total order of events that refines $prec.eq$, and R3-linearizable if
one linearization serves for all of them. We also use a weaker property, which appears to be the condition R0 of Gilbert and Golab @gilbert2014; we could not compare the definitions word by word, because the full text, read in September, was not available to us in December. A history is _causally linearizable_ if some legal sequential order of its operations contains every
completed one and places $o$ before $o'$ whenever $"resp"(o) prec.eq "inv"(o')$ and the two events differ. Such an order contradicts nothing that a signal could reveal, but observers who rely on their own
simultaneity may disagree with it.

*Assumptions.* Histories are finite.
/ H1: Raft's log rules hold, faults are crashes, membership is fixed, and leadership is not transferred while a lease may be held. Every client operation is in the committed log at most once, so retried commands must be filtered.
/ H2: To serve a read, a leader $L$ of term $tau$ looks up its commit index at an event $D$, while it is leader and after it has committed an entry of term $tau$. At a later event $D'$ on its worldline, still as leader, it queries a state machine that has applied at least the entries committed at $D$ and at most those committed at $D'$. Then $"inv" prec.eq D prec.eq D' prec.eq "resp"$. The read relies on one round of heartbeats, which $L$ starts at $A$ and which a majority $Q$, counting $L$, acknowledges in term $tau$. A _lease read_ has its clock check at $D$, after the acknowledgements. A _ReadIndex read_ has $D prec.eq A$ and is answered after the acknowledgements. $A$, $Q$ and the events $B_V$ and $C_V$ below belong to one read.
/ H3: Let $V in Q$ be a voter other than $L$ and $B_V$ the event at which it acknowledges the round. $V$ has not voted in a later term before $B_V$. For lease reads, $V$ also neither starts an election nor grants a vote in a later term before the event $C_V$ at which its own clock has advanced by $T$ since $B_V$. A restart does not shorten this wait. If $V$ crashes, its clock is taken to keep running, so $C_V$ is defined.

The first part of H3 is how Raft handles terms. The second is the rule by which servers ignore vote requests within the minimum election timeout of hearing from a leader @ongaro2014.
Without that rule the usual lease argument already fails in Newtonian time. The restart clause is ours: we found nothing in the thesis about a voter that restarts and forgets when it last
heard from a leader, and if it may vote at once, the lease fails too.

*Theorem 1.* Assume H1 to H3. If every lease read satisfies
$ D prec.eq C_V quad "for every" V in Q without {L}, $ <eq:causal>
then every history of log operations, lease reads and ReadIndex reads is R3-linearizable.

_Proof._ Drop pending reads and pending operations whose entries are never committed. Let $S$ list the logged operations in log
order, and insert each read after the last entry applied at its event $D'$. By H2 that
entry has the term of the serving leader, since log terms do not decrease and the leader's log
has no later term. So reads served by different leaders fall at different positions, in term order. Reads at the
same position have the same leader and are listed in the order of their events $D$. $S$ is a
legal sequential history. It suffices to show that
$ "if" o_2 "precedes" o_1 "in" S, "then" "inv"(o_2) prec.eq "resp"(o_1), $ <eq:dagger>
because then no total order refining $prec.eq$ places $"resp"(o_1)$ before $"inv"(o_2)$, and $S$ is a linearization for all of them.

We first show the _gate_: if a read is served in term $tau$ with lookup $D$, and $K$ is an event at which a leader of a later term $sigma$ has committed an entry of term $sigma$, then $D prec.eq K$.
The majority that elected this leader shares a server $V$ with $Q$. If $V = L$, it voted after leaving term $tau$, hence after $D$. Otherwise its vote came after $B_V$, and for a lease read not before $C_V$.
So $D prec.eq C_V prec.eq K$ by @eq:causal for a lease read, and $D prec.eq A prec.eq B_V prec.eq K$ for a ReadIndex read.

+ _Both logged._ The server that responds to $o_1$ has applied $o_1$'s entry, so its log contains $o_2$'s entry at a lower index. Hence $"inv"(o_2) prec.eq "resp"(o_1)$. This case is the known result for Raft without leases @aeini2026.
+ _$o_2$ logged, $o_1$ a read._ The entry of $o_2$ was applied at $D'_1$, so $"inv"(o_2) prec.eq D'_1 prec.eq "resp"(o_1)$.
+ _$o_2$ a read with lookup $D_2$ in term $tau_2$, $o_1$ logged._ The response to $o_1$ causally follows an event $K$ at which a leader of some term $sigma$ had committed $o_1$'s entry, and with it an entry of term $sigma$, since leaders commit only by counting entries of their own term. If $sigma < tau_2$, Leader Completeness puts $o_1$'s entry before every entry of term $tau_2$, so $o_2$ saw it, contrary to its position. If $sigma = tau_2$, then $K$ is on the same worldline as $D_2$ and, since the entry was not committed at $D_2$, $D_2 prec.eq K$. If $sigma > tau_2$, the gate gives $D_2 prec.eq K$. So $"inv"(o_2) prec.eq D_2 prec.eq K prec.eq "resp"(o_1)$.
+ _Both reads._ If both were served in the same term, $D_2 prec.eq D'_1$ because its commit index does not decrease. Otherwise $tau_2 < tau_1$, and the gate gives $D_2 prec.eq D_1 prec.eq D'_1$. #h(1fr) $square$

The proof uses condition @eq:causal only through the gate. Any other way of enforcing the gate serves as well. In LeaseGuard, for example, voters withhold nothing. Instead a new leader waits, before it
commits, until its last entry of any earlier term is old enough @davis2025. In the form with local timers, let $A$ be the event at which the old leader creates the entry that starts its lease, $B$ the receipt of that entry or a later one by the new leader, and $C$ the end of the wait. If a restart does not shorten the wait, the timer rule below applies. LeaseGuard's
inherited lease reads are not covered, because a leader serves them before it has committed in its own term.

Condition @eq:causal mentions no frame and no clock synchronisation, and Theorem 1 holds for any partial order of events, so also in curved spacetime. In a cluster of three where $Q$ consists of $L$ and one other voter, the condition cannot be weakened without further assumptions:
for any events $B prec.eq C$ and $B prec.eq D$ with $D prec.eq.not C$ there is an execution with these events that satisfies H1 to H3 and is not R2-linearizable. In general less can suffice: the proof only needs every majority to contain $L$ or a voter of $Q$ that satisfies @eq:causal. With two servers no condition is needed, because every later leader needs the vote of $L$. What depends on
the geometry is the timer rule that enforces the condition.

*Proposition 2 (a timer rule).* Consider a static spacetime, in which the metric is $d s^2 = -N^2 d t^2 + d ell^2$ with $N > 0$ and $ell$ independent of the time coordinate $t$, and $c = 1$; flat spacetime in any inertial frame is the case $N = 1$. Assume that every signal between the events considered stays where the metric has this form. Let $L$ move from $A$ to $D$ with speed at most $beta_L$ and $V$ from
$B_V$ to $C_V$ with speed at most $beta_V$, both below 1, measured by static observers, and with any acceleration. Let $N >= N_L$ along the path of $L$ and $N <= N_V$ along the path of $V$. Let every clock's rate
relative to its proper time lie in $[1 - rho, 1 + rho]$ with $0 <= rho < 1$. If $L$ serves lease reads only while its own clock has advanced by less than $T'$ since $A$, and
$ T' <= frac(1 - rho, 1 + rho) dot frac(N_L, N_V) dot frac(T, k(beta_L) k(beta_V)), quad k(beta) = sqrt(frac(1 + beta, 1 - beta)), $ <eq:rule>
then condition @eq:causal holds.

_Proof._ Measure distances $d$ by the travel time of light, so that $p prec.eq q$ implies $d(p, q) <= t_q - t_p$, and $d(p, q) < t_q - t_p$ implies $p prec.eq q$. On a path with speed $w$, the clock's proper time is $d tau = N sqrt(1 - w^2) d t$ and the distance covered is at most $w d t$. Let
$S = (t_D - t_A) + d(A, D)$. Since $(1 + w) d t = k(w) d tau \/ N$, we have $S < k(beta_L) T' \/ (N_L (1 - rho))$. Let $G = (t_C - t_B) - d(B, C)$. Since $(1 - w) d t = d tau \/ (k(w) N)$, we have $G >= T \/ (N_V (1 + rho) k(beta_V))$.
By @eq:rule, $S < G$. With $d(A, B) <= t_B - t_A$ and the triangle inequality, $d(D, C) <= d(D, A) + d(A, B) + d(B, C) <= (t_C - t_D) + S - G < t_C - t_D$. #h(1fr) $square$

For an inertial leader in flat spacetime take its rest frame: $beta_L = 0$, and the usual bound is divided by $k(beta)$ for voters with speed at most $beta$ relative to the leader. The two factors combine like velocities, $k(a) k(b) = k((a + b)\/(1 + a b))$.

*Proposition 3 (a milder rule, and the limits of both rules in flat spacetime).*
+ In the setting of Proposition 2, for voters of any speed below that of light, if $ T' <= frac(1 - rho, 1 + rho) dot frac(N_L, N_V) dot T sqrt(1 - beta_L^2), $ <eq:mild> then no lease read has any $C_V$ in its causal past. If, in addition, every ReadIndex lookup strictly precedes the acknowledgements it relies on, the history is causally linearizable. For an inertial leader in flat spacetime this is the classical rule.
+ Take flat spacetime and three servers. For all $beta_L, beta_V, rho in [0, 1)$ and every $T'$ above the limit in @eq:rule, some execution satisfies H1 to H3 with these speeds, clock errors and lease $T'$ and is not R2-linearizable. In particular, with ideal clocks the classical rule $T' = T$ does not give R2 when the voters recede from the leader at any speed.
+ Take flat spacetime and three servers. If the leader may fly out and back at speed $beta_L$ while the voter rests, then for every $T'$ above the limit in @eq:mild some execution satisfies H1 to H3 and is not causally linearizable: a read is stale for every observer. For ideal clocks and $beta_L > 0$ this includes $T' = T$.

_Proof._ (1) By the clock bounds, $t_D - t_A < T' \/ (N_L (1 - rho) sqrt(1 - beta_L^2)) <= T \/ (N_V (1 + rho)) <= t_C - t_B$. Since $t_A <= t_B$, $t_D < t_C$, so $C_V prec.eq.not D$. The argument for the gate now shows that no $K$ of a later
leader lies in the causal past of $D$, and the four cases show that $S$ never places $o_2$ before $o_1$ when $"resp"(o_1) prec.eq "inv"(o_2)$ and the events differ.
For (2) and (3) take ideal clocks first. (2) Take three servers $L$, $V$ and $W$ at one place, where $L$ starts a round and $V$ acknowledges it at once. $W$ misses the round; it has every entry, and its own election timeout has passed, so it keeps asking for votes. $L$ then leaves at speed $beta_L$, and $V$ and $W$ together at speed $beta_V$ in the opposite direction. At $C_V$, $V$ votes for $W$, which
commits a write and responds. $L$ serves a read at a time between $T\/(k(beta_L) k(beta_V))$ and $T'$, to a client beside it, and returns the old value. For this geometry the bounds in the proof of Proposition 2 are equalities, so $D prec.eq.not C_V$. Some total order refining $prec.eq$ therefore places the completed write before the read.
(3) Use the same servers, with $V$ and $W$ at rest and $L$ returning to them at the moment of the read. The read comes $T'' \/ sqrt(1 - beta_L^2) > T$ after the round for some $T'' < T'$ on the leader's clock, hence after the write has completed at the same place. With clock error, let the voter's clock run at rate $1 + rho$ and the leader's at $1 - rho$. This replaces $T$ by $T\/(1 + rho)$ and $T'$ by $T'\/(1 - rho)$. #h(1fr) $square$

*Limits.* Proposition 2 needs known bounds on speed and on $N$, and covers static spacetimes only, not a rotating or changing gravitational field. The limits were shown to be tight for three servers in flat spacetime, in the worst case that the
bounds allow. They are not claimed to be tight for a known trajectory or with gravity.

*Checks.*
- _Lean._ Theorem 1, the remarks on weakening its condition, and Propositions 2 and 3 are formalised in Lean 4 with Mathlib (`proofs/`). The build fails if a proof is incomplete or uses an axiom beyond Lean's three standard ones.
  H1 to H3 are taken as assumptions, including standard results such as Leader Completeness. Static spacetime enters as a metric space of travel times with bounds on speed and clock rate, not as a Lorentzian manifold. The executions in
  Proposition 3 are lists of events; they do not include each server's log.
- _Numbers._ `analysis/lease_condition.py` tried 100,000 random configurations for each of six checks of Propositions 2 and 3, with ideal clocks, and found no violation. It rejected all seven conditions that were wrong on purpose. It does not test Theorem 1 or gravity.
- _Simulation._ In a small Raft simulator (`sim/`), the longest lease without a bad read lay within $0.006 T$ of $T\/k$ and of $T sqrt(1 - beta^2)$ at all ten speeds from 0 to $0.9 c$. The simulator's tests noticed 23 of 24 faults planted in its code; the last does not change what the protocol does.

= The studies <sec:studies>

#figure(
  table(columns: (1.1fr, 2fr, 1fr),
    table.header[Model][What is analysed][Studies],
    [Asynchronous; loss, duplication, reordering], [Safety of the time-free core: TLA+ specification with hand proof; machine-checked proof in Coq; model checking and trace validation of a Raft variant; safety checks on simulation traces; Raft variants that save message rounds while loss is low], [@ongaro2014 @ongaro2014a @woos2016 @howard2025 @howard2015 @castiglia2020],
    [Partially synchronous], [Liveness of leader election under the timing requirement that broadcast time be much less than the election timeout; election latency on LAN and simulated WAN; sensitivity to simulated time; leader election for Paxos when no link is always timely, but one process can always reach some majority in time], [@ongaro2014 @ongaro2014a @howard2015 @howard2014 @sony2026 @malkhi2005],
    [Partial and asymmetric connectivity], [Repeated elections and livelock under partial partitions; effect of PreVote, CheckQuorum and failure-detector design; real-world partition failures; elections caused by failed links rather than failed leaders], [@zhang2017 @choumas2023 @jensen2021 @ng2023 @liang2024 @howard2014 @howard2025 @alquraan2018],
    [Unreliable or mixed channels], [Which channel failures consensus can tolerate; tight connectivity bounds; graphs mixing synchronous, partially synchronous and asynchronous links], [@naser-pastoriza2023 @naser-pastoriza2025 @giridharan2024],
    [Probabilistic loss and delay], [Split probability, response time, availability and reliability as functions of loss rate, failure rates and timeouts], [@huang2018 @li2023 @li2026 @sakic2019],
    [Variable wide-area delay], [Adaptive or learned election timeouts; leader placement; randomised protocols whose liveness does not rest on timeouts], [@shiozaki2025 @wang2025 @wang2026 @tennage2023 @tennage2025],
    [Wireless, edge, space], [Raft variants and evaluations over vehicular, millimetre-wave, edge and satellite links; quorum design over light-time Earth–Moon–Mars delays], [@hu2026 @luo2023 @jeffery2023 @li2026a @mason2026],
    [Bounded clock rates or synchronised clocks], [Safety of leases and local reads; clocks used for speed or ordering only; impossibility of local reads without timing assumptions], [@katsarakis2025 @thiessen2025 @davis2025 @trach2021 @kettaneh2026 @corbett2013 @moraru2014 @hu2026bodega @sharma2023 @bi2022 @vanrenesse2011 @hupfeld2008 @kolbeck2011 @trencseni2012 @trencseni2026a @geng2022 @roohitavaf2018],
    [Relativistic spacetime], [Relativistic linearizability of Raft under physical causality; transfer of asynchronous correctness to relativistic executions; lease exclusion for PaxosLease], [@aeini2026 @jayanti2025 @trencseni2026b],
  ),
  caption: [Communication models under which Raft and equivalent protocols have been analysed.],
) <tab:models>

#figure(
  table(columns: (auto, 1fr, 1fr),
    table.header[Study][Assumption about clocks][How distant events are compared],
    [Raft thesis @ongaro2014], [Bounded relative drift], [Common time, implicit],
    [Paxos Quorum Leases @moraru2014, Bodega @hu2026bodega], [Bounded relative drift], [Order of messages, then a common time, implicit],
    [PaxosLease @trencseni2012 @trencseni2026a], [Rate within $1 plus.minus rho$ of real time; the 2012 text states no bound in the passages read], [Real time],
    [T-Lease @trach2021], [Bounded drift rate], [Global "now" in the model],
    [Thiessen and others @thiessen2025], [Bounded drift], [Real time],
    [Nerio @vanrenesse2011], [Two variants: rate within $1 plus.minus rho$ of real time; bounded difference], [Real time],
    [FaTLease @hupfeld2008, Flease @kolbeck2011, Bi and others @bi2022], [Bounded difference between any two clocks], [Global or real time],
    [Spanner @corbett2013, Grove @sharma2023], [Interval that contains the true time], [Absolute or global time],
    [LeaseGuard @davis2025], [Interval that contains the true time; bounded drift suffices except for inherited leases], [True time],
    [CockroachDB @kettaneh2026], [Monotonic clocks, timestamps on messages], [Timestamps; real time delegated],
    [Relativistic PaxosLease @trencseni2026b], [Bounded rate against proper time], [Causal order],
  ),
  caption: [What lease designs assume about clocks, and the time in which their safety argument compares events at different nodes. "Implicit" is our reading: the text compares such events without naming a common time.],
) <tab:clocks>

*Other studies.* Relativistic versions of linearizability form a hierarchy from R0 to R3 @gilbert2014. Lamport's early formalism already allowed events in spacetime @lamport1986. Mattern compared vector time with light cones @mattern1989 @mattern1992, and
Matherat and Jaekel compared asynchronous circuits with relativistic causality @matherat2003 @matherat2011. Almeida and Landers and Kramer discuss consistency models with light cones @almeida2024 @landers2026.
Engineering studies quantify clocks and latency for moving or distant nodes, without a coordination protocol @messerschmitt2017 @ashby2003 @messerschmitt2023 @salimnejad2024.

= How the survey was done <sec:method>

The survey asked under which communication models Raft has been analysed, where it depends on time, what is known about distributed computing in relativity, and whether the two have met. It
is a structured survey, not a full systematic review. It follows the reporting logic of PRISMA 2020 @page2021 and uses citation chasing @wohlin2014.

Searches ran in September and December 2026: general web search, arXiv, OpenAlex, alphaXiv, Crossref (for ACM and IEEE publications), and citation chasing with Litmaps, OpenAlex and Semantic Scholar. Included were studies in English that
make a technical contribution, have an explicit communication, timing or clock model at their centre, and concern Raft or protocols like it, computation in relativistic spacetime, or physical timekeeping in distributed systems. @tab:flow gives the
numbers. The exact queries, failed sources and decisions are in `review/`.

#figure(
  table(columns: (1fr, auto), align: (left, right),
    table.header[Stage][Records],
    [*September 2026*], [],
    [Targeted searches (first pass): retained], [34],
    [Backward citation chasing (first pass)], [19],
    [#h(1em) tagged background, not screened], [12],
    [Forward snowballing via Litmaps: citing records (8 seeds)], [56],
    [#h(1em) duplicates and versions merged], [17],
    [#h(1em) already identified], [5],
    [Additional backward chasing (3 reference lists)], [13],
    [#h(1em) tagged background, not screened], [2],
    [Additional forward chasing (2 seeds, OpenAlex and Semantic Scholar)], [20],
    [#h(1em) duplicates and versions merged], [3],
    [Studies screened on title and abstract], [103],
    [#h(1em) excluded], [56],
    [Full texts sought], [47],
    [#h(1em) not retrievable], [5],
    [#h(1em) excluded at full text], [1],
    [Studies included in September], [41],
    [*December 2026 update*], [],
    [Records after merging (databases 218, alphaXiv 15, citation chasing 32, Crossref 353, web leads 4, follow-up 26)], [648],
    [#h(1em) already screened in September], [13],
    [#h(1em) excluded on title], [515],
    [#h(1em) excluded on title and abstract], [81],
    [Full texts sought], [39],
    [#h(1em) not retrievable], [7],
    [#h(1em) excluded at full text], [10],
    [Included from the update], [22],
    [Reclassified from background to study and included], [1],
    [*Studies included in total*], [*64*],
  ),
  caption: [Study selection. Counts for the first search pass come from its log; the others are computed from `review/studies.csv` and `review/update-2026-12-23.csv`.],
) <tab:flow>

#bibliography(("refs.bib", "refs-update.bib"), style: "ieee", title: "References")
