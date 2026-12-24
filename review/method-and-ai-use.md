# Method, AI use and limits in full

The [paper](../paper/main.pdf) gives a short version of this. The text below stood in the paper until 24 December 2026, when the paper was simplified. It is
kept because it records how the survey was done, what the AI system and the author each did, and which errors were corrected. It was written by the AI system. Names in square brackets are keys in `paper/refs.bib` and `paper/refs-update.bib`.

On 24 December 2026, at the author's request, Claude Code (Claude Opus 5.6) shortened the paper and rebuilt it around the hierarchy of ordered broadcasts, which the author suggested. The selection of studies, the theorem and the proofs did not change.

## Research questions

- **RQ1:** Under which communication models have Raft and equivalent protocols been analysed, for which properties, and with which methods?
- **RQ2:** Which Raft mechanisms depend on timing or clock assumptions, for safety or only for liveness, and how are those assumptions stated?
- **RQ3:** Which models of distributed computation in relativistic spacetime exist, and what correctness results do they establish?
- **RQ4:** To what extent have clock-dependent mechanisms been analysed under relativistic or otherwise physically grounded models of time?

## Method

This is a structured survey rather than a full systematic review. It follows
the reporting logic of PRISMA 2020 [page2021] without claiming its complete
procedure, and it uses snowballing as described by Wohlin [wohlin2014].

The survey was run in two stages. The first ran on 25 and 26 September 2026. The second, an
update on 23 December 2026, followed a critical review of the first version by the
same AI system. A smaller follow-up on the same day closed gaps found by a second AI review. `review/search-log.md` gives the exact queries, dates, hit counts, sources
that failed, screening codes and departures from the September protocol.

**Identification (September).** Sixteen targeted web-search queries produced 149 records. A
first pass removed non-scholarly pages and duplicates, screened 73 records by
title and abstract, and retained 34. Backward citation chasing from these and
from the Raft literature added 19 records. These two counts come from the
search log of that first pass; the records it excluded were not re-screened.

**Forward snowballing.** Eight seeds were chosen as the studies most central to
the question that also have few enough citations to screen completely. Five
come from the relativistic and timekeeping strand [gilbert2014, jayanti2025]
[aeini2026, messerschmitt2017, matherat2003], and three concern Raft under
network faults and leases [jensen2021, ng2023, davis2025]. Litmaps returned 56
citing records. Merging preprint and published versions and repeated entries
leaves 39 distinct works, of which 5 had already been identified. A ninth
intended seed, Mattern [mattern1992], is not indexed by Litmaps.

**Additional citation chasing.** Because the relativistic strand is small and
central, two further checks were run. Backward: the reference lists of Aeini and
Golab [aeini2026], Gilbert and Golab [gilbert2014] and Jayanti [jayanti2025]
contributed 13 records not already identified. Forward: every work citing
Gilbert and Golab or Mattern was retrieved from OpenAlex and Semantic Scholar,
since Google Scholar cannot be queried by script, contributing 20 records not
already identified. Together these added two studies [lamport1986, landers2026].

**Screening and eligibility.** Each record was first tagged as background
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

**Update (December).** The September queries ran on a general web search engine, not on a bibliographic database, and
they missed most of the lease literature. The update ran three queries on arXiv and three on
OpenAlex (237 records, 218 after merging) and three on alphaXiv (15 further records). Forward
chasing from seven works added 30 records and one reference list added 2. Crossref was then searched
for ACM and IEEE publications with five queries, keeping the 40 most relevant results per
publisher (366 distinct records, 353 after merging), and 4 records came from web searches for
full texts. Of these 622 records,
13 had already been screened in September. Of the 609 new ones, 498 were excluded on title and 81 on title
and abstract, and full texts were sought for 30. Eight could not be obtained, three were
ineligible and 19 were included at first. One reference tagged as background in September, Spanner
[corbett2013], was reclassified as a study because it states an explicit clock model for leader
leases. Three dblp queries failed and are
recorded as blocked, not as empty. Scopus and Web of Science were not searched in either stage. IEEE Xplore and the ACM Digital Library were reached only through Crossref, whose relevance ranking covers titles and other metadata, not full texts.

**Follow-up (December).** A separate session of the same AI system then reviewed the study adversarially.
It named three relevant works that had not been screened. We screened them, searched
alphaXiv three more times and the web twice, and tried again to obtain missing texts. This added 26 records. Of these, 18 were excluded on
title or abstract, 4 at full text, one could not be obtained, and 3 were included [vanrenesse2011, kolbeck2011, malkhi2005].
An author copy of a fourth study was found [hupfeld2008], and two records from the first round, one unavailable and one excluded on its abstract, proved ineligible when their texts were read. The review also showed that the criterion of
a central clock or communication model had been applied unevenly. Applying it as in the other cases removed one study included before [wang2019], which does not discuss
clocks; we still cite it as background. The result is 23 additions in December and 64 studies in total.
We did not chase the citations of the works added in the follow-up.

**Extraction and reading depth.** Each included study has an extraction card with page
references (`review/cards.md`). Decisions are in `review/studies.csv` and
`review/update-2026-12-23.csv`. Reading was uneven. Of the 23 additions, two were read in full
[trencseni2026b, vanrenesse2011] and 21 by targeted passages. Of the 41 September studies, 7 cards state a partial
reading; for the other 34 the depth was not recorded. The flow table is in Appendix C of the paper.

## An AI-driven study: who did what

This study is AI-driven. Claude (Anthropic) did most of the research work, not
only the writing. It worked through a chat interface connected to web search,
the author's Zotero library and arXiv, and as Claude Code working directly in the
project repository. We report the division of work because it bears directly on how far
the findings can be trusted. The repository history attributes the September work
in Claude Code to Claude Opus 5.5; the December revision was made by Claude
Opus 5.6. The model version used in the chat interface was not recorded.

**Performed by Claude in chat (September):**
- proposing the research questions, search strings and eligibility criteria;
- running the targeted searches and the first screening pass;
- resolving bibliographic metadata and adding records to Zotero;
- drafting the text of this article;
- a preliminary lease argument and a numerical check of it, both now replaced by Appendix A of the paper.

**Performed by Claude Code (September):**
- tagging records as background or study, merging versions, and attributing forward-snowballing records to their seeds;
- title and abstract screening of all studies against the stated criteria;
- retrieving full texts, from open-access sources and, with the author's permission, through the author's browser session, and assessing full-text eligibility;
- the additional citation chasing described in the Method;
- checking the authors, title and year of every bibliography entry that has a DOI or arXiv identifier against Crossref or arXiv;
- extracting data into one card per included study;
- checking sentences that attribute a result to a cited work against the cards.

**Performed by Claude Code (December), at the author's request to improve the study:**
- a critical review of the September version, which found the errors listed below;
- the update search, its screening, 23 new cards and the corresponding text;
- the condition, proofs and numerical script of Appendix A of the paper;
- at the author's request, the Lean formalisation of those proofs and a Raft simulator with experiments and an interactive viewer;
- an adversarial review of the result in three rounds by a separate session, which was told to find errors and had not written any of it, except for one proof that it contributed in the second round (the clock error in Proposition 3 (2)), and the corrections listed below;
- the rewriting of this article, the README and the review documentation.

**Performed by the author:**
- posing the motivating question and deciding the scope;
- choosing to reduce a full systematic review to a structured survey;
- confirming the snowballing seeds and running the forward chase in Litmaps, a citation index rather than a generative tool;
- supplying full texts that could not be retrieved automatically;
- approving the September screening and full-text eligibility decisions at two checkpoints.

**Corrections made in December.** The September version said that no study
examines leases in relativistic spacetime; one appeared on 2 October 2026 [trencseni2026b],
after the text was written but before the README repeated the claim on 6 October. It offered a conjecture that only a
non-inertial leader can lose lease time; this is true for causally stale reads
in flat spacetime but false for linearizability in every frame (Appendix A of the paper). It misdescribed one
PreVote experiment, described proof sketches as proofs, called five
unavailable studies peripheral although one is on topic, and implied a
uniform full-text reading.

**Corrections made after the second AI review.** The first draft of the December revision sorted lease assumptions into four kinds that
overlapped (the clock table in Appendix B of the paper replaces them). It left out an assumption of Theorem 1, that no operation is logged twice. It applied one inclusion criterion unevenly and overlooked four
relevant studies. The simulator's checker missed some reads that were older than a read already answered, and its random schedules could not tell some wrong lease rules from
right ones. Repairing the tests exposed an error in the simulated protocol: the rejection of a message from an old term could be counted as an acknowledgement in the new one.
The proofs were also extended to accelerating leaders, static gravity, ReadIndex reads and leases that bind the new leader instead of the voters.

**Verification status.** No human has independently checked the extraction or the
proofs. Lean has checked the steps of the proofs in Appendix A of the paper, but not whether their assumptions and definitions describe Raft. The September protocol called for a blind re-screening of 20% of
records with an agreement statistic. A sample of 20 records is prepared
(`review/blind-check.csv`, seed 20260926), but the re-screening **has not been done**, so
there is no agreement rate to report. Both reviews were
made by the same AI system that wrote the study. They are not peer review. Background
references were not checked against full texts, except the two lease classics
[gray1989, liskov1993], which were read in part. The principal risks are misattributed or
overstated claims, screening errors that a second human reviewer would catch,
errors in the proofs, and a uniform framing from a single drafting voice.

## Threats to validity

**The study is AI-driven.** The same AI system proposed the questions, searched, screened, extracted, wrote, reviewed its
own draft and derived Appendix A of the paper. Its errors are likely to be correlated across these steps, so
agreement between them is weak evidence. The second review, by a separate session, found errors that the first had missed, which shows both that such reviews help and that errors remain likely. Independent human checking is the main thing this study lacks.

**The gap was a hypothesis before the search.** The lease question was proposed
by the chat assistant in its first answer, before any screening, and it shaped
the search terms, the eligibility criteria and the choice of snowballing seeds.
The survey was therefore aimed at the gap it reports, and a reader should weigh
the RQ4 conclusion accordingly. Independent support comes from Aeini and Golab,
who name clock-based algorithms as future work in their own words [aeini2026]. The
September version illustrates the risk: it reported the gap as complete, and the December update found a study inside it.

**Screening.** Screening, extraction
and drafting were done by an AI system, and no human screened independently. In September the author approved decisions made by
the AI rather than making them, which invites automation bias. The blind
re-screening planned as a check has not been done, and the December decisions have not been reviewed by the author.
Several decisions were borderline. The criterion of a central communication or clock model was first applied unevenly to papers that mention clocks only in passing, and was then
applied strictly to all of them.

**Reading depth.** Claims about 28 of the 64 studies rest on partial readings, and for 34 the depth
was not recorded (`review/studies.csv`). Statements that a study does not treat something are correspondingly less certain.

**Identification.** The September stage relied on targeted web search, and its queries were partly seeded with known items,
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

**Retrieval.** Twelve studies were excluded only because their full texts could
not be obtained, five in September and seven in December. At least five look on topic, judging by title, abstract or a paper that cites them: a Raft extension for spaceborne systems in which clients set a delay limit and
followers may serve stale reads within it [ye2025], a Raft variant with leases, a Raft variant with two clocks, an algorithm for local reads whose later generalisation is included [bi2022], and an early leader election with quorums and expiry times
(`review/studies.csv` lists all twelve). Where only a
preprint was available, it was used in place of the published version.
