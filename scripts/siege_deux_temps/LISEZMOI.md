# Le siège en deux temps : comment y brancher une quête

Le siège est l'ossature : dix vagues au château de la carte d'essai, la grande porte qui cède à la dixième, le repli, puis la nuit dans la gorge (le grand siège). Une quête (la quête 10, par exemple) s'y accroche sans rien changer à ces fichiers : elle écoute des signaux et pose des questions.

Tout est provisoire et réglé dans `scripts/bdd/data/siege_deux_temps.json`. Chaque étape a sa ligne au journal, sous `[siège]`.

## Trouver le siège

```gdscript
const Siege := preload("res://scripts/siege_deux_temps/siege_deux_temps.gd")

var siege := Siege.de(self)   # null hors de la carte d'essai, ou système éteint
```

Le nœud est posé au chargement de la carte, puis il attend trois images de physique avant de lire la partie. Une quête qui le cherche dans son `_ready()` attend donc un peu, ou se branche au premier signal.

## Quand il commence

Le siège attend (étape `"attente"`). Il commence tout seul quand la quête 10 (`10_les_dix_vagues`, réglage `commence_avec_la_quete`) arrive à son étape « armee » (`commence_a_l_etape`), au plus une seconde après ; ou par `/siege mercenaires`, `vague N`, `repli`, `gorge`. Avant, les vagues venues seules restent ordinaires, rien n'est compté, et le recruteur n'est pas là. Une quête peut aussi le commencer elle-même : `siege.commencer("pourquoi")` (faux s'il a déjà commencé).

## Les signaux (sur la carte d'essai)

| Signal | Quand |
|---|---|
| `siege_commence(pourquoi)` | il commence : la prochaine vague est la vague 1 |
| `vague_annoncee(vague)` | les signes d'une vague du siège commencent (1 à 10) |
| `vague_la(vague)` | elle est là ; « Vague 3 sur 10 » s'affiche |
| `vague_finie(vague)` | battue, repartie ou arrêtée |
| `porte_cedee` | la dixième est là : la grande porte cède, le repli commence |
| `depart_vers_la_gorge(emporte)` | le héros part ; `emporte` dit ce qui vient avec lui |

Les mercenaires ont les leurs, sur `siege.compagnie` : `recrutes`, `un_de_moins(nom)`.

## Les questions

| Fonction | Réponse |
|---|---|
| `etape()` | `"attente"` (pas commencé), `"vagues"`, `"repli"` (la porte a cédé) ou `"gorge"` (parti) |
| `commence()` | faux tant qu'il attend |
| `vague()` | la dernière vague du siège venue, 0 avant la première |
| `nombre_de_vagues()` | 10 |
| `entre_deux_vagues()` | vrai quand rien ne s'annonce : on répare, on recrute, on allume les feux |
| `prochaine_dans_s()` | secondes avant les signes de la prochaine vague |
| `emporte()` | ce qu'on emporterait en partant maintenant (voir plus bas) |
| `compagnie.debout()` | les mercenaires debout |

## Retenir le départ

Le repli s'ouvre dès que la porte cède. Une quête peut faire attendre le départ, par exemple le temps d'aller chercher quelqu'un :

```gdscript
siege.porte_cedee.connect(func() -> void: siege.retenir_le_depart("quete_10", "Maëlle est encore au marché"))
# … plus tard
siege.liberer_le_depart("quete_10")
```

Tant qu'une clé retient le départ, le feu du repli ne propose rien. `siege.partir()` fait partir sans clic (rien ne part s'il est retenu).

## Ce qui part vers la gorge

`emporte()` rend :

```
{"vague": 10, "mercenaires": ["Le bouclier", "L'arc"], "pans": 7, "pans_intacts": 3,
 "portes_debout": 1, "etals_debout": 2, "feux": 4, "gorge": {…les règles du moment…}}
```

Ce dictionnaire est écrit dans la partie au départ (`memoire["emporte"]`). Dans la gorge, `arrivee_gorge.gd` le lit et règle la nuit : défenseurs par poste, pierres au-dessus de la porte, étais déjà posés. Les feux d'alarme comptent déjà pour les cavaliers de l'aube (`charge.gd`). Dans la gorge, le nœud du groupe `arrivee_gorge` émet `nuit_reglee(emporte, regle)` une fois la nuit réglée ; `regle` vaut `{"par_poste", "pierres", "etais"}`.

## Pour essayer sans attendre

Au chat de la carte d'essai, ou dans F1 > Lancer > Essais : `/siege` dit où il en est ; `/siege mercenaires` fait venir les cinq sans payer ; `/siege vague 1`, `5` ou `10` appelle cette vague du siège tout de suite (celles d'avant comptent pour passées) ; `/siege repli` fait céder la porte ; `/siege gorge` fait céder la porte et part. Les signaux ci-dessus partent comme pour de vrai.

## Ce qu'il ne faut pas faire

- Ne pas écrire soi-même dans `Sauvegarde.lieux["siege_deux_temps"]` : la quête garde ses propres données.
- Ne pas changer `nuit.json` ni `nuit.gd` pour la gorge : passer par `arrivee_gorge.gd`, ou demander.
