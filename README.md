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

## Licence

Le code de ce dépôt est sous licence **AGPLv3** (GNU Affero General Public
License version 3) — voir [`LICENSE`](./LICENSE). En résumé : il reste libre
d'être copié, modifié et redistribué, mais si une version modifiée de ce code
est exposée via un réseau (par exemple un serveur de jeu en ligne), le code
source de cette version doit être mis à disposition des utilisateurs — c'est
la clause propre à l'AGPL qui la distingue de la GPL classique.

**Ça ne couvre pas les assets.** Les modèles, textures et animations du
dossier [`assets/kaykit/`](./assets/kaykit/) sont des créations tierces de
Kay Lousberg (KayKit), sous licence **CC0** (domaine public, aucune attribution
requise), avec leur propre fichier `License.txt` dans chaque pack. Les deux
licences coexistent sans conflit : l'AGPLv3 du dépôt ne s'étend pas à des
fichiers qui portent déjà leur propre licence plus permissive, et ne change
rien aux droits accordés par leurs auteurs. Ne pas mélanger les deux :
réutiliser le code sous AGPLv3 n'impose rien sur ces assets, et réutiliser les
assets CC0 n'impose rien sur le code.

## Lancer le jeu

Ouvrir le dossier du projet dans Godot 4.8, puis appuyer sur F5.

Déplacement, comme dans WoW : W/S pour avancer et reculer, A/D pour tourner le héros, Q/E pour les pas de côté, Maj maintenue pour marcher, Espace pour sauter.
Souris : clic gauche maintenu pour tourner la caméra autour du héros, clic droit maintenu pour tourner le héros avec la caméra, les deux boutons pour avancer, molette pour zoomer.
Avec le clic droit maintenu, A/D font des pas de côté.
Le clic gauche n'attaque pas : les attaques passent par les touches 1 à 4, ou par un clic sur les cases.
Interface : B (sac), C (profil), J (journal), 1 à 4 (sorts), Échap (fermer).
