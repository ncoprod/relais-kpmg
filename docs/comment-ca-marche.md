# Comment ça marche

## Le problème

Dans un réseau comme KPMG, la même question revient d'un pays à l'autre. Par exemple : *« Notre client vend des abonnements SaaS en Inde : quelle GST ? »*. La réponse existe souvent déjà dans un mémo écrit par KPMG Inde pour un autre client. Mais celui qui pose la question à Paris ne le sait pas. Il demande donc un avis à un expert local, ce qui prend des jours et coûte plusieurs milliers d'euros. Le mémo existant, lui, ne rapporte rien à son auteur.

## L'idée

Relais met en relation la question et le mémo qui y répond déjà, sans que personne ne perde la main sur son travail :

- **l'auteur reste propriétaire** de son mémo. Il est cité, notifié à chaque usage, et sa firme reçoit 100 % de la refacturation interne ;
- **le demandeur paie une fraction** du prix d'un avis d'expert, après avoir vu ce qu'il achète ;
- **rien n'est inventé** : chaque phrase de la réponse cite un extrait exact du mémo. Ce qui ne s'appuie sur aucun mémo est retiré ou renvoyé à un expert.

## Deux niveaux

| | Niveau 1 : réponse automatique | Niveau 2 : expert |
|---|---|---|
| Quand | Un mémo du réseau répond à la question | Aucun mémo ne répond, ou il ne couvre qu'une partie |
| Ce qu'on reçoit | La réponse citée, par pays, et les mémos complets | Le contact de l'auteur le plus proche, puis son devis |
| Prix (hypothèse) | 500 € par rapport pays | Environ 3 000 €, moins ce qui a déjà été payé au niveau 1 |
| Qui est payé | La firme de l'auteur, à 100 % | La firme de l'expert |

Contacter un auteur est toujours gratuit. Un rapport payé peut être contesté pendant 7 jours pour un motif précis (citation inexacte, mémo périmé, mauvais pays, hors sujet). Le code ou un juge automatique tranche, et un relecteur de la firme de l'auteur traite l'appel.

## Le parcours, étape par étape

**1. Connexion.** On se connecte avec le compte de sa firme (authentification unique ; à terme Entra ID chez KPMG). Payer demande de confirmer un second facteur.

**2. La question part chiffrée.** La question est chiffrée avant d'entrer dans le réseau. Seul le moteur du réseau peut la lire. Le routeur, qui relie tout le monde, ne voit que du chiffré : il gère l'identité, l'acheminement et le registre des paiements, jamais le contenu.

**3. Le moteur cherche les pays concernés.** Pour la question SaaS : l'Inde et l'Allemagne. Un pays cité seulement comme contexte ne déclenche pas de recherche.

**4. Les firmes remettent leurs mémos, pour cette question seulement.** Chaque firme garde ses mémos chez elle (un « nœud » par firme). Pour cette question, elle remet au moteur ses mémos publiés sur le droit des pays concernés. Ils sont signés, chiffrés pour le moteur et inscrits dans le journal de la firme. Un mémo périmé ou réservé au contact n'est jamais lu en entier.

**5. L'agent lit et rédige.** Un modèle (Claude Sonnet 5.5 dans la démo) lit ces mémos dans un dossier isolé, avec un outil Python enfermé dans un bac à sable sans réseau. Il rédige une réponse par pays, et chaque phrase porte l'extrait exact qui la fonde. Le dossier est supprimé après la question. Le moteur ne garde que les mémos qu'il cite.

**6. Le code vérifie tout.** Avant que quoi que ce soit ne soit proposé :
- chaque citation doit se trouver **mot pour mot** dans le mémo ;
- chaque chiffre (taux, seuil, montant) doit **figurer dans le mémo**, sinon la phrase est retirée ;
- le mémo doit être **en vigueur**, **publié** et relu par la firme de l'auteur ;
- il doit porter sur le **droit du pays demandé** : si on demande l'Inde, seule l'Inde répond.

**7. Le rapport avant paiement.** Le demandeur voit ce qui a été trouvé, sans la réponse elle-même : par pays, l'auteur, la firme, la date, et en quoi la situation est proche ou exacte. Il voit aussi les aspects couverts (taux, champ d'application…) et un **score de confiance calculé par le code**, pas par le modèle. Il peut préciser sa question, dire « non, ce n'est pas ma situation » ou choisir les rapports à acheter.

**8. Paiement et réponse.** Le demandeur choisit les pays, saisit un code dossier et confirme avec son second facteur. Il reçoit :
- la réponse, par pays, chaque phrase avec sa citation et sa traduction ;
- les mémos complets cités ;
- un **reçu signé** par le moteur : l'empreinte de la réponse et de chaque mémo. L'app le vérifie elle-même, sur votre Mac, avec la clé publique du moteur épinglée dans l'app : la signature, puis l'empreinte de ce qui est affiché (chaque phrase, chaque citation, les paiements, les mémos). Au moindre écart, le reçu est marqué « NOT verified » ;
- un rapport PDF filigrané au nom du demandeur.

**9. À voir aussi (« See also »).** Relais signale les mémos d'autres firmes qui ont traité le sujet pour un client présent dans le pays, par exemple KPMG France pour un client en Inde. Ces mémos ne sont pas lus par le moteur et ne sont pas facturés : on peut juste contacter leur auteur gratuitement.

## Ce qui tourne pour la démo

| Élément | Démo | En production chez KPMG |
|---|---|---|
| Firmes | 100 firmes fictives, 990 mémos fictifs | Les firmes membres volontaires |
| Hébergement | Une machine virtuelle Azure (Autriche) : routeur, moteur, 101 nœuds | Un nœud dans l'environnement de chaque firme |
| Connexion | Authelia (OpenID Connect) avec comptes de test | Entra ID, avec le second facteur de KPMG |
| Modèle | Claude Sonnet 5.5 sur abonnement, dans un bac à sable | Le modèle de chaque firme dans son propre environnement (Azure OpenAI ou Claude dans Microsoft Foundry) |
| App | macOS, native | macOS et Windows |

## Ce qu'il reste à faire pour un pilote

- Le client Windows (l'app Mac suit le même contrat d'API).
- Brancher Entra ID et le paiement interne réel (codes dossier, refacturation).
- Un modèle hébergé dans l'environnement KPMG, sans abonnement individuel.
- Les questions sur trois ou quatre pays : Relais y répond pays par pays, mais laisse encore parfois un pays ouvert par prudence. C'est le point faible mesuré.
- Un pilote sur deux ou trois firmes volontaires, avec leurs vrais mémos.
