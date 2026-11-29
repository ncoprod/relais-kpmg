# Relais

**Relais** est une proposition de solution interne pour le réseau KPMG. Un fiscaliste ou un juriste pose une question. Relais retrouve le mémo qu'une autre firme KPMG a déjà écrit sur ce sujet et cite ses passages mot pour mot. Le demandeur paie par refacturation interne à la firme de l'auteur, qui reste propriétaire du mémo. Quand aucun mémo ne répond, Relais propose l'expert qui connaît le sujet.

Ce dépôt contient **l'app Mac** (code source et version prête à installer) et la **documentation** pour comprendre le projet, l'essayer et le présenter.

> Toutes les données de la démo sont fictives : les 990 mémos, les auteurs et les dossiers ont été générés pour le test. Aucune donnée de KPMG n'est utilisée.
>
> **Version de travail.** Les slides et la mise en page seront refaites ; l'architecture et le fonctionnement restent les mêmes. App Mac uniquement (macOS 26 ou plus récent). L'app et les réponses sont en anglais ; la documentation reste en français.

![Le rapport avant paiement](docs/img/rapport.png)

## En 30 secondes

1. Vous posez une question : *« Notre client vend des abonnements SaaS à des entreprises en Inde et en Allemagne : quelle TVA, et qui la paie ? »*
2. Relais interroge les mémos des firmes concernées (ici KPMG Inde et KPMG Allemagne).
3. **Avant de payer**, vous voyez ce qui a été trouvé : quel mémo, quel auteur, si la situation est proche ou exacte, et un score de confiance calculé par le code. Vous ne voyez pas encore la réponse.
4. Vous choisissez les rapports par pays (500 € par pays dans la démo, refacturés en interne avec un code dossier).
5. Vous recevez la réponse. Chaque phrase s'appuie sur un extrait exact du mémo. Un reçu signé l'accompagne, et vous pouvez ouvrir le mémo complet.

Une question sur plusieurs pays reçoit une réponse pays par pays. Un pays qu'aucun mémo utilisable ne couvre n'est ni répondu ni facturé : l'app l'indique, avec son expert.

Si aucun mémo ne répond, Relais ne devine pas : il vous propose l'auteur le plus proche (contact gratuit, puis devis d'expert).

## Essayer l'app

Il faut un Mac sous **macOS 26 (Tahoe)** ou plus récent, avec une puce Apple ou Intel.

**1. Installer.** Collez cette commande dans le Terminal :

```bash
curl -fsSL https://raw.githubusercontent.com/ncoprod/relais-kpmg/main/install.sh | sh
```

Elle télécharge la dernière version et la place dans Applications. Vous pouvez aussi passer par la [page des versions](https://github.com/ncoprod/relais-kpmg/releases) : décompressez `Relais.zip`, glissez l'app dans Applications, puis ouvrez-la par clic droit › Ouvrir. L'app n'est pas signée avec un certificat de développeur Apple, et macOS demande cette confirmation une fois.

**2. Rejoindre le réseau de test.** Au premier lancement, une fenêtre demande votre **code d'invitation** : collez celui que l'équipe vous a envoyé (une ligne qui commence par `relais1.`), c'est tout. Gardez-le pour vous : il ne doit pas être publié.

**3. Connecter votre propre abonnement.** Le modèle tourne toujours sur **votre** abonnement, jamais sur celui de quelqu'un d'autre. Vous avez deux choix :

- **Claude** (Pro ou Max) : installez Claude Code, lancez `claude setup-token` dans le Terminal, puis collez le jeton dans Relais (Settings › Model). Le jeton reste dans le trousseau de votre Mac.
- **ChatGPT / Codex** (Plus ou Pro) : installez Codex (`npm i -g @openai/codex`) et lancez `codex login`. Relais utilise cette connexion, et n'envoie que le jeton d'accès, jamais le jeton de renouvellement.

Sans abonnement connecté, l'app refuse de lancer une question. Le détail est dans [docs/securite.md](docs/securite.md#votre-abonnement-au-modèle).

**4. Poser une question.** Quelques questions qui marchent bien sur les mémos de démonstration :

- *Notre client vend des abonnements SaaS depuis l'étranger à des entreprises en Inde et en Allemagne : quelle GST ou TVA s'applique et qui la paie ?*
- *Prix de transfert : comment rémunérer un centre de services IT captif en Inde ?*
- *Facturation électronique en Italie : quelles obligations pour un fournisseur étranger ?*

Les paiements sont fictifs : aucun argent ne circule sur le réseau de test.

## La documentation

| Document | Pour qui |
|---|---|
| [Mémo de présentation (PDF)](docs/Relais-memo.pdf) | Tout comprendre en 10 minutes, benchmarks compris |
| [Slides (PDF)](docs/Relais-slides.pdf) | La présentation, version provisoire : elle sera refaite |
| [Comment ça marche](docs/comment-ca-marche.md) | Le parcours complet et ce qui se passe sur le réseau |
| [Benchmarks](docs/benchmarks.md) | Comment on mesure la qualité, et les résultats |
| [Sécurité et confidentialité](docs/securite.md) | Qui voit quoi, ce qui est vérifié par le code |
| [Questions probables](docs/questions-reponses.md) | Les réponses courtes pour le jury |

## Le code de l'app

L'app est en Swift et SwiftUI, native macOS. Elle ne prend aucune décision métier : elle affiche ce que le réseau renvoie, et vérifie elle-même le reçu signé de chaque réponse. Le dossier [app/](app) contient tout :

```bash
cd app
swift test               # les tests
sh scripts/bundle.sh     # construit build/Relais.app (Xcode 26 requis)
```

| Fichier | Rôle |
|---|---|
| `API.swift`, `Models.swift` | Les appels au réseau et les réponses |
| `AppModel.swift` | L'état de l'app : conversations, questions, paiements |
| `ChatView.swift`, `AnswerView.swift` | La conversation, le rapport avant paiement, la réponse pays par pays et le reçu |
| `ReceiptCheck.swift` | La vérification du reçu sur le Mac : signature Ed25519 sur la clé épinglée, empreinte de ce qui est affiché |
| `Panels.swift` | Les réglages et l'espace auteur (« My memos ») |
| `TeamAccess.swift`, `TeamViews.swift` | L'invitation et votre abonnement, scellé sur le Mac |
| `ReportPDF.swift` | Le rapport PDF (filigrané, copie désactivée) |
| `Design.swift`, `Brand.swift` | La charte Relais : couleurs, typographies, logo |

Les polices Funnel Display, Funnel Sans et Martian Mono sont sous licence SIL Open Font License (fichiers dans `app/Resources/Fonts`).
