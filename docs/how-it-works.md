# How it works

## The problem

In a network like KPMG, the same question comes up from one country to another. For example: *"Our client sells SaaS subscriptions in India: which GST applies?"*. The answer often already exists in a memo written by KPMG India for another client. But the person asking in Paris does not know that. So they ask a local expert for advice, which takes days and costs several thousand euros. The existing memo, meanwhile, earns its author nothing.

## The idea

Relais connects the question to the memo that already answers it, without anyone losing control of their work:

- **the author keeps ownership** of the memo. They are cited and notified at each use, and their firm receives 100% of the internal recharge;
- **the requester pays a fraction** of the price of expert advice, after seeing what they are buying;
- **nothing is invented**: every sentence of the answer quotes an exact extract from the memo. Whatever rests on no memo is removed or referred to an expert.

## Two levels

| | Level 1: automatic answer | Level 2: expert |
|---|---|---|
| When | A memo in the network answers the question | No memo answers, or one covers only part of it |
| What you receive | The quoted answer, by country, and the full memos | The contact of the closest author, then their quote |
| Price (assumption) | €500 per country report | About €3,000, minus what was already paid at level 1 |
| Who is paid | The author's firm, 100% | The expert's firm |

Contacting an author is always free. A paid report can be disputed for 7 days on a specific ground (inaccurate quote, outdated memo, wrong country, off topic). The code or an automated judge decides, and a reviewer from the author's firm handles the appeal.

## The journey, step by step

**1. Sign-in.** You sign in with your firm's account (single sign-on; Entra ID at KPMG in time). Paying requires confirming a second factor.

**2. The question leaves encrypted.** The question is encrypted before it enters the network. Only the network's engine can read it. The router, which connects everyone, sees only encrypted data: it handles identity, routing and the payment ledger, never the content.

**3. The engine finds the countries concerned.** For the SaaS question: India and Germany. A country mentioned only as context does not trigger a search.

**4. The firms hand over their memos, for this question only.** Each firm keeps its memos at home (one "node" per firm). For this question, it hands the engine its published memos on the law of the countries concerned. They are signed, encrypted for the engine and recorded in the firm's log. An outdated or contact-only memo is never read in full.

**5. The agent reads and writes.** A model (Claude Sonnet 5.5 in the demo) reads these memos in an isolated folder, with a Python tool locked in a sandbox with no network. It writes one answer per country, and every sentence carries the exact extract that supports it. The folder is deleted after the question. The engine keeps only the memos it cites.

**6. The code checks everything.** Before anything is offered:
- every quote must appear **word for word** in the memo;
- every figure (rate, threshold, amount) must **appear in the memo**, otherwise the sentence is removed;
- the memo must be **in force**, **published** and reviewed by the author's firm;
- it must concern the **law of the country asked about**: if you ask about India, only India answers.

**7. The report before payment.** The requester sees what was found, without the answer itself: by country, the author, the firm, the date, and how the situation is close or exact. They also see the aspects covered (rates, scope and so on) and a **confidence score calculated by the code**, not by the model. They can refine their question, answer "No" if it is not their situation, or choose which reports to buy.

**8. Payment and answer.** The requester chooses the countries, enters a matter code and confirms with their second factor. They receive:
- the answer, by country, with each sentence accompanied by its quote and translation;
- the full memos cited;
- a **receipt signed** by the engine: the fingerprint of the answer and of each memo. The app checks it itself, on your Mac, with the engine's public key pinned in the app: first the signature, then the fingerprint of what is displayed (every sentence, every quote, the payments, the memos). At the slightest mismatch, the receipt is marked "NOT verified";
- a PDF report watermarked with the requester's name.

**9. See also.** Relais points out memos from other firms that dealt with the subject for a client located in the country, for example KPMG France for a client in India. These memos are not read by the engine and are not charged: you can simply contact their author for free.

## What runs for the demo

| Element | Demo | In production at KPMG |
|---|---|---|
| Firms | 100 fictional firms, 990 fictional memos | The volunteer member firms |
| Hosting | One Azure virtual machine (Austria): router, engine, 101 nodes | One node in each firm's environment |
| Sign-in | Authelia (OpenID Connect) with test accounts | Entra ID, with KPMG's second factor |
| Model | Claude Sonnet 5.5 on a subscription, in a sandbox | Each firm's own model in its own environment (Azure OpenAI or Claude in Microsoft Foundry) |
| App | macOS, native | macOS and Windows |

## What remains for a pilot

- The Windows client (the Mac app follows the same API contract).
- Connecting Entra ID and the real internal payment (matter codes, recharge).
- A model hosted in the KPMG environment, with no individual subscription.
- Questions on three or four countries: Relais answers them country by country, but still sometimes leaves a country open out of caution. This is the measured weak point.
- A pilot with two or three volunteer firms, using their real memos.
