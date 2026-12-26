# Mon Jeu 3D

**Statut : alpha prototype. Pas le jeu final.**

Un monde 3D explorable, style cartoon, qu'on parcourt seul en vue à la troisième personne. Codé en GDScript sous Godot 4.8. Les décors et personnages viennent des packs KayKit, en licence CC0 (libres de droits, utilisables sans attribution).

## Statut : alpha prototype

Ce dépôt sert à tester des idées de jeu — déplacement, caméra, décor, interactions — pas à construire le jeu définitif. Le but est de voir vite si une idée fonctionne, pas de livrer un produit fini ou soigné.

## Et après : V1 en C++ / Unreal Engine

Une fois les idées validées ici, la V1 sera réécrite depuis zéro en C++ avec Unreal Engine. Ce dépôt ne deviendra pas le jeu final : il sert à décider ce que ce jeu final devra faire.

## Ce que ça change pour qui contribue

- On privilégie ce qui permet de **trancher vite une question de game design**, plutôt que ce qui serait propre dans dix ans.
- Pas d'architecture élaborée, pas d'abstraction prématurée, pas d'outillage lourd : ça ne vaut pas la peine ici, le code ne sera pas repris tel quel en V1.
- Mais ce qui existe doit être **correct et vérifiable**. Un prototype qui ment sur son comportement ne sert à rien : les décisions de game design prises dessus seraient prises sur de fausses bases, et donc perdues.
- Les décisions de game design (quelle mécanique, quelle règle, quel comportement) ne se prennent pas dans le code. Elles passent par les **issues** du dépôt.

## Où aller ensuite

- [`MON_JEU_CONTEXT.md`](./MON_JEU_CONTEXT.md) : état détaillé du projet, fichier par fichier.
- [`ROADMAP.md`](./ROADMAP.md) : les prochaines étapes.
- Les [issues](https://github.com/Chakapif/mon-jeu/issues) du dépôt : questions de game design ouvertes.

## Lancer le jeu

Ouvrir le dossier du projet dans Godot 4.8, puis appuyer sur F5.

Déplacement : W/A/S/D, Espace pour sauter, clic droit maintenu pour tourner la caméra, molette pour zoomer.
