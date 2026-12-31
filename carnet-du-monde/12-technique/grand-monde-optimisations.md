# Le grand monde de l'alpha : quoi faire pour qu'il soit détaillé et sans chargement

Recherche du 31 décembre 2026, pour Godot 4.8 et le rendu Compatibility (OpenGL 3.3). Rien n'a été essayé pour ce document : il réunit de la lecture (documentation, code source, discussions) et des nombres relevés dans les journaux du jeu. Chaque fiche dit ce qui est prouvé et ce qui reste à mesurer.

## Le résumé

**Est-ce possible ?** Oui pour la taille. La documentation de Godot dit qu'un monde de moins de 8 192 × 8 192 m, centré sur le point zéro, n'a pas besoin de réglage spécial. Le nôtre est juste à cette limite : son centre doit donc être au point zéro, et les bords à 4 096 m de chaque côté.

**Le sol.** L'extension gratuite Terrain3D sait dessiner un sol de cette taille avec notre rendu. Elle ne sait pas encore charger le sol morceau par morceau. Ce n'est pas bloquant : avec un point de relief tous les 2 m (aujourd'hui, c'est tous les 2,5 m), le sol entier devrait tenir en mémoire dès le départ.

**Pourquoi le jeu se fige aujourd'hui.** Lire un fichier n'est qu'une partie du travail. Il faut ensuite l'envoyer à la carte graphique, puis préparer la façon de le dessiner. Avec notre rendu, ces deux étapes arrêtent le jeu, même quand la lecture se fait à côté.

**L'idée principale.** Charger une seule fois, pendant l'accueil, une bibliothèque commune : tous les arbres, rochers, herbes et leurs images. Ensuite, quand le héros marche, le jeu ne lit plus que des listes de positions (« un chêne ici, un rocher là »). C'est très léger, donc sans à-coup. Seuls les lieux uniques, comme un château, se chargent en plus, bien avant qu'on y arrive.

**Beaucoup de détails, oui, mais bien rangés :**
- dix formes d'arbre coûtent peu si elles partagent les mêmes images. Dix jeux d'images coûtent dix fois plus de mémoire ;
- tourner, agrandir ou teinter un objet ne coûte presque rien, et casse la répétition ;
- l'herbe et les petits objets ne se dessinent que près du héros, et sans ombre ;
- au loin, un arbre devient une image plate, qu'on ne distingue pas du vrai.

**Le point dur.** Sur la carte graphique de référence, qui a 2 Go, le dessin d'une image en plein écran prend déjà environ 23 millièmes de seconde, et 26 dans les vues chargées. Pour 40 images par seconde, il en faudrait 23 au plus, même dans ces vues-là. La plus grande part semble venir de ce que coûte chaque point de l'écran. Il faut donc des matières plus simples, surtout pour le sol et le lointain. L'image, elle, reste à sa taille entière.

**Ce qu'on ne sait pas encore :** si Terrain3D tourne bien sur cette carte graphique, et combien coûte son sol. C'est le premier essai à faire.

---

## 1. Les nombres de départ

Relevés dans les journaux du jeu du 28 au 30 décembre 2026, sur la machine de référence (une carte de 2 Go, OpenGL 3.3). Environ 16 700 relevés, un par seconde.

| | Fenêtre 1 280 × 720 | Fenêtre 1 920 × 1 017 |
|---|---|---|
| Images par seconde (milieu des relevés) | 41 | 36 |
| Temps de la carte graphique | 17,3 ms | 23,3 ms |
| Préparation du dessin par le processeur | 8,5 ms | 6,0 ms |
| Scripts | 3,6 ms | 3,6 ms |
| Physique | 3,4 ms | 3,2 ms |
| Appels de dessin | 990 | 431 |
| Triangles | 0,82 million | 0,51 million |
| Mémoire graphique | 1 034 Mio | 1 082 Mio (jusqu'à 1 205) |

Un **appel de dessin** est un ordre donné à la carte graphique : « dessine ceci ». Un ordre peut couvrir un seul objet ou mille objets pareils.

Trois règles de calcul tirées de ces relevés. Ce sont des **estimations** : les scènes n'étaient pas les mêmes d'un relevé à l'autre.

- **Processeur** : environ 3 ms, plus 5 à 6 millionièmes de seconde par appel de dessin. L'accord est bon en 1 280 × 720 (R² = 0,73), moyen en grande fenêtre (0,46).
- **Taille de l'image** : à nombre de triangles proche (0,75 à 0,9 million), la carte met 17,4 ms pour 0,92 million de points et 26,3 ms pour 1,95 million. Cela fait environ 9 ms par million de points.
- **Triangles** : 7 à 9 ms par million, ombres comprises. C'est la règle la plus fragile : selon la taille de fenêtre retenue, le calcul donne de 1 à 9 ms, et il s'accorde mal à l'ensemble des relevés (R² = 0,25). Je garde la valeur haute, par prudence.

## 2. Le budget

### Machine de référence : 2 Go, 40 images par seconde, image entière

40 images par seconde laissent 25 ms par image. Le processeur et la carte graphique travaillent en même temps : chacun doit tenir dans ces 25 ms.

**Carte graphique : 23 ms au plus**

| Poste | Aujourd'hui, vue chargée (estimé) | Cible |
|---|---|---|
| Points de l'écran (1,95 million) | 17 ms | **14 ms** |
| Triangles, ombres comprises | 7 ms (0,8 million) | 7 ms (0,83 million) |
| Le reste | 2 ms | 2 ms |
| **Total** | **26 ms** | **23 ms** |

Les 3 ms à gagner viennent des fiches 9 à 12, à qualité d'image égale. Tant qu'elles ne sont pas mesurées, **ce budget est un objectif, pas une promesse**.

**Processeur : 18 ms au plus**, pour garder 7 ms de réserve.

| Poste | Cible |
|---|---|
| Préparer le dessin (620 appels) | 7 ms |
| Scripts | 4 ms |
| Physique | 4 ms |
| Poser et retirer les morceaux du monde | 2 ms |
| Réserve | 1 ms |

**Le décor autour du héros.** Calcul : surface de l'anneau × densité ; 40 % des objets sont supposés dans l'image ; les objets sont groupés par case de sol et par forme.

| Quoi | Distance | Densité | Objets posés | Triangles par objet | Triangles vus | Case, formes | Appels |
|---|---|---|---|---|---|---|---|
| Touffes d'herbe, près | 0-24 m | 4 par m² | 7 200 | 12 | 35 000 | 16 m, 3 | 15 |
| Touffes d'herbe, milieu | 24-48 m | 1,5 par m² | 8 100 | 8 | 26 000 | 16 m, 2 | 28 |
| Touffes d'herbe, loin | 48-96 m | 1 pour 4 m² | 5 400 | 6 | 13 000 | 32 m, 2 | 28 |
| Cailloux, fleurs, branches | 0-48 m | 1 pour 4 m² | 1 800 | 60 | 43 000 | 32 m, 6 | 30 |
| Buissons et rochers | 0-120 m | 1 pour 25 m² | 1 800 | 150 | 109 000 | 64 m, 6 | 43 |
| Arbres, près | 0-56 m | 1 pour 40 m² | 250 | 1 500 | 148 000 | 32 m, 5 | 32 |
| Arbres, milieu | 56-160 m | 1 pour 40 m² | 1 750 | 200 | 141 000 | 64 m, 5 | 56 |
| Silhouettes d'arbres | 160-600 m | 1 pour 60 m² | 17 500 | 4 | 28 000 | 128 m, 1 | 33 |
| Forêts lointaines fondues | 600 m et plus | — | — | — | 25 000 | 512 m | 20 |
| **Décor** | | | **environ 44 000** | | **570 000** | | **285** |

Et tout le reste :

| Quoi | Triangles | Appels |
|---|---|---|
| Sol | 50 000 | 20 |
| Ombres du soleil, 2 tranches, 70 m | 100 000 | 90 |
| Héros et une quinzaine de personnages | 110 000 | 150 |
| Effets et interface | — | 75 |
| **Total avec le décor** | **830 000** | **620** |

Une forêt aussi dense ne laisse pas de place à un château entier au même endroit. Un lieu habité prend le budget des arbres qu'il remplace.

**Mémoire graphique : 1 400 Mo au plus.** Le reste (environ 650 Mo) va au système et aux imprévus.

| Poste | Mo | D'où vient le nombre |
|---|---|---|
| Relief et peinture du sol, un point tous les 2 m, couleur compressée | 160 | calcul, fiche 1 |
| Images du sol, 8 matières de 1 024 | 21 | 8 × 2 images × 1,33 |
| Bibliothèque du décor, images | 250 | environ 90 jeux de 1 024, ou 23 de 2 048 |
| Bibliothèque du décor, formes | 60 | supposé |
| Positions des objets | 10 | 44 000 × 64 octets = 3 Mo, avec de la marge |
| Ombres | 40 | soleil 2 048² (8 Mo), lampes 4 096² (32 Mo) |
| Images de travail du rendu | 40 | supposé |
| Deux lieux uniques à la fois | 240 | plafond choisi : 120 chacun |
| Héros, créatures, effets, interface | 500 | supposé : le détail d'aujourd'hui n'est pas mesuré |
| **Total** | **1 321** | |

Un jeu d'images = couleur opaque (0,67 Mo) + relief (1,33 Mo) + rugosité et creux (0,67 Mo), soit 2,67 Mo en 1 024 et 10,7 Mo en 2 048, compressé avec les versions réduites.

### Carte récente de 6 à 8 Go, 60 images par seconde

Rien n'est mesuré ici. Une RTX 2060 (6 Go) calcule environ 8 fois plus vite que la carte de référence et lit sa mémoire 7 fois plus vite. Une RX 6600 (8 Go) : 12 fois et 5 fois. Je ne compte que 4 fois plus, par prudence.

| | 2 Go, 40 images/s | 6 à 8 Go, 60 images/s |
|---|---|---|
| Temps de la carte graphique | 23 ms | 13 ms |
| Triangles, ombres comprises | 0,83 million | 3 millions |
| Appels de dessin | 620 | 1 500, limité par le processeur |
| Mémoire graphique du jeu | 1,4 Go | 3,5 à 4 Go |
| Herbe | jusqu'à 96 m | jusqu'à 200 m, 2 à 3 fois plus dense |
| Arbres entiers | jusqu'à 56 m | jusqu'à 120 m |
| Images du décor | 1 024 surtout | 2 048 |
| Ombres | 70 m, 2 tranches | 150 m, 4 tranches |

Même monde et mêmes positions pour tous : seules changent les distances, la part d'herbe et la taille des images. Le reste du code est commun.

### Combien coûtent dix formes d'arbre au lieu d'une

| | 1 forme | 5 formes | 10 formes |
|---|---|---|---|
| Appels de dessin (arbres jusqu'à 160 m) | 17 | 87 | 175 |
| Temps du processeur en plus | — | environ 0,4 ms | environ 0,9 ms |
| Mémoire des formes (supposé 50 Ko chacune) | 0,05 Mo | 0,25 Mo | 0,5 Mo |
| Images **partagées**, 1 024 | 2,7 Mo | 2,7 Mo | 2,7 Mo |
| Images **séparées**, 1 024 | 2,7 Mo | 13 Mo | 27 Mo |
| Images **séparées**, 2 048 | 10,7 Mo | 53 Mo | 107 Mo |

Conseil : dix formes par région du monde, trois à cinq par case de sol, un seul jeu d'images pour toutes. Varier la rotation, la taille et la teinte de chaque arbre.

## 3. Les fiches

Effort : petit (une séance), moyen (quelques jours d'agent), grand (plus).

### Fiche 1 — Terrain3D, tout le sol en mémoire

- **Ce que c'est.** Une extension (licence MIT, active : dernier changement le 28/12/2026) qui dessine le sol fin près de la caméra et grossier au loin.
- **En Compatibility.** Oui d'après sa documentation : « fully supported since Terrain3D 1.0 and Godot 4.4 ». La version 1.1.0 (30/10/2026) annonce Godot 4.5 à 4.8.
- **Taille.** 32 × 32 régions au plus, de 64 à 2 048 points de côté. Pour 8 192 m avec un point tous les 2 m : 64 régions de 512 points, soit 1 024 m chacune.
- **Mémoire.** Trois données de 4 octets par point (hauteur, matière, couleur).

| Réglage | Un point par mètre | Un point tous les 2 m |
|---|---|---|
| Couleur non compressée | 805 à 895 Mo | 201 à 224 Mo |
| Couleur compressée | 626 Mo | **157 Mo** |

  Recoupement : une demande de changement de l'extension (#1004) mesure 2,3 Go graphiques pour 700 régions de 512 points, soit environ 12,5 octets par point. Il faut compter presque autant de mémoire ordinaire. La couleur se compresse dans l'éditeur, avant l'export, et ne se modifie plus en jeu (#842).
- **Chargement par morceaux.** Aucune version publiée ne l'a. Trois propositions sont ouvertes (#491, #1004, #1059), prévues pour la 1.2. Ajouter des régions soi-même en jeu reconstruit tous les tableaux : environ 40 ms d'arrêt avec 68 régions de 512 (#491, i5-8400 et RTX 2060, Forward+). À ne pas faire en marchant.
- **Collision.** Garder « Dynamic / Game », qui ne la calcule qu'autour de la caméra (64 m). « Full / Game » est très lent au départ en 1.1.0 (#1071, corrigé après la 1.1.0). Hors des régions : aucune collision, on tombe.
- **Défaut connu.** Un `Terrain3DMaterial` gardé après la suppression du terrain fait planter le suivant (#1106, ouvert, vu en Godot 4.8). Supprimer le parent plutôt que le terrain, et ne pas changer sa matière en jeu.
- **Coût du dessin.** Le réglage d'office (`mesh_size` 48) fait environ 400 000 triangles avant tri ; à 24, environ 100 000 (calcul). La matière d'office lit beaucoup d'images par point. L'extension fournit une version `lightweight` pour le matériel modeste : la prendre d'abord. Fond du monde sur « None » ou « Flat », `tessellation_level` à 0.
- **Effort.** Moyen. **Risque.** Moyen : aucun retour trouvé sur une carte de cet âge, et une vieille carte AMD plantait jusqu'à la mise à jour de son pilote (#802).
- **Mesure.** Scène vide, sol seul, 1 920 × 1 017 : temps de la carte graphique, mémoire, durée d'ouverture. Comparer matière d'office, `lightweight` et sol actuel.
- **À savoir.** La future 2.x abandonnera Compatibility ; la 1.x restera en entretien (Tokisan, 12/01/2026).

### Fiche 2 — La bibliothèque commune, chargée une fois

- **Ce que c'est.** Toutes les formes et matières du décor sont chargées pendant l'accueil et jamais libérées. Un morceau du monde n'est qu'un fichier de positions.
- **Le gain.** En marchant, presque plus rien à envoyer à la carte graphique et aucune matière nouvelle à préparer : les deux causes d'à-coup disparaissent pour le décor courant.
- **Pourquoi c'est nécessaire chez nous.** Dans le code de Godot 4.8, le rendu OpenGL déclare qu'il ne sait pas créer d'images hors du fil principal (`can_create_resources_async()` renvoie `false`). Les images lues en fond attendent donc le fil principal, et tout ce qui attend part à la même image (`flush_all()`). Un responsable de Godot le dit aussi : la lecture en fond n'aide que pour le disque (#80770).
- **Effort.** Moyen. **Risque.** Faible, si la bibliothèque tient dans ses 310 Mo.
- **Mesure.** Traverser la carte à 40 m/s en ligne droite : aucune image à plus de 33 ms.

### Fiche 3 — Des cases de sol et des paquets d'objets (MultiMesh)

- **Ce que c'est.** Un MultiMesh dessine des milliers d'objets pareils en un seul appel.
- **Le gain.** Ordre de grandeur : 6 000 touffes d'herbe passent de 10 480 appels à 18 (kit SphereX, matériel non vérifié). Une scène de 2 279 petits objets en Compatibility : 5 947 appels, puis 160 (DrawFold). Ces deux pages refusent la lecture directe : je n'ai que l'extrait du moteur de recherche.
- **En Compatibility.** Oui, et c'est **obligatoire**. Le regroupement automatique d'objets pareils n'existe qu'en Forward+ (documentation 4.8). Chez nous, chaque surface de chaque objet est un appel.
- **Les règles.** Un paquet est visible ou caché en entier, et prend un seul niveau de détail, choisi au point le plus proche. Il faut donc un paquet par case et par forme. Un modèle = une seule surface et une seule matière : un arbre avec tronc et feuilles séparés double les appels.
- **Remplir vite.** Donner toutes les positions d'un coup (`MultiMesh.buffer`), déjà prêtes dans le fichier. Pas mille appels de script.
- **Effort.** Moyen. **Risque.** Faible.
- **Mesure.** Appels de dessin et temps « dessin » du journal.

### Fiche 4 — Lire en fond sans blocage

- **Ce que c'est.** `ResourceLoader.load_threaded_request`, déjà utilisé par `lecture_de_fond.gd`.
- **Deux défauts ouverts de Godot 4.8 :**
  - #120827 : une scène dont le script fait `preload()` d'une autre scène avec script peut bloquer pour toujours. Reproduit en 4.8.stable. Cela ressemble beaucoup au gel vu chez nous (7 fois sur 60), sans que ce soit prouvé ;
  - #125989 : trop de demandes à la fois bloquent aussi. Avec 4 au plus, le cas d'essai passe. Vu en Forward+.
- **Nos règles.** Jamais de script dans un morceau du monde. Quatre lectures à la fois au plus, comme aujourd'hui. Pas de `use_sub_threads`. Les personnages se créent dans le fil principal, un par image, comme le fait déjà `bulle_ennemis.gd`.
- **Effort.** Petit. **Risque.** Moyen tant que ces défauts sont ouverts.
- **Mesure.** 60 ouvertures de suite puis une heure de traversée automatique, sans blocage.

### Fiche 5 — Un quota par image

- **Ce que c'est.** À chaque image, poser des morceaux jusqu'à une limite de temps, puis attendre la suivante.
- **Réglage de départ.** 2 ms de pose et 1 Mo envoyé à la carte graphique par image. Ces deux nombres sont supposés, à régler par la mesure. Une image de 2 048 pèse 5,33 Mo et ne se coupe pas : les lieux uniques prennent du 1 024 tant que ce n'est pas mesuré.
- **Qui le fait déjà.** L'extension Open World Database a une limite de temps par image (`batch_time_limit_ms`).
- **Retirer.** Godot 4.8 supprime beaucoup de nœuds bien plus vite (16 000 : de 3 134 ms à 14 ms, notes de version). Étaler quand même.
- **Effort.** Petit. **Risque.** Faible.

### Fiche 6 — Précharger selon la vitesse

- **Ce que c'est.** Plus le héros va vite, plus on charge loin devant.
- **Règle de départ.** Marge = vitesse × 4 secondes, ajoutée à la distance de vue de chaque anneau. On décharge une case plus loin qu'on ne charge, sinon on charge et décharge sans arrêt au bord.

| | Héros, 10 m/s | Cheval, 20 m/s | Vol, 40 m/s |
|---|---|---|---|
| Marge devant | 40 m | 80 m | 160 m |
| Cases de 32 m par seconde (vue 96 m) | 1,9 | 3,8 | 7,5 |
| Cases de 64 m par seconde (vue 160 m) | 0,8 | 1,6 | 3,1 |
| Cases de 128 m par seconde (vue 600 m) | 0,7 | 1,5 | 2,9 |

- **En vol rapide.** Sauter l'herbe et les petits cailloux : on ne les voit pas de haut.
- **Exemple connu.** *Marvel's Spider-Man* coupe la ville en environ 800 carrés de 128 m et en charge à peu près un par seconde à pleine vitesse (Insomniac, 2018).
- **Effort.** Petit. **Risque.** Faible.

### Fiche 7 — Préparer les matières avant de les voir

- **Le problème.** En OpenGL, une matière se prépare à son premier dessin et tout le jeu attend. Godot n'a pas de solution automatique pour ce rendu : la page sur les à-coups dit qu'elle ne concerne que Forward+ et Mobile, et conseille d'afficher chaque matière une image d'avance.
- **La bonne nouvelle.** Le résultat est gardé sur le disque, version par version. Le gros du coût ne vient donc qu'au premier lancement, ou après une mise à jour du jeu.
- **Le piège.** Une même matière a plusieurs versions : en paquet ou seule, avec ombre ou sans, avec brouillard ou sans. Il faut préparer les vraies combinaisons.
- **À faire.** Une liste fermée d'une trentaine de matières. Les dessiner en petit pendant l'accueil, une par image. Cela remplace l'écran noir de `prechauffage.gd`.
- **Effort.** Moyen. **Risque.** Moyen : la première ouverture du jeu restera plus lente.
- **Mesure.** Vider le cache, lancer, traverser la carte : compter les images de plus de 50 ms. Recommencer sans vider.

### Fiche 8 — Moins de triangles avec la distance

- **Godot le fait seul** à l'import (niveaux de détail automatiques, déjà actifs sur presque tous nos modèles). Cela marche aussi en Compatibility.
- **Plages de visibilité.** Cacher un objet au-delà d'une distance, ou le remplacer par une version simple. Marche aussi chez nous.
- **Attention au fondu.** Les modes « Self » et « Dependencies » ne marchent qu'en Forward+ (référence de `GeometryInstance3D`). Chez nous, le changement serait net et sans marge. Prendre « Disabled » avec une marge, ou le tramage de la matière (`Distance Fade`, « Object Dither »).
- **Effort.** Petit. **Risque.** Changement visible si les deux versions se ressemblent mal.

### Fiche 9 — L'herbe

- **Ce qui coûte.** Les images à trous : le même point d'écran est calculé plusieurs fois. Notre carte est justement limitée par les points.
- **Conseil.** De vrais brins, 6 à 12 triangles par touffe, sans transparence. Couleur prise au sol, éclairage calculé par sommet (`Shading Mode: Per-Vertex`), aucune ombre portée, vent dans la matière.
- **Au loin.** Moins de touffes mais plus larges : c'est ce que fait *Ghost of Tsushima*, qui passe aussi de 15 à 7 sommets par brin (notes sur sa conférence, lues en extrait). Au-delà de 96 m, la couleur du sol suffit.
- **Particules ou paquets ?** Terrain3D fournit un exemple d'herbe par particules, posée seule autour de la caméra et sans rien stocker. Sa documentation juge les paquets plus rapides à nombre égal. Je n'ai rien trouvé sur cet exemple en Compatibility : commencer par les paquets.
- **Effort.** Moyen. **Risque.** Moyen.
- **Mesure.** Même vue, herbe allumée puis éteinte : 3 ms de carte graphique au plus.

### Fiche 10 — Des matières moins chères par point d'écran

C'est la fiche qui doit rendre les 3 ms manquantes, sans toucher à la taille de l'image.

- **Le sol** couvre souvent la moitié de l'écran. Un seul relief de matière près du héros, aucun au-delà de 60 m environ.
- **L'image posée sur trois faces** (« triplanar »), utilisée pour la pierre, lit trois fois plus d'images. La garder pour les falaises vues de près ; ailleurs, de vraies coordonnées dans le modèle.
- **Au loin**, une matière sans relief ni reflet. La documentation de Godot conseille la même chose, et rappelle qu'une version à moins de triangles ne réduit pas ce coût-là.
- **Feuillages** : éclairage par sommet, découpe nette plutôt que transparence, et des feuilles taillées au plus près du dessin.
- **Transparence** : fumée, brume et eau se paient à chaque couche. Limiter leur surface et leur nombre.
- **Effort.** Moyen. **Risque.** Un peu de changement d'allure : à montrer avant et après.
- **Mesure.** Une matière à la fois, même vue, même fenêtre.

### Fiche 11 — Les ombres

- **Ce que ça coûte.** Le soleil redessine chaque objet dans chaque tranche qui le contient. Une passe de profondeur redessine aussi les objets pleins, et le compteur d'appels de Godot ne la compte pas (code 4.8).
- **À garder.** 70 m et 2 tranches, comme aujourd'hui, avec une image d'ombres de 2 048.
- **À retirer.** L'ombre de l'herbe, des cailloux et de tout objet de moins de 60 cm. Pour les arbres, une forme simplifiée qui ne sert qu'à l'ombre.
- **Au loin.** Une tache sombre dessinée dans la couleur du sol sous les arbres remplace l'ombre.
- **Une lampe avec ombre** redessine en plus tous les objets qu'elle touche. Deux au plus à la fois.
- **À suivre.** Godot 4.9 réduit le travail des ombres du soleil (#126582 et #126207, fusionnés en décembre 2026).
- **Mesure.** Ombres allumées puis éteintes, même vue.

### Fiche 12 — Ne pas dessiner ce qui est caché

- **Ce que c'est.** Godot peut écarter ce qui est derrière un mur ou une colline (« occlusion culling »). Le tri est fait par le processeur.
- **Le gain.** Fort en ville et en intérieur, faible en plaine d'après la documentation. Le processeur de référence est déjà chargé.
- **En Compatibility.** Je n'ai rien lu qui l'exclue, mais rien non plus qui le confirme : à essayer.
- **Pièges.** Le calcul automatique des caches ignore les paquets MultiMesh. Terrain3D a son propre outil pour le relief. Ne pas déplacer un cache en jeu.
- **Conseil.** Attendre le premier village. En revanche, dessiner la carte avec des collines et des virages : ce qui ne se voit pas ne coûte rien.
- **Effort.** Moyen. **Risque.** Un objet qui disparaît à tort.

### Fiche 13 — Les silhouettes lointaines

- **Ce que c'est.** Au-delà de 160 m, un arbre devient une image plate prise d'avance sous plusieurs angles. Au-delà de 600 m, une forêt entière devient une seule forme simple.
- **Le gain.** 4 triangles au lieu de 200, et toutes les espèces dans un seul paquet.
- **Extensions trouvées.**
  - *Octahedral Impostor LOD* (hdrsniped, décembre 2026) : gratuite, annonce maintenant Compatibility, mais très peu connue et sous une licence à elle, à lire avant usage. Une planche de 1 024 pèse environ 11 Mo, une de 2 048 environ 45 Mo ;
  - *Octahedral Impostors* (Deritu) : la 1.0.2 corrige Compatibility ; la 2.0 est payante ;
  - celle de wojtekpil (MIT) n'a pas bougé depuis 2021.
- **Conseil.** Commencer simple : huit vues par arbre, une seule planche de 2 048 compressée pour toutes les espèces, sans relief (5,3 Mo). N'aller vers une extension que si le résultat déplaît.
- **Effort.** Moyen. **Risque.** Changement visible à 160 m.

### Fiche 14 — Les images : ce qui marche et ce qui ne marche pas chez nous

- **Ne marche pas.** Le chargement par finesse de Godot 4.8 (« texture streaming ») : Forward+ et Mobile seulement. Le format « High Quality » (BPTC) : ignoré en Compatibility.
- **Marche.** La compression « VRAM Compressed » (S3TC), les versions réduites (mipmaps), la limite de taille à l'import, les tableaux d'images.

| Taille | Non compressée | Compressée |
|---|---|---|
| 1 024 | 5,33 Mo | 1,33 Mo (0,67 si opaque) |
| 2 048 | 21,33 Mo | 5,33 Mo (2,67 si opaque) |

- **Chez nous.** 1 336 images sur 2 068 sont importées sans compression. Beaucoup servent à l'interface, où c'est normal. À vérifier une par une pour le décor 3D, surtout `kaykit/dungeon` (203) et `chateau_nord/objets` (40).
- **Tableaux d'images.** Ils mettent plusieurs matières dans un seul objet, donc moins de changements. Ils demandent des images de même taille et une matière écrite pour ça. Terrain3D le fait pour le sol. Pour le décor, une planche commune par famille suffit au début.
- **Nouveau en 4.8.** Les décalcomanies (mousse, boue, taches posées sur le décor) marchent en Compatibility : 64 au plus d'office.
- **Effort.** Petit. **Risque.** Faible.

### Fiche 15 — Se passer de nœuds pour le décor

- **Ce que c'est.** Donner directement les paquets au moteur (`RenderingServer`), sans créer d'objets Godot. Terrain3D l'a fait pour ses objets en 1.1 et annonce environ deux fois plus vite dans son essai (#722).
- **Quand.** Avec 285 paquets visibles, ce n'est pas urgent. Le faire si la pose des cases dépasse ses 2 ms.
- **Collisions.** Seulement pour les troncs et rochers à moins de 64 m environ, posés et retirés avec les cases.
- **Effort.** Moyen. **Risque.** Moyen : ce qui n'a pas de nœud doit être libéré à la main.

### Fiche 16 — Les chemins des ennemis, par morceaux

- **Aujourd'hui.** Une seule carte des chemins, calculée à chaque ouverture en lisant toute la scène ; cette lecture arrête le jeu.
- **À faire.** Un morceau par case de 64 m, calculé d'avance et rangé dans un fichier. Godot prévoit ce cas (« Baking navigation mesh chunks for large worlds »), avec une marge de bord pour que les morceaux se raccordent exactement. Charger seulement autour du héros, sur 128 m.
- **Si un calcul en jeu reste nécessaire** (maison construite) : en tâche de fond, et à partir des formes de collision, jamais des modèles.
- **Effort.** Grand. **Risque.** Moyen : un bord mal raccordé bloque un ennemi.

### Fiche 17 — Les bêtes et les ennemis au loin

- **Le modèle.** *Assassin's Creed Origins* a trois états : vrai à moins de 80 m, à chaque image ; allégé plus loin (une image sur deux si on le voit, une fois par seconde sinon) ; virtuel hors de vue, mis à jour toutes les 5 à 15 secondes.
- **Chez nous.** `bulle_ennemis.gd` fait déjà l'essentiel : loin du héros, un ennemi n'est qu'une fiche (vie, mort ou vivant, retour). `gestes_lointains.gd` fait l'état allégé.
- **À ajouter.** Une position qui avance dans la fiche (patrouille, troupeau) et un rangement par case, pour ne pas parcourir toutes les fiches du monde.
- **Ennemi loin du sol solide.** Lire la hauteur du terrain (`get_height`) au lieu d'une collision, comme le conseille Terrain3D.
- **Effort.** Moyen. **Risque.** Faible.

### Fiche 18 — La sauvegarde par zones

- **Ce que c'est.** N'enregistrer que ce qui a changé, rangé par case : arbre coupé, coffre ouvert, mort.
- **Pourquoi.** Un seul fichier réécrit chaque minute grossirait avec le monde.
- **À faire.** Le système de morceaux de `sauvegarde.gd` (`ranger()`) peut accueillir une entrée par case. Écrire seulement les cases modifiées. Donner à chaque objet du monde un numéro fixe, sinon un arbre déplacé dans une mise à jour casse la partie.
- **Effort.** Moyen. **Risque.** Moyen : à décider avant le premier arbre.

### Fiche 19 — Entrer quelque part sans écran noir

- **Intérieurs simples.** Les laisser dans le monde, à leur place, cachés au-delà d'une distance. `batiment_ouvert.gd` fait déjà ainsi.
- **Grands intérieurs et autres mondes.** Commencer à lire à l'approche de la porte. Une porte lourde, un couloir ou un escalier couvre la fin.
- **Longs voyages** (retour après la mort, portail) : préparer l'arrivée **avant** de déplacer le héros. Quelques secondes d'incantation suffisent à le cacher ; leur durée doit suivre le chargement, pas l'inverse.
- **Effort.** Moyen. **Risque.** Faible.

### Fiche 20 — Les grandes distances

- **Précision.** Godot conseille 4 096 à 8 192 m du centre comme limite pour un jeu vu de dos. Nos bords sont à 4 096 m, nos coins à 5 793 m : pas d'un demi-millimètre environ.

| Distance du centre | Plus petit pas |
|---|---|
| 1 024 à 2 048 m | 0,0001 m |
| 2 048 à 4 096 m | 0,0002 m (limite conseillée à la première personne) |
| 4 096 à 8 192 m | 0,0005 m (limite conseillée à la troisième personne) |
| 8 192 à 16 384 m | 0,001 m |

- **Où ça tremblera d'abord.** Les matières posées depuis le monde (« triplanar ») et les particules en coordonnées du monde, d'après la documentation.
- **Interpolation physique.** Déjà active dans le projet. Après un déplacement instantané, appeler `reset_physics_interpolation()`, sinon le héros glisse à travers la carte pendant un instant.
- **Mesure.** Se tenir dans un coin de la carte vide, héros immobile puis en marche, et regarder les mains et les ombres.

## 4. Les autres solutions regardées

| Solution | Ce qu'elle apporte | Avis |
|---|---|---|
| Open World Database (MIT, active, 422 étoiles) | découpe une scène en cases, limite de temps par image | À étudier. Elle déplace des nœuds et prévient qu'elle peut en supprimer par erreur. Moins adaptée à 44 000 objets |
| Chunx (MIT) | découpe en morceaux | Pas de changement depuis décembre 2024 : écarté |
| HTerrain (Zylann) | terrain en scripts, rendu OpenGL prévu | 4 097 points de côté au plus : 8 192 m avec un point tous les 2 m, pile la limite. **Solution de secours** |
| TerraBrush (MIT, actif) | terrain et feuillage | Pas étudié en détail |
| Voxel Tools (Zylann, MIT) | grottes, sol creusable | Plus lourd, pas notre besoin |

Je n'ai pas trouvé de récit chiffré d'un grand jeu Godot en monde ouvert déjà sorti. Ce qui s'en approche : le jeu de l'auteur de #1004 (700 régions de sol, 24 km parcourus, environ 99 % des images sous 20 ms avec son propre chargement) et un projet en 2,5D dont la pose des cases dans le fil principal donnait des pointes à 99 ms (oravitsa, #5).

## 5. Notre code

**Ce qui resservira**

| Fichier | Pour quoi |
|---|---|
| `lecture_de_fond.gd` | quatre lectures à la fois, jamais de script en fond : la bonne base |
| `bulle_monde.gd`, `bulle_ennemis.gd` | des personnages présents seulement près du héros, un créé par image |
| `nature.gd` | paquets d'arbres par modèle et par distance |
| `lieux/paysage.gd` | un dessin par matière et par carré de 60 m, petits objets sans ombre |
| `corps_reuni.gd` | un personnage dessiné en un appel, préparé d'avance |
| `gestes_lointains.gd` | des gestes ralentis au loin |
| `voisinage.gd` | rangement par cases |
| `temps_image.gd`, `bench.gd` | les mesures de ce document |

**Ce qui bloquera**

| Fichier | Le problème |
|---|---|
| `outils/terrain_lib.gd`, `outils/generer_terrain.gd` | carte de 500 m, un point tous les 2,5 m, murs à 245 m. Remplacés par Terrain3D |
| `scripts/vue_carte.gd` (`DEMI_MONDE` = 250) | minimap et grande carte sur une seule image du monde |
| `scripts/carte_parchemin.gd` (`DEMI` = 250) | dessine toute la carte d'un coup, en lisant tous les arbres |
| `scripts/dragon.gd` (`DEMI_CARTE` = 260) | tableau des sommets de toute la carte. À 8 192 m avec des cases de 10 m : environ 670 000 cases. Lire plutôt la hauteur du sol sur son cercle |
| `scripts/navigation_ennemis.gd` | une seule carte des chemins, lecture de toute la scène (fiche 16) |
| `scripts/prechauffage.gd` | écran noir au départ, et ne prépare que ce qu'on voit de là (fiche 7) |
| `scripts/nature.gd` | range tous les arbres de la carte dans des paquets sans case : rien n'est écarté derrière la caméra |
| `scripts/bulle_ennemis.gd` | à vérifier : le parcours de tous les postes, quand il y en aura des milliers |
| `scripts/sauvegarde.gd` | un seul fichier (fiche 18) |
| `scripts/hors_carte.gd` | une seule hauteur de chute pour toute la carte. Dans une vallée profonde, elle serait fausse |
| `scripts/vagues.gd` et ses fichiers | visent un château unique. À rattacher à un lieu |

Environ 200 fichiers `.gd`, tests compris, parcourent le groupe « ennemis ». Avec la bulle, ce groupe reste petit ; ne jamais y mettre les ennemis virtuels.

## 6. L'ordre de travail

**Avant de poser le premier arbre**

1. Essayer Terrain3D 1.1.0 vide sur la machine de référence, matière `lightweight`. Si c'est non : HTerrain.
2. Fixer ce qui ne se change plus après : centre au point zéro, un point tous les 2 m, cases de 32, 64 et 128 m, numéro fixe pour chaque objet.
3. Écrire le format d'un morceau du monde : des positions, aucun script.
4. Faire la bibliothèque commune et la préparation des matières pendant l'accueil.
5. Faire le chargeur : anneaux, marge selon la vitesse, quota par image.
6. Faire la traversée automatique à 10, 20 et 40 m/s, avec un rapport : pire image, images de plus de 33 ms, appels, triangles, mémoire. **Tout ajout au décor repasse ce test.**

**Avec le premier anneau, au centre**

7. Herbe, cailloux, trois à cinq formes d'arbre, une seule planche d'images. Mesurer à chaque couche.
8. Matières simples au loin et ombres triées.
9. Chemins par morceaux et sauvegarde par cases.
10. Silhouettes à 160 m.

**Peut attendre**

11. Forêts fondues au-delà de 600 m : inutile tant que la carte n'est remplie qu'au centre.
12. Ennemis virtuels qui se déplacent.
13. Objets cachés derrière les murs : au premier village.
14. Réglages pour les cartes récentes. Une taille de rendu réduite peut aussi être un choix offert à chaque joueur, jamais un moyen de tenir le budget.

## 7. Prouvé, supposé, contradictoire

**Prouvé** (lu dans la documentation ou le code de Godot 4.8, ou mesuré chez nous)
- La limite de taille en simple précision.
- Pas de regroupement automatique, pas de chargement d'images par finesse, pas de BPTC, pas de fondu « Self » en Compatibility.
- L'envoi des images et la préparation des matières arrêtent le fil principal en OpenGL.
- Aucune version publiée de Terrain3D ne charge les régions au fur et à mesure.
- Les temps et la mémoire du tableau 1.

**Supposé** (à mesurer)
- Terrain3D fonctionne sur la machine de référence, et à quel prix.
- 9 ms par million de points, 7 à 9 ms par million de triangles.
- 14 ms pour les points de l'écran après la fiche 10.
- Les 500 Mo des créatures, effets et interface.
- 1 Mo et 2 ms par image pour la pose.
- Tout le budget des cartes de 6 à 8 Go.
- Notre gel est bien le défaut #120827.

**Contradictoire**

| Sujet | Une source dit | Une autre dit | Ce que je retiens |
|---|---|---|---|
| Terrain3D et Compatibility | notes de la 0.9.2 : non pris en charge | documentation actuelle : pris en charge depuis la 1.0 | la plus récente ; les erreurs #768 et #924 sont fermées |
| Taille maximum de Terrain3D | anciennes pages : 16 × 16 régions | documentation actuelle : 32 × 32, soit 65,5 km | 32 × 32 |
| Page « Tips » de Terrain3D | chargement par régions « in progress » (#675) | travail actuel dans #1004 et #1059, visé pour la 1.2 | rien de publié |
| Fondu entre deux distances | guide « Visibility ranges » : aucune limite citée | référence de la classe : Forward+ seulement | la référence |
| Silhouettes de hdrsniped | bibliothèque d'extensions : Forward+ et Mobile | page du projet : Compatibility aussi | à essayer |

## 8. Les sources

Lues le 31/12/2026.

**Godot 4.8, documentation**
- [Grandes coordonnées](https://docs.godotengine.org/en/4.8/tutorials/physics/large_world_coordinates.html)
- [Chargement en arrière-plan](https://docs.godotengine.org/en/4.8/tutorials/io/background_loading.html) et [fils d'exécution](https://docs.godotengine.org/en/4.8/tutorials/performance/thread_safe_apis.html)
- [Optimisation 3D](https://docs.godotengine.org/en/4.8/tutorials/performance/optimizing_3d_performance.html) et [carte graphique](https://docs.godotengine.org/en/4.8/tutorials/performance/gpu_optimization.html)
- [MultiMesh](https://docs.godotengine.org/en/4.8/tutorials/performance/using_multimesh.html) (page signalée comme ancienne) et [serveurs](https://docs.godotengine.org/en/4.8/tutorials/performance/using_servers.html)
- [Niveaux de détail](https://docs.godotengine.org/en/4.8/tutorials/3d/mesh_lod.html), [plages de visibilité](https://docs.godotengine.org/en/4.8/tutorials/3d/visibility_ranges.html), [objets cachés](https://docs.godotengine.org/en/4.8/tutorials/3d/occlusion_culling.html)
- [À-coups et matières](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html), [comparaison des rendus](https://docs.godotengine.org/en/4.8/tutorials/rendering/renderers.html)
- [Images : import](https://docs.godotengine.org/en/4.8/tutorials/assets_pipeline/importing_images.html) et [chargement par finesse](https://docs.godotengine.org/en/4.8/tutorials/rendering/texture_streaming.html)
- [Ombres](https://docs.godotengine.org/en/4.8/tutorials/3d/lights_and_shadows.html)
- [Chemins : morceaux](https://docs.godotengine.org/en/4.8/tutorials/navigation/navigation_using_navigationmeshes.html), [performance](https://docs.godotengine.org/en/4.8/tutorials/navigation/navigation_optimizing_performance.html), [raccords](https://docs.godotengine.org/en/4.8/tutorials/navigation/navigation_connecting_navmesh.html)
- [Notes de la version 4.8](https://godotengine.org/releases/4.8/)

**Godot 4.8-stable, code**
- [`rasterizer_gles3.h`](https://github.com/godotengine/godot/blob/4.8-stable/drivers/gles3/rasterizer_gles3.h), [`rasterizer_scene_gles3.cpp`](https://github.com/godotengine/godot/blob/4.8-stable/drivers/gles3/rasterizer_scene_gles3.cpp), [`shader_gles3.h`](https://github.com/godotengine/godot/blob/4.8-stable/drivers/gles3/shader_gles3.h), [`rendering_server_default.cpp`](https://github.com/godotengine/godot/blob/4.8-stable/servers/rendering/rendering_server_default.cpp)
- [`GeometryInstance3D.xml`](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/GeometryInstance3D.xml), [`ProjectSettings.xml`](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/ProjectSettings.xml)

**Godot, discussions**
- [#120827](https://github.com/godotengine/godot/issues/120827) (ouvert, 29/12/2026), [#125989](https://github.com/godotengine/godot/issues/125989) (ouvert, 24/12/2026), [#126500](https://github.com/godotengine/godot/issues/126500) (ouvert, 27/12/2026), [#80770](https://github.com/godotengine/godot/issues/80770) (ouvert depuis 2023)
- [#126582](https://github.com/godotengine/godot/pull/126582) et [#126207](https://github.com/godotengine/godot/pull/126207) (prévus pour la 4.9)

**Terrain3D**
- [Introduction](https://terrain3d.readthedocs.io/en/latest/docs/introduction.html), [plateformes](https://terrain3d.readthedocs.io/en/latest/docs/platforms.html), [performance](https://terrain3d.readthedocs.io/en/latest/docs/performance.html), [collision](https://terrain3d.readthedocs.io/en/latest/docs/collision.html), [objets](https://terrain3d.readthedocs.io/en/latest/docs/instancer.html) (documentation 1.2 en cours)
- [Versions](https://github.com/TokisanGames/Terrain3D/releases) (1.1.0-stable, 30/10/2026), [annonce de la 2.x](https://tokisan.com/terrain3d-gpu-driven-workflow/) (12/01/2026)
- [#491](https://github.com/TokisanGames/Terrain3D/issues/491), [#1004](https://github.com/TokisanGames/Terrain3D/pull/1004), [#1059](https://github.com/TokisanGames/Terrain3D/pull/1059), [#1106](https://github.com/TokisanGames/Terrain3D/issues/1106) (ouverts)
- [#722](https://github.com/TokisanGames/Terrain3D/pull/722), [#842](https://github.com/TokisanGames/Terrain3D/pull/842), [#768](https://github.com/TokisanGames/Terrain3D/issues/768), [#802](https://github.com/TokisanGames/Terrain3D/issues/802), [#924](https://github.com/TokisanGames/Terrain3D/issues/924), [#1071](https://github.com/TokisanGames/Terrain3D/issues/1071) (fermés)

**Autres extensions**
- [Open World Database](https://github.com/DigitallyTailored/Godot-Open-World-Database), [Chunx](https://github.com/SlashScreen/chunx), [HTerrain](https://github.com/Zylann/godot_heightmap_plugin), [TerraBrush](https://github.com/spimort/TerraBrush), [Voxel Tools](https://github.com/Zylann/godot_voxel)
- [Octahedral Impostor LOD](https://github.com/hdrsniped/octahedral-impostor-lod-godot), [impostors de wojtekpil](https://github.com/wojtekpil/Godot-Octahedral-Impostors), [impostors de Deritu](https://deritu.itch.io/octahedral-impostors-godot/devlog/1829012/octahedral-impostors-102-compatibility-renderer-smaller-scenes-undo) (extrait seulement)

**Autres jeux et mesures**
- [Spider-Man, Insomniac](https://blog.playstation.com/2018/09/06/insomniac-interview-the-tech-behind-marvels-spider-man) (06/09/2018)
- [Assassin's Creed Origins, Ubisoft](https://news.ubisoft.com/en-us/article/1fBJdvSr4f7pMNH3EQ8Z2Y/assassins-creed-origins-building-living-worlds-through-artificial-intelligence) (02/05/2018)
- [L'herbe de Ghost of Tsushima, GDC](https://gdcvault.com/play/1027214/) (extrait seulement)
- [DrawFold](https://marlwren.itch.io/drawfold/devlog/1941794/why-2279-small-objects-cost-5947-draw-calls-in-godot-and-when-merging-them-does-not-help) et [SphereX](https://rkspherex.itch.io/spherex-mobile-3d-kit-for-godot/devlog/1891845/godot-4-mobile-3d-10480-draw-calls-to-18-and-the-two-cases-where-our-fixes-made-it-worse) (extraits seulement)
- [oravitsa #5](https://github.com/diegoami/oravitsa/issues/5) (extrait seulement)
- [RTX 2060 et RX 6600](https://technical.city/en/gpu/GeForce-RTX-2060-vs-Radeon-RX-6600) (extrait seulement)
