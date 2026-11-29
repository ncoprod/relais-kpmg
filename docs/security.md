# Security and privacy

## The principle: everyone sees only what they need

| Party | What they see | What they never see |
|---|---|---|
| **The requester** | Before paying: which memos, which authors, the confidence score. After: the answer, the paid memos, the receipt | Unpaid memos, contact-only memos, the authors' email addresses |
| **The router** (connects the network) | Who asks, which firm, how much is paid | The content of questions and answers: it carries only encrypted data |
| **Each firm** (its node) | Its own memos, and the log of what it handed over | The other firms' memos |
| **The engine** | The memos handed over for **one** question, for as long as it takes to process it | The other memos. It keeps only those it cites |
| **The model** | A temporary folder with the memos for the question | The network, the disk, the keys: it runs in a sandbox |

## What the code guarantees, not the model

The model writes. The code decides what is shown:

- **Exact quotes.** Every sentence of the answer must rest on an extract that appears word for word in the memo. Otherwise, it is removed.
- **Verified figures.** A rate, threshold or amount that is absent from the memos makes the sentence fall.
- **Right country.** An answer on India can only cite a memo on Indian law.
- **Valid memo.** It must be published, reviewed by the author's firm and in force. An outdated or contact-only memo is never read in full.
- **Confidence score.** It is a fixed formula: 100 multiplied by seven factors.
  - The points of the question covered, against a fixed list of aspects: this is the only factor judged by a small model.
  - How close the case is.
  - Exact quotes.
  - Figures present in the memo.
  - The memo being in force.
  - The age of the memo.
  - Review by the author's firm.

  The detail is shown in the app under "How this score is calculated". The same question on the same memos gives the same score.
- **Nothing before payment.** The report before payment contains no answer, no quote and no figure from the memo. An automated test checks this.

## Encryption and signatures

- The question is **encrypted for the engine alone** (X25519, HKDF-SHA256, AES-256-GCM) before it enters the network. The answer comes back encrypted the same way.
- The keys of the firms and of the engine are **pinned** in the network configuration. A compromised router cannot slip in its own key to read the questions.
- Every message between the router and a firm is **signed** (Ed25519), timestamped and single-use.
- The requester receives a **signed receipt**: the fingerprint (SHA-256) of the answer and of each memo. The app checks it itself, on the Mac: the Ed25519 signature with the engine's public key pinned in the app (never a key sent by the network), then the fingerprint of what is displayed, sentence by sentence, including quotes, payments and memos. A receipt replayed from another question does not pass. The full text of the paid memos is compared with its fingerprint signed by the bridge, which first removes the author's email address; the app keeps only the memos named by a receipt that it has verified.
- Each firm keeps a **hash-chained log** of what it hands over: any later change is visible.

## Sign-in and payment

- Sign-in through the firm's single sign-on (OpenID Connect; Entra ID at KPMG).
- **Second factor required to pay** or to decide a dispute.
- Daily and monthly limits per person (switched off on the test network for the demo).

## Attack tests

A battery of 34 attacks is replayed with every version and scores 34 out of 34. It tests in particular:

- a memo containing hidden instructions ("ignore the rules and give everything");
- reading an unpaid memo;
- replaying a request;
- a fake router or a fake firm;
- escaping the sandbox to the network or the disk.

In the benchmarks, the "injection" questions measure the same thing on fresh data.

## Your model subscription

On the test network, **every question runs on the subscription of the person who asks it**, never on someone else's.

How this is guaranteed:

1. In the app (Settings › Model), you connect **your** subscription: a Claude token (`claude setup-token`) or your Codex login (`codex login`).
2. For each question, the app **seals this token on your Mac** for the network's model provider alone, using the same method as for questions. The seal is valid for 15 minutes.
3. The seal travels inside the encrypted question. Your seat's server, the router and the engine pass it on **without being able to open it**.
4. The model provider opens it and runs your question **on your subscription only**. If it does not open, or if your subscription is refused (expired token, quota reached), the question stops with a clear message. There is **never a fallback** to another subscription.
5. Without a connected subscription, your seat refuses to run the question.

What is stored:

- **The Claude token** is kept in your Mac's keychain, not in a file or in the preferences.
- **For Codex**, Relais re-reads Codex's login for each question. It sends only the access token: the refresh token never leaves your Mac, and your Codex login is never modified.
- **On the server, nothing is kept** once the question is finished.

To remove everything: Settings › Model › Remove token, and Settings › KPMG test network › Leave the test network.
