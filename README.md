# Relais

**Relais** is a proposed internal solution for the KPMG network. A tax adviser or lawyer asks a question. Relais finds the memo that another KPMG firm has already written on the subject and quotes its passages word for word. The requester pays by internal recharge to the author's firm, which keeps ownership of the memo. When no memo answers the question, Relais suggests the expert who knows the subject.

This repository contains **the Mac app** (source code and a ready-to-install build) and the **documentation** to understand the project, try it and present it.

> All demo data is fictional: the 990 memos, the authors and the matters were generated for testing. No KPMG data is used.
>
> **Work in progress.** Mac app only (macOS 26 or later). The app, the answers and the documentation are in English.

![The report before payment](docs/img/report.png)

## In 30 seconds

1. You ask a question: *"Our client sells SaaS into India and Germany: which GST or VAT applies?"*
2. Relais searches the memos of the countries concerned (here KPMG India and KPMG Germany).
3. **Before you pay**, you see what was found: which memo, which author, whether the situation is close or exact, and a confidence score calculated by the code. You do not see the answer yet.
4. You choose the country reports (€500 per country in the demo, recharged internally with a matter code).
5. You receive the answer. Every sentence rests on an exact extract from the memo. A signed receipt comes with it, and you can open the full memo.

A question on several countries gets an answer country by country. A country that no usable memo covers is neither answered nor charged: the app says so, and shows its expert.

If no memo answers, Relais does not guess: it suggests the closest author (free contact, then an expert quote).

![The answer, quoted word for word](docs/img/answer.png)

## Try the app

You need a Mac running **macOS 26 (Tahoe)** or later, with an Apple or Intel chip.

**1. Install.** Paste this command into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/ncoprod/relais-kpmg/main/install.sh | sh
```

It downloads the latest version and puts it in Applications. You can also use the [releases page](https://github.com/ncoprod/relais-kpmg/releases): unzip `Relais.zip`, drag the app into Applications, then open it with right-click › Open. The app is not signed with an Apple developer certificate, and macOS asks for this confirmation once.

**2. Join the test network.** On first launch, a window asks for your **invitation code**: paste the one the team sent you (a line that starts with `relais1.`), and that is all. Keep it to yourself: it must not be published.

**3. Connect your own subscription.** The model always runs on **your** subscription, never on someone else's. You have two choices:

- **Claude** (Pro or Max): install Claude Code, run `claude setup-token` in Terminal, then paste the token into Relais (Settings › Model). The token stays in your Mac's keychain.
- **ChatGPT / Codex** (Plus or Pro): install Codex (`npm i -g @openai/codex`) and run `codex login`. Relais uses this login, and sends only the access token, never the refresh token.

Without a connected subscription, the app refuses to run a question. The details are in [docs/security.md](docs/security.md#your-model-subscription).

**4. Ask a question.** A few questions that work well on the demo memos:

- *Our client sells SaaS subscriptions from abroad to companies in India and Germany: which GST or VAT applies and who pays it?*
- *Transfer pricing: how should a captive IT services centre in India be remunerated?*
- *E-invoicing in Italy: what obligations apply to a foreign supplier?*

Payments are fictional: no money moves on the test network.

## Documentation

| Document | For whom |
|---|---|
| [Presentation memo (PDF)](docs/Relais-memo.pdf) | Understand everything in 10 minutes, benchmarks included |
| [Slides (PDF)](docs/Relais-slides.pdf) | The presentation, with the benchmark figures |
| [How it works](docs/how-it-works.md) | The full journey and what happens on the network |
| [Benchmarks](docs/benchmarks.md) | How quality is measured, and the results |
| [Security and privacy](docs/security.md) | Who sees what, and what the code checks |
| [Likely questions](docs/faq.md) | Short answers for the jury |

## The app code

The app is written in Swift and SwiftUI, native to macOS. It makes no business decisions: it displays what the network returns, and checks the signed receipt of each answer itself. The [app/](app) folder contains everything:

```bash
cd app
swift test               # the tests
sh scripts/bundle.sh     # builds build/Relais.app (Xcode 26 required)
```

| File | Role |
|---|---|
| `API.swift`, `Models.swift` | Network calls and responses |
| `AppModel.swift` | App state: conversations, questions, payments |
| `ChatView.swift`, `AnswerView.swift` | The conversation, the report before payment, the country-by-country answer and the receipt |
| `ReceiptCheck.swift` | Receipt verification on the Mac: Ed25519 signature against the pinned key, fingerprint of what is displayed |
| `Panels.swift` | Settings and the author space ("My memos") |
| `TeamAccess.swift`, `TeamViews.swift` | The invitation and your subscription, sealed on the Mac |
| `ReportPDF.swift` | The PDF report (watermarked, copying disabled) |
| `Design.swift`, `Brand.swift` | The Relais identity: colours, typefaces, logo |

The Funnel Display, Funnel Sans and Martian Mono fonts are licensed under the SIL Open Font License (files in `app/Resources/Fonts`).
