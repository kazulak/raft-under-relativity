# Raft under Relativity

> **This is an AI-driven study.** Claude, an AI system made by Anthropic, proposed the
> research questions, ran the searches, screened the records, extracted the data, derived
> the lease condition and wrote the paper, the review files and this README. Tomasz Kazulak
> posed the question, set the scope, supplied some full texts and approved the September 2026
> screening decisions. The author has not yet reviewed the December 2026 update. The study has **not**
> been peer reviewed, and no human has independently checked the screening, the extraction or
> the proofs.

**Raft under Physical Communication Models: What Relativity Changes, and What It Does Not.**
A structured literature survey, revised 23 December 2026. [Read the paper (PDF)](paper/main.pdf).

## Origin

This project began as a question I asked myself during a lecture on distributed
consensus: would Raft still work if its nodes were far apart and moving relative
to each other, so that signals take real time to arrive, clocks tick at
different rates, and the nodes cannot agree on what happens "at the same time"?
I wanted to know whether anyone had answered it, and where the answer would
actually matter. This AI-driven survey is how I looked for the answer.

## What the literature shows

The survey covers 64 studies: 41 from September 2026 and 23 added in December 2026. Reading
depth was uneven and is recorded per study in `review/studies.csv`.

1. **The safety of Raft's log needs no clocks.** It depends on no timing assumption, and it has
   been proved to survive relativistic causality (Aeini and Golab 2026; Jayanti 2025).
2. **Work on delay, loss and partitions mostly concerns liveness and performance.** The
   exceptions are safety violations found in implementations.
3. **Leases are where clocks matter for safety.** Most lease designs assume a bound on clock rates or a
   bound on the difference between clocks, and nearly all compare distant events in a common time. One study, *PaxosLease in
   Relativistic Inertial Frames* (Trencséni, October 2026), analyses leases in special
   relativity, for a protocol other than Raft and for inertial participants. No study was found
   on Raft's leader lease or lease reads in relativistic spacetime, or on any lease under
   acceleration or gravity. Scopus and Web of Science were not searched, and ACM and IEEE
   publications were searched only through Crossref metadata.

## What this study adds (AI-derived, not reviewed by a person)

Section 7 of the paper gives a condition under which Raft with lease reads is linearizable in
every frame, with one common linearization: every lease read must lie in the causal past of the
moment at which each voter in the lease quorum may vote again.

- For an inertial leader in flat spacetime this holds if the usual lease bound is also divided by
  the relativistic Doppler factor k = √((1+β)/(1−β)), where β bounds the voters' speed relative to the
  leader as a fraction of the speed of light. The same factor appears in the PaxosLease result above.
- If the leader accelerates, a second factor k for its own speed is needed. Static gravity adds the ratio of the
  slowest leader clock to the fastest voter clock. In flat spacetime, already with three
  servers, no longer lease guarantees linearizability in every frame in the worst case that the speed and clock bounds allow.
- The usual bound alone, with an inertial leader, still prevents any stale read that a signal could
  reveal. It does not give linearizability in every frame. A leader that flies out and back can serve
  reads that are stale for everyone unless its lease also shrinks by √(1−β²).
- The cost is small: 0.5 ms for a 10 s lease between satellites in low Earth orbit (β = 5·10⁻⁵).

This replaces a conjecture in the September version that was wrong. The proofs are written out in the
paper and [machine-checked in Lean](proofs/README.md). Lean confirms that the results follow from the stated
assumptions about Raft. It cannot confirm that those assumptions describe Raft correctly, and no person has reviewed them. The
timer rules are also checked numerically, for ideal clocks, by `analysis/lease_condition.py`.

## Learn Raft by watching it

[`sim/`](sim/README.md) is a Raft simulator in Rust with an interactive viewer. Twelve lessons start with a healthy cluster and
change one assumption at a time: crashes, partitions, bad clocks, the speed of light, and a leader that flies away.

```
cd sim
cargo run --release
```

![A leader that flies away, as seen by a moving observer](sim/images/flies-away-moving-observer.png)

The [experiments](sim/results/README.md) measure how often each way of reading goes wrong. They describe this simulator, not a production system.

## Open questions

1. Can the theorem's assumptions be derived from a mechanised model of Raft itself, and does it extend to
   membership changes and leadership transfer?
2. What is the best timer rule for servers on known paths, such as satellites, and what works in a spacetime that is not static?
3. Do follower, quorum and roster leases admit the same treatment?
4. In which realistic configurations do these factors exceed the margin already
   allowed for clock drift?

## What has not been done

- The blind human re-screening planned in September. `review/blind-check.csv` holds the 20 sampled
  records with empty decision columns, so there is no agreement rate.
- A human review of the December searches, inclusions, cards, proofs and simulator, including whether the Lean definitions describe Raft.
- Searches of Scopus, Web of Science, IEEE Xplore and the ACM Digital Library. Three dblp queries
  were attempted and failed.
- Full reading of most included studies, as far as the records show.

## Repository contents

| Path | Contents |
|---|---|
| `paper/main.typ`, `paper/main.pdf` | The paper. Build with `typst compile paper/main.typ`. |
| `paper/refs.bib` | Bibliography, auto-exported from Zotero by Better BibTeX. Don't edit it by hand. |
| `paper/refs-update.bib` | References added in December 2026, not yet in Zotero. |
| `review/search-log.md` | Exact queries, dates, hit counts, failed sources, screening codes, departures from the protocol. |
| `review/studies.csv` | September records, plus every December record that reached full text: decisions, reasons, reading depth. |
| `review/update-2026-12-23.csv` | All 648 records of the December update with decisions. |
| `review/cards.md` | Data-extraction cards for the 64 included studies, written by the AI system. |
| `review/blind-check.csv` | Sample prepared for a blind human re-screening. **Not yet filled in.** |
| `review/litmaps-forward.bib` | Forward-citation export used for snowballing. |
| `proofs/` | Lean 4 proofs of the lease condition. Run `lake build` there. |
| `sim/` | Raft simulator, viewer, experiments and their results (Rust). |
| `analysis/lease_condition.py` | Numerical check of the timer rules, with failure controls. Run `python analysis/lease_condition.py` (Python 3, no dependencies). |

Full texts were kept locally and are not redistributed. The paper's method,
AI-use and threats-to-validity sections describe how the survey was done and
where its limits are.

## AI systems used

| Stage | System | Work |
|---|---|---|
| September 2026, chat | Claude (model version not recorded) | Research questions, search strings, first searches and screening, first draft |
| September and October 2026, repository | Claude Code, Claude Opus 5.5 | Screening, full-text retrieval, extraction, citation chasing, claim checks, README |
| December 2026, repository | Claude Code, Claude Opus 5.6 | Critical review of the first version, update search, 23 new cards, lease condition and proofs, Lean formalisation, Rust simulator and experiments, rewriting. A separate session then reviewed the result adversarially, and its findings were worked in |

Both December reviews were made by the same family of AI systems that wrote the study. They are not
independent reviews. The paper lists what the second one changed.

## History

An earlier version of this repository was a Raft simulator in Julia. An internal
audit found defects that voided its results, and I restarted the project from
the literature: first establish what is known, then decide what is worth
building. The Rust simulator in `sim/` is new and shares no code with it. The Julia code remains in the git history, before commit
`396b3c8`.

## License

MIT, see [LICENSE](LICENSE).
