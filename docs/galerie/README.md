# Galerie de Skydown

**Une place dans la collection, une note graphique et un avis de joueur répondent à trois questions différentes.** Une épée peut rester en réserve parce qu'une autre convient mieux au même rôle. Ce choix ne suffit pas à conclure que sa texture est mauvaise.

Analyse documentaire du 2 janvier 2027. La version du jeu examinée est `57c05b01f`. Les constats sur l'installation locale sont datés. Ils peuvent différer de ce qu'on obtient en clonant le dépôt.

## Par où commencer ?

| Question | Résultat principal |
|---|---|
| [Que deviennent les modèles à 4 ou moins et ceux sous 7 ?](classement-et-reserve.md) | Entre deux campagnes, les notes restent stables, et c'est voulu. Après une mise en réserve, il faut donc une campagne complète pour tout renoter. |
| [Peut-on se fier aux comparaisons ?](fiabilite.md) | L'ordre de qualité change pour 25 des 169 paires de même genre revues. Il manque un jugement indépendant en jeu pour savoir quel ordre était préférable. |
| [Qu'ont fait DINOv2 et CLIP ?](tri-visuel.md) | L'ancienne archive couvre 3 411 vignettes. Le nouveau trieur attend un autre format, et son premier calcul n'a jamais été lancé. |
| [Retrouve-t-on en jeu ce qu'on a vu ?](rendu-et-shaders.md) | Pas toujours. L'image de l'auteur, la fiche à noter et la carte n'ont pas la même lumière. Vorndrak se note avec son ancienne peau, alors que le jeu lui en met une autre. |

## Plan proposé pour la prochaine campagne

1. **Définir la liste de départ.** Distinguer les modèles actifs, la réserve, les variantes du même modèle et les choix protégés. Conserver la date et la vue de référence de chaque fiche.
2. **Contrôler d'abord les décisions fragiles.** Revoir des paires du même usage des deux côtés de 4 et de 7, en masquant les notes. Commencer par les cas où la qualité et le réalisme tirent la moyenne dans des sens opposés. Deux variantes de même qualité peuvent rester ensemble.
3. **Décider manuellement de la réserve, puis renoter tous les actifs.** Vérifier que chaque modèle restant a été revu. Distinguer les changements dus au nouveau groupe de ceux dus à une nouvelle image.
4. **Montrer le modèle sous la lumière du jeu.** Avant de l'installer, mettre côte à côte l'image sur laquelle il a été choisi et une vue sous la lumière de la carte, avec la matière que le jeu lui donne.
5. **Mesurer l'apport du tri visuel séparément.** Sur des choix gardés à part, compter les bonnes découvertes manquées et les propositions inutiles. Évaluer le classement graphique à partir des comparaisons en 3D.

Cette étude n'a modifié aucun choix, aucune note, aucun modèle ni aucun shader. Les pages distinguent les données du dépôt, les relevés de l'installation locale et les vérifications encore à faire. Aucun chiffre tiré des réponses données dans la galerie n'est publié ici.

## Où se prend chaque décision ?

| Question | Où regarder | Ce qui reste enregistré |
|---|---|---|
| Ce modèle a-t-il sa place dans le monde ? | Galerie web de préparation | Choix, éventuelle mise en réserve et commentaire |
| Comment se classe-t-il parmi les autres ? | Outils de classement de l'installation locale | Qualité graphique et réalisme sur 10, date et, selon les fiches, forme et matières |
| Que pense un joueur du modèle qu'il voit ? | « Noter les modèles » chez Aldric | Note personnelle de 0 à 9, par identifiant de modèle |

La [galerie web du dépôt](../../outils/galerie/LISEZMOI.md) sait présenter des sujets et conserver les réponses. La version locale examinée ajoute des pages de comparaison, des dossiers par peuple, un classement et un tri par image. Ces fonctions supplémentaires ne sont pas toutes livrées avec le dépôt. Les réponses individuelles et les fichiers d'apprentissage restent privés.

## De la première image à la 3D

1. **Présélection.** La galerie peut présenter des vues de l'auteur avant le téléchargement du modèle. On peut ainsi juger l'intérêt d'une découverte avant de préparer sa version jouable.
2. **Exposition.** Sur la carte d'essai, la [liaison](../../scripts/galerie/liaison.gd) lit les sujets du serveur local. Pour entrer dans l'arène, un sujet externe doit contenir au moins un candidat avec une fiche `modele`. Le jeu peut alors demander son fichier 3D au format GLB. Une image ou un lien vers un lecteur externe ne suffit pas.
3. **Version des joueurs.** [L'exposition](../../scripts/galerie/exposition.gd) ignore la galerie de préparation dans cette version. [La progression dans l'histoire](../../scripts/livraison/joueurs.gd) détermine quelles vitrines du jeu Aldric peut montrer.

**À savoir.** Une référence vers le lecteur 3D d'un site permet de tourner autour du modèle dans la page web. Elle ne suffit pas à l'arène, qui demande un fichier. Un sujet composé seulement de telles références n'y apparaît donc pas.

## Ce que le joueur peut noter

Le [catalogue](../../scripts/bdd/data/modeles_a_noter.json) contient 328 entrées, dont 36 liées à une quête. Il annonce aussi 2 030 modèles dans un [paquet facultatif](../../outils/modeles_a_noter/LISEZMOI.md). Le nombre annoncé ne garantit ni la présence du paquet, ni la disponibilité de tous les modèles sur un poste.

La [liste du montreur](../../scripts/galerie/modeles_a_noter.gd) vérifie les ressources du jeu, évite de reprendre un identifiant déjà présent et peut masquer un boss encore inconnu. La [fenêtre de notation](../../scripts/galerie/fenetre_noter.gd) enregistre chaque réponse avant de passer au modèle suivant. « Passer » permet de revenir plus tard. Zéro est une vraie note.

Les [notes du joueur](../../scripts/galerie/notes_des_modeles.gd) survivent à la suppression d'une partie. Une note reste associée à son identifiant même si le paquet manque lors d'une ouverture ultérieure. Aucun transfert automatique vers le classement sur 10 n'a été trouvé dans ce parcours.

## Repères pour vérifier une anomalie

| Observation | Premier contrôle |
|---|---|
| Un sujet web manque dans l'arène | Vérifier la version du jeu puis la présence d'une fiche `modele` dans le sujet. |
| Un modèle manque dans la liste à noter | Vérifier le paquet, la quête, les filtres et la disponibilité de la ressource dans Godot. |
| Le dossier contient le GLB et le jeu l'ignore | Distinguer le fichier source de la ressource importée que Godot sait charger. |
