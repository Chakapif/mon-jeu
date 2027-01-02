# Galerie de Skydown

**Une place dans la collection, une note graphique et un avis de joueur répondent à trois questions différentes.** Une épée peut rester en réserve parce qu'une autre convient mieux au même rôle. Ce choix ne suffit pas à conclure que sa texture est mauvaise.

Analyse documentaire du 2 janvier 2027. La version du jeu examinée est `57c05b01f`. Les constats sur l'installation locale sont datés. Ils peuvent différer de ce qu'on obtient en clonant le dépôt.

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

**Cas observé.** Dans la liste construite à partir des fichiers locaux, 291 sujets regroupaient 700 candidats. Parmi eux, 582 portaient une référence Sketchfab et aucun ne fournissait la fiche 3D attendue par l'arène. Cela explique pourquoi cette liste ne lui apportait aucun sujet externe. Ce décompte ne renseigne ni sur les fichiers déjà téléchargés ailleurs, ni sur les vitrines propres au jeu.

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

Un essai local antérieur a réussi 47 vérifications sur 49 dans [le test de notation](../../scripts/test_noter_modeles.gd). Le premier échec signalait le Damné et le phare. Le second portait sur la taille de la liste chargée sans le paquet. Les deux GLB étaient présents sur disque. L'import est une piste à vérifier, la cause reste ouverte. Ces résultats décrivent ce poste lors de l'essai. Cette étude documentaire n'a relancé ni l'import ni le jeu.
