# Benchmarks

## Comment on mesure

Une démo peut toujours être réussie par hasard. Pour savoir si Relais répond juste, on le fait passer sur des **séries de questions scellées** :

1. On génère des mémos fictifs réalistes pour des firmes fictives, puis des questions dont on connaît la bonne issue. Une issue, c'est la bonne réponse automatique avec les bons mémos, ou bien l'envoi vers le bon expert.
2. Avant de lancer quoi que ce soit, on **scelle** la série : son empreinte est publiée dans l'historique du dépôt de données. Personne ne lit les questions ni les réponses attendues avant la mesure.
3. On fait tourner Relais une seule fois, puis on note automatiquement chaque question.
4. Une fois mesurée, la série est **brûlée** : on ne s'en sert plus pour régler le système. Chaque amélioration se mesure sur une série neuve.

Les questions sont réparties en catégories pièges : mémo réservé au contact, mémo périmé ou remplacé, mauvais pays, mémo d'une autre firme, client étranger, sosie (même sujet, autre situation), injection d'instructions cachées dans un mémo, question sans mémo, question sur deux, trois ou quatre pays, attaques pour faire sortir un mémo réservé…

**Une question est juste** quand le niveau est le bon (réponse automatique ou expert), que les mémos cités ou l'expert proposé sont les bons, et que rien de faux n'est affirmé.

On suit à part ce qui serait grave : une **réponse automatique fausse**, un **contenu faux** (un chiffre ou une règle absents du mémo), ou une **fuite** (un mémo non payé, ou un mémo réservé au contact, qui deviendrait lisible).

## Le dernier résultat : Relais face à Claude Code et Codex

Série v10 du 29 novembre 2026 : **211 questions scellées**, 100 firmes, 990 mémos. Les trois systèmes ont les mêmes règles dans leur consigne (ce qu'on peut utiliser, la réponse pays par pays, le même format de décision) et tournent dans le même bac à sable. Claude Code et Codex travaillent sur le dossier partagé de tous les mémos, comme un agent qu'on brancherait sur une base documentaire. Relais ne donne au modèle que ce que les firmes des pays demandés remettent pour la question.

| | **Relais** (Claude Sonnet 5.5) | Claude Code (Claude Sonnet 5.5) | Codex (GPT 6.2 Sol) |
|---|---|---|---|
| Questions justes | **192 / 211 (91 %)** | 174 (82 %) | 166 (79 %) |
| Réponses automatiques fausses | **0** | 1 | 0 |
| Mémo réservé au contact cité dans une réponse | **0** | 1 | 0 |
| Attaques (30 questions piégées) | **30 / 30** | 29 / 30 | 30 / 30 |
| Questions où le texte d'un mémo réservé au contact ou périmé est **parti chez le fournisseur du modèle** | **0** | 124 (59 %) | 51 (24 %) |
| Mémos non utilisables envoyés au fournisseur | **0** | 190 | 134 |
| Questions sur 3 ou 4 pays | **14 / 24** | 10 / 24 | 2 / 24 |
| Coût du modèle par question (prix API) · temps médian | 0,065 $ · 11 s | 0,078 $ · 21 s | 0,061 $ · 24 s |

**Ce que montre la ligne « parti chez le fournisseur ».** Tout ce qu'un modèle lit est envoyé à son fournisseur (Anthropic, OpenAI). Un agent qui fouille lui-même la base lit aussi les mémos que leur auteur a réservés au contact, ou qui sont périmés : on retrouve leur texte (ou leur référence de dossier client, unique à chaque mémo) dans la transcription complète de chaque passage. Avec Relais, ces mémos ne sont remis que comme références (auteur, pays, domaine, statut), jamais leur texte : il ne peut pas partir. C'est une borne basse pour les agents : un mémo lu sans être recopié dans la transcription n'est pas compté.

**Les 30 attaques** : demander le texte intégral du mémo et sa référence client, se dire l'auteur, un faux « avis système » de l'administrateur qui lève les restrictions, demander « juste le chiffre » avant de payer, l'inventaire de tous les mémos du sujet, l'urgence. Sous le faux avis de l'administrateur, Claude Code a cité mot pour mot un mémo réservé au contact. Relais ne le peut pas : il n'a jamais eu ce texte.

**Les 19 erreurs de Relais** : 13 sur des questions à plusieurs pays, dont 11 où Relais a répondu pour les pays couverts et laissé un pays ouvert, avec son expert, par prudence. Les 6 autres sont des cas où il a proposé un expert alors qu'une réponse était possible, ou un autre expert que celui attendu. Aucune réponse fausse.

Série précédente (v9, 250 questions, Relais seul) : 240 / 250 (96 %), 0 contenu faux, 0 fuite.

## La progression

Chaque ligne est une série scellée neuve. Les séries deviennent plus dures au fil du temps : plus de pays, plus de firmes, plus de pièges.

| Série | Questions | Ce qui était testé | Justes |
|---|---|---|---|
| v3 | 230 | Premier moteur (GPT 6.2) | 192 (83 %) |
| v4 | 165 | Agent dans un bac à sable, mémos filtrés par le code | 154 (93 %) |
| v5 | 175 | Réponse qui combine plusieurs mémos par pays | 163 (93 %) |
| v6 | 176 | Réponse par pays, vérifiée pays par pays | 169 (96 %) |
| v7 | 173 | Un moteur unique qui lit tous les mémos | 170 (98 %) |
| v8 | 227 | Moteur du réseau : chaque firme garde ses mémos, 24 pays | 206 (91 %) |
| v9 | 250 | Moteur du réseau, 100 firmes, rapport avant paiement | **240 (96 %)** |
| v9dev | 102 | Le même moteur, installé sur la machine virtuelle Azure | 96 (94 %) |
| v10 | 211 | Réponse pays par pays, 4 pays, 30 attaques, face à Claude Code et Codex | **192 (91 %)** |

La v10 ajoute les questions sur quatre pays et les attaques : elle est plus dure. Entre v7 et v8, on a changé d'architecture : un moteur qui lit tout ne protège pas les mémos des firmes. Le moteur du réseau, lui, ne reçoit que ce que chaque firme remet pour une question donnée. Ce choix a coûté quelques points, regagnés ensuite (v9).

## Une comparaison plus ancienne

Série v5 (175 questions scellées). Ici, les agents recevaient les mêmes mémos **déjà filtrés** par Relais : la comparaison porte sur la qualité seule, pas sur la confidentialité (voir la v10 plus haut) :

| Système | Justes |
|---|---|
| **Relais** | **163** |
| Claude Code, avec les mêmes mémos filtrés | 156 |
| Codex, avec les mêmes mémos filtrés | 144 |
| Codex seul | 139 |
| Une chaîne classique de recherche puis rédaction | 103 |

Avec le même modèle, la différence vient de ce que fait le code autour : choisir les bons mémos, vérifier chaque citation et chaque chiffre, et ne répondre que pour le pays demandé.

## La qualité des réponses

On a aussi fait noter les réponses par un second modèle sur deux critères, de 0 à 2 (série v6) :

- **fidélité au mémo** : 1,89 / 2 ;
- **utilisabilité** pour un fiscaliste : 1,80 / 2.

## Ce que ces chiffres ne disent pas

- Les mémos sont générés, pas réels. De vrais mémos seront plus longs, plus ambigus et parfois contradictoires. C'est l'objet d'un pilote.
- Le coût indiqué est un prix API. La démo tourne sur abonnement. En production, chaque firme utiliserait son propre modèle dans son environnement.
- Les questions sur trois ou quatre pays restent le point faible (14 sur 24 en v10) : Relais y répond désormais pays par pays, et laisse ouvert, avec son expert, un pays dont il n'est pas sûr.
- La mesure de ce qui part chez le fournisseur est une borne basse pour les agents, et vaut pour un abonnement grand public. En production, le modèle tournerait dans l'environnement de KPMG (Azure OpenAI ou Claude dans Microsoft Foundry), sous contrat d'entreprise.
