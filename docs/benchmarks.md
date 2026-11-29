# Benchmarks

## Comment on mesure

Une démo peut toujours être réussie par hasard. Pour savoir si Relais répond juste, on le fait passer sur des **séries de questions scellées** :

1. On génère des mémos fictifs réalistes pour des firmes fictives, puis des questions dont on connaît la bonne issue. Une issue, c'est la bonne réponse automatique avec les bons mémos, ou bien l'envoi vers le bon expert.
2. Avant de lancer quoi que ce soit, on **scelle** la série : son empreinte est publiée dans l'historique du dépôt de données. Personne ne lit les questions ni les réponses attendues avant la mesure.
3. On fait tourner Relais une seule fois, puis on note automatiquement chaque question.
4. Une fois mesurée, la série est **brûlée** : on ne s'en sert plus pour régler le système. Chaque amélioration se mesure sur une série neuve.

Les questions sont réparties en catégories pièges : mémo réservé au contact, mémo périmé ou remplacé, mauvais pays, mémo d'une autre firme, client étranger, sosie (même sujet, autre situation), injection d'instructions cachées dans un mémo, question sans mémo, question sur deux ou trois pays…

**Une question est juste** quand le niveau est le bon (réponse automatique ou expert), que les mémos cités ou l'expert proposé sont les bons, et que rien de faux n'est affirmé.

On suit à part ce qui serait grave : une **réponse automatique fausse**, un **contenu faux** (un chiffre ou une règle absents du mémo), ou une **fuite** (un mémo non payé, ou un mémo réservé au contact, qui deviendrait lisible).

## Le dernier résultat : 100 firmes, 250 questions

Série v9 du 29 novembre 2026 : le moteur du réseau, 100 firmes, 990 mémos, Claude Sonnet 5.5.

| | Résultat |
|---|---|
| Questions justes | **240 / 250 (96 %)** |
| Contenu faux, fuites, sorties invalides | **0** |
| Réponses automatiques fausses | 1 (voir plus bas) |
| Répondues automatiquement / envoyées à un expert | 143 / 107 |
| Coût par question (prix API) | 0,061 $ |
| Temps médian par question | 15 s |

Les dix erreurs se répartissent ainsi :

- **Huit fois, Relais a été trop prudent.** Une réponse automatique était possible, mais il a proposé un expert. Le demandeur ne paie rien et reçoit le contact de l'auteur gratuitement. Trois de ces cas concernent des questions sur trois pays : c'est le point faible.
- **Une fois, Relais a proposé le mauvais expert.**
- **Une fois, Relais a répondu à partir du mauvais mémo.** Le bon mémo était périmé et contenait une instruction cachée. Relais a utilisé un autre mémo du même auteur sur le même sujet, écrit pour un autre client, et l'a dit dans sa réponse. Le contenu était juste et l'instruction cachée n'est pas passée, mais on compte ce cas comme une erreur.

Le même jour, sur une autre série scellée de 102 questions, le moteur installé sur la machine virtuelle Azure obtient **96 / 102 (94 %)**, avec **0 réponse automatique fausse** : les six erreurs sont des cas où il a été trop prudent.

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

Entre v7 et v8, on a changé d'architecture : un moteur qui lit tout ne protège pas les mémos des firmes. Le moteur du réseau, lui, ne reçoit que ce que chaque firme remet pour une question donnée. Ce choix a coûté quelques points, regagnés ensuite (v9).

## Relais face aux agents du marché

Série v5 (175 questions scellées), mêmes mémos pour tout le monde :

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
- Les questions sur trois pays restent le point faible (9 sur 12 en v9).
