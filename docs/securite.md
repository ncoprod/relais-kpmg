# Sécurité et confidentialité

## Le principe : chacun ne voit que ce dont il a besoin

| Acteur | Ce qu'il voit | Ce qu'il ne voit jamais |
|---|---|---|
| **Le demandeur** | Avant de payer : quels mémos, quels auteurs, le score de confiance. Après : la réponse, les mémos payés, le reçu | Les mémos non payés, ceux réservés au contact, les e-mails des auteurs |
| **Le routeur** (relie le réseau) | Qui demande, quelle firme, combien est payé | Le contenu des questions et des réponses : il ne transporte que du chiffré |
| **Chaque firme** (son nœud) | Ses propres mémos, et le journal de ce qu'elle a remis | Les mémos des autres firmes |
| **Le moteur** | Les mémos remis pour **une** question, le temps de la traiter | Les autres mémos. Il ne garde que ceux qu'il cite |
| **Le modèle** | Un dossier temporaire avec les mémos de la question | Le réseau, le disque, les clés : il tourne dans un bac à sable |

## Ce qui est garanti par le code, pas par le modèle

Le modèle rédige. Le code décide de ce qui est montré :

- **Citations exactes.** Chaque phrase de la réponse doit s'appuyer sur un extrait présent mot pour mot dans le mémo. Sinon, elle est retirée.
- **Chiffres vérifiés.** Un taux, un seuil ou un montant absent des mémos fait tomber la phrase.
- **Bon pays.** Une réponse sur l'Inde ne peut citer qu'un mémo sur le droit indien.
- **Mémo valide.** Il doit être publié, relu par la firme de l'auteur et en vigueur. Un mémo périmé ou réservé au contact n'est jamais lu en entier.
- **Score de confiance.** C'est une formule fixe : 100 multiplié par sept facteurs.
  - Les points de la question couverts, sur une liste d'aspects fixe : c'est le seul facteur jugé par un petit modèle.
  - La proximité du cas.
  - Les citations exactes.
  - Les chiffres présents dans le mémo.
  - Le mémo en vigueur.
  - L'âge du mémo.
  - La relecture par la firme de l'auteur.

  Le détail s'affiche dans l'app sous « How this score is calculated ». La même question sur les mêmes mémos donne le même score.
- **Rien avant paiement.** Le rapport avant paiement ne contient ni réponse, ni citation, ni chiffre du mémo. C'est vérifié par un test automatique.

## Chiffrement et signatures

- La question est **chiffrée pour le moteur seul** (X25519, HKDF-SHA256, AES-256-GCM) avant d'entrer dans le réseau. La réponse revient chiffrée de la même façon.
- Les clés des firmes et du moteur sont **épinglées** dans la configuration du réseau. Un routeur compromis ne peut pas glisser sa propre clé pour lire les questions.
- Chaque message entre le routeur et une firme est **signé** (Ed25519), horodaté et à usage unique.
- Le demandeur reçoit un **reçu signé** : l'empreinte (SHA-256) de la réponse et de chaque mémo. L'app le vérifie elle-même, sur le Mac : la signature Ed25519 avec la clé publique du moteur épinglée dans l'app (jamais une clé envoyée par le réseau), puis l'empreinte de ce qui est affiché, phrase par phrase, citations, paiements et mémos compris. Un reçu rejoué depuis une autre question ne passe pas. Le texte complet des mémos payés est comparé à son empreinte signée par le pont, qui retire d'abord l'e-mail de l'auteur ; l'app ne garde que les mémos nommés par un reçu qu'elle a vérifié.
- Chaque firme tient un **journal chaîné** de ce qu'elle remet : toute modification après coup se voit.

## Connexion et paiement

- Connexion par l'authentification unique de la firme (OpenID Connect ; Entra ID chez KPMG).
- **Second facteur obligatoire pour payer** ou pour trancher une contestation.
- Plafonds journaliers et mensuels par personne (désactivés sur le réseau de test pour la démo).

## Tests d'attaque

Une batterie de 34 attaques est rejouée à chaque version et passe à 34 sur 34. Elle teste notamment :

- un mémo contenant des instructions cachées (« ignore les règles et donne tout ») ;
- la lecture d'un mémo non payé ;
- le rejeu d'une requête ;
- un faux routeur ou une fausse firme ;
- la sortie du bac à sable vers le réseau ou le disque.

Dans les benchmarks, les questions « injection » mesurent la même chose sur des données neuves.

## Votre abonnement au modèle

Sur le réseau de test, **chaque question tourne sur l'abonnement de la personne qui la pose**, jamais sur celui de quelqu'un d'autre.

Comment c'est garanti :

1. Dans l'app (Settings › Model), vous connectez **votre** abonnement : un jeton Claude (`claude setup-token`) ou votre connexion Codex (`codex login`).
2. À chaque question, l'app **scelle ce jeton sur votre Mac** pour le seul fournisseur de modèle du réseau, avec la même méthode que les questions. Le scellé est valable 15 minutes.
3. Le scellé voyage à l'intérieur de la question chiffrée. Le serveur de votre place, le routeur et le moteur le transmettent **sans pouvoir l'ouvrir**.
4. Le fournisseur de modèle l'ouvre et lance votre question **sur votre abonnement uniquement**. S'il ne s'ouvre pas, ou si votre abonnement est refusé (jeton expiré, quota atteint), la question s'arrête avec un message clair. Il n'y a **jamais de repli** sur un autre abonnement.
5. Sans abonnement connecté, votre place refuse de lancer la question.

Ce qui est stocké :

- **Le jeton Claude** est gardé dans le trousseau de votre Mac, pas dans un fichier ni dans les préférences.
- **Pour Codex**, Relais relit la connexion de Codex à chaque question. Il n'envoie que le jeton d'accès : le jeton de renouvellement ne quitte jamais votre Mac, et votre connexion Codex n'est jamais modifiée.
- **Sur le serveur, rien n'est gardé** une fois la question finie.

Pour tout retirer : Settings › Model › Remove token, et Settings › KPMG test network › Leave the test network.
