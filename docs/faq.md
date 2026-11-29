# Likely questions

Short answers, for the oral presentation.

**Why would firms share their memos?**
Because they are paid, and they give up nothing. The author's firm receives 100% of the internal recharge. The memo stays with the firm, and the author is cited and notified at each use. Today, a memo that is already written earns nothing more. With Relais, it is reused.

**What if the AI makes things up?**
The model writes, but the code decides what is shown. Every sentence must quote an exact extract from the memo. Every figure must appear in it, otherwise the sentence is removed. On the latest sealed set (211 questions), there were 0 wrong automatic answers and 0 false content. When Relais is not sure, it suggests an expert instead of answering.

**What do you see before paying?**
Which memo, which author and which firm, the date, how the situation resembles yours, and a confidence score calculated by the code. You do not see the answer itself: otherwise there would be nothing left to pay for.

**How much does it cost?**
In the demo, €500 per country report, against about €3,000 for expert advice. These are assumptions to be calibrated with KPMG. The model costs about $0.06 per question.

**What if the answer does not fit?**
You can dispute it for 7 days, on a specific ground: inaccurate quote, outdated memo, wrong country or off topic. The code or an automated judge decides, and a reviewer from the author's firm handles the appeal. You can also talk to the author for free, or move up to the expert level: you then pay the difference, not the full price.

**Where is the data?**
Each firm keeps its memos at home. For a question, it hands the engine only what concerns the countries asked about, and it keeps a record of each handover. The central router sees only encrypted data. In production, each firm's model runs in its own environment (Azure OpenAI or Claude in Microsoft Foundry).

**Why not simply use Copilot or ChatGPT on a SharePoint?**
Three reasons:
- a general assistant does not know who is allowed to read what between firms;
- it does not pay the author;
- it does not check its quotes.

On the same set of 211 sealed questions, with the same memos, Relais gets 192 against 174 for Claude Code and 166 for Codex. And Claude Code, connected to the memo folder, sent the text of contact-only memos to Anthropic on 59% of the questions. Relais can also be opened in Copilot (via Copilot Studio) as an entry point.

**Does anything go to Anthropic or OpenAI?**
Yes: everything the model reads goes to its provider. That is why Relais gives it only the usable memos, from the countries asked about, for this question. The text of a contact-only or outdated memo is never handed to it, so it cannot leave. An agent such as Claude Code or Codex connected to the memo folder reads everything: on the v10 set, text from unusable memos went to the provider on 59% of the questions with Claude Code, 24% with Codex. In production, the model runs in the KPMG environment (Azure OpenAI or Claude in Microsoft Foundry), under an enterprise contract, with no training on the data.

**And a question on three or four countries?**
Relais answers country by country. A country that no usable memo covers is neither answered nor charged: you see its expert, to contact for free.

**What does not work well yet?**
Questions on three or four countries: Relais still sometimes leaves a country open out of caution (14 correct out of 24 in v10, against 10 for Claude Code and 2 for Codex). The app exists only on Mac for now. And the demo memos are generated: a pilot with real memos is needed.

**How did you measure?**
With sets of questions sealed before each measurement, without anyone reading them. Each set is used only once. The details are in [benchmarks.md](benchmarks.md).

**What is needed for a pilot?**
- Two or three volunteer firms and their published memos.
- The Entra ID sign-in and a model in the KPMG environment.
- The matter codes for the recharge.

The app and the architecture are already there.
