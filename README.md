# Skydown

**Un jeu d'action et d'aventure en 3D, sombre et difficile, où l'on joue seul.** On explore un pays de neige et de ruines où les morts se relèvent, on défend un château, et on affronte des créatures bien plus grandes que soi.

**Statut : pré-alpha, un prototype.** Le jeu est gratuit et son code est libre. Il n'est pas fini : des choses vont changer ou casser.

## Jouer

**[Télécharger la pre-alpha-1](https://github.com/Chakapif/mon-jeu/releases/tag/pre-alpha-1)**, pour Windows 10 ou 11 et pour Linux 64 bits (1,3 Go), en bas de la page.

1. Extraire tout le zip. Rien ne s'installe.
2. Ouvrir **Skydown** sous Windows, `Skydown.x86_64` sous Linux.
3. Attendre : le premier chargement peut figer l'image une minute ou deux.

Puis **Jouer**, à l'accueil, commence l'histoire. Le fichier Windows est fabriqué et contrôlé sous Linux : dis-nous s'il marche chez toi. Les détails et les pannes connues sont sur la page de téléchargement.

Une panne, une question : notre [Discord](https://discord.gg/wgwTphCmxU), ou une [issue](https://github.com/Chakapif/mon-jeu/issues) avec la version, la carte et ce que tu faisais.

## Ce qu'on peut faire

- **Suivre l'histoire** : dix-neuf quêtes à la suite, du premier tas d'os jusqu'au combat final.
- **Se battre** à l'épée, à l'arc ou à la magie : on pare, on esquive, on attend le bon moment. Les boss s'apprennent.
- **Choisir ses talents** sans choisir de classe : chaque arbre se mélange aux autres, jusqu'au niveau 60.
- **Défendre le château**, le réparer, puis tenir une nuit de grand siège.
- **Explorer** une lande et un grand pays au nord, des îles volantes, un phare, une église, des ruines ; voler avec une voile, ou sur un dragon.
- **S'équiper** : butin, trois marchands au château, forge, coffre personnel.
- **Récolter et bâtir** : bois, pierre, puis une maison à meubler.
- **Visiter d'autres cartes**, derrière « Autres mondes ».

Le jeu est dur, et mourir en fait partie. À la mort, le héros se relève au château et la quête en cours repart du début ; il garde son niveau, son équipement, son or et ses quêtes finies. La partie s'enregistre toute seule.

La liste complète, chose par chose, est dans l'[inventaire de la version](docs/inventaire_release.md) et dans les [fiches de la carte d'essai](CARTE_D_ESSAI.md).

## Les touches pour commencer

| Touche ou souris | Effet |
|---|---|
| W / S, Q / E | avancer et reculer, pas de côté |
| A / D, ou clic droit maintenu | tourner le héros |
| Espace | sauter |
| Clic droit bref | viser et attaquer un ennemi, parler, fouiller, ouvrir |
| 1 à 6 | les sorts de la barre |
| B / C / J / M / N | sac, profil, journal, carte, talents |
| Échap | le menu, et les options |

Ces touches suivent leur place sur un clavier QWERTY ou QWERTZ. Elles se changent dans les options. [Toutes les commandes](docs/commandes.md).

## Les cartes

| Carte | Nom dans le dépôt | Ce que c'est |
|---|---|---|
| **L'histoire** | `essai`, « carte d'essai » | Le projet central : un monde qui dure, avec les quêtes et la progression. |
| **Jeanzantest** | `jeanzantest` | La défense du château par vagues, avec ses styles, ses améliorations et son record. Sa progression est à part. |
| **Le premier monde** | `jeu`, « carte de jeu » | La base dont les deux autres héritent. Rien n'y entre sans l'accord du game designer. |

Chaque carte a sa propre partie. Le [registre des cartes](scripts/cartes.gd) liste aussi les mondes qu'on visite en chemin.

## Ouvrir le projet dans Godot

Importer [project.godot](project.godot) dans **Godot 4.8**, attendre la fin de l'import, puis appuyer sur **F5**. `-- --carte=essai` ou `-- --carte=jeu` sautent l'accueil ; `-- --nouvelle-partie` joue sans lire ni écrire la sauvegarde.

- [Guide technique](docs/README.md) : par où commencer, selon ce qu'on cherche.
- [Contexte du projet](MON_JEU_CONTEXT.md) : comment il est fait, et les pièges à connaître.
- [Feuille de route](ROADMAP.md), [tâches et défauts connus](TODO.md), [idées](IDEES.md).
- [Vérifier le projet](outils/README_verification.md) et [les outils](outils/LISEZMOI.md).

Ce dépôt est un prototype écrit en GDScript : il sert à essayer vite. La V1 sera réécrite de zéro en C++ avec Unreal Engine. Les choix de game design se décident dans les [issues](https://github.com/Chakapif/mon-jeu/issues).

## Licences et crédits

**Merci** à tous ceux dont le travail est dans ce jeu : [`REMERCIEMENTS.md`](./REMERCIEMENTS.md).

Le code est sous [GNU AGPL v3](LICENSE) : on peut le copier, le modifier et le redistribuer ; une version modifiée proposée à travers un réseau doit publier son code source.

Les modèles, images, sons, musiques et polices gardent chacun leur licence. Certaines demandent de citer l'auteur, d'autres interdisent de vendre. Voir les [crédits des ressources](assets/CREDITS.md), les [auteurs des icônes](assets/icones/CREDITS.md) et le fichier de licence de chaque pack.
