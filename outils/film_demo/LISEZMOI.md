# Les vidéos des quêtes

Une vidéo par quête, jouée par un pilote : un vrai combat, avec les touches et la souris, sans commande ni aide.
45 à 60 secondes, l'interface à l'écran, la vue du joueur. Refaite quand la quête change.

| Fichier | Rôle |
|---|---|
| `film_quete.gd` | lance le pilote (`outils/pilote_alpha.gd`) sur une quête, et le cadreur |
| `joue/<quête>.gd` | le combat de cette quête, joué pour être regardé : où il se place, ce qu'il garde pour les groupes |
| `joue/commun_film.gd` | ce qu'ils partagent |
| `cadreur.gd` | dit quand on tourne (`MOMENT debut`, `MOMENT fin`), écrit le titre ; sans fichier dans `joue/`, il choisit les moments seul |
| `garde.gd`, `interdits.json` | regarde l'écran pendant le film et signale ce qui ne doit pas s'y voir ; relève les sons joués |
| `tmp_quete.sh`, `tmp_manque.py` | la quête jouée sans image sur un serveur, et l'inventaire des ressources qu'elle charge |
| `pc/` | le tournage sur un PC avec une carte graphique, puis le montage (`monter-quete.py`) |

Le pilote n'est pas dans cette branche : `outils/pilote_alpha.gd`, `pilote_choses.gd` et `pilote_combats/` viennent de
`chantier-alpha-pilote-pc-essai` (commit `c497a9b1e`). Les parties de départ (`alpha_reprise/`) non plus.

## Ce qu'un combat de film n'a pas le droit de faire

Comme ceux du pilote : il lit le jeu et n'envoie que des touches et des clics. Jamais de commande, jamais d'écriture
dans le jeu. La partie de départ est une vraie partie, à ce moment de l'histoire ; l'arme tenue et l'ordre de
la barre d'objets y sont choisis ; on peut retirer un objet du sac, jamais en ajouter.

## Regarder avant de donner

- [ ] La vue montre l'action ; rien ne la cache, elle n'est pas collée à un mur.
- [ ] On comprend en cinq secondes : qui attaque, d'où, ce qu'il faut tenir.
- [ ] Le héros ne tourne pas en rond, ne pousse pas un mur, ne reste pas sans rien faire.
- [ ] Ni menu d'essai, ni message d'erreur, ni texte sur un autre.
- [ ] Le son suit l'image. La fin est nette : victoire ou mort.
