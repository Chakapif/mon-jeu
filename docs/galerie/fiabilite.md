# Peut-on se fier au classement pour décider d'une mise en réserve ?

[Retour à la galerie](README.md) · [Classement et réserve](classement-et-reserve.md) · [Tri visuel](tri-visuel.md)

**Pour 25 des 169 paires de même genre revues sur plusieurs planches, les agents ont inversé l'ordre de qualité entre le premier et le dernier passage.** Sur les 144 autres paires, le premier et le dernier ordre concordent. On ignore combien de ces jugements correspondent au choix qu'aurait fait une personne devant les modèles en jeu.

Ce relevé répond à une question limitée. Si deux fiches A et B reviennent ensemble, A reste-t-elle devant B ? Un changement de position de A sur la planche ne compte que si A et B échangent leur ordre. A peut passer de la première à la troisième place et rester devant B.

## Ce que montrent les observations

Une planche est un groupe d'images à mettre dans l'ordre. Dix images servent fréquemment de repères entre planches. Elles ont beaucoup plus de chances de revenir ensemble que deux découvertes ordinaires.

| Paires vues au moins deux fois | Paires distinctes | Ordre inversé en qualité | Ordre inversé en réalisme |
|---|---:|---:|---:|
| Tous genres, repères inclus | 9 523 | 625 (6,6 %) | 605 (6,4 %) |
| Tous genres, repères exclus | 779 | 88 (11,3 %) | 80 (10,3 %) |
| Même genre, repères exclus | 169 | 25 (14,8 %) | 24 (14,2 %) |
| Même sélection, dates extrêmes sans ambiguïté | 157 | 25 (15,9 %) | 19 (12,1 %) |

Chaque ligne resserre la précédente. Les mêmes 169 paires sont observées pour les deux critères. Sept changent d'ordre sur les deux à la fois. En tout, **42 paires sur 169** changent sur au moins un axe. Les écarts entre lignes peuvent venir de la difficulté des comparaisons retenues. Retirer les repères du décompte ne mesure pas l'effet qu'aurait leur retrait des planches pendant le jugement.

**Forme et matières.** Après exclusion des repères, seules trois paires reviennent sur plusieurs planches pour ces critères. Aucune ne s'inverse en forme et deux s'inversent en matières. C'est insuffisant pour départager la fiabilité de ces diagnostics.

## Comment retrouver ces nombres

Les fichiers de travail sont locaux. Le relevé porte sur les 614 ordres de `comparaisons.jsonl` répartis sur 272 planches, du 31 décembre 2026 à 0 h 56 au 1er janvier 2027 à 6 h 26, heure de Paris. La liste de référence est celle de `classement.json` du 1er janvier à 6 h 59.

1. Séparer les quatre critères. Pour chaque planche, garder les clés exactes du classement, hors fiches de renvoi `comme`. Retirer une observation si elle précède la date d'annulation de sa fiche dans `annulees.json`.
2. Former toutes les paires de fiches distinctes d'une même planche et conserver leur ordre. Une paire A/B et une paire B/A ont la même identité.
3. Pour chaque paire revue sur des planches distinctes, comparer sa première observation à sa dernière. La compter une seule fois. À heure égale, conserver l'ordre des lignes du journal. Dans la dernière ligne du tableau, écarter aussi les paires dont la première ou la dernière heure est partagée entre plusieurs passages.
4. Pour les lignes sans repères, exclure toute paire dont au moins un membre figure dans `reperes.json`. Pour restreindre au même genre, exiger deux valeurs identiques de `genre_note` dans la liste de référence.

Après exclusion des repères, 3 085 paires de même genre sont visibles au moins une fois en qualité. Seules 169 sont revues, soit 5,5 %. Elles réunissent 191 fiches, 34 genres et 125 planches. Parmi elles, 154 apparaissent deux fois, les 15 autres plus souvent. Le contrôle des extrémités manque un aller-retour en qualité.

**Limites.** Les paires partagent des fiches et des planches. Elles ne constituent pas 169 essais indépendants. La sélection des reprises peut favoriser des cas difficiles. Une fiche conserve parfois sa clé quand sa photo change. Deux fiches du même genre peuvent avoir des usages différents. Ce relevé ne permet donc ni d'attribuer les inversions à un défaut du juge, ni d'annoncer un taux d'erreur pour les seuils de 4 et de 7.

## L'expérience qui manque

L'hypothèse à tester est qu'avec plusieurs vues comparables, on écarte moins de variantes jugées satisfaisantes en jeu, à nombre égal de modèles examinés. Une meilleure stabilité seule ne suffirait pas. Un juge peut reproduire la même erreur à chaque passage.

| Question | Comparaison proposée | Ce qu'il faudrait compter |
|---|---|---|
| Le même juge se répète-t-il ? | Représenter les mêmes images dans un ordre différent, sans afficher l'avis précédent. | Inversions, égalités et cas impossibles à juger. |
| La présentation change-t-elle le résultat ? | À modèle identique, faire varier un seul élément à la fois, par exemple la lumière, puis le cadrage. | Décisions qui traversent 4 ou 7 à collection constante. |
| Plusieurs vues aident-elles à décider ? | Confronter la vue unique et plusieurs vues fixes au même avis indépendant donné en 3D, à rôle et distance comparables. | Modèles à garder envoyés vers la réserve, bonnes découvertes écartées sous 7 et modèles insuffisants présentés à tort. |
| Le tri protège-t-il la diversité ? | Pour deux variantes jugées aussi bonnes l'une que l'autre, autoriser la réponse « garder les deux ». | Cas où une variante de qualité équivalente est écartée, par famille. |

**Avant le premier jugement**, figer la collection active, les groupes de variantes, les notes de départ et les règles de calcul. Tirer des exemples des deux côtés de chaque seuil, y compris parmi les modèles rarement montrés. Distinguer ce contrôle ciblé d'un échantillon représentatif de la collection. Masquer les notes et alterner l'ordre de présentation. Séparer l'avis graphique du choix de conservation et permettre de s'abstenir.

**Pour départager les méthodes**, garder tous les exemplaires d'un même sujet du même côté de la séparation entre réglage et évaluation. Sur des sujets encore inutilisés, comparer les méthodes sur les mêmes cas. Publier les effectifs, les absences et l'écart avec une marge d'incertitude calculée en tirant à nouveau des sujets entiers. Si la marge inclut zéro, le bénéfice reste indéterminé. Garder le choix manuel pour la réserve.

### Pourquoi l'ancien essai sur 200 réponses ne règle pas la question

Le protocole local du 31 décembre prévoyait 200 réponses récentes, dont 178 positives. Toutes les fiches avaient au moins 7. Tout accepter aurait donné 89 % de bonnes réponses tout en laissant passer chacun des 22 refus. Cet échantillon seul ne permet pas d'étudier les modèles que le filtre cache.

Dans `outils/gout/comparer.py`, le programme retire ensuite les images sans empreinte et ajoute des réponses sous 7. Le résultat nommé `les_200_seules` sélectionne les notes à partir de 7. Sa taille peut donc différer de 200. Il faut retrouver le nombre d'images réellement évaluées dans chaque groupe avant de comparer les résultats. Aucun bilan `trois-juges.json` n'a été retrouvé dans le dossier attendu.

Les chiffres du premier tableau proviennent de l'historique. L'expérience proposée ici n'a pas été conduite.
