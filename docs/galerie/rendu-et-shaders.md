# Ce que la galerie montre des modèles et des shaders

[Retour à la galerie](README.md) · [Fiabilité des comparaisons](fiabilite.md)

**Le Vorndrak qu'on note n'est pas celui qu'on combat.** « Noter les modèles » charge le fichier du corps, avec sa peau d'origine, « charbon ». Le jeu lui met ensuite la peau « braise » et ajoute ses yeux. La note porte donc sur l'ancienne peau, et rien à l'écran ne le dit. Chez Aldric, les quatre peaux partagent aussi la même vignette.

Un *shader* est un programme qui participe au dessin de l'image. La forme vient notamment du maillage 3D. Pour chaque surface, une matière fournit des réglages et souvent des images au shader. Le résultat dépend aussi de la lumière, du point de vue et parfois du temps.

Cette lecture de la version `57c05b01f` suit trois cas accessibles depuis la galerie. Le dépôt contient 344 fichiers `.gdshader` suivis par Git, dont 333 de type `spatial`, 6 de type `canvas_item` et 5 de type `sky`. S'y ajoutent 41 fichiers de code partagé `.gdshaderinc`. Compter les fichiers ne donne ni le nombre de shaders actifs dans une vue ni le coût de cette vue.

## Quelle image est jugée ?

| Vue | Ce que le programme prépare | Conséquence pour la comparaison |
|---|---|---|
| Galerie web | Image de présentation ou vue préparée. Le [tri visuel](tri-visuel.md) travaille sur des vignettes. | La pose et la lumière sont celles de l'auteur, souvent un éclairage de studio. Rien ne montre encore le modèle sous la lumière du jeu. |
| [Plateau de notation](../../scripts/galerie/plateau.gd) | Monde séparé, fond sombre, soleil chaud avec ombres, reflets du ciel, rendu filmique. La plus grande des deux mesures, hauteur ou diagonale au sol, est ramenée à deux mètres. | Une pièce et un château peuvent remplir l'écran. Leur lisibilité à la distance de jeu reste à vérifier. |
| [Arène](../../scripts/galerie/exposition.gd) | Le [panneau](../../scripts/galerie/panneau.gd) propose la lumière du jeu, le jour, la nuit et les torches. L'exposition peut construire un personnage avec ses effets. | Passer du jour à la nuit modifie ensemble la couleur, la force et la direction du soleil ainsi que l'ambiance. Ce changement compare deux scènes entières. |

### La lumière n'est pas la même

| Réglage | [Plateau de notation](../../scripts/galerie/plateau.gd) | Carte d'essai, [ambiance](../../scripts/bdd/data/ambiance.json) |
|---|---|---|
| Soleil | Chaud, force 1,15 | Un peu froid, force 1,3 |
| Lumière ambiante | Ciel bleu et gris, force 0,8 | Violette, force 0,95 |
| Courbe de l'image | Filmique | Aucune : celle de Godot par défaut, linéaire |
| Couleurs | Telles quelles | Saturation à 0,85 et contraste à 1,04 |
| Brouillard et halo | Aucun | Un brouillard violet à partir de 60 m, et un halo léger |

Le même fichier devrait donc paraître plus froid et moins coloré sur la carte que sur le plateau. Les lieux à part, comme les grottes ou le grand siège, ont encore leurs propres réglages. Pour juger la fidélité, le plus simple est d'ajouter la lumière de la carte au plateau, comme le choix « Du jeu » qui existe déjà dans l'arène. Ces écarts sont lus dans les réglages. Aucune image n'a été comparée.

### La pose et les textures

Le plateau cherche une animation de repos, sinon prend la première hors `RESET`, puis recadre le sujet après deux images s'il est animé. Le [réglage de rotation](../../scripts/bdd/data/galerie.json) est de 14 secondes par tour. Une vue prise dès l'ouverture et une autre prise en cours de geste peuvent donc différer.

**Les textures peuvent aussi suivre deux chemins.** Pour un GLB externe reçu dans l'arène, [le chargeur](../../scripts/galerie/modele_brut.gd) tente de réduire les images non compressées qui dépassent 2 048 pixels de côté puis de les compresser. La [fenêtre de notation](../../scripts/galerie/fenetre_noter.gd) passe `-1` et saute cette étape pour les fichiers bruts du paquet. Une ressource déjà importée est chargée directement par Godot. Il faut connaître le fichier et le parcours de chargement avant d'attribuer un détail flou à l'auteur.

## Vorndrak, un même corps sous plusieurs matières

Le [catalogue à noter](../../scripts/bdd/data/modeles_a_noter.json) donne deux chemins, `dragon.glb` et `dragon_ferme.glb`. Pour les deux, l'import ([ailes fermées](../../assets/dragons/vorndrak/dragon_ferme.glb.import), [ailes ouvertes](../../assets/dragons/vorndrak/dragon.glb.import)) indique la [matière d'origine](../../assets/dragons/vorndrak/peau.tres), celle de la peau « charbon ». La fenêtre charge ces fichiers directement, sans passer par l'habillage du jeu.

Pour la vitrine du jeu, [l'étal](../../scripts/galerie/etal.gd) passe par [la fabrication du personnage](../../scripts/montrer.gd). Quand le corps sélectionné est celui de Vorndrak, sa [scène](../../assets/dragons/vorndrak/vorndrak.tscn) part du même `dragon_ferme.glb`, ajoute les yeux et leurs halos, puis [l'habillage](../../scripts/peau_vorndrak.gd) choisit la matière du corps. Le [dragon en vol](../../scripts/dragon.gd) appelle aussi cet habillage.

| Élément | Ce qui change effectivement | Ce qu'une image seule peut masquer |
|---|---|---|
| [Peau](../../scripts/peau_vorndrak.gdshader) | Les creux sont estimés en comparant chaque détail à une version moins précise de la texture. L'orientation des surfaces et les os des ailes guident la couleur. Le relief des écailles module les reflets. | Une tache sombre peut être traitée comme un creux. L'effet dépend de la texture, sans changement de forme du corps. |
| [Yeux](../../assets/dragons/vorndrak/yeux.gdshader) | Le shader dessine l'iris et la fente. La lumière émise varie dans le temps avec un coefficient compris entre 0,76 et 1. | Une capture fige un instant de cette variation. |
| [Halo](../../assets/dragons/vorndrak/lueur_yeux.gdshader) | Une petite surface tournée vers la caméra ajoute de la lumière selon l'angle du regard. La scène fixe sa force à 0,18. | Le halo peut disparaître de profil alors que la matière de l'œil reste la même. |

**Le nom « braise » peut induire en erreur.** Dans les [réglages de peau](../../scripts/bdd/data/peau_vorndrak.json), la variante choisie `braise` fixe `lueur_contour` à zéro et laisse `braises` à sa valeur par défaut, zéro aussi. Les deux termes d'émission de la peau sont donc nuls pour cette variante. Le contour éclairé, les reflets et le contre-jour des ailes restent possibles. Les yeux ont leur propre émission. La variante `braise_sourde`, elle, fixe `braises` à 0,05.

Pour comparer **l'ensemble des réglages de peau**, les [quatre entrées du montreur](../../scripts/bdd/data/montrer.json) permettent de conserver le même corps, la même pose et la même lumière. Plusieurs réglages changent entre deux variantes. Une préférence pour l'une d'elles ne désigne donc pas à elle seule le réglage responsable. Le [test existant](../../scripts/test_peau_vorndrak.gd) contrôle notamment les os et l'application des matières. Il ne mesure aucune préférence visuelle.

## Le Sorcier, un état de combat particulier

Le [montreur](../../scripts/montrer.gd) place le Sorcier à sa taille du lac avec `entier = true`. Le [script du corps](../../scripts/boss_final/sorcier/corps_sorcier.gd) force alors la valeur de fissuration à zéro. Les [réglages de duel](../../scripts/bdd/data/boss_final/corps_sorcier.json) prévoient pourtant une progression de 0,2 à 1. Le [shader du corps](../../scripts/boss_final/sorcier/corps_sorcier.gdshaderinc) combine relief, métal et rugosité avec des zones où la surface laisse place à une image du ciel. La vitrine du corps entier ne suffit donc pas pour juger la progression des fissures.

Le [shader de contour](../../scripts/boss_final/sorcier/corps_contour.gdshader) calcule un liseré selon la distance et la direction de vue. L'allure choisie, `entre_deux`, fixe toutes ses forces à zéro. Le script n'ajoute la passe de contour que si la force calculée est positive. La présence du fichier dans le dépôt ne prouve donc pas qu'il dessine ce liseré dans la vitrine.

## Le sol, un effet extérieur au modèle

[L'arène](../../scripts/galerie/arene.gd) emploie la même matière pour le sol, le seuil et la rampe. Le [shader](../../scripts/galerie/sol_arene.gdshader) place ses motifs selon la position dans le monde. Il mélange sable et dalles selon la distance au centre et des variations irrégulières.

Le commentaire en tête du fichier annonce deux échelles pour chaque image. Dans le calcul actuel, seule la couleur du sable utilise deux échelles, dont une tournée. La couleur des dalles et chaque image de relief sont lues une fois. Cela fait cinq lectures de texture écrites dans le calcul de surface. Le relief du sable suit la première échelle. La visibilité de cette différence reste à mesurer.

**Contrôle proposé.** Observer les pieds ou le bord inférieur du même modèle sur le sable puis sur les dalles, sous la même lumière, à la même taille à l'écran. Si la silhouette se perd sur un seul fond, vérifier son contraste avant de conclure à un problème de texture du modèle.

Cette étude s'appuie sur les fichiers et leurs réglages. Aucun rendu, test du jeu ni chronométrage sur carte graphique n'a été effectué pour cette page.
