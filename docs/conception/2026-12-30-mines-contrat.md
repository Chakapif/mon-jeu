# Les mines : le contrat entre les quatre agents

La fiche du jeu : [2026-12-30-mines-fiche.md](2026-12-30-mines-fiche.md).
Quatre agents construisent en même temps, chacun dans son worktree, sur sa branche partie de `chantier-a-part`.
**Un fichier n'a qu'un seul propriétaire.** Un besoin dans le fichier d'un autre se note dans son propre fichier `TODO/mines-a-verifier-<agent>.md`, il ne se corrige pas soi-même.

## Ce qui marche déjà

- La carte est dans le menu. Sa sauvegarde à elle est `user://sauvegarde_mines.json`.
- Elle a les systèmes de Jeanzantest : styles, six sorts, cartes, vagues, herse, coffre, tout perdre à la mort (`"comme": "jeanzantest"` dans `monde.json`).
- Les manches sont celles de `scripts/vagues_chateau.gd`, le même script que Jeanzantest. **Aucun script ne demande sur quelle carte il est.** Tout ce qui change est dans `scripts/bdd/data/mondes/mines/`.
- Les gobelins, les trolls et le nain sont provisoires, avec des modèles du dépôt.

## Les repères

En mètres. x va vers l'est, z vers le **sud**. Le sol est à 0 partout où l'on marche, la roche monte à 16 m.
Le point zéro est la porte. **Dehors est au nord (z négatif), le tombeau au sud (z positif).** Le héros naît donc face à la porte.

| Quoi | Où (x, z) | Nom dans `lieux.json` |
|---|---|---|
| Départ du héros | 5, 27 | `depart` |
| Tombeau de pierre, que la foule entoure | 0, 28 | `tombeau` |
| Nain, et but des ennemis | 0, 21 | `nain` |
| Marchand | -18, 40 | `marchand` |
| Coffre personnel | 18, 42 | `coffre` |
| Porte, avec les règles de la herse : 4 m de large, 5 m de haut | 0, 0 | `porte` |
| Trois premiers gobelins | -2.5, -9 ; 0, -11 ; 2.5, -9 | `gobelin_1` à `gobelin_3` |
| Centre de la salle, arène du démon | 0, -35 | `salle` |
| Sortie du démon | 0, -52 | `demon` |
| Bouche de la galerie de l'ouest | -50, -24 | `galerie_ouest` |
| Bouche de la galerie du nord | 0, -70 | `galerie_nord` |
| Bouche de la galerie de l'est | 50, -24 | `galerie_est` |

- Salle du tombeau : x de -30 à 30, z de 0 à 60. La « cour » où les ennemis abîment le tombeau : x de -29 à 29, z de 1 à 59.
- Salle des colonnes : x de -50 à 50, z de -70 à 0. Douze colonnes de 3 m, à x = ±16 et ±36, z = -14, -34 et -54.
- Allée libre pour le démon : x de -14 à 14, z de -66 à -4.
- Galeries : 16 m de large, 167 à 173 m de long. Les ennemis naissent à 75 m de la porte (manche 1), jusqu'à 100 m (manche 7 et après).

Un script ne recopie jamais ces nombres : `Lieu.place("demon")` et `Lieu.cap("nain")` (`scripts/mines/lieu.gd`).

**Jamais rien de solide au-dessus d'une route ou d'une salle, donc pas de plafond.** Les vagues cherchent le sol par le haut, à 40 m. Sous -3 m, un ennemi est jugé tombé.

## Les nœuds

`Main` (`scripts/mines/carte.gd`), et dessous :
`Player`, `Hud`, `Dialogue`, `Boutique`, `SpawnPoint`, `WorldEnvironment`, `Sun`, `CoffrePersonnel`, `Pnjs/Nain`, `Pnjs/Marchand`, `Terrain`, `Lieu`, `Vagues`, `Vagues/Herse`, `SuiviQuetes`, `Manches`, `Demon`.
Le nain garde l'identifiant `pnj_villageoise`, le marchand `pnj_marchand` : les quêtes et la boutique les connaissent sous ces noms.
Raccourcis sur `Main` : `lieu`, `manches`, `demon`. Ils existent déjà dans le `_ready` de `manches.gd` et de `demon.gd`.

## Les ennemis

| Identifiant dans une manche | Fiche | Rôle | Vient de |
|---|---|---|---|
| `gobelin_des_mines` | la même | la foule | guerrier, bretteur, hache |
| `gobelin_tetu` | la même | va droit au tombeau sans regarder le héros | grand bouclier |
| `gobelin_archer` | la même | tire de loin, ligne jaune au sol | arbalétrier, mages |
| `troll` | `troll_des_mines` | casse la herse d'un coup | la Brute |
| `gobelin_rapide` | la même | court plus vite que le héros | bretteur |
| `grand_troll` | la même | charge le héros, s'assomme contre une colonne | l'éléphant |
| aucun (pas dans une manche) | `demon_des_mines` | après la manche 10 | infernal |

- Famille des six premiers : `gobelin_des_mines`. La première quête compte les morts de cette famille. Leur force selon le niveau du héros est dans `styles.json`, « ennemis », même nom.
- `troll` est un « spécial » (`assauts_ennemis.json`) : sa taille, sa vie et son coup se règlent là. `grand_troll` a sa propre fiche (`pnjs_en_plus_ennemis.json`), comme l'éléphant.
- Ces identifiants ne changent plus.

## Les données

Le jeu lit d'abord le fichier commun, puis celui des mines. **Une clé écrite dans les mines remplace la clé entière.**
`assauts.json` est coupé en quatre pour les mines, un morceau par agent. Une même clé ne doit être que dans un seul morceau.

| Fichier (`scripts/bdd/data/mondes/mines/`) | À qui | Clés |
|---|---|---|
| `assauts_lieu.json` | lieu | `chateau`, `luthien`, `porte`, `routes`, `groupes`, `depart_m`, `marche` |
| `assauts_ennemis.json` | ennemis | `speciaux`, `sortes`, `tetus`, `chasseurs`, `os_ensorceles`, `habits`, `tirs`, `maximum_vivants` |
| `assauts_manches.json` | nain et manches | `mots`, `sons`, `boss`, `vagues`, `sans_fin`, `entassement`, `tambours`, `renfort`, `recompense_x`, `danger`, `butin`, `plaisirs`, `fin` |
| `assauts_demon.json` | démon | `demon` |

Lecture dans un script : `Assaut.reglages()["demon"]`, `Assaut.mot("titre")`, `Assaut.phrase("pendant")`.

## Ce que chacun fournit aux autres

**Lieu** (`scripts/mines/lieu.gd`, nœud `Lieu`)
- `static place(id: String) -> Vector3` et `static cap(id: String) -> float` (radians).
- `torches: Array[OmniLight3D]` : celles de la salle, de la plus loin de la porte à la plus proche.
- `eteindre_les_torches(duree_s: float)` et `rallumer_les_torches(duree_s: float)` : une par une. Celles du tombeau restent allumées.

**Ennemis**
- Les fiches et les identifiants du tableau. `Apparition.creer("gobelin_des_mines")` (`scripts/apparition.gd`) en donne un, prêt à être ajouté.

**Nain et manches** (`scripts/mines/manches.gd`, nœud `Manches`)
- `tambours(actifs: bool)` : à écrire. Les tambours annoncent chaque manche et se taisent pour le démon.
- `Vagues.faire_fuir()` : à écrire dans `scripts/vagues_chateau.gd`. Ceux qui restent courent vers les galeries, ne frappent plus, puis disparaissent. Ils comptent comme abattus.

**Démon** (`scripts/mines/demon.gd`, nœud `Demon`)
- `signal commence` : la manche 10 est gagnée, il arrive. `Manches` coupe les tambours.
- `signal vaincu` : il est mort. Les torches sont rallumées par le démon, les tambours reviennent à la manche suivante.

Pour appeler ce qu'un autre n'a pas encore écrit : `if noeud.has_method("faire_fuir"):`.

## Le démon, point par point

1. `Vagues` a tout ce qu'il faut. Aucun nouveau crochet dans `vagues.gd`.
2. Tant que `vagues.numero == 10 and vagues.en_cours()` et qu'il n'est pas mort : `vagues.retenir_fin(&"demon")`. À regarder à chaque image, pas seulement sur `vague_commencee` : une partie rouverte en pleine manche ne redonne pas ce signal.
3. Il commence quand `vagues.restants() == 0`, ou un peu avant en appelant `faire_fuir()`.
4. `commence.emit()`, `lieu.eteindre_les_torches(...)`, puis `Apparition.creer(reglages()["fiche"])` posé en `Lieu.place(reglages()["place"])`, avec `set_meta("poste_bulle", true)` pour qu'il ne revienne pas. L'infernal sort de terre avec `sortir()`.
5. À sa mort : `vagues.liberer_fin(&"demon")`. La manche 10 finit alors d'elle-même : récompense, puis la 11.
6. Partie quittée pendant le combat : la manche 10 reprend sans gobelin et le démon recommence. C'est voulu.
7. Mort du héros, ou `/vague stop` : `vagues.en_cours()` devient faux. Retirer le démon et rallumer les torches.
8. Son nom et sa vie à l'écran : `scripts/barre_boss.gd`. Une ligne dans le suivi : `$SuiviQuetes.ajouter_source(self)`, avec un signal `change` et une fonction `suivis()`, comme dans `vagues_chateau.gd`.
9. Sa vie : 300 points sur la fiche, bien trop peu. Repère sur Jeanzantest : un gardien a 11 550 points à la vague 10, niveau 1.

## Qui a le droit de modifier quoi

| Agent | Fichiers |
|---|---|
| **Lieu** | `scenes/mondes/mines.tscn`, `scripts/mines/carte.gd`, `scripts/mines/lieu.gd`, `scripts/mines/lieu_*`, `scenes/mines/lieu_*`, `outils/mines/`, `assets/mondes/mines/`, et dans `mondes/mines/` : `monde.json`, `lieux.json`, `assauts_lieu.json`, `herse.json`, `reglages.json`, `systemes.json` |
| **Ennemis** | `scripts/mines/ennemis_*`, `scenes/mines/ennemis_*`, dans `mondes/mines/` : `pnjs_en_plus_ennemis.json`, `assauts_ennemis.json`, et la seule entrée « ennemis / gobelin_des_mines » de `scripts/bdd/data/styles.json` |
| **Nain et manches** | `scripts/mines/manches.gd`, `scripts/mines/manches_*`, `scenes/mines/nain.tscn`, `scripts/bdd/data/sons.json` (ajouts seulement), dans `mondes/mines/` : `assauts_manches.json`, `nain.json`, `quetes.json`, `pnjs.json`. Il est aussi le seul à pouvoir toucher `scripts/vagues_chateau.gd`, `scripts/assaut.gd`, `scripts/ecran_bilan.gd` et `scripts/recompense_quete.gd`, sans rien changer à Jeanzantest |
| **Démon** | `scripts/mines/demon.gd`, `scripts/mines/demon_*`, `scenes/mines/demon_*`, dans `mondes/mines/` : `pnjs_en_plus_demon.json`, `assauts_demon.json` |

- Chacun a son fichier `TODO/mines-a-verifier-<agent>.md` et peut créer `scripts/test_mines_<agent>.gd`.
- Tout le reste du dépôt ne se modifie pas, en particulier `scripts/ennemi.gd`, `scripts/infernal.gd`, `scripts/vagues.gd`, `scripts/herse.gd`, `scripts/main.gd`, `scripts/bdd/catalogue.gd`, `project.godot` et `assets/CREDITS.md`.
- Un modèle qui n'est pas encore dans le dépôt : CC0 ou CC-BY seulement, dans `assets/mines/<agent>/`, avec son crédit dans `assets/mines/<agent>/CREDITS.md`. La réunion le recopie dans `assets/CREDITS.md`.
- Un nouveau fichier `.gd` s'ajoute avec son `.uid`.

## Déplacer une place

Seul l'agent « lieu » le fait, dans `lieux.json` **et** `assauts_lieu.json`, puis il relance `python3 outils/mines/relief.py` si une galerie a bougé.
