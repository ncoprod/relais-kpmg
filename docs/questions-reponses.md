# Questions probables

Des réponses courtes, pour l'oral.

**Pourquoi les firmes partageraient-elles leurs mémos ?**
Parce qu'elles sont payées, et qu'elles ne cèdent rien. La firme de l'auteur reçoit 100 % de la refacturation interne. Le mémo reste chez elle, l'auteur est cité et notifié à chaque usage. Aujourd'hui, un mémo déjà écrit ne rapporte plus rien. Avec Relais, il est réutilisé.

**Et si l'IA invente ?**
Le modèle rédige, mais c'est le code qui décide de ce qui est montré. Chaque phrase doit citer un extrait exact du mémo. Chaque chiffre doit y figurer, sinon la phrase est retirée. Sur la dernière série scellée (211 questions), 0 réponse automatique fausse et 0 contenu faux. Quand Relais n'est pas sûr, il propose un expert au lieu de répondre.

**Qu'est-ce qu'on voit avant de payer ?**
Quel mémo, quel auteur et quelle firme, la date, en quoi la situation ressemble à la sienne, et un score de confiance calculé par le code. On ne voit pas la réponse elle-même : sinon, il n'y aurait plus rien à payer.

**Combien ça coûte ?**
Dans la démo, 500 € par rapport pays, contre environ 3 000 € pour un avis d'expert. Ce sont des hypothèses à calibrer avec KPMG. Le coût du modèle est d'environ 0,06 $ par question.

**Et si la réponse ne convient pas ?**
On peut la contester pendant 7 jours, pour un motif précis : citation inexacte, mémo périmé, mauvais pays ou hors sujet. Le code ou un juge automatique tranche, et un relecteur de la firme de l'auteur traite l'appel. On peut aussi parler gratuitement à l'auteur, ou passer au niveau expert : on paie alors la différence, pas le prix plein.

**Où sont les données ?**
Chaque firme garde ses mémos chez elle. Pour une question, elle n'en remet au moteur que ce qui concerne les pays demandés, et elle garde la trace de chaque remise. Le routeur central ne voit que du chiffré. En production, le modèle de chaque firme tourne dans son propre environnement (Azure OpenAI ou Claude dans Microsoft Foundry).

**Pourquoi pas simplement Copilot ou ChatGPT sur un SharePoint ?**
Trois raisons :
- un assistant général ne sait pas qui a le droit de lire quoi entre firmes ;
- il ne rémunère pas l'auteur ;
- il ne vérifie pas ses citations.

Sur la même série de 211 questions scellées, avec les mêmes mémos, Relais fait 192 contre 174 pour Claude Code et 166 pour Codex. Et Claude Code, branché sur le dossier des mémos, a envoyé chez Anthropic le texte de mémos réservés au contact sur 59 % des questions. Relais peut aussi s'ouvrir dans Copilot (via Copilot Studio) comme point d'entrée.

**Est-ce que quelque chose part chez Anthropic ou OpenAI ?**
Oui : tout ce que le modèle lit part chez son fournisseur. C'est pour ça que Relais ne lui donne que les mémos utilisables, des pays demandés, pour cette question. Le texte d'un mémo réservé au contact ou périmé ne lui est jamais remis, donc il ne peut pas partir. Un agent comme Claude Code ou Codex branché sur le dossier des mémos lit tout : sur la série v10, du texte de mémos non utilisables est parti chez le fournisseur sur 59 % des questions avec Claude Code, 24 % avec Codex. En production, le modèle tourne dans l'environnement de KPMG (Azure OpenAI ou Claude dans Microsoft Foundry), sous contrat d'entreprise, sans entraînement sur les données.

**Et une question sur trois ou quatre pays ?**
Relais répond pays par pays. Un pays qu'aucun mémo utilisable ne couvre n'est ni répondu ni facturé : on voit son expert, à contacter gratuitement.

**Qu'est-ce qui ne marche pas encore bien ?**
Les questions sur trois ou quatre pays : Relais y laisse encore parfois un pays ouvert par prudence (14 justes sur 24 en v10, contre 10 pour Claude Code et 2 pour Codex). L'app n'existe que sur Mac pour l'instant. Et les mémos de la démo sont générés : il faut un pilote avec de vrais mémos.

**Comment avez-vous mesuré ?**
Avec des séries de questions scellées avant chaque mesure, sans que personne les lise. Chaque série n'est utilisée qu'une fois. Le détail est dans [benchmarks.md](benchmarks.md).

**Qu'est-ce qu'il faut pour un pilote ?**
- Deux ou trois firmes volontaires et leurs mémos publiés.
- La connexion Entra ID et un modèle dans l'environnement KPMG.
- Les codes dossier pour la refacturation.

L'app et l'architecture sont déjà là.
