# Sons provisoires : où déposer les vrais

Le système `sons_provisoires` est activé dans [essai](../scripts/bdd/data/essai/systemes.json) et réservé à cette carte. Les mondes qui déclarent `comme: essai`, dont le Grand Siège, peuvent en hériter. Jeanzantest suit des [règles de surcharge différentes](../scripts/bdd/README.md). Le catalogue des effets est [sons_provisoires.json](../scripts/bdd/data/sons_provisoires.json). Pour les répliques des esprits, utiliser le [guide des voix](../scripts/boss_final/commun/LISEZMOI.md).

## Remplacer un son

1. Trouver son nom dans `scripts/bdd/data/sons_provisoires.json` (« fichiers »).
2. Déposer le vrai son **sous le même nom** dans `assets/sons/provisoires/`, en `.ogg`
   (mono, 44,1 kHz ; quelques secondes au plus, sauf une boucle).
3. Changer sa ligne dans [les crédits des sons](../assets/sons/provisoires/CREDITS.md) (auteur, licence, page).
4. Quand tous les sons d'un évènement sont vrais : retirer `"provisoire": true` de sa fiche.

Un évènement peut avoir plusieurs fichiers (`_1`, `_2`…) : le jeu en tire un au hasard.
On peut en ajouter un (`_3`) en l'écrivant aussi dans « fichiers ».

## Les emplacements

Les autres noms se lisent dans `sons_provisoires.json`.

| Nom | Où il joue |
|---|---|
| `cloche_du_chateau_*` | la cloche de la cour (`chateau_cassable.json`, « cloche ») |
| `siege_*` | le grand siège : cors, cadence, échelles, bélier, herse, murs, charge, pluie (boucle), tonnerre ; la clé de chaque moment est dans `mondes/grand_siege/nuit.json`, « sons » |
| `trait_du_vide*`, `malediction`, `dernier_mot`, `forme_du_vide`, `tisseombre_*` | le Tisseombre (`facons/tisseombre.json`, « _sons ») |
| `cri_alerte_<famille>_*`, `cri_attaque_<famille>_*` | un ennemi qui voit le héros, puis qui lève son arme (`sons_jeu.gd`) ; famille de `pnjs.json` : squelette, draugr, gardien, gobelin, fantome, necromancien, infernal, elephant, dragonnet. Pas plus d'un cri toutes les 2,5 s par ennemi, jamais pour un boss |

Voix des esprits du boss final : `assets/voix/boss_final/<esprit>/<erreur>_<1 à 3>.ogg`
(lues par `boss_final/commun/voix_esprits.gd`, sur le bus « Voix »). Les provisoires sont des voix
de synthèse (`outils/voix/synthese.py`), listées dans `boss_final/commun.json`, « voix » > « provisoires ».

## Écouter sans jouer

`/son <nom>` (terminal, carte d'essai) joue un son provisoire tel quel : `/son siege_belier`.
`/son air/chute` dit les trois phrases d'une erreur d'esprit. Sans nom : la liste.
Les lignes « Écoute… » de la liste « À tester » font la même chose d'un clic.

## Volumes

Échap > Options : quatre réglettes, voix, effets, ambiance, musique (bus Voix, Bruitages,
Ambiance, Musique). Une fiche choisit son bus avec « bus » (Bruitages si rien n'est dit).

## Refaire les sons provisoires

`outils/sons/choix.py` dit quel clip va où ; `outils/sons/preparer.py` les prend un à un
(3 à 10 minutes entre deux prises), les coupe, les met au même niveau, les mesure ;
`outils/sons/ranger.py` les range ici avec leurs crédits. Personne ne les a écoutés :
seuls la durée, le niveau, la saturation et le silence sont vérifiés.
