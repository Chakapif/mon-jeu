# Documentation technique de Skydown

Relevé du 2 janvier 2027, sur `main` au [commit 57c05b01f](https://github.com/Chakapif/mon-jeu/commit/57c05b01f). La [présentation du projet](../README.md) reste à la racine. Pour commencer une intervention, lire le [contexte du dépôt](../MON_JEU_CONTEXT.md) et repérer la scène concernée dans [l’architecture](architecture.md).

## Par où commencer ?

| Question | Guide | Point à vérifier |
|---|---|---|
| Pourquoi une modification atteint-elle les deux modes ? | [Scènes et scripts](architecture.md) · [Catalogue](../scripts/bdd/README.md) | Distinguer héritage des scènes, héritage des scripts et superposition des JSON. Jeanzantest a ses propres exceptions. |
| Pourquoi la partie change-t-elle au retour ? | [Transitions](architecture.md#quatre-transitions-à-distinguer) · [Reprise](../scripts/README_donnees.md#fichiers-et-reprise) | Identifier le fichier actif, la visite éventuelle et les données partagées entre les cartes. |
| Pourquoi l’image change-t-elle entre F5 et l’export ? | [Compatibility et Forward+](rendu.md) | Identifier le rendu du dernier processus ouvert, puis la qualité choisie et les ombres. |
| Comment lire les chiffres des deux modes ? | [Mesures en fenêtre](performances.md#mesures-en-fenêtre-sous-windows) · [Gels du navire](performances.md#apparition-du-navire) | Vérifier la résolution réelle et la fréquence des relevés. Une lecture de fichier peut allonger le temps attribué à la physique. |
| Où chercher la cause d’un blocage ? | [Performances](performances.md) · [Journalisation](../scripts/README_debug.md) | Séparer lecture des ressources, installation de la scène, calcul de navigation, sauvegarde et rendu. |
| Peut-on retirer une copie ? | [Doublons](doublons.md) · [Ressources](../assets/README_assets.md) · [Banque](../banque/README.md) | Un contenu identique peut servir sous deux chemins ou avoir deux réglages d’import. |
| Pourquoi le sol diffère-t-il de la collision ? | [Terrain et lande](../outils/README_terrain.md) · [Génération du Nord](../outils/mondes/README.md) | Retrouver la source et les deux ressources générées pour la variante chargée. |
| Quel outil a écrit la partie ? | [Terminal et assistant](../outils/porte_mcp/LISEZMOI.md) · [Outils](../outils/LISEZMOI.md) | Relever le profil et le premier changement. Un autre worktree peut partager le même dossier utilisateur. |
| Pourquoi un élément manque-t-il dans un paquet ? | [Import des sources](../outils/README_verification.md) · [Livraison](../outils/livraison/README.md) · [Version testeur](../outils/version_testeur/LISEZMOI.md) | Distinguer la sélection des fichiers, les fonctions d’export et la version de la notice. |

## Les deux parcours à comparer

- **Carte d’essai.** Suivre [les nœuds propres à l’essai](../scenes/essais/LISEZMOI.md), [les données de progression](../scripts/bdd/data/essai/histoire/LISEZMOI.md) et [les mondes](../scripts/bdd/data/mondes/LISEZMOI.md). Pour le Grand Siège, relever l’origine de la partie. La même scène peut être ouverte depuis l’accueil ou en visite. Pour le combat final, les [classes communes](../scripts/boss_final/commun/LISEZMOI.md) et [l’ossature](../scripts/boss_final/ossature/LISEZMOI.md) décrivent les interfaces.
- **Jeanzantest.** Partir de [sa scène](../scenes/jeanzantest.tscn), lire les [réglages propres au mode](../scripts/bdd/data/jeanzantest/) et les [données héritées](../scripts/bdd/jeanzantest_herite.json). Pour un problème de redémarrage, distinguer partie neuve, abandon et retour au menu. Les [fiches de suivi](../TODO.md#fiches-de-suivi-conservées) datent des chantiers d’origine.

## Comment tenir ces pages à jour

Les constats techniques, les hypothèses et les objectifs ont des usages différents. Le [TODO](../TODO.md) indique les cas ouverts. La [feuille de route](../ROADMAP.md) et les [critères de pré-alpha](PRE_ALPHA_FINIE.md) précisent ce qu’il reste à démontrer sur une version donnée. Les [carnets de conception](conception/LISEZMOI.md) et le [banc du 26 décembre](bench_fenetre_2026-12-26.md) conservent la date de leurs observations.

Pour une liste générée, corriger la source indiquée puis utiliser son générateur depuis la racine. Les pages suivantes sont réécrites en entier. Relire les différences avant de les enregistrer.

| Page générée | Source à relire | Générateur |
|---|---|---|
| [Outils](../outils/TOUS_LES_OUTILS.md) | En-têtes des scripts | [lister_outils.py](../outils/depot/lister_outils.py) |
| [Catalogue de ressources](../assets/CATALOGUE.md) | Fichiers du dépôt et références détectées | [catalogue_assets.py](../outils/catalogue_assets.py) |
| [Packs de réserve](../outils/banque/LISTE.md) | `SOURCES.md` de chaque pack | [lister.py](../outils/banque/lister.py) |
| [Inventaire de livraison](inventaire_release.md) | [inventaire.json](../outils/inventaire_release/inventaire.json) | [ecrire.py](../outils/inventaire_release/ecrire.py) |
| [Fiches de la carte d’essai](../CARTE_D_ESSAI.md) | [Fiches](../scripts/bdd/data/fiches_essais/) lues par [fiches_essais.gd](../scripts/fiches_essais.gd) | [generer_carte_essai.gd](../outils/generer_carte_essai.gd) avec Godot et le projet importé |

Deux limites subsistent dans les inventaires de cette révision. Sur 525 outils recensés, [histoire_acte1a_anims.py](../outils/histoire_acte1a_anims.py) n’a pas d’en-tête exploitable. Sur 37 packs de réserve, 9 ont des informations à compléter. Pour les droits d’utilisation, revenir aux fichiers de provenance et aux [crédits](../assets/CREDITS.md). Un classement automatique ne suffit pas à établir la licence d’un fichier.
