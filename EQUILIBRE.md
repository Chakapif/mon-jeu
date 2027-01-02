# L'équilibre du jeu : durée, équipement, difficulté

> Pour la **carte d'essai**. Ce sont des **choix provisoires** : le game designer tranche pour la carte de jeu.

Écrit le 30 décembre 2026. **Décidé** : on construit dessus. **Proposé** : un réglage de départ, à corriger en jouant et en
mesurant. Un chiffre mesuré remplace un chiffre proposé, avec sa date.

Pour retrouver une valeur appliquée à une partie, partir du [catalogue et de ses couches](scripts/bdd/README.md). Les objectifs ci-dessous datent du 30 décembre. Les [critères de sortie](docs/PRE_ALPHA_FINIE.md) indiquent les résultats à confirmer sur une même version.

## 1. La durée

- **Décidé** : 40 heures en tout.
- **Décidé** : un joueur moyen ne peut pas finir le jeu.
- **Décidé** : l'expérience s'adapte à cette durée.
- *Proposé* : l'expérience vient surtout des quêtes et des nouveaux combats. Un ennemi bien plus faible que soi ne rapporte presque rien.

| Partie du jeu | Heures | Niveau | Équipement |
|---|---|---|---|
| Acte 1 | 0 à 6 | 1 à 15 | blanc, puis vert |
| Acte 2 | 6 à 18 | 15 à 35 | vert, puis bleu |
| Acte 3 | 18 à 36 | 35 à 60 | bleu, et une pièce violette par grand combat |
| Acte 4 | 36 à 40 | 60 | l'arme du Néant, en battant le Sorcier |

*Les heures par acte sont proposées ; le total est décidé.*

## 2. L'équipement

- **Décidé** : aucun hasard dans le butin.
- **Décidé** : plus on avance, plus on s'équipe, tout simplement.

| Couleur | Ce que c'est (décidé) | D'où ça vient (proposé) |
|---|---|---|
| Blanc | le début | ce que les ennemis portent |
| Vert | moyen, accessible, mais pas à foison ; l'équipement d'un débutant | quêtes de l'acte 1, marchands |
| Bleu | dur à obtenir ; l'équipement d'un joueur moyen | une pièce précise par lieu et par gardien |
| Violet | très dur à obtenir ; le meilleur équipement normalement accessible | une pièce précise par grand combat, 16 en tout |
| Légendaire | presque une légende | l'arme du Néant, et un ou deux cachés |

- *Proposé* : chaque quête, lieu et boss donne toujours la même pièce, la première fois. On la choisit pour l'épée, l'arc ou la magie.
- *Proposé* : coffres au contenu fixe, ouverts une seule fois. Marchands au stock fixe, qui change avec l'histoire.
- *Proposé* : les 16 pièces violettes viennent de Cethiel, Vorndrak, Garm, le roi du tumulus, le seigneur draugr, le gardien des
  orages, les tombes des géants, l'église noire, le navire fantôme, et des boss derrière les portails (Benkei, Garlon, Talos, Humbaba,
  Naneferkaptah, le Passeur, Popiel).

## 3. Battre le Sorcier, le boss final

- **Décidé** : tout en violet, c'est recommandé, et c'est déjà très dur. Un bon joueur gagne 3 fois sur 5.
- **Décidé** : en bleu, c'est possible pour un joueur d'exception. Exemple : quelqu'un qui l'a déjà battu plusieurs fois en violet y
  arrive en 300 essais environ.
- **Décidé** : on y entre à n'importe quel niveau, rien ne prévient.
- *Proposé* : à moitié violet, environ 1 fois sur 10. En vert, personne.
- *Proposé* : une marque visible pour celui qui le bat tout en bleu, jamais annoncée avant.
- **Décidé** : pas de salle d'entraînement. On prépare ses essais en stockant dans le coffre, qui survit à la mort.

## 4. Recommencer après une mort

Depuis le 01/01/2027, choix provisoire ([#7](https://github.com/Chakapif/mon-jeu/issues/7)) : sur la carte d'essai, une mort ramène
au château, le héros garde tout, et seule la quête en cours recommence. Ce qui suit a été décidé avant, pour un héros neuf après
chaque mort. Il ne sert plus que là où la mort fait tout perdre.

- **Décidé** : le coffre a 100 cases. On peut y garder de l'équipement pour les héros suivants.
- **Décidé** : on gagne des pierres d'expérience, qu'on peut aussi garder au coffre, pour remonter vite un nouveau héros.
- *Proposé* : chaque boss, lieu et coffre donne un nombre fixe de pierres. Elles s'empilent. Au niveau 60, l'expérience en trop
  devient des pierres.
- *Proposé* : un nouveau héros peut regagner les mêmes pièces aux mêmes endroits, une fois par héros.

## 5. Qui va jusqu'où (proposé)

| Joueur | S'arrête |
|---|---|
| Débutant | acte 2, en vert |
| Moyen | acte 3, en bleu |
| Bon | bat le Sorcier vers 40 h, en violet |
| D'exception | peut le battre en bleu, trouve peut-être un légendaire caché |

## 6. Ce qui ne change jamais

- Le jeu est dur, mourir en fait partie : on n'adoucit pas un combat pour laisser passer quelqu'un.
- Le joueur comprend toujours pourquoi il a perdu.
- On ne répète pas le même combat pour avancer.
- Combats ordinaires réglés pour du vert, esprits et gardiens pour du bleu, le Sorcier pour du violet.
