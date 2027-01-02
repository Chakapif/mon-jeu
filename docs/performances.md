# Performances et limites des mesures

Relevé du 2 janvier 2027 sur `main` à `57c05b01f`, Godot 4.8 stable. Ce bilan exploite les journaux existants et le code. Aucune comparaison graphique entre révisions n’est disponible. **On observe des dépassements de seuil au chargement. On ne sait pas encore combien d’images par seconde une modification a fait perdre.**

## Ce que montrent les journaux

| Observation | Localisation | Portée |
|---|---|---|
| 434 ms pour charger le catalogue pendant `test_cartes.gd` | `main._enter_tree` → `Joueur.relire_donnees` → sérialisation du personnage → `Catalogue.obtenir_classe` | La relecture de l’ancien état demande déjà le catalogue. Le seuil du projet est 250 ms |
| 292 ms au retour à l’accueil dans le même test | `Cartes.quitter` → `Sauvegarde.fermer_carte` → `_lire_compte` → arbres de talents → `Catalogue.arbre_talents` | Le retour peut reconstruire les tables avant même de choisir la destination suivante |
| 292 ms à l’entrée directe dans Jeanzantest | [catalogue.gd](../scripts/bdd/catalogue.gd#L262), via la relecture de `Joueur` | Même seuil dépassé sur un autre chemin. Ces trois valeurs sont des alertes isolées, sans médiane |
| Avertissement de Godot pendant l’analyse de la géométrie de l’essai | [navigation_ennemis.gd](../scripts/navigation_ennemis.gd#L186) | Le moteur signale un accès aux maillages du moteur de rendu. Le temps attribuable à cet accès reste inconnu |
| À la fermeture directe de Jeanzantest après 300 images, huit instances encore enregistrées et des ressources de rendu signalées | Rendu factice en mode sans fenêtre, allocations de matériau, shader, instance et canevas | Il faut distinguer une libération tardive à la fermeture d’une croissance à chaque retour. Aucun taux de fuite établi |
| Blocage de plusieurs secondes au changement de carte, jusqu’à 18 s au retour du siège | Signalement du 31 décembre dans [TODO](../TODO.md) | Cas historique à reproduire sur la même machine. Le relevé sans fenêtre ne mesure pas le gel vu par le joueur |

Les lancements directs passaient par `--headless --quit-after 300`. La durée totale du processus comprend le démarrage et l’arrêt. La diviser par 300 donnerait un indicateur trompeur. Les avertissements de lecture Unicode contenant `Unexpected NUL character` n’identifient pas le fichier concerné. Leur lien avec les lenteurs reste inconnu.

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
| Décor construit, détruit ou rouvert | [Navigation](../scripts/navigation_ennemis.gd) par gabarit, réutilisation possible de la géométrie, calcul en arrière-plan | La collecte initiale des collisions reste bloquante. Séparer `duree_lecture_ms` et `duree_dedans_ms` de `duree_calcul_ms` et `duree_calcul_dedans_ms`. Le code demande déjà des collisions statiques. Identifier la forme qui mène au maillage avant de modifier le réglage |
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
