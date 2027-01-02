# Données de progression et ordre des étapes

Sur `main`, 19 fichiers numérotés décrivent les entrées 01 à 18 et l’insertion 10b. Les autres fichiers du dossier portent des réglages ou des données utilisées par ces entrées. Compter tous les JSON du dossier donnerait un total erroné. Pour le passage de la carte d’essai au Grand Siège, voir [la visite et la reprise](../../../../../docs/architecture.md#quatre-transitions-à-distinguer) et [les fichiers de partie](../../../../README_donnees.md).

« Là où rien ne meurt » (`docs/conception/2026-12-30-la-ou-rien-ne-meurt.md`). Système `histoire` : carte
d'essai et grand siège ; éteint sur la carte de jeu et sur Jeanzantest. **Tout est provisoire.**

## Une quête = un fichier

`NN_nom.json` dans ce dossier (NN : son numéro, deux chiffres). Chacun travaille dans les siens.
Les quêtes se suivent dans l'ordre des numéros : une seule est en cours à la fois.
**Glisser une quête sans renuméroter** : `NNb_nom.json` se joue juste après la NN (`10b_les_sept_feux.json`
: « 10 bis »). La suivante l'attend toute seule. `/histoire 10b` y mène. Dans le code, une quête se
reconnaît à son `id`, se range par son `rang` et se dit par `Recit.dite_de(fiche)` ; jamais par `numero` seul.

```json
{
	"_etat": "ce qui est branché, ce qui reste (pour nous, jamais montré)",
	"titre": "Trois tas d'os",
	"acte": 1, "lieu": "la route", "niveau": 1,
	"conditions": {"apres": ["01_trois_tas_d_os"], "niveau_min": 0, "si": {"sauve:enfant": true}},
	"phrases": [ ... ],            dites quand la quête commence
	"etapes": [ ... ],
	"phrases_fin": [ ... ],        dites quand elle finit
	"memoire": {"mort:roland": true},   ce qu'elle change dans le monde, à la fin
	"donne": {"emplacement": "torse", "rarete": "commun"},   sa pièce fixe (ou "objet": id)
	"passe": "Une ou deux lignes, au passé, pour le journal.",
	"a_tester": {"commande": "/lieu maelle", "lieu": [x, y, z], "memoire": {...}},
	"repliques": {"maelle": [{"si": {...}, "texte": "…", "voix": ""}]}
}
```

- `decor` (facultatif) : `[{"scene": "res://…tscn" ou "script": "res://…gd", "lieu": [x, y, z], "si": {…}}]`,
  ce qui reste dans le monde après la quête (les portails, le mur, la porte des morts). Voir « Décor qui dure ».
- `conditions` (facultatif) : `apres` vaut par défaut la quête du numéro d'avant.
- `niveau` : celui du héros que donne le bouton « À tester ».
- `donne` : `{"emplacement", "rarete"}` : la pièce de cet emplacement, fabriquée au niveau du héros à la fin
  de la quête, une fois (scripts/pieces_des_quetes.gd ; sac plein, elle attend la prochaine ouverture de la carte).
  Une liste en donne plusieurs, et chacune peut avoir son `si` (mémoire du monde, lue à la fin de la
  quête) : `[{"objet": "epee_longue", "rarete": "rare", "si": {"fait:anneau_rapporte": true}}]`. Sans
  lui, elle n'est pas donnée (`pièce non donnée` au journal).
  `{"pieces": 1125}` donne de l'or, droit dans la bourse, à la fin de la quête seulement.
  Avec `"a_deux_mains": "cape"`, qui tient une arme à deux mains reçoit la pièce de cet emplacement à la
  place d'un bouclier. La pièce prend la sorte que le héros porte déjà, et sa couleur monte s'il le faut
  pour valoir au moins ce qu'il porte (épique au plus). Jamais deux fois la même pièce qu'une autre
  source : `test_recompenses_utiles` le contrôle.
- La réputation que donne une quête finie : `reputation.json`, à côté, `{id: points}`. Elle ouvre les outils de Gaspard, rien d'autre.
- `repliques` : ce que disent les personnages pendant cette quête, avant celles de `personnages.json`.

## Une phrase

`{"qui": "maelle", "texte": "Lève-toi. {precedent} est resté couché.", "voix": "", "si": {...}}`

- `qui` : un nom de `personnages.json`, ou `""` (ce qu'on voit, sans personne qui parle).
- `voix` : le fichier son, vide en attendant. Toujours écrit.
- `si` (facultatif) : la phrase n'est dite que si la mémoire le permet.
- `{heros}` : le nom du héros. `{precedent}` : le nom du dernier héros tombé, « Celui d'avant » sinon.
- Le ton : sombre, phrases courtes, personne ne plaisante. Rien n'annonce la suite, aucune mise en
  garde contre la mort, aucun « prêt ? ».

## Une étape

Champs communs : `id`, `type`, `journal` (une phrase courte, 70 signes au plus : ce que dit le journal
tant qu'elle dure), `phrases` (dites quand elle commence ; pour `parler`, dites par le personnage
quand on lui parle), `phrases_fin`, `memoire` (notée quand elle est faite), `revient` (["qui"] : un mort
qui revient, seulement si l'histoire le dit).
Dans un autre monde (`mondes.json`), l'objectif change : `journal_la_bas` quand l'étape s'y joue (`monde`) ;
sinon `journal_ailleurs`, et le repère est sur le portail du retour. Sans lui : « Repasse le portail. », puis `journal`.

| type | ce qui la finit |
|---|---|
| `aller` | `lieu` [x, y, z] et `rayon_m` (10), ou `carte` (« grand_siege »), ou `trace` |
| `parler` | parler à `qui` (clic droit) : il dit ses `phrases`, même si c'est un marchand |
| `porter` | parler à `qui` avec `objet` dans le sac (il le prend) ; sinon il dit `pas_encore` |
| `battre` | `cible` (identifiant de pnjs.json, ou une liste) tué `quantite` fois, ou `trace` |
| `tenir`, `attendre` | `trace` vue `quantite` fois (1 par défaut) |
| `quete` | la quête du catalogue `quete` (quetes.json) rendue ; déjà rendue, elle compte |
| `choisir` | `options` : `[{"id", "trace" ou "cible" ou "qui", "phrases", "memoire"}]` ; la première qui arrive gagne, notée `choix:<choix>` |
| `script` | `script` : un .gd ; `commencer(deroulement, etape)` est appelé, il appelle `deroulement.finir_etape("id")` (voir la règle plus bas) |

**Règle des scripts d'étape** : un script `extends Node` est posé sur la carte ouverte et part avec
elle ; un autre est gardé par l'histoire. `commencer()` est rappelé **à chaque ouverture de carte**
(rechargement, mort, retour d'un autre monde) tant que l'étape dure : il doit accepter d'être relancé,
et retrouver son état dans la mémoire du monde, jamais dans ses variables. L'étape finie, son nœud
s'en va, sauf s'il a une fonction `encore_la()` : il part alors de lui-même. `"dure_la_quete": true` sur
l'étape : son script est aussi relancé quand une étape suivante de la même quête est en cours.

**Règle des combats** : une étape de combat finit par un combat, jamais autrement. `test_combats_des_quetes`
lit toutes les fiches et rougit si l'une se passe en marchant quelque part, ou quand une vague s'en va
d'elle-même. Un script qui fait naître des ennemis dit dans `"combat"` de son étape ce qui la finit.

**Règle des attentes** : une phrase, un son ou une scène qui n'est pas joué, coupé ou couvert par un
autre ne bloque jamais l'histoire. L'étape finit sur le fait (l'ennemi abattu, l'objet posé, le lieu
atteint), jamais sur ce qu'on en dit. Une étape finie par une `trace` ou un script le dit dans
`"fini_par"` : `"héros : …"` (ce qu'il fait lui-même), `"fait : …"`, `"temps : …"` (minuté par le jeu,
jamais par un son), ou `"voulu : …"`, l'exception et sa raison. Un script du jeu qui écrit la ligne la
redit tant que son étape dure : dite trop tôt, elle serait perdue. `test_etapes_qui_attendent` lit toutes
les fiches et rougit sinon.
**Un fait qui n'arrive qu'une fois** : `"d_avance": true`. Arrivé avant son étape, il est retenu avec la
partie (`avance:<quête>/<étape>`) et compte quand elle vient ; aucune étape n'est sautée.
`"d_avance": "<id de quête>"` : pendant la quête d'avant aussi.

**Une chose à faire sur le chemin** (`"type": "script", "script": "res://scripts/histoire/en_chemin.gd"`) :
elle attend qu'on la fasse. Sa `trace` (avec `exemple`) la finit, et rien d'autre : ni aller plus loin, ni
prendre une porte, ni parler, ni attendre. Le reste est sous `en_chemin` :
- `dit` (phrases du début), `donne` (`{"potion_vie": 1}`, une fois par héros) ;
- `deja` : vraiment fait avant elle, elle passe (les noms sont dans `deja()`) ;
- `besoin` (`{"potion_vie": 1}`) : ce qu'elle consomme ; perdu, il est rendu sur place (à moins de `pres_m`),
  une fois par minute au plus, avec `dit_besoin` ;
- `demande` (`{"systeme"}`, `{"lieu_vivant"}` ou `{"groupe"}`) : ce qui doit être sur la carte. Absent trente
  secondes : impossible, elle se ferme sans rien dire au joueur ; seul le journal de partie dit pourquoi ;
- `consignes` (`{"lac": {"journal", "ou"}}`) : l'objectif d'un de ses temps, quand un script qui en hérite
  appelle `consigne("lac")` ; `montrer(point)` y met le repère ;
- `montre_aussi` (`[x, y, z]`) : un second repère sur les deux cartes, le but d'après, quand l'étape n'est
  qu'un moyen d'y aller (le canon, et le phare qu'il vise).
**Clair pour le joueur** : un seul but à la fois, une ligne d'objectif qui dit quoi faire, un repère au bon
endroit. Chaque détour a une phrase de quelqu'un (`dit`, `qui` non vide) qui dit pourquoi y aller.
Déjà faite ou impossible, la mémoire garde `passe:<quête>/<étape>` ; `phrases_fin` se dit donc avec
`"si": {"non:passe:<quête>/<étape>": true}`. Exemples : `loup`, quête 1 ; `oeuf`, quête 15.

`quand` : un vrai signal du jeu, jamais le journal (`ecoute_du_jeu.gd`) : `"lieu_gagne:orages"`,
`"garm_vaincu"`, `"dragon_tue"`, `"vague_finie"`, `"siege_tenu"`, `"carte_ouverte:essai"` (un seul, ou
une liste). Une `cible` est finie par le signal `ennemi_mort`, avec ou sans `--debug`. En jeu, une
étape qui a son `quand` ou sa `cible` ne lit plus sa `trace` : rien ne compte deux fois.

`trace` (le temps que tout passe aux signaux) : une expression cherchée dans le journal de partie, toujours avec `exemple`, une ligne qu'elle
reconnaît (les tests la jouent) (`[ennemi] mort : garm#12 …`,
`[siege] … la nuit est tenue`). Un décor à fabriquer peut finir une étape en notant
`get_node("/root/Debug").noter("histoire", "passage : village")` : les fiches attendent ces passages
(`\\[histoire\\] passage : village`) tant que le lieu n'existe pas.

## La mémoire du monde

Des faits « genre:sujet » → valeur, propres au héros (`Joueur.histoire`, `memoire_du_monde.gd`) :
`mort:roland`, `sauve:enfant`, `paye:mercenaires`, `perdu:anneau`, `choix:dernier_nom`, `fait:phare_allume`,
`vu:registre`. Chaque quête finie note aussi `fait:<son id>`.

- Lire, dans une condition `si` : `{"mort:roland": true}` (su), `{"sauve:enfant": false}` (pas su),
  `{"choix:enfant": "emmene"}` (égal), `{"non:mort:roland": true}` (le contraire),
  `{"compte:precedent": true}` (un héros est déjà tombé).
- Lire, dans le code : `get_node("/root/Joueur").histoire.sait("mort:roland")`, `.valeur("choix:enfant")`, `.est_mort("roland")`.
- Écrire, dans le code : `.noter("sauve:enfant")`, `.noter("paye:mercenaires", 3)`.
- **Reprendre un métier** : `"reprend": ["gaspard"]` dans `personnages.json` : Gaspard mort, Isaure fait
  aussi son métier (à son clic, sa `phrase_reprise`, un bouton pour son étal, un pour celui de Gaspard).
- **Un mort ne revient jamais** : `noter("mort:x", false)` est refusé. Mort, un personnage de
  `personnages.json` qui a un `pnj` disparaît de sa place et ne parle plus.
- **Ce qui survit au héros** : une clé `compte:<fait>` (dans `memoire`, ou en condition `si`) va au
  compte, avec le coffre (`histoire_du_compte.gd` : `noter`, `sait`, `valeur`). Exemple : la quête 18
  note `compte:fin_vue` ; la partie suivante le lit. Un essai (`/histoire N`) n'en écrit jamais.
- **À chaque ouverture de carte** : `a_l_ouverture.json` liste des scripts (`{"script", "si"}`) posés
  sur la carte qui s'ouvre, `ouvrir(deroulement)` appelé ; pour le code, le signal
  `carte_rouverte(carte)` de `/root/Histoire`.
- Elle est sauvée avec la partie, et se perd avec le héros. Ce qui survit est dans le compte, avec le
  coffre : le mur des noms (`histoire_du_compte.gd`). Le héros qui tombe y est gravé.

## Relance, décor qui dure, file de phrases

- **Relance** : à chaque ouverture de carte, le script de l'étape « script » en cours est relancé
  (`commencer()` rappelé). Il accepte d'être relancé et retrouve son état dans la mémoire du monde.
- **Décor qui dure** : le champ `decor` d'une fiche. À chaque ouverture de carte, et dès que la mémoire
  change, chaque décor dont `si` est vrai (par défaut `{"fait:<id de la quête>": true}`) est posé sur la
  carte, à `lieu` ; `poser(deroulement, decor)` est appelé s'il existe. `si` devenu faux : il est retiré.
- **File de phrases** : les phrases dites d'un coup passent l'une après l'autre en bas de l'écran (de 3 à
  8 s selon leur longueur, 0,6 s d'écart), chacune au journal (`dit : …` quand elle est dite,
  `à l'écran : …` quand elle s'affiche).
- **Crochet d'ouverture** : `a_l_ouverture.json`, et le signal `carte_rouverte(carte)`.
- **Dire depuis un script** : `deroulement.dire([{"qui": "maelle", "texte": "…", "voix": ""}])`, ou
  `deroulement.dire("…", "maelle")` : la même file, le même journal.

## À venir, et ce que l'histoire provoque

- `"ajoutee": true` (étape) : ajoutée au milieu d'une quête déjà jouée par quelqu'un. Une partie d'avant garde l'étape où elle
  était (`deroulement.gd`, `_remettre_au_rang`). Toutes celles ajoutées à une quête, depuis la première version jouée, la portent.
- `"retiree": true` (étape) : personne ne s'y arrête plus, mais elle garde son rang, pour les parties d'avant. On ne
  l'ôte pas de la fiche, et on n'en change pas l'ordre.
- `"a_venir": true` : la quête n'a pas encore son vrai lieu ni son vrai combat. Elle n'est pas jouée à
  moitié : sa page (titre, `passe`, écran de `histoire-ecran`), sa mémoire posée comme si elle était
  faite (première option des choix, rien au compte), puis la suivante. L'agent de l'acte ôte le champ
  quand sa quête est prête. Au journal : `[histoire] quête N à venir : …`.
- `"provoque": "vague_seule"` : l'étape appelle la vraie vague (horloge du monde, comme `/vague seule`),
  à son début et après chaque vague comptée, et la rappelle si rien n'est venu en 90 s. Seule une
  vague « venue seule » sur le château compte, pas une vague d'essai.
- Signaux de `deroulement` pour l'écran : `quete_commencee`, `etape_commencee` (« journal », « lieu »),
  `etape_finie`, `quete_finie`, `quete_a_venir`.
- `taire_ses_quetes` et `guide` (personnages.json) : Maëlle ne donne plus ses quêtes d'avant
  l'histoire, et redit l'étape en cours quand on lui reparle.

## Secours : jamais bloqué

Une étape que rien du jeu ne termine encore a un **repère de secours** : une colonne de lumière
froide à six pas devant le héros, avec la phrase du journal au-dessus. Y marcher (ou F tout près) fait
l'étape ; pour un choix, un repère par option. Au journal : `[histoire] étape de secours : …`.
Sont « sans jeu » : une trace `[histoire] passage : …` (rien d'autre ne l'écrit), une cible absente de
`pnjs.json`, une carte qui n'existe pas, une catégorie (« ailleurs ») ou une carte (« cartes ») de `secours.json`.
**Le vrai jeu prend la place tout seul** : dès que l'étape a un `lieu`, un `qui`, un `script`, une
cible qui existe, ou `"secours": false` (quand un script du jeu écrit sa trace), le repère disparaît.
`test_histoire` joue les dix-neuf sans commande et rougit si une étape n'a ni jeu ni secours.

## Essayer

- Liste « À tester » : une ligne par quête, qui mène à son début (`/histoire N`) : ce qui précède est
  fait par le chemin ordinaire (la première option de chaque choix), la mémoire avec, et le héros est
  mis au niveau de la fiche.
- `a_tester.remettre` : les commandes qui remettent le boss de la quête à neuf avant d'y aller (`/lieu orages orage`, `/stop`).
- `/histoire_passer` : l'étape en cours est faite. `/histoire_choix emmene` : choisir une option.
- Le journal de partie note `[histoire] quête N commencée`, `étape …`, `dit : …`, `choix …`, `quête N finie`.
- Tests : `test_histoire` (les dix-neuf d'un bout à l'autre, sauver et recharger, mourir).

## Le code

`scripts/histoire/` : `recit.gd` (lit et vérifie ces fiches), `deroulement.gd` (le fil, sans scène),
`histoire.gd` (le nœud `/root/Histoire` en jeu), `memoire_du_monde.gd`, `histoire_du_compte.gd`.
