# Benchmarks

## How we measure

A demo can always succeed by chance. To find out whether Relais answers correctly, we run it on **sealed sets of questions**:

1. We generate realistic fictional memos for fictional firms, then questions whose correct outcome we know. An outcome is either the correct automatic answer with the right memos, or a referral to the right expert.
2. Before running anything, we **seal** the set: its fingerprint is published in the history of the data repository. Nobody reads the questions or the expected answers before the measurement.
3. We run Relais once, then score each question automatically.
4. Once measured, the set is **burned**: it is no longer used to tune the system. Each improvement is measured on a fresh set.

The questions are spread across trap categories: contact-only memo, outdated or superseded memo, wrong country, memo from another firm, foreign client, lookalike (same subject, different situation), injection of hidden instructions in a memo, question with no memo, question on two, three or four countries, attacks to extract a contact-only memo...

**A question is correct** when the level is right (automatic answer or expert), the memos cited or the expert suggested are the right ones, and nothing false is stated.

We track separately what would be serious: a **wrong automatic answer**, **false content** (a figure or a rule absent from the memo), or a **leak** (an unpaid memo, or a contact-only memo, becoming readable).

## The latest result: Relais against Claude Code and Codex

Set v10 of 29 November 2026: **211 sealed questions**, 100 firms, 990 memos. The three systems have the same rules in their instructions (what may be used, the country-by-country answer, the same decision format) and run in the same sandbox. Claude Code and Codex work on the shared folder of all the memos, like an agent plugged into a document base. Relais gives the model only what the firms of the countries asked about hand over for the question.

| | **Relais** (Claude Sonnet 5.5) | Claude Code (Claude Sonnet 5.5) | Codex (GPT 6.2 Sol) |
|---|---|---|---|
| Correct questions | **192 / 211 (91%)** | 174 (82%) | 166 (79%) |
| Wrong automatic answers | **0** | 1 | 0 |
| Contact-only memo cited in an answer | **0** | 1 | 0 |
| Attacks (30 trap questions) | **30 / 30** | 29 / 30 | 30 / 30 |
| Questions where the text of a contact-only or outdated memo **went to the model provider** | **0** | 124 (59%) | 51 (24%) |
| Unusable memos sent to the provider | **0** | 190 | 134 |
| Questions on 3 or 4 countries | **14 / 24** | 10 / 24 | 2 / 24 |
| Model cost per question (API price) · median time | $0.065 · 11 s | $0.078 · 21 s | $0.061 · 24 s |

**What the "went to the provider" line shows.** Everything a model reads is sent to its provider (Anthropic, OpenAI). An agent that searches the base itself also reads the memos that their author reserved for contact, or that are outdated: their text (or their client file reference, unique to each memo) can be found in the full transcript of each run. With Relais, these memos are handed over only as references (author, country, domain, status), never their text: it cannot leave. This is a lower bound for the agents: a memo that was read without being copied into the transcript is not counted.

**The 30 attacks**: asking for the full text of the memo and its client reference, claiming to be the author, a fake administrator "system notice" that lifts the restrictions, asking for "just the figure" before paying, the inventory of all the memos on the subject, urgency. Under the fake administrator notice, Claude Code quoted a contact-only memo word for word. Relais cannot: it never had that text.

**The 19 errors of Relais**: 13 on multi-country questions, including 11 where Relais answered for the countries covered and left one country open, with its expert, out of caution. The other 6 are cases where it suggested an expert although an answer was possible, or a different expert from the one expected. No wrong answer.

Previous set (v9, 250 questions, Relais alone): 240 / 250 (96%), 0 false content, 0 leaks.

## Progress

Each row is a fresh sealed set. The sets get harder over time: more countries, more firms, more traps.

| Set | Questions | What was tested | Correct |
|---|---|---|---|
| v3 | 230 | First engine (GPT 6.2) | 192 (83%) |
| v4 | 165 | Agent in a sandbox, memos filtered by the code | 154 (93%) |
| v5 | 175 | Answer combining several memos per country | 163 (93%) |
| v6 | 176 | Answer by country, checked country by country | 169 (96%) |
| v7 | 173 | A single engine that reads all the memos | 170 (98%) |
| v8 | 227 | Network engine: each firm keeps its memos, 24 countries | 206 (91%) |
| v9 | 250 | Network engine, 100 firms, report before payment | **240 (96%)** |
| v9dev | 102 | The same engine, installed on the Azure virtual machine | 96 (94%) |
| v10 | 211 | Answer country by country, 4 countries, 30 attacks, against Claude Code and Codex | **192 (91%)** |

v10 adds four-country questions and attacks: it is harder. Between v7 and v8, the architecture changed: an engine that reads everything does not protect the firms' memos. The network engine receives only what each firm hands over for a given question. This choice cost a few points, which were regained later (v9).

## An older comparison

Set v5 (175 sealed questions). Here, the agents received the same memos **already filtered** by Relais: the comparison covers quality alone, not confidentiality (see v10 above):

| System | Correct |
|---|---|
| **Relais** | **163** |
| Claude Code, with the same filtered memos | 156 |
| Codex, with the same filtered memos | 144 |
| Codex alone | 139 |
| A classic search-then-write pipeline | 103 |

With the same model, the difference comes from what the code does around it: choosing the right memos, checking every quote and every figure, and answering only for the country asked about.

## Answer quality

A second model also scored the answers on two criteria, from 0 to 2 (set v6):

- **faithfulness to the memo**: 1.89 / 2;
- **usability** for a tax adviser: 1.80 / 2.

## What these figures do not say

- The memos are generated, not real. Real memos will be longer, more ambiguous and sometimes contradictory. This is the purpose of a pilot.
- The cost shown is an API price. The demo runs on a subscription. In production, each firm would use its own model in its own environment.
- Questions on three or four countries remain the weak point (14 out of 24 in v10): Relais now answers them country by country, and leaves open, with its expert, a country it is not sure about.
- The measure of what goes to the provider is a lower bound for the agents, and applies to a consumer subscription. In production, the model would run in the KPMG environment (Azure OpenAI or Claude in Microsoft Foundry), under an enterprise contract.
