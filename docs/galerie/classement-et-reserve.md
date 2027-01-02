# Classement relatif et mise en réserve

[Retour à la galerie](README.md) · [Tri visuel](tri-visuel.md)

## La règle de collection

**Une nouvelle épée aussi réussie que les précédentes peut entrer dans la collection.** Sa famille peut déjà être abondante. La diversité des variantes est recherchée. Le nombre d'épées peut orienter la recherche vers d'autres besoins, sans justifier de retirer des points à une épée.

La règle retenue pour la suite de l'étude est un cycle de sélection.

1. Comparer chaque nouveauté aux modèles déjà retenus pour le même usage et à la même échelle. Une porte de maison et une herse de forteresse ne remplissent pas le même rôle.
2. Conserver les variantes retenues. Les fiches sous 7 peuvent être réexaminées lorsqu'une meilleure solution existe. Une belle forme peut aussi justifier un travail sur ses matières.
3. À intervalles réguliers, le responsable de la collection décide des mises en réserve parmi les notes de **4 ou moins**. L'ancien fichier reste disponible. Les choix déjà validés en jeu restent protégés.
4. Figer la liste de ce qui reste actif et **renoter toute cette liste**. La réserve sort de la population de référence. L'historique daté permet de comprendre les déplacements.
5. Utiliser ce nouveau classement jusqu'à la campagne suivante. Un passage à 4 ou moins après le recalcul ne déclenche aucune nouvelle sortie automatique.

La qualité graphique d'un objet inchangé peut rester constante alors que sa place varie. Si plusieurs meilleures variantes arrivent, les précédentes peuvent descendre. Après une mise en réserve, celles qui restent peuvent remonter. L'effet dépend des modèles effectivement comparés. Le classement relatif n'impose aucun quota fixe.

## Ce que fait l'outil local observé

Le relevé date du 2 janvier 2027. Les fichiers mentionnés ici appartiennent à l'installation de préparation du jeu.

| Étape | Comportement constaté |
|---|---|
| Comparaisons | Dans `classer.py`, la fonction `ranger()` enregistre un ordre par planche et par critère. Chaque paire de la planche apporte une indication de préférence. |
| Qualité et réalisme | Pour chaque axe, le calcul initial associe 70 % du rang général et 30 % du rang parmi les semblables quand le groupe est assez fourni. Sous huit références, il cherche des genres voisins puis peut revenir au seul rang général. Les créatures imaginaires ont un traitement particulier pour le réalisme. |
| Note de présentation | La galerie fait la moyenne de la qualité et du réalisme. Les corrections personnelles peuvent prévaloir. Le filtre des nouveautés ordinaires attend au moins 7 et une justification. Les versions d'un effet à départager ont leur propre parcours. |
| Forme et matières | `formes.py` calcule deux diagnostics séparés. Une forme à 7 ou plus et des matières sous 5 peuvent déclencher une annotation. La moyenne affichée ne se déduit pas de ces deux diagnostics. |
| Remplacement | Une annotation de texture signale une possibilité. Le choix d'un remplaçant suppose d'examiner le rôle et l'usage réel. Une décision de galerie n'installe aucun fichier dans le jeu. |

### Trois écarts à connaître avant une renotation

**1. La liste classée dépasse la collection active.** La fonction `tous()` rassemble aussi des candidats, des références du jeu et des variantes liées. La fonction `repondus()` admet les réponses « réserve ». Le calcul ne s'appuie pas sur la seule sélection visible dans la page de comparaison.

Le registre local `reserve-lui.json` contient 234 entrées datées d'avant le calcul du 1er janvier à 6 h 59. Les 234 clés figurent encore dans le classement. Parmi elles, 82 sont à 4 ou moins, 96 entre les deux seuils et 56 à 7 ou plus. Une mise en réserve a donc pu concerner une fiche bien classée.

Pour **20 de ces fiches**, le journal contient même une comparaison de qualité et une de réalisme après la décision enregistrée et avant le calcul. Le rapprochement exige la clé exacte, hors renvois `comme`, et écarte les observations antérieures à une annulation. Il ne reconstitue pas toutes les anciennes décisions. Pour mesurer l'effet sur les autres rangs, il faudrait comparer deux calculs sur les mêmes jugements, avec et sans ces références.

**2. Le recalcul ordinaire conserve les anciennes notes.** Dans `calculer()`, les fiches déjà notées qui n'ont pas été rejugées servent de témoins. À partir de 300 témoins, le programme utilise les 61 plus proches à chaque niveau de l'échelle pour rapprocher les nouvelles notes des anciennes. Les corrections personnelles suivent des règles séparées. Relancer ce calcul après une sélection ne garantit donc pas une renotation générale.

**3. Le palier historique est indépendant de la mise en réserve.** Le mécanisme `palier()` prépare une nouvelle série de planches tous les 1 000 modèles comptabilisés. Il faut ensuite les juger. Le calcul général réduit le poids des anciennes comparaisons au quart pour les observations antérieures au palier. Un palier enregistré ne prouve pas que chaque modèle actif a été revu après la dernière mise en réserve.

## Lire les chiffres sans confondre les collections

Relevé du fichier `classement.json` calculé le 1er janvier 2027 à 6 h 59, heure de Paris. Chaque ligne compte une fois, selon son origine. La moyenne est celle des deux axes enregistrés, avant toute correction plus récente de l'interface.

| Origine des fiches | Jusqu'à 4 inclus | Au-dessus de 4 et sous 7 | À partir de 7 | Total | Avec forme et matières |
|---|---:|---:|---:|---:|---:|
| Galerie | 507 | 528 | 730 | 1 765 | 908 |
| Jeu | 324 | 107 | 38 | 469 | 21 |
| **Ensemble** | **831** | **635** | **768** | **2 234** | **929** |

Ces 2 234 lignes incluent 99 fiches qui renvoient à une autre par le champ `comme`. Les 469 fiches d'origine « jeu » n'ont pas le même périmètre que les 328 modèles du [catalogue du montreur](../../scripts/bdd/data/modeles_a_noter.json). On ne peut en tirer ni le nombre de modèles uniques jouables ni une liste de 831 fichiers à retirer.

### Pourquoi regarder les deux axes avant la réserve ?

Sur les 831 fiches à 4 ou moins, **55 ont une qualité graphique supérieure à 4**. Une fiche atteint même 7,3 en qualité et 0,7 en réalisme. Sa moyenne vaut exactement 4. À l'autre extrémité, 92 des 768 fiches à 7 ou plus ont une qualité graphique inférieure à 7. Le réalisme peut donc faire franchir le seuil dans les deux sens.

Seules 329 des 831 fiches à 4 ou moins renseignent à la fois la forme et les matières. Parmi elles, 22 ont une forme à 7 ou plus, dont 9 avec des matières sous 5. Ce dernier groupe permettrait de vérifier sur des cas concrets si un changement de matière suffit à rendre un modèle intéressant. Pour les 502 fiches sans ce diagnostic, la moyenne ne permet pas de le savoir.

### D'une note faible à un remplacement possible

Le fichier préparatoire `en-face.json` est reproductible à partir des 2 234 lignes. Pour chaque fiche du jeu à 4 ou moins sans marque `valide`, chercher les autres fiches du même genre à 7 ou plus avec au moins trois points d'avance, sans marque `bloc` ni `suit`. Les ensembles de clés ainsi obtenus correspondent aux 275 listes du fichier.

| Étape | Fiches du jeu |
|---|---:|
| À 4 ou moins | 324 |
| Dont celles portant une marque de validation ou de protection | 49 |
| Restant à examiner | 275 |
| Parmi ces 275, avec au moins une proposition du même genre | 259 |
| Parmi ces 275, sans proposition du même genre | 16 |

Sur les 259 listes non vides, 80 proposent au moins une des 234 clés de réserve repérées plus haut. Si on écartait ces clés à classement inchangé, une seule liste deviendrait vide. Il resterait donc 258 listes non vides. Cette simulation de filtrage ne prédit pas le résultat d'une renotation.

**Une proposition du même genre peut avoir la mauvaise taille ou le mauvais rôle.** La page « Tes vieux choix » suit un autre chemin. `revoir.py` part des rapprochements vérifiés dans `face.txt`, inclut aussi des anciens choix sous 7 et exige au moins un candidat au niveau demandé. Le fichier `choix/a-revoir.json` contient 60 lignes courantes dont 6 incluent une clé de réserve parmi les remplaçants. Le serveur tient encore compte des décisions et protections avant l'affichage. Ces décomptes ne disent pas combien de propositions ont été vues ou acceptées.

### Ce qui change une décision près des seuils

- **Réglage selon la description.** La fonction `regler()` applique un bonus pouvant atteindre un point à certaines catégories d'animaux et de bâtiments si la justification contient des termes associés au réel ou à la numérisation. Dans ce relevé, 195 fiches conservent une note avant réglage. Pour 46 d'entre elles, la moyenne passe de moins de 7 à 7 ou plus. Cette différence se lit dans les valeurs enregistrées. Elle ne dit pas si le bonus est justifié.
- **Arrondi.** La page « Comparer » coupe la note au dixième. Une moyenne de 4,05 y apparaît à 4,0. Neuf fiches du relevé valent 4,05. Elles sont au-dessus du seuil de 4. À l'autre frontière, cinq fiches valent 6,95. Le filtre principal compare la moyenne à deux décimales, tandis que certains outils secondaires arrondissent d'abord au dixième. L'affichage seul ne permet pas de reconstituer toutes les décisions.
- **Même objet, plusieurs fiches.** Les annulations d'anciennes images et le regroupement des doublons passent par `comparaisons()` pour la qualité et le réalisme. La version examinée de `formes.py` relit directement les rangements. Il reste à vérifier si les anciennes vues pèsent encore dans ces deux diagnostics.

## Comment reconnaître un cycle complet ?

Un bilan de campagne devrait permettre de retrouver la date, les identifiants actifs avant et après, les variantes regroupées, les décisions de réserve et les deux ordres de classement. Trois vérifications rendent le bilan lisible.

- Chaque fiche sortie de la sélection reste retrouvable dans la réserve et dans son historique.
- Chaque modèle resté actif dispose d'un résultat de la nouvelle campagne ou d'une raison explicite d'absence. Une image illisible ne vaut pas zéro.
- Un modèle inchangé qui descend peut être relié à l'évolution du groupe, à une nouvelle comparaison ou à une correction. Une modification du seul cadrage doit rester identifiable.

Ces contrôles décrivent le résultat attendu. Aucune renotation, mise en réserve ou modification du programme n'a été effectuée pour cette étude.
