// Raft under physical communication models: a structured literature survey
// Build: typst compile paper/main.typ   |   live: typst watch paper/main.typ
// refs.bib is auto-exported by Better BibTeX from the Zotero collection "Raft".
// refs-update.bib holds the entries added in the December 2026 revision.

#set document(title: "Raft under Physical Communication Models", author: "Tomasz Kazulak")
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
  #text(size: 16pt, weight: "bold")[Raft under Physical Communication Models:\ What Relativity Changes, and What It Does Not]
  #v(0.6em)
  #text(size: 11pt)[Tomasz Kazulak] \
  #text(size: 9.5pt)[Independent, AI-driven study]
  #v(0.3em)
  #text(size: 9pt, fill: gray.darken(30%))[Structured literature survey · revised 23 December 2026 · not peer reviewed]
]

#v(0.6em)
#block(inset: 8pt, stroke: 0.6pt, width: 100%)[
  #set par(first-line-indent: 0em)
  #set text(size: 9.5pt)
  *This is an AI-driven study.* Claude, an AI system made by Anthropic, proposed the research
  questions, ran the searches, screened the records, extracted the data, derived the results of
  @sec:lease and wrote the text. The author posed the motivating question, set the scope, supplied
  some full texts and approved the September 2026 screening decisions. The author has not yet
  reviewed the December 2026 update. No second human has checked the screening, the extraction or
  the proofs. Details are in @sec:ai.
]

#v(0.8em)
#block(inset: (x: 1.8em))[
  #set par(first-line-indent: 0em)
  #text(weight: "bold")[Abstract.]
  Consensus protocols such as Raft are specified against abstract communication
  models. Physical systems add constraints those models do not name: a finite
  signal speed, clocks that measure proper time, and no observer-independent
  simultaneity. This AI-driven survey covers 61 studies, found by targeted searches, a
  database update and citation chasing, and asks what is known about Raft under
  non-ideal and physically grounded models. The studies support three findings.
  First, the safety of Raft's replicated log depends on no timing assumption and
  has been proved to survive relativistic causality. Second, the literature on Raft
  under loss, partitions and variable delay mostly concerns liveness and
  performance. Third, clock-based leases are the exception: their safety depends on
  elapsed time, and the lease studies state that assumption in four different ways, almost
  always against a common reference time. One study, published in October 2026, analyses
  a lease protocol (PaxosLease) in special relativity for inertial participants. We
  found no study of Raft's leader lease or of lease-based reads in relativistic
  spacetime, and none of leases under acceleration or gravity; Scopus and Web of Science
  were not searched, and ACM and IEEE publications only through Crossref. Separately from the
  survey, we derive a frame-invariant condition under which Raft with lease reads is
  linearizable in every frame with one common linearization. For an inertial
  leader it holds if the usual lease bound is divided by the relativistic Doppler
  factor. The derivation is AI-written. Its steps are machine-checked in Lean from stated
  assumptions about Raft, and no person has reviewed it.
]

= Introduction

Distributed-systems courses present consensus against an idealised network in
which messages are delayed arbitrarily but eventually delivered, and processes
share no clock @fischer1985 @dwork1988. A physicist reading these models
naturally asks whether they survive contact with the physical world. Signals
propagate no faster than light. Clocks on moving or gravitationally separated
nodes accumulate different proper times @ashby2003 @messerschmitt2017. And
relativity denies a global notion of "now", on which specifications such as
linearizability @herlihy1990 depend: their definition assumes a total temporal
order, "tantamount to assuming the existence of a global clock" @gilbert2014.
Lamport's logical clocks were themselves motivated by special relativity
@lamport1978, yet whether a concrete, widely deployed protocol stays correct
under physical constraints has only recently been proved, for Raft
@aeini2026, building on relativistic correctness conditions of Gilbert and
Golab @gilbert2014 and Jayanti @jayanti2025.

We take Raft @ongaro2014a as the object of study. It is widely deployed and
precisely specified, and it separates cleanly into a timing-independent safety
core and timing-dependent mechanisms. The survey's aim is to fix the boundaries
of current knowledge before any new analysis is attempted: what has been
established, what follows directly from established models, and what is open.

The contributions, produced by the AI-driven process described in @sec:ai, are
(i) a map of the communication models under which Raft and equivalent protocols have been analysed;
(ii) a classification of Raft's timing-dependent mechanisms by whether they affect safety or only liveness;
(iii) a synthesis of the small literature on distributed computing in relativistic spacetime;
(iv) a comparison of how lease designs state their clock assumptions, and of what has been analysed relativistically; and
(v) a sufficient condition, with proof, for lease reads in Raft to be relativistically linearizable (@sec:lease). The Doppler factor in it was published earlier for PaxosLease @trencseni2026b; we claim no priority for the condition beyond the sources searched.

= Scope and research questions

The object is Raft and leader-based crash-fault-tolerant state-machine
replication whose results transfer to Raft. We consider communication models
ordered by the constraints they impose:
- synchronous;
- partially synchronous @dwork1988;
- asynchronous @fischer1985;
- asynchronous with loss, omission and partial partitions;
- delay- and disruption-tolerant networks @burleigh2003;
- relativistic spacetime, in which delivery respects the light-cone structure and each process measures its own proper time.

Out of scope are time-transfer engineering without a computational model,
quantum communication, and blockchain systems that use Raft as a black box.

/ RQ1: Under which communication models have Raft and equivalent protocols
  been analysed, for which properties, and with which methods?
/ RQ2: Which Raft mechanisms depend on timing or clock assumptions, for safety
  or only for liveness, and how are those assumptions stated?
/ RQ3: Which models of distributed computation in relativistic spacetime exist,
  and what correctness results do they establish?
/ RQ4: To what extent have clock-dependent mechanisms been analysed under
  relativistic or otherwise physically grounded models of time?

= Method

This is a structured survey rather than a full systematic review. It follows
the reporting logic of PRISMA 2020 @page2021 without claiming its complete
procedure, and it uses snowballing as described by Wohlin @wohlin2014.

The survey was run in two stages. The first ran on 25 and 26 September 2026. The second, an
update on 23 December 2026, followed a critical review of the first version by the
same AI system. `review/search-log.md` gives the exact queries, dates, hit counts, sources
that failed, screening codes and departures from the September protocol.

*Identification (September).* Sixteen targeted web-search queries produced 149 records. A
first pass removed non-scholarly pages and duplicates, screened 73 records by
title and abstract, and retained 34. Backward citation chasing from these and
from the Raft literature added 19 records. These two counts come from the
search log of that first pass; the records it excluded were not re-screened.

*Forward snowballing.* Eight seeds were chosen as the studies most central to
the question that also have few enough citations to screen completely. Five
come from the relativistic and timekeeping strand @gilbert2014 @jayanti2025
@aeini2026 @messerschmitt2017 @matherat2003, and three concern Raft under
network faults and leases @jensen2021 @ng2023 @davis2025. Litmaps returned 56
citing records. Merging preprint and published versions and repeated entries
leaves 39 distinct works, of which 5 had already been identified. A ninth
intended seed, Mattern @mattern1992, is not indexed by Litmaps.

*Additional citation chasing.* Because the relativistic strand is small and
central, two further checks were run. Backward: the reference lists of Aeini and
Golab @aeini2026, Gilbert and Golab @gilbert2014 and Jayanti @jayanti2025
contributed 13 records not already identified. Forward: every work citing
Gilbert and Golab or Mattern was retrieved from OpenAlex and Semantic Scholar,
since Google Scholar cannot be queried by script, contributing 20 records not
already identified. Together these added two studies @lamport1986 @landers2026.

*Screening and eligibility.* Each record was first tagged as background
(foundational or method references, such as FLP, DLS, linearizability, PRISMA
and the lease and failure-detector classics) or as a study; only studies were screened. A study was included if its subject is Raft
or leader-based crash-fault replication whose results transfer to Raft, a model
of distributed computation in relativistic spacetime, or quantified relativistic
or physical timekeeping in distributed systems; if an explicit communication,
timing or clock model is central to it; if it makes a technical contribution;
and if it is in English. Exclusion reasons were Raft as a black-box orderer,
Byzantine-only protocols, physics without a distributed-system model,
non-scholarly or insufficient detail, duplicates, and unavailable full text.
In September, title and abstract screening covered 103 distinct studies. Full texts were
obtained for 42 of the 47 retained, from open-access sources, the authors'
sites, or the author's institutional access; the other 5 were excluded as
unavailable. Full-text eligibility removed one more, leaving 41 studies.

*Update (December).* The September queries ran on a general web search engine, not on a bibliographic database, and
they missed most of the lease literature. The update ran three queries on arXiv and three on
OpenAlex (237 records, 218 after merging) and three on alphaXiv (15 further records). Forward
chasing from seven works added 30 records and one reference list added 2. Crossref was then searched
for ACM and IEEE publications with five queries, keeping the 40 most relevant results per
publisher (366 distinct records, 353 after merging), and 4 records came from web searches for
full texts. Of these 622 records,
13 had already been screened in September. Of the 609 new ones, 498 were excluded on title and 81 on title
and abstract, and full texts were sought for 30. Eight could not be obtained, three were
ineligible and 19 were included. One reference tagged as background in September, Spanner
@corbett2013, was reclassified as a study because it states an explicit clock model for leader
leases. That gives 20 additions and 61 studies in total. Three dblp queries failed and are
recorded as blocked, not as empty. Scopus and Web of Science were not searched in either stage. IEEE Xplore and the ACM Digital Library were reached only through Crossref, whose relevance ranking covers titles and other metadata, not full texts.

*Extraction and reading depth.* Each included study has an extraction card with page
references (`review/cards.md`). Decisions are in `review/studies.csv` and
`review/update-2026-12-23.csv`. Reading was uneven. Of the 20 additions, one was read in full
@trencseni2026b and 19 by targeted passages. Of the 41 September studies, 7 cards state a partial
reading; for the other 34 the depth was not recorded. @tab:flow summarises the flow.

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
    [Records after merging (databases 218, alphaXiv 15, citation chasing 32, Crossref 353, web leads 4)], [622],
    [#h(1em) already screened in September], [13],
    [#h(1em) excluded on title], [498],
    [#h(1em) excluded on title and abstract], [81],
    [Full texts sought], [30],
    [#h(1em) not retrievable], [8],
    [#h(1em) excluded at full text], [3],
    [Included from the update], [19],
    [Reclassified from background to study and included], [1],
    [*Studies included in total*], [*61*],
  ),
  caption: [Study selection. Counts for the first search pass come from its log; the others are computed from `review/studies.csv` and `review/update-2026-12-23.csv`.],
) <tab:flow>

= An AI-driven study: who did what <sec:ai>

This study is AI-driven. Claude (Anthropic) did most of the research work, not
only the writing. It worked through a chat interface connected to web search,
the author's Zotero library and arXiv, and as Claude Code working directly in the
project repository. We report the division of work because it bears directly on how far
the findings can be trusted. The repository history attributes the September work
in Claude Code to Claude Opus 5.5; the December revision was made by Claude
Opus 5.6. The model version used in the chat interface was not recorded.

*Performed by Claude in chat (September):*
- proposing the research questions, search strings and eligibility criteria;
- running the targeted searches and the first screening pass;
- resolving bibliographic metadata and adding records to Zotero;
- drafting the text of this article;
- a preliminary lease argument and a numerical check of it, both now replaced by @sec:lease.

*Performed by Claude Code (September):*
- tagging records as background or study, merging versions, and attributing forward-snowballing records to their seeds;
- title and abstract screening of all studies against the stated criteria;
- retrieving full texts, from open-access sources and, with the author's permission, through the author's browser session, and assessing full-text eligibility;
- the additional citation chasing described in the Method;
- checking the authors, title and year of every bibliography entry that has a DOI or arXiv identifier against Crossref or arXiv;
- extracting data into one card per included study;
- checking sentences that attribute a result to a cited work against the cards.

*Performed by Claude Code (December), at the author's request to improve the study:*
- a critical review of the September version, which found the errors listed below;
- the update search, its screening, 20 new cards and the corresponding text;
- the condition, proofs and numerical script of @sec:lease;
- at the author's request, the Lean formalisation of those proofs and a Raft simulator with experiments and an interactive viewer;
- the rewriting of this article, the README and the review documentation.

*Performed by the author:*
- posing the motivating question and deciding the scope;
- choosing to reduce a full systematic review to a structured survey;
- confirming the snowballing seeds and running the forward chase in Litmaps, a citation index rather than a generative tool;
- supplying full texts that could not be retrieved automatically;
- approving the September screening and full-text eligibility decisions at two checkpoints.

*Corrections made in December.* The September version said that no study
examines leases in relativistic spacetime; one appeared on 2 October 2026 @trencseni2026b,
after the text was written but before the README repeated the claim on 6 October. It offered a conjecture that only a
non-inertial leader can lose lease time; this is true for causally stale reads
in flat spacetime but false for linearizability in every frame (@sec:lease). It misdescribed one
PreVote experiment, described proof sketches as proofs, called five
unavailable studies peripheral although one is on topic, and implied a
uniform full-text reading.

*Verification status.* No human has independently checked the extraction or the
proofs. Lean has checked the steps of the proofs in @sec:lease, but not whether their assumptions and definitions describe Raft. The September protocol called for a blind re-screening of 20% of
records with an agreement statistic. A sample of 20 records is prepared
(`review/blind-check.csv`, seed 20260926), but the re-screening *has not been done*, so
there is no agreement rate to report. The review of the September version was
made by the same AI system that wrote it. It is not peer review. Background
references were not checked against full texts, except the two lease classics
@gray1989 @liskov1993, which were read in part. The principal risks are misattributed or
overstated claims, screening errors that a second human reviewer would catch,
errors in the proofs, and a uniform framing from a single drafting voice.

= Results

== RQ1: Communication models and methods

@tab:models maps the corpus. The division of labour is sharp. Protocol safety
is analysed by proof in the asynchronous model: Raft's TLA+ specification lets
the network reorder, drop and duplicate messages, and State Machine Safety is
proved against it by hand @ongaro2014. A machine-checked proof in Coq
establishes the same property, and end-to-end linearizable replication, for an
implementation under a network semantics with drops, duplication and
reordering; it covers safety only @woos2016. A Raft-derived protocol has been model
checked, with implementation traces validated against the specification, under
the same kind of network abstraction @howard2025. Most of the rest,
from lossy links to wireless and space deployments, is analysed for liveness,
latency or availability, by simulation, analytical modelling or testbeds. One recent
simulation study warns that such results can depend on how simulated time advances: with
election timeouts driven by scheduler events, 15 of 20 Multi-Paxos runs were unstable,
against none when time advanced in separate rounds, and a Raft experiment showed the same dependence
@sony2026. Protocols that assume something about clocks form a separate group, treated under RQ2. Some
exceptions concern implementations rather than the protocol: real systems
violate safety under network partitions, for instance by letting an isolated
leader serve stale reads @alquraan2018, and model checking has found safety bugs
where an implementation diverged from Raft @howard2025.

#figure(
  table(columns: (1.1fr, 2fr, 1fr),
    table.header[Model][What is analysed][Studies],
    [Asynchronous; loss, duplication, reordering], [Safety of the time-free core: TLA+ specification with hand proof; machine-checked proof in Coq; model checking and trace validation of a Raft variant; safety checks on simulation traces; Raft variants that save message rounds while loss is low], [@ongaro2014 @ongaro2014a @woos2016 @howard2025 @howard2015 @castiglia2020],
    [Partially synchronous], [Liveness of leader election under the timing requirement that broadcast time be much less than the election timeout; election latency on LAN and simulated WAN; sensitivity to simulated time], [@ongaro2014 @ongaro2014a @howard2015 @howard2014 @sony2026],
    [Partial and asymmetric connectivity], [Repeated elections and livelock under partial partitions; effect of PreVote, CheckQuorum and failure-detector design; real-world partition failures; elections caused by failed links rather than failed leaders], [@zhang2017 @choumas2023 @jensen2021 @ng2023 @liang2024 @howard2014 @howard2025 @alquraan2018],
    [Unreliable or mixed channels], [Which channel failures consensus can tolerate; tight connectivity bounds; graphs mixing synchronous, partially synchronous and asynchronous links], [@naser-pastoriza2023 @naser-pastoriza2025 @giridharan2024],
    [Probabilistic loss and delay], [Split probability, response time, availability and reliability as functions of loss rate, failure rates and timeouts], [@huang2018 @li2023 @li2026 @sakic2019],
    [Variable wide-area delay], [Adaptive or learned election timeouts; leader placement; randomised protocols whose liveness does not rest on timeouts], [@shiozaki2025 @wang2025 @wang2026 @tennage2023 @tennage2025],
    [Wireless, edge, space], [Raft variants and evaluations over vehicular, millimetre-wave, edge and satellite links; quorum design over light-time Earth–Moon–Mars delays], [@hu2026 @luo2023 @jeffery2023 @li2026a @mason2026],
    [Bounded clock rates or synchronised clocks], [Safety of leases and local reads; clocks used for speed or ordering only; impossibility of local reads without timing assumptions], [@katsarakis2025 @thiessen2025 @davis2025 @trach2021 @kettaneh2026 @corbett2013 @moraru2014 @wang2019 @hu2026bodega @sharma2023 @bi2022 @trencseni2012 @trencseni2026a @geng2022 @roohitavaf2018],
    [Relativistic spacetime], [Relativistic linearizability of Raft under physical causality; transfer of asynchronous correctness to relativistic executions; lease exclusion for PaxosLease], [@aeini2026 @jayanti2025 @trencseni2026b],
  ),
  caption: [Communication models under which Raft and equivalent protocols have been analysed.],
) <tab:models>

== RQ2: Timing-dependent mechanisms

Raft uses time in four places (@tab:timing). Election timeouts, heartbeats, and
the PreVote and CheckQuorum extensions affect only availability. Raft requires
that "safety must not depend on timing" @ongaro2014 and ensures at most one
leader per term @ongaro2014a; a badly tuned timeout causes needless or failed
elections @ongaro2014. How PreVote and CheckQuorum behave under partial
connectivity depends on the shape of the partition. No partition is needed: when single links fail
in a network that stays connected, leadership can oscillate or no server can win an election, and in one
experiment on plain Raft a leader was available for 42% of the time @zhang2017. In one emulation, plain Raft cycled
through elections under a partial partition. In etcd, with its form of CheckQuorum, the same
partition caused no election while it lasted and one when it healed, and PreVote
removed that one @jensen2021. PreVote does not prevent every
disruptive-server case @ongaro2014. With PreVote and CheckQuorum enabled,
Raft recovers from the quorum-loss and chained scenarios but stays unavailable
for the whole partition when the only quorum-connected server has an outdated
log, because a Raft leader must also hold the most up-to-date log @ng2023.
CheckQuorum can leave a well-connected
node's term lagging, so that recovery takes many election rounds
@liang2024. A leader that cannot receive messages can keep followers
from timing out @howard2025.

The exception is the leader lease used to serve linearizable reads without a
quorum round-trip. The Raft thesis extends the lease to the start of a
heartbeat round plus the election timeout divided by a clock drift bound, and
states the assumption as a bound on relative drift: over a given time period,
no server's clock advances more than this bound times any other. If it is
violated the system "could return arbitrarily stale information" @ongaro2014.
ReadIndex, the quorum-based alternative, confirms leadership with one round of
heartbeats to a majority and uses no clock @ongaro2014.

Some timing assumption is unavoidable for reads that contact no other replica. Katsarakis and others prove that
no linearizable read/write register in an asynchronous network that tolerates one replica crash
has an execution containing a local read @katsarakis2025.

Lease designs state the clock assumption in four ways.

*Bounded rate only.* Clocks need not be synchronised, but their rates must be close.
This is the original position: leases require "only that clocks have a known
bounded drift" @gray1989, and Liskov notes that lease-based caches need synchronised
clock rates rather than synchronised clocks @liskov1993. The Raft thesis, Paxos Quorum Leases
@moraru2014, Bodega @hu2026bodega and PaxosLease @trencseni2012 @trencseni2026a take
this form. So does the Paxos system behind Chubby, whose master uses a shorter timeout than the replicas
to allow for drift @chandra2007, and a design for local reads that schedules events between pairs
of drifting clocks without synchronising them @thiessen2025. The revised PaxosLease analysis bounds each clock's rate against real time, says that it
assumes Newtonian time, and notes that Raft systems serving reads under a
leader lease inherit the same obligations @trencseni2026a.

*Bounded uncertainty around a true time.* LeaseGuard assumes clocks that return an interval
guaranteed to contain the true time, and loses linearizability if those bounds are wrong
@davis2025. Spanner's leader leases rest on the same kind of interval @corbett2013. Grove, which
machine-checks lease-based reads, models a global clock whose value the interval must
contain @sharma2023. Bi and others assume clocks synchronised within a known bound @bi2022.

*Bounded rate against a global time.* T-Lease models synchronised clocks with a maximum
drift rate against a global time and treats an attacker who changes clock value or
frequency as the threat @trach2021. The TLA+ specification of a quorum lease ported to a
Raft variant is simpler still and uses one global timer @wang2019.

*Agreement on timestamps.* CockroachDB's Leader Leases rely only on
monotonic local clocks, carry hybrid-logical-clock timestamps on every message,
and argue, with proof sketches, that leases are disjoint over timestamps "on which both [nodes]
agree, although in real time the two nodes reach that timestamp at different
times". The link from those timestamps to real-time consistency is delegated
to a transaction layer that assumes loosely synchronised clocks @kettaneh2026.

Clocks can also be used without safety depending on them, which Liskov recommends where
possible @liskov1993. Nezha uses synchronised clocks to order messages on a fast path and
stays correct when they fail @geng2022. A Raft-based store uses hybrid logical clocks to
give session guarantees, which are weaker than linearizability @roohitavaf2018.

#figure(
  table(columns: (auto, auto, 1fr),
    table.header[Mechanism][Affects][Timing assumption as stated],
    [Election timeout, heartbeat], [Liveness], [broadcastTime ≪ electionTimeout ≪ MTBF @ongaro2014],
    [PreVote, CheckQuorum], [Liveness], [As above; outcome under partial connectivity depends on partition shape],
    [Leader lease (lease reads)], [*Safety*], [Bounded relative clock drift @ongaro2014; bounded uncertainty around true time @davis2025 @corbett2013; maximum drift rate against global time @trach2021; disjointness over hybrid-logical-clock timestamps, real time delegated @kettaneh2026],
    [ReadIndex reads], [Neither], [None (one round of heartbeats to a majority)],
  ),
  caption: [Where Raft depends on time.],
) <tab:timing>

== RQ3: Distributed computing in relativistic spacetime

The strand is small, continuous and recent. Lamport's formalism for
interprocess communication already admitted executions whose events are points
of four-dimensional spacetime ordered by the happens-before relation of special
relativity, next to the more familiar global-time models @lamport1986. Mattern
compared vector time with Minkowski space-time when he introduced it @mattern1989, and later
developed the comparison: for two
processes, vector-time order and light-cone order are basically identical, and
causality-preserving deformations of time diagrams correspond to Lorentz
transformations @mattern1992. Matherat and Jaekel argued that synchronous
circuits rely on the simultaneity classes of Newtonian space-time and
asynchronous circuits on the causal structure of relativistic space-time
@matherat2003. They later generalised the trace formalism for delay-insensitive
circuits to relativistic causality @matherat2011.

Gilbert and Golab defined four relativistic variants of linearizability that
need no global clock and form a hierarchy: R0, the direct generalisation to
partially ordered events; R1, linearizable in some frame of reference; R2, in
every frame; and R3, in every frame with a single common linearization. Only R2
is local, which is why they consider it the most natural definition. R3 is the
strongest condition, is easier to reason about, and is not local. They also
give sufficient conditions for deducing R2 and R3 from R1, and remark, without a
full proof, that Paxos state machine replication satisfies them and so yields
R3 @gilbert2014. Jayanti's central theorem relates classical, relativistic and
purely computational executions of asynchronous algorithms: an algorithm
satisfies a property classically if and only if it does in every observer's
frame, so every linearizable algorithm is relativistically linearizable. His
definition differs slightly from R2 by admitting only orderings that correspond
to actual reference frames, and his model has no clocks @jayanti2025. Aeini and
Golab proved R3 for any execution of Raft, taking the final leader's log order
as the single linearization @aeini2026. Their model treats every operation as a
log command, so read optimisations are outside it.

The one study that treats clocks concerns leases. Trencséni restates the exclusion
property of PaxosLease causally: the expiry of one holder's lease must lie in the causal past of the next
holder's acquisition. This holds exactly when every inertial observer sees the leases
as disjoint. The protocol meets it if the acceptors' exclusion period is at least
$k = sqrt((1+beta)\/(1-beta))$ times the proposer's lease, where $beta$ is the relative speed as a
fraction of $c$, and a further factor covers clock-rate error. The analysis is limited to
special relativity, inertial participants and commands that travel at light speed; it does not
treat Raft, reads or linearizability @trencseni2026b.

Two works use light cones to discuss consistency models. Almeida defines a physical
happens-before relation by membership of the future light cone and objects that
events in spacetime have no totally ordered real-time background of the kind linearizability
assumes @almeida2024. Landers and Kramer frame consistency models as observers of a causal graph and argue
that linearizability needs a global serializer because a single order over
spacelike-separated operations is "a preferred frame" no observer's light cone
supplies. Their relativistic reading is explicitly interpretive; the model itself
uses Newtonian real time @landers2026.

A separate engineering literature quantifies relativistic timekeeping. It
gives closed-form models of relativistic clock rate and synchronisation for
system designers, and notes that some distributed computing needs time
intervals rather than ordering alone @messerschmitt2017. In GPS,
the net rate offset of a satellite clock is about $4.46 times 10^(-10)$, and
clocks are synchronised by convention in an Earth-centred inertial frame
@ashby2003. For relativistic spacecraft, the query–response latency seen on one
node's clock follows from the trajectories @messerschmitt2023. Clock drift
between two nodes raises the average age of information, in closed form
@salimnejad2024.
None of these timekeeping studies contains a model of distributed coordination.

== RQ4: Clock-based coordination under physical time

The two literatures have met once. PaxosLease is a clock-dependent mechanism with a safety proof in special
relativity @trencseni2026b. Everything else lies on one side or the other. The
relativistic linearizability results cover asynchronous algorithms, whose correctness makes no reference to
clocks; Jayanti's model has no clocks at all @jayanti2025, and Aeini and Golab name
algorithms that use physical clocks for coordination as future work @aeini2026. A general
condition for when ordering by physical clocks respects causality, namely that
timestamp order refines causality if and only if twice the clock-error bound
does not exceed the minimum cross-node latency, is stated against Newtonian
real time @landers2026. The other lease studies reason, explicitly or by comparing distant events,
against a common time. CockroachDB's design comes closest to avoiding it, but leaves the
step from timestamps to real-time consistency to a layer that assumes loosely
synchronised clocks @kettaneh2026.

@tab:gap states what we did not find. "None found" means that no study was found
in the sources searched, not that none exists.

#figure(
  table(columns: (1fr, auto, auto, auto),
    table.header[Mechanism][Common time][Special relativity, inertial][Acceleration or gravity],
    [Raft operations through the log], [@ongaro2014 @woos2016], [@aeini2026 @jayanti2025], [@aeini2026 @jayanti2025],
    [Lease exclusion (one holder)], [@trencseni2026a @corbett2013 @kettaneh2026 @trach2021], [@trencseni2026b (PaxosLease)], [none found],
    [Raft leader lease and lease reads], [@ongaro2014 @davis2025], [none found; see @sec:lease], [none found; see @sec:lease],
    [Follower or quorum read leases], [@moraru2014 @hu2026bodega @wang2019 @sharma2023 @bi2022 @thiessen2025], [none found], [none found],
  ),
  caption: [Mechanisms by the model of time in which their safety has been analysed. The relativistic linearizability results are stated for physical causality in general, so they cover both relativistic columns.],
) <tab:gap>

= Discussion <sec:discussion>

We separate what the surveyed studies establish from our own reasoning. Only
the first list below reports findings of the literature. The rest of this section
and all of @sec:lease are our own work, produced by the AI system, and are not results of the survey.

*Established by the surveyed studies.*
- The safety of Raft's log is independent of timing @ongaro2014, is machine-checked for an implementation @woos2016, and holds under relativistic causality @jayanti2025 @aeini2026.
- Raft's liveness requires the timing requirement broadcastTime ≪ electionTimeout ≪ MTBF @ongaro2014, and fails in specific ways under partial and asymmetric connectivity @zhang2017 @jensen2021 @ng2023 @liang2024 @howard2025.
- Without timing assumptions, a crash-tolerant linearizable register cannot serve local reads @katsarakis2025.
- Among the mechanisms described in the Raft thesis, the safety of reads depends on clocks only for the leader lease @ongaro2014.
- Lease exclusion can be stated and enforced causally in special relativity, for PaxosLease with inertial participants @trencseni2026b.

*Our reasoning.* Three consequences seem to follow from the models above.
- A network that delivers messages only into the sender's future light cone produces a subset of asynchronous executions, so asynchronous safety arguments that do not mention time transfer. Jayanti's equivalence theorem proves a general form of this for asynchronous algorithms @jayanti2025.
- Physics bounds message delay from below, by distance over $c$, and makes it time-varying. For timeouts this instantiates partial synchrony rather than replacing it, so for liveness we expect relativity to act only through delay and clock rate. No surveyed study proves this.
- @tab:magnitudes compares the sizes involved. The largest effect of motion is first order in $beta = v\/c$: a changing propagation delay. For satellites it is of the same order as the tolerance of quartz oscillators. Time dilation and gravitational rate offsets are several orders of magnitude smaller.

#figure(
  table(columns: (1fr, auto, 1fr),
    table.header[Effect][Order][Typical size],
    [Changing propagation delay (first-order Doppler)], [$beta$], [$5 times 10^(-5)$ between LEO satellites meeting head-on; $10^(-4)$ at Earth's orbital speed],
    [Time dilation], [$beta^2 \/ 2$], [$approx 3 times 10^(-10)$ in low Earth orbit],
    [Net rate offset, GPS orbit vs. geoid (gravitational blueshift less time dilation)], [$Delta Phi \/ c^2$, $beta^2 \/ 2$], [$approx 4.46 times 10^(-10)$ @ashby2003],
    [Commodity quartz oscillator tolerance], [n/a], [$10^(-5)$ to $10^(-4)$ (general knowledge, not from a surveyed study)],
    [Drift rate allowed for by Spanner], [n/a], [$2 times 10^(-4)$ @corbett2013],
  ),
  caption: [Orders of magnitude of rate effects relevant to timeouts and leases. Values without a citation are our estimates.],
) <tab:magnitudes>

*Why leases are different.* What does not reduce to delay is the relativity of simultaneity. It
matters where a protocol converts elapsed time on one clock into a claim about another node.
"The leader's lease ends before any follower votes" compares two distant events. If they are
spacelike separated, observers disagree about their order. A bound on clock rates alone does
not settle the matter, because each observer compares distant clocks through its own
simultaneity convention. The next section replaces the comparison by a causal one.

= A frame-invariant condition for Raft lease reads <sec:lease>

This section is a derivation, not a finding of the survey. It was written by the AI system and
has been reviewed by nobody else. Lean has checked the proof steps (see _Checks_ below). The causal form of the condition and the factor $k$ parallel
the PaxosLease result @trencseni2026b; what is added is the setting of Raft, linearizability of
whole histories, non-inertial voters, and a separation between two kinds of stale read.

*Notation.* Write $p prec.eq q$ if $p = q$ or a signal from event $p$ can reach event $q$, and assume that $prec.eq$ is a
partial order. For an operation $o$, $"inv"(o)$ and $"resp"(o)$ are its invocation and response events. Following Aeini and Golab @aeini2026,
a history is R2-linearizable if it is linearizable under every total order of events that refines $prec.eq$, and R3-linearizable if
one linearization serves for all of them.

*Assumptions.*
/ H1: Raft's log rules hold, faults are crashes, membership is fixed, and leadership is not transferred while a lease may be held.
/ H2: A leader $L$ of term $tau$ starts a heartbeat round at event $A$ and collects acknowledgements in term $tau$ from a majority $Q$, counting itself. It serves a lease read at an event $D$ on its worldline only while it is leader, only after it has committed an entry of term $tau$, and from a state machine that has applied its log exactly up to its commit index at $D$. Each read satisfies $"inv" prec.eq D prec.eq "resp"$.
/ H3: A voter $V in Q$ other than $L$ that receives the heartbeat at $B_V$ neither starts an election nor grants a vote in a later term before the event $C_V$ at which its own clock has advanced by $T$ since $B_V$. A restart does not shorten this wait.

H3 is the rule by which servers ignore vote requests within the minimum election timeout of hearing from a leader @ongaro2014.
Without that rule, or if a restarted voter may vote at once, the usual lease argument already fails in Newtonian time.

*Theorem 1.* Assume H1 to H3. If every lease read satisfies
$ D prec.eq C_V quad "for every" V in Q without {L}, $ <eq:causal>
then every history of log operations and lease reads is R3-linearizable.

_Proof._ Drop pending reads and pending operations whose entries are never committed. Let $S$ list the logged operations in log
order, and insert each lease read after the last entry applied at its event $D$. By H2 that
entry has the term of the serving leader, since log terms do not decrease and the leader's log
has no later term. So reads served by different leaders fall at different positions, in term order. Reads at the
same position have the same leader and are listed in worldline order. $S$ is a
legal sequential history. It suffices to show that
$ "if" o_2 "precedes" o_1 "in" S, "then" "inv"(o_2) prec.eq "resp"(o_1), $ <eq:dagger>
because then no total order refining $prec.eq$ places $"resp"(o_1)$ before $"inv"(o_2)$, and $S$ is a linearization for all of them.

+ _Both logged._ The server that responds to $o_1$ has applied $o_1$'s entry, so its log contains $o_2$'s entry at a lower index. Hence $"inv"(o_2) prec.eq "resp"(o_1)$. This case is the known result for Raft without leases @aeini2026.
+ _$o_2$ logged, $o_1$ a read served at $D_1$._ The entry of $o_2$ was applied at $D_1$, so $"inv"(o_2) prec.eq D_1 prec.eq "resp"(o_1)$.
+ _$o_2$ a read served at $D_2$ by leader $L_2$ of term $tau_2$, $o_1$ logged._ The response to $o_1$ causally follows an event $K$ at which a leader of some term $sigma$ advanced its commit index over $o_1$'s entry. If $sigma < tau_2$, Leader Completeness puts the entry in $L_2$'s log before every entry of term $tau_2$, so it was applied at $D_2$, contrary to the position of $o_2$. If $sigma = tau_2$, then $K$ is on $L_2$'s worldline and, since the entry was not covered at $D_2$, $D_2 prec.eq K$. If $sigma > tau_2$, the majority that elected the leader of term $sigma$ shares a server $V$ with $Q$. If $V = L_2$, it voted after leaving term $tau_2$, hence after $D_2$. Otherwise $V$ acknowledged the heartbeat in term $tau_2$, so its vote in term $sigma$ came after $B_V$ and, by H3, not before $C_V$; with condition @eq:causal, $D_2 prec.eq C_V prec.eq K$. In every remaining case $"inv"(o_2) prec.eq D_2 prec.eq K prec.eq "resp"(o_1)$.
+ _Both reads._ If one leader served both, $D_2 prec.eq D_1$ because its commit index does not decrease. Otherwise $tau_2 < tau_1$, and the vote argument of case 3 gives $D_2 prec.eq D_1$, since $L_1$ served $D_1$ after its election. #h(1fr) $square$

Condition @eq:causal mentions no frame and no clock synchronisation. It also makes sense in curved spacetime, where the
timer rule that enforces it must be worked out for the geometry at hand. In flat spacetime there is a simple rule.

*Proposition 2 (a sufficient timer rule).* In Minkowski spacetime, let $L$ move inertially from $A$ on, and let every voter move with
speed at most $beta c$, $beta < 1$, relative to $L$ between $B_V$ and $C_V$, with any acceleration. Let every clock's rate
relative to its proper time lie in $[1 - rho, 1 + rho]$ with $0 <= rho < 1$. If $L$ serves lease reads only while its own clock has advanced by less than $T'$ since $A$, and
$ T' <= frac(1 - rho, 1 + rho) dot T / k, quad k = sqrt(frac(1 + beta, 1 - beta)), $ <eq:rule>
then condition @eq:causal holds.

_Proof._ Use $L$'s rest frame with $c = 1$ and $A$ at the origin. Along $V$'s worldline let $u = t - |x|$, the time at which light now reaching $V$ left $L$. Since $A prec.eq B_V$, $u(B_V) >= 0$. Per unit of
$V$'s proper time, $u$ grows at rate at least $(1 - b)\/sqrt(1 - b^2) = sqrt((1 - b)\/(1 + b)) >= 1\/k$, where $b <= beta$ is the current speed. From $B_V$ to $C_V$ the proper time is at least $T\/(1 + rho)$, so
$u(C_V) >= T\/(k(1 + rho))$. A read at $D$ has proper time, and hence time coordinate, below $T'\/(1 - rho) <= T\/(k(1 + rho)) <= u(C_V)$. Light from $D$ therefore reaches $V$ no later than $C_V$. #h(1fr) $square$

*Proposition 3 (what the classical rule does and does not give).* Take ideal clocks, $rho = 0$, and $L$ inertial in Minkowski spacetime.
+ If $T' <= T$, no lease read is _causally stale_: a read never misses a write of a later term whose response causally precedes the read's invocation.
+ For every $beta in (0, 1)$ and every $T'$ with $T\/k < T' <= T$, some execution satisfies H1 to H3 and is not R2-linearizable.

_Proof._ (1) If it did, then $A prec.eq B_V prec.eq C_V prec.eq "resp"(w) prec.eq "inv"(r) prec.eq D$ for the voter $V$ shared by the two majorities; $V != L$ because $L$ is still leader at $D$. This causal
path contains proper time $T$. An inertial worldline maximises proper time between its events, so $L$'s proper time from $A$ to $D$ is at least $T >= T'$, a contradiction.
(2) Take three servers $L$, $V$ and $W$. $V$ and $W$ stay together and recede from $L$ at speed $beta c$. The heartbeat reaches only $V$, at light speed, when $V$ is
arbitrarily close to $L$; $W$ has every entry but misses the heartbeat. Then $u(C_V)$ is arbitrarily close to $T\/k$. At $C_V$, $V$ votes for $W$, which commits a new write $w$ and responds; as the delays between $V$ and $W$ tend to zero, so does the increase of $u$.
So $u("resp"(w)) < t_D < T'$ for some read event $D$ after the acknowledgement returns, with a client beside $L$. That read returns the old value, and its invocation does not causally precede $"resp"(w)$. Some total order refining $prec.eq$ therefore places the completed write before the read, and the history is not linearizable under it. #h(1fr) $square$

*Reading the result.* The two parts separate two standards. With the classical bound and an inertial leader, no
signal can reveal a stale read: news of the missed write cannot have reached the reader. That is weaker than linearizability in every frame, which is what Raft
satisfies without leases @aeini2026. The stronger standard costs a factor $1\/k approx 1 - beta$ in lease length. For
$beta = 5 times 10^(-5)$ and $T = 10$ s the difference $T - T\/k$ is 0.5 ms; for $beta = 10^(-4)$ and $T = 3600$ s it is 0.36 s. This is no larger than ordinary allowances for clock drift, and it applies only if the
new leader is elected, commits and responds within a comparable time. We therefore do not expect the effect to matter for present systems.

A non-inertial leader can violate part (1), because it can accumulate less proper time than a causal path that leaves and rejoins it. In
curved spacetime even free fall does not guarantee the maximum. At a radius of 7000 km in the Schwarzschild field of the Earth, a clock on a circular geodesic falls behind a static clock at the same radius by 1.85 µs per orbit. The earlier version of this survey
conjectured that only a leader off a geodesic can lose lease time. That fails here, and it fails in flat spacetime when the standard is R2.

*Checks.* `analysis/lease_condition.py` samples 200,000 random configurations per check, with piecewise inertial voters in three space dimensions. It found no violation of
Proposition 3 (1), of Proposition 2 with $rho = 0$, or of the spacelike separation used in Proposition 3 (2). Four deliberately wrong bounds, among them the time-dilation factor in place of $k$, were all rejected. These are numerical checks of the
two propositions and do not test Theorem 1.

_Machine-checked proofs._ Theorem 1 and Propositions 2 and 3 are formalised in Lean 4 with Mathlib (`proofs/`). The build
fails if a proof is incomplete or uses an axiom beyond Lean's three standard ones. Theorem 1 is proved for an arbitrary partial order of events, Proposition 2
for flat spacetime of any dimension and voters with any integrable velocity, stated in the leader's rest frame. The formalisation takes H1 to H3 as assumptions. This includes standard results that we did
not derive from the protocol, such as Leader Completeness. The execution for Proposition 3 (2) is constructed explicitly, with zero delay between servers
at the same place; for shorter leases the same construction satisfies all assumptions of Theorem 1, so they are consistent. Lean establishes
that the conclusions follow from the definitions. Whether the definitions capture Raft and R3-linearizability still needs a human reader.

_Simulation._ A discrete-event simulator of Raft in one space dimension (`sim/`) judges each read only by which events a signal could connect. With ideal clocks, a
leader passing the voters at constant speed $0.6 c$ and then losing contact, and $T = 150$ ms, the classical lease $T' = T$ gave reads whose freshness depends on the observer in 789 of 1000 runs, and causally stale
reads in none. With $T' = T\/k$ neither occurred. The rates describe these settings, not real systems. In runs in which the leader flew out and back at $0.9 c$, the classical
lease did give causally stale reads, as expected for a non-inertial leader.

= Threats to validity

*The study is AI-driven.* The same AI system proposed the questions, searched, screened, extracted, wrote, reviewed its
own draft and derived @sec:lease. Its errors are likely to be correlated across these steps, so
agreement between them is weak evidence. Independent human checking is the main thing this study lacks.

*The gap was a hypothesis before the search.* The lease question was proposed
by the chat assistant in its first answer, before any screening, and it shaped
the search terms, the eligibility criteria and the choice of snowballing seeds.
The survey was therefore aimed at the gap it reports, and a reader should weigh
the RQ4 conclusion accordingly. Independent support comes from Aeini and Golab,
who name clock-based algorithms as future work in their own words @aeini2026. The
September version illustrates the risk: it reported the gap as complete, and the December update found a study inside it.

*Screening.* Screening, extraction
and drafting were done by an AI system, and no human screened independently (@sec:ai). In September the author approved decisions made by
the AI rather than making them, which invites automation bias. The blind
re-screening planned as a check has not been done, and the December decisions have not been reviewed by the author.
Several inclusions were borderline, notably a study that ports a lease to a Raft variant without discussing clocks @wang2019.

*Reading depth.* Claims about 26 of the 61 studies rest on partial readings, and for 34 the depth
was not recorded (`review/studies.csv`). Statements that a study does not treat something are correspondingly less certain.

*Identification.* The September stage relied on targeted web search, and its queries were partly seeded with known items,
which biases toward known work. The December stage covered arXiv, OpenAlex, alphaXiv and, for ACM and IEEE only, the
top of Crossref's relevance ranking. Most Crossref records were off topic, and three of the five studies added last were found by reading
abstracts of unpromising titles or through web leads, so relevant work was probably missed. Its lease and
relativity queries were not repeated for the partition, wireless and delay literature. Only counts survive from the 149 records of the
first search pass, not the records themselves, so that pass cannot be
reproduced and its exclusions were not re-screened. Forward snowballing
depends on Litmaps' index, which does not cover one intended seed; for that
seed and for Gilbert and Golab, citing works were taken from OpenAlex and
Semantic Scholar instead of Google Scholar, and those indexes may miss citations
from venues they cover poorly. The relativistic strand is small, but the update shows that it grows within
weeks. The Raft-under-faults strand is large, and it is represented rather than exhausted.

*Retrieval.* Thirteen studies were excluded only because their full texts could
not be obtained, five in September and eight in December. At least one is on topic: a Raft extension for spaceborne systems in which clients set a delay limit and
followers may serve stale reads within it; we read only its abstract @ye2025. Where only a
preprint was available, it was used in place of the published version.

= Conclusion and next steps

Physics changes little about Raft's log. Its safety survives relativistic
causality, and we expect its liveness to see physics only as delay and clock rate. The point of
contact is the lease, which turns local elapsed time into a claim about other nodes. The literature states
that claim almost always against a common time. The one relativistic analysis found covers
PaxosLease with inertial participants. For Raft we offer a causal condition under which lease reads keep the strongest relativistic
linearizability property, and a timer rule that enforces it in flat spacetime. Lean has checked both from stated assumptions; both await review by a person.

Open questions:

+ Can the assumptions of Theorem 1 be derived from a mechanised model of the protocol, such as the Coq proof of Raft @woos2016, and does the theorem extend to membership changes and leadership transfer?
+ What timer rule enforces condition @eq:causal for an accelerating leader or in a gravitational field?
+ Do follower, quorum and roster leases @moraru2014 @hu2026bodega admit the same treatment, and does CockroachDB's timestamp-based disjointness @kettaneh2026 have a causal formulation?
+ In which realistic configurations, such as satellites, ground–orbit links and interplanetary distances, does the factor $k$ exceed the margin already allowed for clock drift?

#bibliography(("refs.bib", "refs-update.bib"), style: "ieee", title: "References")
