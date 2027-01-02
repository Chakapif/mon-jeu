# Banque d'assets

Une réserve de modèles libres dans laquelle piocher pour les essais.

Godot n'importe pas ce dossier (fichier `.gdignore`), donc le jeu et les tests ne ralentissent pas.
Quand un modèle sert, on le copie dans [assets/](../assets/README_assets.md). Le fichier source et la ressource importée peuvent donc être identiques. Le [relevé des doublons](../docs/doublons.md) distingue ces cas des copies internes à `assets/`.

Le [répertoire des sources](../outils/banque/LISTE.md) se régénère avec `python3 outils/banque/lister.py`. Un nom dans cette liste indique une provenance. Il ne garantit ni que le jeu utilise le fichier ni que sa licence autorise tous les usages.

Rangement : `banque/<source>/<pack>/`, un fichier `.glb` par modèle (sauf `quaternius/maison-modulaire`,
en `.gltf` à images partagées), et un `SOURCES.md` par pack (auteur, licence, page d'origine). Les fichiers marqués CC-BY obligent à **créditer l'auteur** :
reporter sa ligne dans `assets/CREDITS.md` au moment de la copie.

| Pack | Contenu |
|---|---|
| `quaternius/monstres` | monstres animés (gobelinoïdes, blobs, squelettes, araignée…) |
| `quaternius/animaux` | ferme, forêt, mer, dinosaures |
| `quaternius/personnages` | héros et villageois animés |
| `polypizza/creatures` | dragons, ours, sanglier, golem, ogre… d'auteurs divers, surtout CC-BY |
| `sketchfab/chevaliers-sombres` | cinq chevaliers en armure, style sombre et réaliste, CC-BY |
| `quaternius/donjon-village` | bâtiments, ponts, quais, bateaux, ruines, mobilier de village |
| `quaternius/maison-modulaire` | pièces qui s'emboîtent pour bâtir une maison : murs, portes, fenêtres, toits, escaliers |
| `quaternius/nature` | arbres, rochers, plantes, cultures, champignons, cristaux |
| `sketchfab/garlon` | Garlon, à pied et sur son cheval de guerre, tels que choisis pour le duel de la clairière, CC-BY |
| `quaternius/objets` | armes, armures, nourriture, potions, coffres, pièces, minerais |
| `polyhaven/ruines` | pierres, statue et morceaux de château scannés ou très réalistes |
| `polyhaven/armes` | dague avec son fourreau, écu, haches, estoc et marteau de guerre, réalistes, CC0 |
| `polyhaven/chateau` | pièces d'un fort de pierre sombre, à assembler, CC0 |
| `objaverse/armes` | épées, hache, arcs, arbalètes, boucliers ronds, bâtons et flèches réalistes, tous CC-BY (`SOURCES.md`) |
| `polyhaven/foret-du-nord` | grand sapin en trois niveaux de détail, fougères, herbe verte, sol de forêt |
| `polyhaven/objets` | matières (cuir, bois, toile, paille, métaux) des objets réalistes, fabriqués par `outils/objets/` |
| `neant/sols` | cinq sols de pierre pour une arène ronde : images, shaders et générateurs |
| `camp` | tente, bannière, feu de camp, cloche et portique, or perdu, terrier : réalistes, faits par nous (`outils/camp/`), à l'échelle 1 |
| `maison-torchis` | un second habit pour la maison à construire : murs de torchis, toit de chaume ; `habit.json` dit comment le remettre |
| `objaverse/armes_deux_mains` | épées à deux mains, lances et marteaux réalistes, toutes en CC-BY |
| `opengameart/vent` | boucle de vent |
| `freesound/sons-remplaces` | trois sons provisoires remplacés, gardés avec leur licence (CC BY 3.0) |
| `objaverse/draugrs` | armure nordique réaliste, l'autre idée pour le chef des draugrs, CC-BY |
| `effets/orbe_du_vide` | un effet retiré du combat de Sauron, prêt à resservir : script, scène, réglages |
| `effets/cercle_de_lances` | un effet remplacé dans le combat de Sauron, prêt à resservir : script, dessins, réglages |
| `effets/cape_du_tisseombre` | deux déchirures de la cape du héros, écartées : seulement leurs réglages, le dessin est dans le jeu |
| `boss/ver_dessine` | le premier Ver géant du combat final : tête, anneau et peau dessinée |
| `boss/benkei` | Benkei, boss du pont des mille sabres, prêt pour son combat : squelette, douze gestes, huit armes (corps en CC-BY) |
| `mesh2motion/gestes` | mouvements humains : courses, coups d'épée, gardes, tirs, chutes |
| `mesh2motion/humains` | la suite, pas encore dans le jeu : combat, esquives, fusil, magie, escalade, nage, métiers, morts-vivants (CC0) |
| `accad/gestes` | captures de mouvement d'acteurs (CC BY 3.0) |
| `100style/demarches` | démarches de vrais acteurs en boucle : de côté, à reculons, accroupi, blessé, ivre, vieillard, mort-vivant (CC-BY 4.0) |
| `rocketbox/habitants` | vie courante, de vrais acteurs : parler, boire, s'asseoir, travailler, départs, arrêts et demi-tours (MIT) |
| `rocketbox/tetes-non-retenues` | six têtes d'hommes réalistes, non retenues pour le héros, Gaspard et Thibault, prêtes à resservir (MIT) |
