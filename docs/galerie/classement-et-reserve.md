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

**1. La liste classée dépasse la collection active.** La fonction `tous()` rassemble aussi des candidats, des références du jeu et des variantes liées. La fonction `repondus()` ajoute tout modèle qui a reçu une réponse, y compris « non » et « réserve ». Un modèle sorti continue donc de servir de point de comparaison aux autres. Pour mesurer cet effet, il faudrait comparer deux calculs sur les mêmes jugements, avec et sans ces modèles.

**2. Le recalcul ordinaire conserve les anciennes notes, et c'est voulu.** La règle est qu'une note ne baisse pas seulement parce que d'autres modèles arrivent. Dans `calculer()`, les fiches déjà notées qui n'ont pas été rejugées servent de témoins. À partir de 300 témoins, le programme utilise les 61 plus proches à chaque niveau de l'échelle pour rapprocher les nouvelles notes des anciennes. Les corrections personnelles passent avant le calcul. Relancer ce calcul après une sélection ne renote donc pas la collection.

**3. Le palier historique est indépendant de la mise en réserve.** Le mécanisme `palier()` prépare une nouvelle série de planches pour tous les modèles déjà notés. Il est prévu tous les 1 000 modèles. Les comparaisons d'avant ne pèsent alors plus qu'un quart. C'est l'outil le plus proche du cycle décrit plus haut, à deux conditions : retirer d'abord la réserve de la liste, et juger **toutes** les planches avant de lancer un seul calcul. Si 300 modèles ou plus n'ont pas été rejugés, ils redeviennent des témoins et ramènent les autres vers l'ancienne échelle.

## Lire une note sans se tromper

- **Réserve ne veut pas dire mauvaise note.** La réserve est un choix de collection. Une fiche bien classée peut y entrer parce qu'une autre tient déjà son rôle.
- **Regarder les deux axes.** La moyenne peut passer sous 4, ou au-dessus de 7, à cause du seul réalisme. Un modèle bien fait et peu réaliste n'appelle pas la même décision qu'un modèle mal fait.
- **Regarder la forme et les matières.** Une belle forme avec des matières faibles peut mériter une nouvelle texture plutôt qu'un remplacement. Beaucoup de fiches n'ont pas encore ce diagnostic.
- **Une fiche n'est pas un modèle.** Plusieurs fiches peuvent renvoyer au même modèle par le champ `comme`. Compter les fiches sous 4 ne donne pas une liste de fichiers à retirer.
- **Un remplaçant proposé n'est pas un remplaçant vérifié.** Le fichier préparatoire `en-face.json` met en face de chaque modèle faible du jeu les fiches du même genre à 7 ou plus, avec au moins trois points d'avance. Il ne regarde ni la taille, ni le rôle exact, ni la réserve. La page « Tes vieux choix » part, elle, de rapprochements vérifiés un par un.

### Ce qui change une décision près des seuils

- **Réglage par famille.** La fonction `regler()` peut relever d'un point au plus la note de certaines familles. La note d'avant réglage est conservée dans la fiche. Un modèle proche de 7 peut donc passer le seuil grâce à ce réglage.
- **Arrondi.** La page « Comparer » coupe la note au dixième. Une moyenne de 4,05 y apparaît à 4,0 alors qu'elle est au-dessus du seuil. Le filtre principal compare la moyenne à deux décimales, tandis que certains outils secondaires arrondissent d'abord au dixième.
- **Vieilles images.** Quand une image est remplacée, les jugements portés sur l'ancienne sont annulés pour la qualité et le réalisme, par `comparaisons()`. `formes.py` relit les rangements directement et ne tient pas compte de ces annulations. La forme et les matières de certaines fiches reposent donc encore sur une image abandonnée. Le diagnostic « à retexturer » peut en dépendre.

## Comment reconnaître un cycle complet ?

Un bilan de campagne devrait permettre de retrouver la date, les identifiants actifs avant et après, les variantes regroupées, les décisions de réserve et les deux ordres de classement. Trois vérifications rendent le bilan lisible.

- Chaque fiche sortie de la sélection reste retrouvable dans la réserve et dans son historique.
- Chaque modèle resté actif dispose d'un résultat de la nouvelle campagne ou d'une raison explicite d'absence. Une image illisible ne vaut pas zéro.
- Un modèle inchangé qui descend peut être relié à l'évolution du groupe, à une nouvelle comparaison ou à une correction. Une modification du seul cadrage doit rester identifiable.

Ces contrôles décrivent le résultat attendu. Aucune renotation, mise en réserve ou modification du programme n'a été effectuée pour cette étude.
