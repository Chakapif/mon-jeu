# Performances et limites des mesures

Les chemins de code décrivent `main` à `57c05b01f` le 2 janvier 2027. Les chiffres viennent de journaux existants, pris sur un portable ancien. La révision exacte du jeu n’est pas établie. On peut y repérer une difficulté récurrente, sans en déduire une régression entre commits.

## Mesures en fenêtre sous Windows

Sur la carte d’essai, **937 relevés sur 2 171 passent sous 30 images/s** malgré une médiane de 33,2. Un ralentissement durable et un gel ponctuel demandent deux lectures différentes. Pour le premier, commencer par le coût du rendu sur la durée. Pour le second, chercher l’événement qui précède l’image bloquée, comme lors de [l’apparition du navire](#apparition-du-navire).

### Deux périodes de la même session

La session retenue passe par Jeanzantest puis par la carte d’essai. Elle tourne sur un portable ancien, dont la carte graphique a 2 Gio de mémoire, depuis les sources, sous Godot 4.8 stable, avec le rendu Compatibility.

| Indicateur | Jeanzantest | Carte d’essai |
|---|---:|---:|
| Vue 3D rendue | 1 920 × 1 017 | 1 480 × 783 |
| Relevés de performance | 2 182 | 2 171 |
| Fréquence médiane | 48,0 images/s | 33,2 images/s |
| Relevés sous 30 images/s | 577 (26,4 %) | 937 (43,2 %) |
| Temps médian de la carte graphique par image | 16,3 ms | 27,9 ms |
| Préparation du dessin par le processeur | 5,7 ms | 9,8 ms |
| Phase des scripts | 2,9 ms | 6,6 ms |
| Phase physique | 3,1 ms | 6,1 ms |
| Mémoire vidéo indiquée par Godot | 1 663 Mio | 1 969 Mio |
| Nœuds de scène, médiane arrondie | 4 442 | 11 896 |

Chaque colonne couvre 37 minutes de la même session, hors des transitions principales. Le tri se fait sur le temps écoulé dans le journal. Pour chaque période, prendre la médiane des valeurs `fps`, `memoire`, `noeuds` et de la **première** valeur de chaque paire moyenne/maximum de [temps_image.gd](../scripts/temps_image.gd). Les lignes de performance sont émises environ une fois par seconde. Chaque relevé pèse autant dans le calcul, même s’il couvre moins d’images. Les pourcentages comptent des relevés, ils ne donnent pas la durée exacte passée sous 30 images/s.

### Deux régimes sur la carte d’essai

La médiane de la carte d’essai mélange deux situations qui ne se soignent pas de la même façon. Le pays du Nord se pose pendant la session, et le héros y entre.

| Médiane | Avant le Nord | Dans le Nord |
|---|---:|---:|
| Relevés | 1 175 | 990 |
| Fréquence | 35,2 images/s | 21,2 images/s |
| Carte graphique | 26,3 ms | 30,3 ms |
| Phase physique | 5,0 ms | 26,1 ms |
| Un pas de physique, dans les images lentes | 4,3 ms | 8,0 ms |
| Nœuds de scène | 11 688 | 16 147 |
| Relevés où la carte graphique coûte plus que tout le calcul | 1 160 | 71 |

- **Avant le Nord, la carte graphique décide.** Elle prend 26 ms pour 1,16 million de pixels, alors que Jeanzantest en demande 16 pour 1,95 million sur la même machine. Les lieux regardés ne sont pas les mêmes, mais l’écart désigne ce que l’essai ajoute, plutôt que la machine ou Godot. Reste à trouver quoi, en éteignant ses systèmes un par un dans la même vue.
- **Dans le Nord, le calcul décide.** Il y a dix ennemis dans les deux cas, et pourtant un pas de physique coûte presque le double. Chaque image lente en joue trois ou quatre, et le retard s’entretient. Soupçon, pas encore mesuré : les collisions détaillées des [lieux du Nord](../scripts/monde/poser_lieux.gd), faites de tous les triangles du modèle.

### Ce que ces chiffres permettent de dire

- **Rendu.** À 30 images/s, une image dure 33,3 ms. Sur l’essai, le temps graphique médian atteint déjà 27,9 ms avec une qualité moyenne et des ombres réduites. Les temps processeur et graphique se recouvrent. Les additionner donnerait une durée trompeuse.
- **Mémoire.** Le compteur vidéo de l’essai culmine à 2 126 Mio, au-dessus des 2 048 Mio dédiés. Godot donne une estimation des allocations. Dans une autre session de la même machine, le quart des relevés où la mémoire est la plus pleine, au-dessus de 2 110 Mio, n’est pas plus lent que les autres. Ces relevés dessinent aussi moins d’objets : un dépassement paraît peu probable comme cause du coût de fond, sans être écarté. Il peut encore expliquer un arrêt ponctuel.
- **Physique.** Sur Jeanzantest, la phase physique dépasse la moitié de la durée de l’image dans 461 des 873 alertes de lenteur, contre 109 sur 1 270 sur l’essai. Le [journal](../scripts/README_debug.md#retrouver-le-début-du-ralentissement) limite ces alertes à une par seconde. On ne peut généraliser ces proportions à toutes les images ni isoler les collisions à partir de ce seul champ.
- **Comparaison.** La vue, le nombre de nœuds, les événements et les réglages diffèrent. La seconde carte profite aussi des ressources déjà lues. Ces chiffres ne mesurent ni le coût d’une fonctionnalité isolée ni un gain possible en passant à [Forward+](rendu.md).

### Ouverture et retour en mémoire

Au premier passage sur l’essai, la lecture anticipée annonce 870 fichiers en 14,2 s. L’écran de chargement reste animé pendant l’attente. Au retour, la scène est déjà en mémoire et la lecture anticipée n’attend plus. Une image dure pourtant **6,42 s**, dont **6,22 s** entre le début du traitement et le dessin. Cela justifie de chercher aussi dans l’installation de la scène et les scripts d’initialisation. Le journal ne désigne pas une fonction unique. Ce trajet passe par Jeanzantest et l’accueil. Le signalement du retour du Grand Siège reste à étudier séparément.

## Autres observations et lancements sans fenêtre

| Observation | Localisation | Portée |
|---|---|---|
| 434 ms pour charger le catalogue pendant `test_cartes.gd` | `main._enter_tree` → `Joueur.relire_donnees` → sérialisation du personnage → `Catalogue.obtenir_classe` | La relecture de l’ancien état demande déjà le catalogue. Le seuil du projet est 250 ms |
| 292 ms au retour à l’accueil dans le même test | `Cartes.quitter` → `Sauvegarde.fermer_carte` → `_lire_compte` → arbres de talents → `Catalogue.arbre_talents` | Le retour peut reconstruire les tables avant même de choisir la destination suivante |
| 292 ms à l’entrée directe dans Jeanzantest | [catalogue.gd](../scripts/bdd/catalogue.gd#L262), via la relecture de `Joueur` | Même seuil dépassé sur un autre chemin. Ces trois valeurs sont des alertes isolées, sans médiane |
| Avertissement de Godot pendant l’analyse de la géométrie de l’essai | [navigation_ennemis.gd](../scripts/navigation_ennemis.gd#L186) | Le moteur signale un accès aux maillages du moteur de rendu. Le temps attribuable à cet accès reste inconnu |
| À la fermeture directe de Jeanzantest après 300 images, huit instances encore enregistrées et des ressources de rendu signalées | Rendu factice en mode sans fenêtre, allocations de matériau, shader, instance et canevas | Il faut distinguer une libération tardive à la fermeture d’une croissance à chaque retour. Aucun taux de fuite établi |
| Blocage de plusieurs secondes au changement de carte, jusqu’à 18 s au retour du siège | Signalement du 31 décembre dans [TODO](../TODO.md) | Cas historique à reproduire sur la même machine. Le relevé sans fenêtre ne mesure pas le gel vu par le joueur |

Les lancements directs passaient par `--headless --quit-after 300`. La durée totale du processus comprend le démarrage et l’arrêt. La diviser par 300 donnerait un indicateur trompeur. Les avertissements de lecture Unicode contenant `Unexpected NUL character` n’identifient pas le fichier concerné. Leur lien avec les lenteurs reste inconnu.

## Apparition du navire

Sur la carte d’essai, cinq apparitions en cours de partie coïncident avec des images de **624 à 1 542 ms**. Chaque fois, le journal signale aussi les ressources du navire. Une autre apparition se trouve au milieu de l’ouverture de la carte, avec 1 119 demandes de fichiers. Elle est exclue du tableau car le chargement de tout le décor se mélange à celui du navire.

| Apparition en cours de partie | Durée de l’image | Dont phase physique | Pas physiques | Fichiers demandés | Durée maximale attribuée aux lectures |
|---|---:|---:|---:|---:|---:|
| 1 | 1 118 ms | 1 102 ms | 2 | 44 | 1 086 ms |
| 2 | 930 ms | 905 ms | 2 | 38 | 894 ms |
| 3 | 1 268 ms | 1 255 ms | 1 | 44 | 1 251 ms |
| 4 | 624 ms | 603 ms | 1 | 38 | 598 ms |
| 5 | 1 542 ms | 1 520 ms | 1 | 44 | 1 516 ms |

Le dernier cas montre comment interpréter [les compteurs](../scripts/README_debug.md#retrouver-le-début-du-ralentissement). La phase physique a duré 1 520 ms en un seul pas. Les 1 516 ms attribuées au maximum aux lectures se situent dans la même image. Les additionner compterait deux fois une grande partie de l’attente.

**Chemin dans les sources de `main`**

1. Le [minuteur de l’horloge](../scripts/horloge_du_monde.gd#L82) fonctionne pendant la physique. L’horloge signale une arrivée avec [est_la.emit](../scripts/horloge_du_monde.gd#L396).
2. [navire_fantome.gd](../scripts/navire/navire_fantome.gd#L87) reçoit le signal et appelle `_venir()`. L’ajout du pont dans l’arbre déclenche son initialisation.
3. [pont_du_navire.gd](../scripts/navire/pont_du_navire.gd#L41) charge et instancie le modèle directement. La construction du pont, de ses collisions et des effets peut donc allonger le pas en cours. Le signal d’annonce précédent offre déjà un moment possible pour anticiper la lecture. Rien ne garde le modèle entre deux passages : la même lecture revient à chaque apparition.

Ces relevés orientent vers le chargement et la création des objets pendant la simulation. Ils ne permettent pas d’isoler le temps du disque, du moteur physique ou de la préparation graphique. Aucune durée de collecte de géométrie ne relie ces cinq gels à la navigation des ennemis.

### Quand le jeu rattrape son retard

Le [changement du 29 décembre](https://github.com/Chakapif/mon-jeu/commit/e77dc0538) rapporte une chute à 5 images/s pendant dix secondes. Une image lente peut repousser plusieurs pas de simulation sur la suivante et prolonger le ralentissement. [limite_rattrapage.gd](../scripts/limite_rattrapage.gd) borne ce travail sur l’essai à [quatre pas par image](../scripts/bdd/data/reglages.json). Ce système est [réservé à l’essai](../scripts/bdd/data/systemes_reserves.json). Jeanzantest conserve le réglage du moteur, normalement huit pas.

À 60 pas par seconde et quatre pas par image, le jeu peut maintenir la cadence de simulation à partir de 15 images/s si le rythme est régulier. En dessous, la simulation peut ralentir. Les lignes `[fluidite]` estiment ce décalage. Réduire le nombre de pas ne raccourcit pas un chargement qui bloque déjà le premier.

## Quelle phase ralentit ?

### Ouverture et retour au menu

1. [Relance du rendu](../scripts/relance_rendu.gd). Une nouvelle instance peut être créée pour respecter [rendu.json](../scripts/bdd/data/rendu.json). Distinguer relance, première compilation des shaders et ouverture dans le même processus.
2. [Lecture anticipée](../scripts/ouverture_d_avance.gd). [ouverture.json](../scripts/bdd/data/ouverture.json) autorise quatre lectures ensemble, deux cartes gardées et une attente au clic de 60 s au plus pour cette phase. `jeu` est exclue de l’anticipation. Le délai ne borne pas l’installation de la scène. Le cache peut accélérer la réouverture en échange de mémoire.
3. [Installation](../scripts/cartes.gd). `Cartes._aller()` charge encore la destination de manière synchrone avant de libérer l’ancienne scène. L’écran de passage prévient le joueur et retient les touches. Mesurer séparément le temps de lecture et le temps avant que les commandes répondent.
4. [Décor et collisions](../scripts/etalement.gd). En fenêtre, les gros ajouts sont distribués sur plusieurs images. Un seul ajout trop lourd peut encore bloquer son image. Lire les lignes `[ouverture]` et séparer ce travail du [préchauffage](../scripts/prechauffage.gd).
5. [Catalogue](../scripts/bdd/catalogue.gd). `choisir_reglages()` invalide le cache au changement de couche. `_assurer_chargement()` lit et valide plusieurs tables ensemble. Compter les reconstructions sur un aller-retour avant d’envisager un autre stockage. Ne pas additionner des alertes de trajets différents.

### Navigation, simulation et interface

| Situation | Travail déjà limité | Ce qui peut encore coûter |
|---|---|---|
| Entrée dans une zone | [Bulle des ennemis](../scripts/bulle_ennemis.gd) et création progressive | Instanciation, animations, scripts et collisions quand plusieurs postes traversent la limite de la bulle |
| Décor construit, détruit ou rouvert | [Navigation](../scripts/navigation_ennemis.gd) par gabarit, réutilisation possible de la géométrie, calcul en arrière-plan | La [collecte dans la scène](https://docs.godotengine.org/en/stable/classes/class_navigationserver3d.html#class-navigationserver3d-method-parse-source-geometry-data) se fait sur le fil principal. Sa durée dépend des objets examinés. Séparer `duree_lecture_ms` et `duree_dedans_ms` de `duree_calcul_ms` et `duree_calcul_dedans_ms`. Le code demande déjà des collisions statiques. Identifier la forme qui mène au maillage avant de modifier le réglage |
| Nombreux ennemis blessés ensemble | [ennemi.gd](../scripts/ennemi.gd#L1247) évite les alertes en chaîne et filtre les voisins | `_appeler_les_voisins()` parcourt le groupe des ennemis quand l’alerte est active. Plusieurs appels dans la même image peuvent répéter le parcours |
| Chiffres de dégâts sur Jeanzantest | [Réserve de 12 étiquettes](../scripts/bdd/data/jeanzantest/chiffres_degats.json), salves regroupées et contours mémorisés | [chiffres_degats.gd](../scripts/chiffres_degats.gd#L332) reprojette barres et zones à éviter à chaque image avec chiffres actifs et liste `eviter` non vide. La limite d’étiquettes ne borne pas le nombre d’ennemis parcourus |
| Image déjà lente | [limite_rattrapage.gd](../scripts/limite_rattrapage.gd) borne les pas physiques quand le système est actif | La simulation peut avancer au ralenti. Comparer le temps réel et le temps simulé, en plus des images par seconde |

### Stockage et traces

- [debug_log.gd](../scripts/debug_log.gd#L428) groupe l’affichage console mais vide le tampon du fichier après chaque ligne. Une rafale d’événements peut donc cumuler des attentes d’entrée-sortie. Corréler lignes par seconde et images lentes. Préserver les événements dont dépend `Debug.ligne_notee`.
- [sauvegarde.gd](../scripts/sauvegarde.gd#L765) regroupe les demandes différées dans la même image. [L’écriture](../scripts/sauvegarde.gd#L984) conserve la sérialisation, la relecture et la copie de secours sur le chemin d’exécution. Le seuil interne est de 100 ms. Aucun dépassement mesuré ici. Comparer la taille et la durée des parties neuves et anciennes avant de modifier les garanties de récupération.
- Les [doublons sur disque](doublons.md) ne prouvent aucune perte de fluidité. Pour chaque paire, vérifier si les deux ressources sont importées, exportées et chargées en même temps.

## Comment établir une régression

Les [critères de pré-alpha](PRE_ALPHA_FINIE.md) portent sur le parcours complet, avec 30 images/s et aucun arrêt supérieur à 5 s. Les [règles de mesure](../outils/REGLES_DE_TRAVAIL.md#mesurer-la-vitesse) fixent un objectif plus exigeant pour une scène isolée, 16,7 ms par image côté processeur comme côté carte graphique. Ces deux temps peuvent se recouvrir.

1. Relever révision, version Godot, système, processeur, carte graphique, pilote, rendu, taille réelle, qualité, synchronisation verticale et mode de journalisation.
2. Reprendre le même état, trajet, cadrage et nombre d’ennemis. Isoler première ouverture, réouverture et retour au menu. Conserver des mesures séparées pour `essai` et `jeanzantest`.
3. Alterner référence et variante en paires courtes à conditions fixes. Noter médiane, pire image, écarts répétés, nombre de pas physiques et mémoire après retour au menu. Un écart répété de plus de 0,7 ms justifie l’examen prévu par les règles du projet.
4. Croiser les lignes `[lenteur]` avec [temps_image.gd](../scripts/temps_image.gd) et le [guide des journaux](../scripts/README_debug.md#qui-ralentit--la-carte-graphique-ou-le-processeur). Si seul le premier passage est lent, isoler compilation et lecture. Si la mémoire monte par paliers, comparer plusieurs cycles identiques après stabilisation du cache.

| Question | Instrument disponible | Limite |
|---|---|---|
| Premier démarrage ou shaders ? | [mesure_premiere_partie.sh](../outils/rendu/mesure_premiere_partie.sh) | Deux ouvertures en fenêtre, données isolées. Les autres caches peuvent aussi se réchauffer |
| Château, foule ou décor ? | [mesure_lenteur.gd](../outils/rendu/mesure_lenteur.gd) | Vue préparée sur `essai`. Les options `vague` et `decors` ne reproduisent pas une manche de Jeanzantest |
| Ombres ou distance ? | [mesure_ombres.gd](../outils/rendu/mesure_ombres.gd), [mesurer_lointains.gd](../outils/mesurer_lointains.gd) | Comparer les mêmes vues et conserver aussi les images pour contrôler la qualité |
| Premier affichage d’un lieu ? | [mesurer_arrivee.gd](../outils/mesurer_arrivee.gd) | Comptes de géométrie et de matières propres au lieu choisi |

Le [compte rendu du 26 décembre](bench_fenetre_2026-12-26.md) conserve sa valeur historique. Les résultats sans fenêtre de ce document ne servent pas de référence graphique.
