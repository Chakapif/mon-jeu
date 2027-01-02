# Skydown

Skydown est un prototype de jeu d’action solo en 3D, en **pré-alpha**. Le projet est développé avec **Godot 4.8** et **GDScript**. Il sert à construire et à comparer deux expériences sur un même socle technique.

| Expérience sur `main` | Dans le dépôt | Particularité |
|---|---|---|
| **L’histoire** | Carte d’essai · `essai` | Projet central. Un monde persistant où se rejoignent exploration, combats, quêtes et progression. |
| **Jeanzantest** | `jeanzantest` | Défense du château par vagues, styles d’équipement, améliorations et record à battre. Sa progression est indépendante. |

Le nom « carte d’essai » est historique. C’est elle que le bouton **Jouer** ouvre dans la version distribuée. La « carte de jeu » (`jeu`, ou « Le premier monde ») reste la scène de base dont les deux expériences héritent. Le [registre des cartes](scripts/cartes.gd) distingue les entrées du menu des mondes que l’on visite en cours de partie.

## Accès

- [Versions Windows et Linux](https://github.com/Chakapif/mon-jeu/releases) · [Commandes](docs/commandes.md) · [Discord](https://discord.gg/wgwTphCmxU)
- Depuis les sources, importer [project.godot](project.godot) dans Godot 4.8, attendre la fin de l’import puis lancer avec **F5**.
- Pour signaler un défaut, ouvrir une [issue](https://github.com/Chakapif/mon-jeu/issues) en précisant la version, la carte et les étapes pour le reproduire.

## Travailler sur le projet

- [Architecture et transitions](docs/architecture.md) · [Contexte technique](MON_JEU_CONTEXT.md) · [Données et sauvegardes](scripts/README_donnees.md) · [Journaux](scripts/README_debug.md)
- [Outils](outils/LISEZMOI.md) · [Vérifications](outils/README_verification.md) · [Feuille de route](ROADMAP.md) · [Tâches et défauts connus](TODO.md)

Le dépôt contient le prototype Godot. La réécriture envisagée en C++ avec Unreal Engine est un projet ultérieur. Les décisions de conception se discutent dans les issues.

## Licences et crédits

Le code est sous [GNU AGPL v3](LICENSE). Les modèles, images, sons, musiques et polices conservent leurs propres licences, dont certaines limitent l’usage commercial. Voir les [crédits des ressources](assets/CREDITS.md), les [auteurs des icônes](assets/icones/CREDITS.md) et les fichiers de licence de chaque pack.
