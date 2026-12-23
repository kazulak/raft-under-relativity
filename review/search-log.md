# Search log and screening rules

Written by Claude Code (Claude Opus 5.6) on 2026-12-23. Sections 1 and 2 were recovered from
`review/protocol.md`, which was deleted from the tree in September 2026 and is still readable with
`git show 396b3c8:review/protocol.md`. An AI agent ran every search listed here.

## 1. Screening codes

The codes in `studies.csv` were never defined in the repository. The definitions below restate the
method section of the paper; the deleted protocol used a different numbering (E1 to E6).

| Code | Meaning |
|---|---|
| IC1 | Subject is Raft, or leader-based crash-fault replication whose results transfer to Raft, or a model of distributed computation in relativistic spacetime, or quantified relativistic or physical timekeeping in distributed systems |
| IC2 | An explicit communication, timing or clock model is central |
| IC3 | Makes a technical contribution |
| IC4 | Written in English |
| EC1 | Raft used only as a black-box orderer |
| EC2 | Byzantine-only protocol |
| EC3 | Physics without a distributed-system model |
| EC4 | Non-scholarly, or insufficient detail |
| EC5 | Duplicate |
| EC6 | Full text not obtained |
| T | December update only: title clearly outside the subject |

An `IC` code given as a reason for exclusion means that the criterion was not met.

## 2. First pass, September 2026 (general web search, at most 10 results per query)

| # | Query | Type | Hits |
|---|---|---|---|
| 1 | Aeini Golab Raft relativistic linearizability arXiv | known item | 9 |
| 2 | Jayanti "On Interplanetary and Relativistic Distributed Computing" | known item | 9 |
| 3 | Gilbert Golab "Making sense of relativistic distributed systems" | known item | 10 |
| 4 | Raft consensus satellite constellation high latency intermittent links | topical | 9 |
| 5 | consensus protocol delay tolerant network interplanetary Paxos Raft space | topical | 9 |
| 6 | Raft liveness partial network partition PreVote CheckQuorum Omni-Paxos | topical | 9 |
| 7 | analytical model Raft leader election time packet loss network delay | topical | 10 |
| 8 | Raft leader lease clock drift linearizability violation bounded clock | topical | 10 |
| 9 | consensus DTN intermittent connectivity replicated state machine space mission | topical | 9 |
| 10 | relativistic clock synchronization distributed algorithms proper time leases | topical | 9 |
| 11 | Messerschmitt "Relativistic timekeeping, motion, and gravity in distributed systems" | known item | 9 |
| 12 | BALLAST Raft timeouts non-stationary WAN arXiv 2512.21165 | known item | 9 |
| 13 | Raft consensus wireless UAV vehicular ad hoc performance | topical | 9 |
| 14 | "Raft consensus reliability in wireless networks: probabilistic analysis" | known item | 10 |
| 15 | leases relativity "twin paradox" distributed systems proper time lease safety | topical | 9 |
| 16 | arXiv 2604.08298 asynchronous quantum distributed computing causality | known item | 10 |

Total: 149 records. Individual records were not kept.

**Departures from the September protocol.**
- The database strings S1 to S4 for Scopus, Web of Science, IEEE Xplore and ACM were written but never run.
- The protocol called S2 and S3 "gap-defining". Approximations of both were run in December, on arXiv and OpenAlex only.
- The protocol required a blind re-screen of 20% of records after at least seven days, with Cohen's kappa. It has not been done. `blind-check.csv` is the prepared sample, with its decision columns empty.
- The protocol limited Raft studies to 2014 to 2026. No included study breaks this rule.

## 3. Update search, 2026-12-23

| Source | Exact query | Records | Status |
|---|---|---|---|
| arXiv A2 | `cat:cs.DC AND abs:raft AND (abs:lease OR abs:leases OR abs:clock OR abs:clocks)` | 5 | complete |
| arXiv A3 | `cat:cs.DC AND (abs:relativistic OR abs:"special relativity" OR abs:"light cone" OR abs:"relativity of simultaneity" OR abs:"proper time" OR abs:minkowski OR abs:spacetime)` | 28 | complete |
| arXiv A4 | `(cat:cs.DC OR cat:cs.OS OR cat:cs.DB) AND (abs:lease OR abs:leases) AND (abs:consensus OR abs:paxos OR abs:linearizable OR abs:linearizability OR abs:replication)` | 10 | complete |
| OpenAlex O2 | `title_and_abstract.search:("raft consensus" OR "raft protocol" OR "raft algorithm" OR "raft leader") AND (lease OR leases OR "clock drift" OR "clock skew" OR "proper time" OR relativistic OR relativity OR spacetime OR "light cone" OR "speed of light")` | 6 | complete |
| OpenAlex O3 | `title_and_abstract.search:("distributed system" OR "distributed systems" OR "distributed computing" OR "distributed algorithm" OR "distributed algorithms" OR linearizability OR linearizable OR "state machine replication") AND ("special relativity" OR "general relativity" OR "light cone" OR "light cones" OR "relativity of simultaneity" OR minkowski OR "proper time" OR "relativistic distributed" OR "relativistic linearizability"),primary_topic.field.id:17` | 22 | complete |
| OpenAlex O4 | `title_and_abstract.search:("leader lease" OR "leader leases" OR "master lease" OR "master leases" OR "quorum lease" OR "quorum leases" OR "read lease" OR "read leases" OR "distributed lease" OR "distributed leases" OR "lease negotiation" OR paxoslease)` | 166 | complete; mostly property leases |
| dblp D2 | `raft lease\|clock` | none | **blocked**: response was not JSON |
| dblp D3 | `relativistic distributed\|linearizab\|consensus\|computing` | none | **blocked** |
| dblp D4 | `lease paxos\|consensus\|linearizab\|quorum\|replicat\|fault\|negotiation\|leader` | none | **blocked** |
| alphaXiv | "Papers analysing leases, physical clocks or clock-based coordination in distributed systems under special or general relativity" | 10 | complete (ranked list) |
| alphaXiv | "Lease-based local reads and leader leases in Paxos or Raft replication, with stated clock assumptions" | 12 | complete (ranked list) |
| alphaXiv | "Distributed computing, consensus or consistency models formulated in relativistic spacetime or with light cones" | 9 | complete (ranked list) |
| Crossref X1 | `raft lease read linearizable clock` | 80 | top 40 for ACM and top 40 for IEEE |
| Crossref X2 | `leader lease consensus clock drift` | 80 | as X1 |
| Crossref X3 | `relativistic distributed computing linearizability consensus` | 80 | as X1 |
| Crossref X4 | `special relativity time dilation distributed consensus lease` | 80 | as X1 |
| Crossref X5 | `paxos quorum lease replicated reads` | 80 | as X1 |
| Scopus, Web of Science | none | none | **not run** |
| IEEE Xplore, ACM DL (own search) | none | none | **not run**; reached only through Crossref |

The Crossref queries used `query.bibliographic`, one publisher at a time (member 320 for ACM, 263 for
IEEE), publications from 1978. They match titles and other metadata, not full texts, and only the top of a
relevance ranking was kept (Crossref reported between 596 and 558,280 matches per query and publisher).
dblp and the Semantic Scholar search were tried again later the same day and were still **blocked**
(HTTP 202 without data; HTTP 429).

A blocked or unrun source is not evidence that nothing exists there.

**Citation chasing.** Works citing `gilbert2014`, `jayanti2025`, `landers2026`, `davis2025`,
`trencseni2026b` and `almeida2024` were taken from Semantic Scholar, and works citing `gilbert2014`,
`jayanti2025`, `aeini2026` and `trach2021` from OpenAlex. Semantic Scholar refused the query for
`aeini2026` (HTTP 429, **blocked**, also on a later retry); OpenAlex listed no citing work for it. The reference list of
`landers2026` was scanned for relativity terms, and `trencseni2026b` was read with its reference list.
General web searches were also used to locate full texts. They led to four further records
(`web:full-text lead`), two of which were included. Their other results were not screened systematically; one
that looks relevant, "Omega Meets Paxos: Leader Election and Stability without Eventual Timely Links", was noticed and not followed up.

**Counts.** The six database queries gave 237 records, 218 after merging. alphaXiv added 15, forward
chasing 30 and the reference lists 2 (U001 to U265). The Crossref queries gave 366 distinct records, of which 353 remained
after merging, and web leads added 4 (U266 to U622). `update-2026-12-23.csv` lists all 622 with decisions:
13 had already been screened in September and 609 were new. Of the new ones, 498 were excluded on title, 81 on title
and abstract, and 30 went to full text (8 not obtained, 3 excluded, 19 included). Spanner
(`corbett2013`), tagged as background in September, was re-tagged as a study and included, which makes 20
additions. *Paxos Made Live* (`chandra2007`) was excluded at full text and is cited as background.

Decisions in this update were made by one AI agent. The author has not yet reviewed them.
