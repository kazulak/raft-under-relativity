# Raft and Relativity

> **This is an AI-driven study.** Claude, an AI system made by Anthropic, did the searches, the reading, the derivations,
> the code and the writing. Tomasz Kazulak asked the question, set the scope and approved the first selection of studies in September 2026.
> It is **not** peer reviewed, and no person has independently checked the study selection, the extracted data or the proofs.

**[Read the paper (PDF)](paper/main.pdf)**: the main text is under five pages; the proof and the survey details are in appendices.

## The question

During a lecture on distributed consensus I asked myself: would [Raft](https://raft.github.io) still work if its nodes were far apart and moving
relative to each other, so that signals take real time, clocks tick at different rates, and nobody agrees on what happens "at the same time"?

## The short answer

1. **Raft's log is fine.** It never uses a clock to decide what is safe. Others have proved that it stays correct under relativity
   (Jayanti 2025; Aeini and Golab 2026).
2. **One optional shortcut can break: the lease read.** The leader trusts its own clock to know that nobody else has been elected.
   With moving servers it can return old data.
3. **The repair is small.** Shorten the lease by the relativistic Doppler factor. For satellites in low Earth orbit that is about 0.5 ms on
   a 10 s lease, no larger than ordinary clock error. The factor was published earlier for a similar protocol, PaxosLease (Trencséni 2026).

This is not a problem for today's systems. It is mainly a clean example of which guarantees depend on time and which do not.

## Which guarantees change?

| Guarantee | What it compares | Under relativity |
|---|---|---|
| FIFO order | Two events at one sender | Same |
| Causal order | Events linked by messages | Same: no message outruns light |
| Total order | The servers' delivery sequences | Same: the protocol chooses the order |
| Real-time order (linearizability) | "A ended before B began", anywhere | **Changes**: observers can disagree |
| Timed promises (leases) | Clocks at different places | **Changes**: clocks run at different rates |

The first three form the classic hierarchy of ordered broadcasts (Hadzilacos and Toueg 1994). Relativity leaves it alone. It affects only guarantees
that also mention time, and there "before" has to mean "a signal could get from one to the other".

## Interesting findings

- **There are two kinds of stale read.** If servers fly apart, a read can be stale for some observers and fresh for others. If the leader flies out and comes
  back, as in the twin paradox, its read is stale for everyone.
- **You cannot avoid the clock.** Without some assumption about time, a fault-tolerant linearizable store cannot serve local reads at all (Katsarakis and others 2025).
  Raft's ReadIndex needs no clock, but costs a round trip.
- **Ordinary networks are the bigger risk.** With failed links in a connected network, plain Raft had a leader only 42% of the time in one experiment (Zhang and others 2017).
- **Relativity and leases had met in one study** among the 64 we looked at. Scopus and Web of Science were not searched, so there may be more.

## Watch it happen

[`sim/`](sim/README.md) is a small Raft simulator with a viewer. In its playground you see the computers and their messages, and you can grab a computer and throw it at up to 95% of light speed.
Twelve lessons then change one assumption at a time.
You need [Rust](https://rustup.rs).

```
cd sim
cargo run --release
```

![A leader comes home from a fast trip and gives old answers](sim/images/playground.png)

## What still needs a person

- Judging whether the assumptions in the [Lean proofs](proofs/README.md) describe Raft. Lean only confirms that the conclusions follow from them.
- Reviewing the December 2026 study selection, and the blind re-screening of 20 records (`review/blind-check.csv`, not filled in).

## Repository contents

| Path | Contents |
|---|---|
| `paper/` | The paper. Build with `typst compile paper/main.typ`. `refs.bib` is exported from Zotero; `refs-update.bib` holds newer references. |
| `proofs/` | Lean 4 proofs of the lease condition. Run `lake build` there. |
| `sim/` | Raft simulator, viewer, experiments and results (Rust). |
| `analysis/lease_condition.py` | Numerical check of the lease rules. Python 3, no dependencies. |
| `review/method-and-ai-use.md` | Full method, who did what, corrections and limits. |
| `review/search-log.md` | Exact queries, dates, hit counts and failed sources. |
| `review/cards.md` | Notes on each of the 64 studies. |
| `review/*.csv`, `review/litmaps-forward.bib` | Every screened record with its decision, and the citation export. |

The AI systems were Claude in chat (version not recorded) and Claude Code with Claude Opus 5.5 (September and October 2026) and Claude Opus 5.6 (December 2026).

An earlier version of this repository was a Raft simulator in Julia. An audit found defects that voided its results, and I restarted from the
literature. That code remains in the git history, before commit `396b3c8`.

## License

MIT, see [LICENSE](LICENSE).
