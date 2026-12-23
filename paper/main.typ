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
  simultaneity. This AI-driven survey covers 64 studies, found by targeted searches, a
  database update and citation chasing, and asks what is known about Raft under
  non-ideal and physically grounded models. The studies support three findings.
  First, the safety of Raft's replicated log depends on no timing assumption and
  has been proved to survive relativistic causality. Second, the literature on Raft
  under loss, partitions and variable delay mostly concerns liveness and
  performance. Third, clock-based leases are the exception: their safety depends on
  elapsed time. Most lease studies assume a bound either on clock rates or on the difference
  between clocks, and compare events at distant nodes in a common time. One study, published in October 2026, analyses
  a lease protocol (PaxosLease) in special relativity for inertial participants. We
  found no study of Raft's leader lease or of lease-based reads in relativistic
  spacetime, and none of leases under acceleration or gravity; Scopus and Web of Science
  were not searched, and ACM and IEEE publications only through Crossref. Separately from the
  survey, we derive a frame-invariant condition under which Raft with lease reads is
  linearizable in every frame with one common linearization, and timer rules that enforce it. For an inertial
  leader the usual lease bound must be divided by the relativistic Doppler
  factor; accelerating leaders and static gravity are covered by further factors. In flat spacetime, already with three servers, no longer lease guarantees this in the worst case that the speed and clock bounds allow.
  The derivation is AI-written. Its steps are machine-checked in Lean from stated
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
(v) a sufficient condition, with proof, for lease reads in Raft to be relativistically linearizable, and timer rules that enforce it (@sec:lease). The causal form of the condition and the Doppler factor were published earlier for PaxosLease @trencseni2026b; we claim no priority.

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
same AI system. A smaller follow-up on the same day closed gaps found by a second AI review. `review/search-log.md` gives the exact queries, dates, hit counts, sources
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
ineligible and 19 were included at first. One reference tagged as background in September, Spanner
@corbett2013, was reclassified as a study because it states an explicit clock model for leader
leases. Three dblp queries failed and are
recorded as blocked, not as empty. Scopus and Web of Science were not searched in either stage. IEEE Xplore and the ACM Digital Library were reached only through Crossref, whose relevance ranking covers titles and other metadata, not full texts.

*Follow-up (December).* A separate session of the same AI system then reviewed the study adversarially (@sec:ai).
It named three relevant works that had not been screened. We screened them, searched
alphaXiv three more times and the web twice, and tried again to obtain missing texts. This added 26 records. Of these, 18 were excluded on
title or abstract, 4 at full text, one could not be obtained, and 3 were included @vanrenesse2011 @kolbeck2011 @malkhi2005.
An author copy of a fourth study was found @hupfeld2008, and two records from the first round, one unavailable and one excluded on its abstract, proved ineligible when their texts were read. The review also showed that the criterion of
a central clock or communication model had been applied unevenly. Applying it as in the other cases removed one study included before @wang2019, which does not discuss
clocks; we still cite it as background. The result is 23 additions in December and 64 studies in total.
We did not chase the citations of the works added in the follow-up.

*Extraction and reading depth.* Each included study has an extraction card with page
references (`review/cards.md`). Decisions are in `review/studies.csv` and
`review/update-2026-12-23.csv`. Reading was uneven. Of the 23 additions, two were read in full
@trencseni2026b @vanrenesse2011 and 21 by targeted passages. Of the 41 September studies, 7 cards state a partial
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
- the update search, its screening, 23 new cards and the corresponding text;
- the condition, proofs and numerical script of @sec:lease;
- at the author's request, the Lean formalisation of those proofs and a Raft simulator with experiments and an interactive viewer;
- an adversarial review of the result in three rounds by a separate session, which was told to find errors and had not written any of it, except for one proof that it contributed in the second round (the clock error in Proposition 3 (2)), and the corrections listed below;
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

*Corrections made after the second AI review.* The first draft of the December revision sorted lease assumptions into four kinds that
overlapped (@tab:clocks replaces them). It left out an assumption of Theorem 1, that no operation is logged twice. It applied one inclusion criterion unevenly and overlooked four
relevant studies. The simulator's checker missed some reads that were older than a read already answered, and its random schedules could not tell some wrong lease rules from
right ones. Repairing the tests exposed an error in the simulated protocol: the rejection of a message from an old term could be counted as an acknowledgement in the new one.
The proofs were also extended to accelerating leaders, static gravity, ReadIndex reads and leases that bind the new leader instead of the voters.

*Verification status.* No human has independently checked the extraction or the
proofs. Lean has checked the steps of the proofs in @sec:lease, but not whether their assumptions and definitions describe Raft. The September protocol called for a blind re-screening of 20% of
records with an agreement statistic. A sample of 20 records is prepared
(`review/blind-check.csv`, seed 20260926), but the re-screening *has not been done*, so
there is no agreement rate to report. Both reviews were
made by the same AI system that wrote the study. They are not peer review. Background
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
violated the system "could return arbitrarily stale information". The thesis advises against leases unless performance requires
them, and its reference implementation does not have them @ongaro2014.
ReadIndex, the quorum-based alternative, confirms leadership with one round of
heartbeats to a majority and uses no clock @ongaro2014.

Some timing assumption is unavoidable for reads that contact no other replica. Katsarakis and others prove that
no linearizable read/write register in an asynchronous network that tolerates one replica crash
has an execution containing a local read @katsarakis2025.

Two questions separate the lease designs: what they assume about clocks, and in which time their argument compares
events at different nodes. @tab:clocks answers both.

*Bounded rate.* Clocks need not be synchronised, but their rates must be close.
This is the original position: leases require "only that clocks have a known
bounded drift" @gray1989, and Liskov notes that lease-based caches need synchronised
clock rates rather than synchronised clocks @liskov1993. The Raft thesis takes this form, as do Paxos Quorum Leases
@moraru2014, Bodega @hu2026bodega, PaxosLease @trencseni2026a, T-Lease, which treats an attacker who changes the clock as the threat and speaks of synchronised clocks with a maximum drift rate
@trach2021, and a design for local reads that schedules events between pairs
of drifting clocks @thiessen2025. So does the Paxos system behind Chubby, whose master uses a shorter timeout than the replicas
to allow for drift @chandra2007. The revised PaxosLease analysis says that it
assumes Newtonian time, and notes that Raft systems serving reads under a
leader lease inherit the same obligations @trencseni2026a.

*Bounded difference.* Clocks may differ from each other, or from a true time, by at most a known amount. FaTLease and Flease assume
such a bound between any two clocks @hupfeld2008 @kolbeck2011, and so do Bi and others for local reads @bi2022.
Spanner's leader leases use an interval guaranteed to contain absolute time @corbett2013. Grove, which
machine-checks lease-based reads, models a global clock whose value the interval must
contain @sharma2023. LeaseGuard is presented with such intervals and loses linearizability if they are wrong, but
its authors note that local timers with bounded drift suffice for everything except reads under a lease inherited from the previous
leader @davis2025. Flease calls a bounded difference a stricter requirement than bounded drift @kolbeck2011. Nerio gives one protocol in both forms and argues that
bounded drift is more likely to hold in practice @vanrenesse2011.

*Timestamps only.* CockroachDB's Leader Leases rely only on
monotonic local clocks, carry hybrid-logical-clock timestamps on every message,
and argue, with proof sketches, that leases are disjoint over timestamps "on which both [nodes]
agree, although in real time the two nodes reach that timestamp at different
times". The link from those timestamps to real-time consistency is delegated
to a transaction layer that assumes loosely synchronised clocks @kettaneh2026.

Whatever the assumption, the argument for safety nearly always places the end of the lease at the holder and at the granter on one time axis.
Several papers state this openly: Nerio and PaxosLease bound rates against real time @vanrenesse2011 @trencseni2026a, T-Lease models a global "now" @trach2021, and the TLA+
specification of a quorum lease ported to a Raft variant uses one global timer @wang2019. The exceptions we found are CockroachDB's timestamps and the relativistic analysis of
PaxosLease (RQ3).

#figure(placement: auto,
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

Clocks can also be used without safety depending on them, which Liskov recommends where
possible @liskov1993. Nezha uses synchronised clocks to order messages on a fast path and
stays correct when they fail @geng2022. A Raft-based store uses hybrid logical clocks to
give session guarantees, which are weaker than linearizability @roohitavaf2018.

#figure(
  table(columns: (auto, auto, 1fr),
    table.header[Mechanism][Affects][Timing assumption as stated],
    [Election timeout, heartbeat], [Liveness], [broadcastTime ≪ electionTimeout ≪ MTBF @ongaro2014],
    [PreVote, CheckQuorum], [Liveness], [As above; outcome under partial connectivity depends on partition shape],
    [Leader lease (lease reads)], [*Safety*], [Bounded clock drift in the thesis @ongaro2014; other designs in @tab:clocks],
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
    [Lease exclusion (one holder)], [@trencseni2026a @corbett2013 @kettaneh2026 @trach2021 @vanrenesse2011 @hupfeld2008 @kolbeck2011], [@trencseni2026b (PaxosLease)], [none found],
    [Raft leader lease and lease reads], [@ongaro2014 @davis2025], [none found; see @sec:lease], [none found; see @sec:lease],
    [Follower or quorum read leases], [@moraru2014 @hu2026bodega @sharma2023 @bi2022 @thiessen2025], [none found], [none found],
  ),
  caption: [Mechanisms by the model of time in which their safety has been analysed. The relativistic linearizability results are stated for physical causality in general, so they cover both relativistic columns. For Bodega, a later preprint reports an execution in which one read optimisation returns an older value after a newer one although all leases are valid @burgelin2026; we did not check it.],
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

This section is a derivation, not a finding of the survey. It was written by the AI system. A separate session of the same system reviewed
an earlier version; no person has. Lean has checked the proof steps (see _Checks_ below). The causal form of the condition and the factor $k$ parallel
the PaxosLease result @trencseni2026b. What is added is the setting of Raft, linearizability of
whole histories, ReadIndex reads, accelerating servers, static gravity, and a separation between two kinds of stale read. The physics used is standard.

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
We found no earlier statement of the rule for accelerating leaders or static gravity in the sources searched (`review/search-log.md`), and claim no priority for it.

*Proposition 3 (a milder rule, and the limits of both rules in flat spacetime).*
+ In the setting of Proposition 2, for voters of any speed below that of light, if $ T' <= frac(1 - rho, 1 + rho) dot frac(N_L, N_V) dot T sqrt(1 - beta_L^2), $ <eq:mild> then no lease read has any $C_V$ in its causal past. If, in addition, every ReadIndex lookup strictly precedes the acknowledgements it relies on, the history is causally linearizable. For an inertial leader in flat spacetime this is the classical rule.
+ Take flat spacetime and three servers. For all $beta_L, beta_V, rho in [0, 1)$ and every $T'$ above the limit in @eq:rule, some execution satisfies H1 to H3 with these speeds, clock errors and lease $T'$ and is not R2-linearizable. In particular, with ideal clocks the classical rule $T' = T$ does not give R2 when the voters recede from the leader at any speed.
+ Take flat spacetime and three servers. If the leader may fly out and back at speed $beta_L$ while the voter rests, then for every $T'$ above the limit in @eq:mild some execution satisfies H1 to H3 and is not causally linearizable: a read is stale for every observer. For ideal clocks and $beta_L > 0$ this includes $T' = T$.

_Proof._ (1) By the clock bounds, $t_D - t_A < T' \/ (N_L (1 - rho) sqrt(1 - beta_L^2)) <= T \/ (N_V (1 + rho)) <= t_C - t_B$. Since $t_A <= t_B$, $t_D < t_C$, so $C_V prec.eq.not D$. The argument for the gate now shows that no $K$ of a later
leader lies in the causal past of $D$, and the four cases show that $S$ never places $o_2$ before $o_1$ when $"resp"(o_1) prec.eq "inv"(o_2)$ and the events differ.
For (2) and (3) take ideal clocks first. (2) Take three servers $L$, $V$ and $W$ at one place, where $L$ starts a round and $V$ acknowledges it at once. $W$ misses the round; it has every entry, and its own election timeout has passed, so it keeps asking for votes. $L$ then leaves at speed $beta_L$, and $V$ and $W$ together at speed $beta_V$ in the opposite direction. At $C_V$, $V$ votes for $W$, which
commits a write and responds. $L$ serves a read at a time between $T\/(k(beta_L) k(beta_V))$ and $T'$, to a client beside it, and returns the old value. For this geometry the bounds in the proof of Proposition 2 are equalities, so $D prec.eq.not C_V$. Some total order refining $prec.eq$ therefore places the completed write before the read.
(3) Use the same servers, with $V$ and $W$ at rest and $L$ returning to them at the moment of the read. The read comes $T'' \/ sqrt(1 - beta_L^2) > T$ after the round for some $T'' < T'$ on the leader's clock, hence after the write has completed at the same place. With clock error, let the voter's clock run at rate $1 + rho$ and the leader's at $1 - rho$. This replaces $T$ by $T\/(1 + rho)$ and $T'$ by $T'\/(1 - rho)$. #h(1fr) $square$

*Reading the result.* The two rules separate two standards. With @eq:mild no signal can reveal a stale read, whether by news of a missed write or by news of what another read returned. That is weaker than linearizability in every frame, which is what Raft
satisfies without leases @aeini2026. For an inertial leader the stronger standard costs a factor $1\/k approx 1 - beta$ in lease length. For
$beta = 5 times 10^(-5)$ and $T = 10$ s the difference $T - T\/k$ is 0.5 ms; for $beta = 10^(-4)$ and $T = 3600$ s it is 0.36 s. The milder standard costs nothing for an inertial leader and a factor of about $1 - beta_L^2\/2$ for one that accelerates.
Gravity enters through $N_L\/N_V$, which for a clock on the ground and one in a GPS orbit differs from 1 by about $5 times 10^(-10)$ (our estimate). All of this is no larger than ordinary allowances for clock drift, and it matters only if the
new leader is elected, commits and responds within a comparable time. We therefore do not expect the effect to matter for present systems.

The September version of this survey conjectured that only a leader off a geodesic can lose lease time. That is wrong in two ways. In flat spacetime it fails when the standard is R2, by Proposition 3 (2). In
curved spacetime it fails even for the milder standard, because free fall does not guarantee the longest proper time: at a radius of 7000 km in the Schwarzschild field of the Earth, a clock on a circular geodesic falls behind a static clock at the same radius by 1.85 µs per orbit.

*Limits.* Proposition 2 needs a known bound on speeds and on $N$, and it covers static spacetimes only, not a rotating or changing gravitational field. The rule is tight for the worst case allowed by the bounds on speed and clock error in flat spacetime, shown for three servers, not for a known trajectory. We did not show that it is tight with gravity.

*Checks.* _Machine-checked proofs._ Theorem 1, the remarks on weakening its condition, and Propositions 2 and 3 are formalised in Lean 4 with Mathlib (`proofs/`). The build
fails if a proof is incomplete or uses an axiom beyond Lean's three standard ones. The formalisation takes H1 to H3 as assumptions. This includes standard results that we did
not derive from the protocol, such as Leader Completeness. Static spacetime enters as a metric space of travel times with speed and rate bounds along paths, not as a Lorentzian manifold. The executions of
Proposition 3 are lists of events at leaders and voters with zero delay between servers at the same place; they do not include each server's log. For early reads the same construction satisfies all assumptions of Theorem 1, so they are consistent. Lean establishes
that the conclusions follow from the definitions. Whether the definitions capture Raft and R3-linearizability still needs a human reader.

_Numerical check._ `analysis/lease_condition.py` samples 100,000 random configurations for each of six checks of Propositions 2 and 3, with ideal clocks and piecewise inertial paths in three space dimensions, and found no violation. Seven deliberately wrong conditions, among them the time-dilation factor in place of $k$, were all rejected.
It does not test Theorem 1 or gravity.

_Simulation._ A discrete-event simulator of Raft in one space dimension (`sim/`) judges each read only by which events a signal could connect. With ideal clocks, a
leader passing the voters at constant speed $0.6 c$ and then losing contact, and $T = 150$ ms, the classical lease $T' = T$ gave reads whose freshness depends on the observer in 800 of 1000 runs, and reads stale for every observer in none. With $T' = T\/k$ neither occurred.
In runs in which the leader flew out and back at $0.9 c$, the classical lease gave reads stale for every observer in 457 of 1000 runs, and the rule @eq:mild in none. These rates describe the settings, not real systems, and random schedules hide small excesses: they could not tell some wrong rules from right ones. We therefore added schedules without slack and searched for the longest lease without a bad read.
It lies within $0.006 T$ of the limits $T\/k$ and $T sqrt(1 - beta^2)$ at all ten speeds from 0 to $0.9 c$ (`sim/results/`). The simulator and its tests were checked by planting 24 faults in the code. The tests noticed 23; the last one does not change what the simulated protocol does.

= Threats to validity

*The study is AI-driven.* The same AI system proposed the questions, searched, screened, extracted, wrote, reviewed its
own draft and derived @sec:lease. Its errors are likely to be correlated across these steps, so
agreement between them is weak evidence. The second review, by a separate session, found errors that the first had missed, which shows both that such reviews help and that errors remain likely. Independent human checking is the main thing this study lacks.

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
Several decisions were borderline. The criterion of a central communication or clock model was first applied unevenly to papers that mention clocks only in passing, and was then
applied strictly to all of them (@sec:ai).

*Reading depth.* Claims about 28 of the 64 studies rest on partial readings, and for 34 the depth
was not recorded (`review/studies.csv`). Statements that a study does not treat something are correspondingly less certain.

*Identification.* The September stage relied on targeted web search, and its queries were partly seeded with known items,
which biases toward known work. The December stage covered arXiv, OpenAlex, alphaXiv and, for ACM and IEEE only, the
top of Crossref's relevance ranking. Most Crossref records were off topic, and the second AI review named three relevant studies that had not been screened, two of which no query had returned, so relevant work was probably missed. Its lease and
relativity queries were not repeated for the partition, wireless and delay literature. Only counts survive from the 149 records of the
first search pass, not the records themselves, so that pass cannot be
reproduced and its exclusions were not re-screened. Forward snowballing
depends on Litmaps' index, which does not cover one intended seed; for that
seed and for Gilbert and Golab, citing works were taken from OpenAlex and
Semantic Scholar instead of Google Scholar, and those indexes may miss citations
from venues they cover poorly. The relativistic strand is small, but the update shows that it grows within
weeks. The Raft-under-faults strand is large, and it is represented rather than exhausted.

*Retrieval.* Twelve studies were excluded only because their full texts could
not be obtained, five in September and seven in December. At least five look on topic, judging by title, abstract or a paper that cites them: a Raft extension for spaceborne systems in which clients set a delay limit and
followers may serve stale reads within it @ye2025, a Raft variant with leases, a Raft variant with two clocks, an algorithm for local reads whose later generalisation is included @bi2022, and an early leader election with quorums and expiry times
(`review/studies.csv` lists all twelve). Where only a
preprint was available, it was used in place of the published version.

= Conclusion and next steps

Physics changes little about Raft's log. Its safety survives relativistic
causality, and we expect its liveness to see physics only as delay and clock rate. The point of
contact is the lease, which turns local elapsed time into a claim about other nodes. The literature states
that claim almost always in a common time. The one relativistic analysis found covers
PaxosLease with inertial participants. For Raft we offer a causal condition under which lease reads keep the strongest relativistic
linearizability property, and timer rules that enforce it for moving servers and in static gravity. In flat spacetime, already with three servers, no longer lease guarantees linearizability in every frame in the worst case that the bounds allow. Lean has checked them from stated assumptions; the assumptions, the definitions and the text await review by a person.

Open questions:

+ Can the assumptions of Theorem 1 be derived from a mechanised model of the protocol, such as the Coq proof of Raft @woos2016, and does the theorem extend to membership changes and leadership transfer?
+ What is the best rule for servers with known trajectories, such as satellites on published orbits, and what replaces Proposition 2 in a spacetime that is not static?
+ Do follower, quorum and roster leases @moraru2014 @hu2026bodega admit the same treatment, and does CockroachDB's timestamp-based disjointness @kettaneh2026 have a causal formulation?
+ In which realistic configurations, such as satellites, ground–orbit links and interplanetary distances, do the factors in @eq:rule exceed the margin already allowed for clock drift?

#bibliography(("refs.bib", "refs-update.bib"), style: "ieee", title: "References")
