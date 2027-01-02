# Socle de données (inventaire, personnage, équipement, sorts, quêtes, sauvegarde)

Ce document décrit les scripts qui portent les données du jeu : personnage,
inventaire, équipement, capacités, quêtes et sauvegarde. Ce que chaque script
expose ici est l'API à utiliser, y compris par l'interface.

`Joueur` et `Sauvegarde` sont enregistrés en autoload : voir la section
[Enregistrement en autoload](#enregistrement-en-autoload-fait).

## Vue d'ensemble

```
Joueur (joueur.gd, à autoloader sous le nom "Joueur")
├── personnage : Personnage ─────────┐
│                                    │  Personnage est GÉNÉRIQUE : un futur
├── inventaire : Inventaire          │  PNJ en aura un aussi (section PNJ).
└── quetes : GestionnaireQuetes      │
                                     │
Personnage (personnage.gd)          │
├── identité : nom, niveau, classe  ◄┘
├── stats vitales : PV, mana (avec signaux de changement)
├── equipement : Equipement
└── sorts : CarnetSorts

Sauvegarde (sauvegarde.gd, à autoloader sous le nom "Sauvegarde")
└── sauvegarder(position, Joueur) / charger(Joueur) → user://sauvegarde.json
```

**Pourquoi Personnage et Joueur sont séparés, sans héritage :** l'identité,
les PV/mana, l'équipement et les sorts sont communs à n'importe quel
personnage (joueur ou PNJ). L'inventaire (sac à objets) et la progression
de quêtes n'ont de sens que pour le joueur. Plutôt que de faire hériter
Joueur de Personnage (hiérarchie), `joueur.gd` **compose** un `Personnage`
(accessible via `joueur.personnage`) et y ajoute ses deux champs propres.
Un futur PNJ fera exactement pareil dans son propre script, sans toucher
à `personnage.gd`.

## Une seule ressource : la mana

En dehors des points de vie, il n'y a **que la mana**. Toutes les classes y
piochent, guerrier compris. Il n'y a volontairement pas de barre ni de champ
« énergie » : ne pas en ajouter.

## Classes de personnage

Une classe est une **entrée de données**, dans
`scripts/bdd/data/classes.json` : `id`, `nom`, `description`,
`points_de_vie`, `mana`, `capacites` (identifiants de
`scripts/bdd/data/capacites.json`), `emplacements_barre` (nombre de cases de la
barre). Pour
ajouter « guerrier » ou « mage », ajouter une entrée : aucun code à changer.

La seule classe aujourd'hui est **`mj`** (maître du jeu). C'est une classe de
mise au point pour le développeur, pas un équilibrage : 100 PV, 1000 de mana (3000 sur la carte d'essai),
six capacités et six cases.

## Niveaux et expérience

La table `scripts/bdd/data/niveaux.json` a une ligne par niveau ; **le niveau
maximum est le nombre de lignes**. `seuil` est l'expérience totale depuis le
niveau 1, `gain_pv` / `gain_mana` / `gain_degats` ce qu'on reçoit en atteignant
le niveau (0 pour l'instant). Courbe et expérience donnée par les ennemis : **provisoires**.

`Personnage` garde l'expérience acquise dans le niveau en cours :

- `ajouter_experience(montant)`, `obtenir_experience()`,
  `obtenir_experience_requise()` (0 au maximum).
- Signaux `experience_change(experience, requise)`, `experience_gagnee(montant)`,
  `niveau_monte(niveau)`.

`progression_joueur.gd` (nœud `Progression` de `player.tscn`) donne, à la mort
d'un ennemi, les `niveaux_donnes` et l'`experience_donnee` de son entrée de PNJ,
et ajoute le cumul des `gain_degats` à `CombatJoueur.bonus_degats` (frappes et
poignards). Mourir ne fait rien perdre.

### Une seule règle pour les dégâts et la vie (carte d'essai)

Nombres dans `bdd/data/regle_degats.json`, calcul dans `regle_degats.gd`. Deux
systèmes : `regle_degats` (les dégâts, des deux côtés) et `vie_en_secondes` (la vie
des ennemis). Une carte qui a sa propre façon de faire met `false` dans son
`systemes.json`, pour l'un, l'autre ou les deux.

- **Base d'une attaque, par cible** = 30 × (incantation + recharge, 10 s au plus : `cycle_max_s`)
  × coefficients, partagée entre les coups qu'un même ennemi en prend (`par_ennemi`) :
  1,33 au contact, 1,5 si elle s'incante sur place, 0,667 si elle touche plusieurs
  cibles, 0,83 si elle part toute seule. C'est le `degats` de `capacites.json`.
- **Dégâts réels** = base × (niveau + arme ÷ 30), par `Personnage.degats_de()` :
  l'arme compte autant pour un gros coup que pour dix petits.
- **Coup d'un ennemi** = 1 % de la vie du héros par seconde entre deux coups. Dans
  `pnjs.json`, `degats` vaut pour 1000 de vie et suit le niveau
  (`Personnage.degats_subis()`). Annoncé au sol (gardiens) : 40 % par seconde
  d'annonce, × 0,667 ; sur la carte d'essai, 25 % au plus (`degats_part` de
  `gardiens_realistes.json`), et jamais plus de la moitié aux vagues élevées
  (`coup_max_part`). Tuer d'un coup demande 2 s d'annonce au moins.
- **Vie d'un ennemi** = `tient_s` (secondes, `pnjs.json`) × 80 × niveau du héros ;
  avec l'équipement de référence, × 2 × ce que valent une seconde et l'arme de
  référence : 85 par seconde au niveau 1. Sans `tient_s`, c'est `points_de_vie`. Une
  vague plus forte change `renfort_vie` puis appelle `accorder_sa_vie()`. Dans une
  vague, un squelette ne garde que `part_du_coup` de son coup (`vagues.json`), car ils
  frappent à plusieurs.
- **Équipement de référence** (système `equipement_de_reference`, réservé à la carte
  d'essai par `systemes_reserves.json` ; ailleurs, vies et coups d'avant) : la rareté
  de l'équipement complet, au niveau du joueur, pour laquelle un ennemi est réglé. Peu
  commun pour les ennemis normaux ; rare pour les gardiens, Cethiel, le dragon vert et
  les miniboss ; épique pour le Sorcier. Cherchée par identifiant, puis par famille,
  puis `defaut` (`RegleDegats.rarete_de_reference()`). Elle fixe leur vie et leurs
  coups : un héros équipé ainsi perd exactement la part écrite, armure comptée
  (`avant_armure()`). Ce que porte le joueur n'y change rien : mieux équipé, il gagne
  plus vite et tient plus longtemps. Sans armure, un coup d'ennemi ne retire jamais
  plus de 90 % de la vie (`coup_max_sans_armure`), sauf ceux qui tuent exprès.
- **Élément et résistance** (`resistances.gd`), facultatifs. Un sort peut avoir un
  `element` (`air`, `eau`, `feu`, `terre` ou `foudre`, dans `capacites.json`), un
  ennemi des `resistances` (`{"feu": 0.5}` : la moitié du feu est retirée). Sans l'un
  ou sans l'autre, rien ne change. Jamais de soin, et 1 de dégât au moins.

**Rythme des armes** (système `rythme_des_armes`, réservé à la carte d'essai, champs `rythme` et `balayage` de
`objets.json`, calcul dans `Catalogue.au_rythme_de_l_arme()`). `rythme` multiplie les
dégâts, la recharge, la mana et le recul des coups au contact : dague 0,6, épée 1,
hache 1,5.
Les dégâts par seconde sont donc les mêmes, et chaque arme reste dans la règle.
Sous 1, le geste est plus vif ; au-dessus, il ne ralentit pas. `balayage` : part du
coup que prennent les autres ennemis à portée, devant le héros (hache 0,3, épée
0,15, dague rien). `test_rythme_armes.gd` mesure de vrais combats.
Autres champs d'une arme, tous facultatifs : `force` (× les seuls dégâts, 5 % d'écart
au plus), `portee_coup` (m), `zone` (`devant`, `onde` autour de la cible, `ligne`
derrière elle) et sa taille `zone_m`, `recul_coup` (m, à chaque coup automatique ;
2 au plus, sinon ce serait un contrôle), `recul_voisins`. Le recul de la touche 1 suit
le rythme sans dépasser `rythme_recul_max` fois celui de l'épée (`reglages.json`).
Ses gestes sont dans `tenue` : `frappe`, `puissant` et `garde`.

**Armes à deux mains** (système `armes_a_deux_mains`, réservé à la carte d'essai) :
`sans_bouclier: true` sur l'objet verrouille l'emplacement du bouclier
(`Joueur.refus_d_equiper()`, `bouclier_verrouille()`), et la touche de parade lève
l'arme. `part_deux_mains`, sur la capacité `blocage`, dit ce qui passe d'un coup paré,
et `plafond_deux_mains` le plus qu'une parade puisse coûter (en % de la vie maximale) :
sinon les gros coups des boss tueraient en deux minutes un joueur sans faute.
À ne pas confondre avec `tenue.deux_mains` (arc, arbalète) : là, le bouclier reste
porté, dans le dos. `test_armes_deux_mains.gd` vérifie le tout.

Ajouter un sort : écrire sa recharge et son incantation, lancer `/degats` dans le
terminal du jeu et recopier le nombre de la règle. `test_regle_degats.gd` échoue
si une attaque s'en écarte de plus de 5 %.

**Un sort vaut un % de l'attaque automatique** (système `sorts_en_pourcentage`, réservé à
la carte d'essai). Tout est dans un tableau, `bdd/data/force_des_sorts.json` :
`"boule_de_feu": {"contact": 1049, "distance": 831, "baton": 1364}`. Trois nombres, car les
armes n'ont ni le même coup ni le même rythme. Le coup automatique est le même partout,
boss compris ; sa force est au même endroit (« attaque »). La vie des boss garde ses
propres nombres (« fiches_de_reference » de `vie_selon_niveau.json`). `Joueur.capacite()` en tire les « degats » du sort ; ceux
de `capacites.json` ne valent plus que là où le système est éteint. L'attaque se lit à un
seul endroit, `Joueur.attaque_automatique()`. `test_sorts_en_pourcentage.gd` échoue si un
sort qui blesse n'a pas sa ligne.

**La mana compte à tout niveau** (système `mana_a_niveau`, réservé à la carte d'essai) :
`bdd/data/mana_des_sorts.json` donne le prix de chaque sort en % de la barre du niveau,
appliqué dans `Personnage.presser()`. Le prix et la vitesse à laquelle
la barre remonte dépendent de l'arme (« par_arme »). Une petite réserve paie toujours un
dash et un bouclier. Une parade et une esquive parfaite en rendent (`mana_des_sorts.gd`), la mise à
mort aussi (`coups_d_adresse.json`). Un sort qui porte `facon` garde sa propre règle.

### Les six caractéristiques (système `caracteristiques`)

**Allumé sur la carte d'essai**, et réservé à elle (`systemes_reserves.json`) : une carte
qui en reprend les réglages, comme Jeanzantest, garde ses nombres d'avant. Demande aussi
`regle_degats`. Nombres dans `bdd/data/caracteristiques.json`, calcul dans
`caracteristiques.gd`. Il dit ce que valent le héros et ses objets ; la force des ennemis
reste l'affaire d'`equipement_de_reference`, qu'on allume ou éteint à part.

- **Force, Agilité, Intelligence, Endurance** : 1000 au niveau 1, +100 par niveau, plus
  les objets. 1 point d'Endurance donne 1 de vie, 1 point d'Intelligence 1 de mana.
  **Critique** et **Hâte** ne viennent que des objets, en pour cent, plafonnés à 35 et 25.
- **Critique** : la chance qu'un coup fasse double dégât (`critique_multiplie`), tirée pour
  chaque ennemi touché dans `coup_donne.gd`. Ni la brûlure ni l'ombre des armes du Néant
  n'en font : elles suivent déjà la force du coup. Le chiffre s'écrit en gros, avec un « ! »,
  et le journal garde `[combat] critique : <sort>, <dégâts> sur <ennemi>`.
- **Hâte** : recharge, incantation, geste et coup automatique ÷ (1 + hâte), mana qui remonte
  × (1 + hâte) (`Personnage.presser()`). Une incantation ne descend pas sous
  `incantation_min_s` ; l'esquive et le bouclier ne changent pas (`sans_hate`).
- **Dégâts** = base × (caractéristique + arme) ÷ 1000, une arme commune valant 333 au
  niveau 1. L'arme en main décide de la caractéristique (`armes`), les sorts magiques
  prennent l'Intelligence, `attaques` donne les exceptions (les poignards).
- **Rien de perdu** (`compensation_des_degats`, `Caracteristiques.compensation()`) : ces dégâts sont
  multipliés pour qu'un héros dont les objets ont la tendance de son arme frappe en moyenne comme
  avant, critiques et hâte compris, avec trois pièces ou seize, à l'arme comme aux sorts. Un objet
  d'une autre tendance baisse les coups de l'arme et monte autre chose. À 0, seuls les points comptent.
  Le héros de référence en profite aussi : les ennemis gardent leur vie d'avant.
- **Objets** : la qualité donne 0, 1, 2, 3 ou 4 statistiques (`points`), multipliées par le
  poids de l'emplacement (`poids`) et le niveau. Lesquelles : la tendance de l'objet
  (`tendances`), quatrième partie de sa clé, `epee:rare:25:force`. La qualité ne multiplie
  alors plus que l'armure, et une part de la vie et de la mana des bijoux (`qualite_des_bijoux`) :
  les caractéristiques remplacent cet écart, elles ne s'y ajoutent pas.
- **Le mélange** (`Butin.tirer_tendance()`) : trois fois sur quatre, un objet trouvé ou en
  vente a la tendance de l'arme en main (`tendance_selon_l_arme`), sinon une des six au
  hasard. Une arme a la sienne, sinon critique ou hâte. Ce qui est donné (`Butin.au_niveau()` :
  Maëlle, panneau F1) a toujours celle qui sert. À force égale, elle passe devant
  (`Butin.cote()`) : un emplacement est « au maximum » avec un légendaire de niveau 60 et
  de la bonne tendance. La mauvaise ne demande jamais une rareté de plus.
- **Héros de référence** (`RegleDegats.bilan_de_reference()`) : ses seize pièces comptent, de la
  tendance de son arme, critique et hâte en moyenne. La vie des ennemis reste celle d'avant.
  L'examen du dernier combat compte de la même façon.
- **Journal** : `[butin] ramassé : …, tendance : force (arme en main)` ou `(au hasard)`, et
  `[stats] force 9108, …` à chaque objet équipé.
- **Comparer** : `Joueur.comparer(cle)` dit ce que devient le héros avec cet objet. L'info-bulle
  du sac, la boutique et le choix de récompense affichent le même texte. Dans le sac, « ▲ »
  si rien ne baisse, « ≠ » si une chose monte et une autre baisse.

Un autre système (talents, enchantements) ajoute sa part ainsi :

```gdscript
# 50 points de Force, puis 5 % de Force et 3 % de chance de critique en plus.
personnage.caracteristiques.ajouter("talents", {"force": 50}, {"force": 0.05, "critique": 0.03})
```

Rappeler la même source remplace ce qu'elle avait mis ; `{}` l'enlève. Rien n'est
sauvegardé : chaque système redonne sa part au chargement.

`gagner_niveaux(nombre)` monte directement de niveaux, avec les mêmes signaux et
gains que l'expérience. **Provisoire** : un squelette donne 1 niveau et revient
après 60 s, pour tester vite.

## Quêtes et dialogue

Une quête est une **entrée de données** dans `scripts/bdd/data/quetes.json` :
`titre`, `description`, `donneur` (identifiant d'un PNJ amical), `objectif`
(`type` : seul `"tuer"` existe ; `cible` : la `famille` des victimes dans
`pnjs.json` ; `quantite` ; `libelle`), `recompense` (`niveaux`, `experience`) et
les quatre `textes` (`proposition`, `en_cours`, `a_rendre`, `terminee`). Une
quête de plus du même genre ne demande aucune ligne de code.

`recompense` peut avoir un bloc `choix` : `phrase` (dite par le donneur),
`rarete`, et `objets` (identifiants) ou `liste` (`"equipements"` : tout ce qui
s'équipe). « Rendre la quête » montre alors ces objets, par emplacement
(`choix_recompense.gd`), et rien n'est rendu avant « Prendre ». `objets_au_choix(id)` est le seul endroit
qui fabrique ces objets ; `rendre(id, personnage, inventaire, choisi)` vérifie le
choix et la place dans le sac, puis donne tout d'un coup. `argent` (absent ou 0 :
pas d'argent) propose aussi une somme à la place d'un objet : ce qu'un marchand
paierait le plus cher de la liste, fois ce nombre (`argent_au_choix(id)`). Elle se
choisit avec `Butin.MONNAIE` et se prend même sac plein.

- Situations : `a_donner` → `en_cours` → `a_rendre` → `terminee`
  (`Joueur.quetes.situation(id)`). Seules les morts **après** acceptation
  comptent. L'avancement est dans les quêtes déjà sauvegardées.
- `repetable` : une fois rendue, la quête revient aussitôt à `a_donner` et
  repart de zéro (texte `proposition_suivante` s'il existe).
  `nombre_rendues(id)` et le signal `quete_rendue(id, nombre)` servent à ce qui
  dépendra des quêtes rendues (réputation, plus tard).
- Suivi à gauche de l'écran (`suivi_quetes.gd`, système `suivi_quetes`) : il
  montre ce que renvoie `Joueur.quetes.suivis()`. Une autre source (les primes)
  s'ajoute avec `ajouter_source(objet)` ; la forme attendue est en tête du script.
- PNJ à qui parler : `scenes/pnj_amical.tscn` + son `id_pnj` (`attitude`
  `"amical"`). Groupe `pnj_amicaux`, `etat_quete()` renvoie `"a_donner"`,
  `"a_rendre"` ou `""` (« ! » et « ? » au-dessus de sa tête).
- Un PNJ amical dont l'entrée a un bloc `rejoint` (vitesse et distances, voir
  `accompagnement.gd`) court vers le joueur dès que `donneur_attend(id_pnj)` est
  vrai : une quête à rendre, ou juste rendue. Il rentre quand on accepte ou refuse
  la suivante. Sans ce bloc, il reste à sa place.
- `scenes/dialogue.tscn` : **clic droit bref** sur le PNJ, à moins de 4 m
  (maintenu ou avec mouvement, le clic droit reste celui de la caméra).

Nom, textes, position et récompense de la première quête : **provisoires**.

## Régénération (`regeneration.gd`)

Nœud `Regeneration` de `scenes/player.tscn`. Après **5 secondes** sans
attaquer ni subir de dégâts, PV et mana remontent de **5 par seconde**. Toute
baisse des PV ou de la mana relance l'attente (dash compris, puisqu'il coûte de
la mana). Une attaque gratuite doit appeler `signaler_combat()`.

Les vitesses sont dans `data/reglages.json`. Sur la carte d'essai, une barre de vie
vide est pleine en **120 s** hors combat (`vie_barre_pleine_s`), et la mana est
une part de la barre : pleine en **20 s** hors combat et en **100 s** pendant le
combat (`mana_barre_pleine_s`, `mana_barre_pleine_en_combat_s`). Quand la mana
d'une classe change, la partie enregistrée suit, barre pleine.

## Mort et retour (`retour_au_spawn.gd`)

Nœud `RetourAuSpawn` de `scenes/player.tscn`. À 0 PV, le joueur revient au
`SpawnPoint`, PV et mana au maximum, sans rien perdre et sans écran de fin.

## Les scripts, un par un

### `inventaire.gd` → classe globale `Inventaire` (`extends RefCounted`)

Sac d'objets générique (identifiant → quantité). On range des identifiants du
catalogue (`obj_0001`), jamais des noms : le nom se demande à
`Catalogue.obtenir_objet(id)` au moment de l'affichage.

- `ajouter(id_objet: String, quantite: int = 1) -> bool` — refuse (et renvoie
  `false`) si `quantite <= 0`.
- `retirer(id_objet: String, quantite: int = 1) -> bool` — refuse si
  `quantite <= 0` OU s'il n'y a pas assez en stock.
- `compter(id_objet: String) -> int` — 0 si l'objet n'existe pas.
- `possede(id_objet: String, quantite: int = 1) -> bool` — la question qu'une
  quête doit poser (« as-tu 3 champignons ? »), sans connaître le stockage.
- `vider() -> void`
- `vers_dictionnaire() -> Dictionary` / `charger_dictionnaire(donnees) -> void`
  — pour la sauvegarde.

Il retient aussi dans quelle case est chaque pile. Les quantités font toujours
foi : les cases s'accordent sur elles.

- `cases() -> Array` — une pile par case, `{"cle", "quantite"}`, `{}` pour un trou.
- `deplacer(de, autre, vers_case) -> String` — vers une case de cet inventaire ou
  d'un autre : pose, complète la pile du même objet ou échange. `""`, ou la raison
  du refus.
- `vider_case(rang) -> void` — retire la pile de cette case précise (objet jeté).
- `envoyer(de, autre) -> String` — là où il y a de la place ; le reste ne bouge pas.
- `ramasser(cle, quantite) -> bool`, `peut_recevoir(cle, quantite) -> bool` —
  refusent quand le sac est plein (`ajouter` ne refuse jamais : ce qui dépasse
  rentre dès qu'une case se libère).
- Sans le système `ranger_sac` (carte de jeu), le sac se range tout seul, sans trou.

`Inventaire.new("nom_du_reglage")` donne un coffre : son nombre de cases est ce
réglage de `reglages.json`. Le coffre personnel est `Sauvegarde.coffre`. Un objet de
type `quete` n'y entre pas ; un objet absent du catalogue y reste sans se perdre.

### `equipement.gd` → classe globale `Equipement` (`extends RefCounted`)

Mémorise ce qui est équipé dans chaque emplacement. **Ne connaît aucun
inventaire** (un PNJ n'en a pas forcément) : c'est du pur rangement.

- `Equipement.emplacements()` — ceux de la carte (`data/emplacements.json`) :
  arme, bouclier, casque et torse, ou seize avec `equipement_16`.
- `Equipement.emplacements_pour(sorte)` — ceux qui acceptent cette sorte d'objet.
- `equiper_objet(emplacement: String, id_objet: String) -> bool` — écrase
  l'ancien contenu de l'emplacement s'il y en avait un (il est perdu si on
  ne l'a pas récupéré avant avec `retirer_objet`).
- `retirer_objet(emplacement: String) -> String` — vide l'emplacement et
  renvoie ce qui y était équipé (`""` si vide).
- `obtenir(emplacement: String) -> String`
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)`

### `sort.gd` → classe globale `Sort` (`extends RefCounted`)

Un sort, ou « capacité » : `id`, `nom`, `cout_mana`, `delai_recharge`, `type`
(`"physique"` par défaut, ou `"magique"`). Ne se lance pas tout
seul (c'est `combat_joueur.gd` qui le fait) ; c'est juste la donnée.

- `Sort.new(id, nom, cout_mana, delai_recharge, type)`
- `vers_dictionnaire()` / `Sort.depuis_dictionnaire(donnees)` (méthode
  statique).

### `carnet_sorts.gd` → classe globale `CarnetSorts` (`extends RefCounted`)

Sorts connus + barre d'emplacements (4 par défaut ; la classe `mj` en a 6).

- `apprendre_sort(sort: Sort) -> void`
- `connait(id_sort: String) -> bool`
- `obtenir_sort(id_sort: String) -> Sort` (ou `null`)
- `obtenir_sorts_connus() -> Array` (des `Sort`, pour un futur menu)
- `placer_dans_barre(emplacement: int, id_sort: String) -> bool` — refuse
  si l'emplacement est hors de la barre, si le sort n'est pas connu, ou
  **si ce sort occupe déjà un autre emplacement** (jamais deux fois dans
  la barre).
- `deplacer_dans_barre(emplacement: int, id_sort: String) -> bool` — un sort déjà
  dans la barre change de case ; il échange sa place avec celui qui s'y trouve.
- `retirer_de_la_barre(emplacement: int) -> void`
- `obtenir_barre() -> Array` — une entrée par case, `""` = case vide.
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)` — seuls les
  identifiants et la barre sont gardés ; au chargement, le reste est relu dans
  `Catalogue`. Un identifiant disparu est ignoré avec un avertissement.

### `etat_quete.gd` → classe globale `EtatQuete` (`extends RefCounted`)

L'avancement d'UNE quête : `id`, `nombre_etapes`, `etape_actuelle`,
`statut` (`EtatQuete.Statut.NON_COMMENCEE / EN_COURS / TERMINEE`) et
**`recompense_donnee: bool`**, un champ séparé exprès. `attend_reponse` : rendue,
et le donneur attend qu'on accepte ou refuse le cycle suivant.

- `commencer() -> void`, `avancer_etape() -> void` (passe automatiquement
  à `TERMINEE` sur la dernière étape), `est_terminee() -> bool`.
- `donner_recompense() -> bool` — **seule porte d'entrée** pour donner la
  récompense : renvoie `true` la première fois (c'est à l'appelant de
  donner la récompense à ce moment-là), `false` ensuite (déjà donnée, ou
  quête pas terminée). Aucune autre vérification à faire ailleurs dans le
  jeu : si cette méthode a renvoyé `true` une fois, elle ne le fera plus.
- `vers_dictionnaire()` / `EtatQuete.depuis_dictionnaire(donnees)`.

### `gestionnaire_quetes.gd` → classe globale `GestionnaireQuetes` (`extends RefCounted`)

Range toutes les quêtes du joueur par identifiant.

- `enregistrer_quete(id_quete: String, nombre_etapes: int = 1) -> EtatQuete`
- `obtenir_quete(id_quete: String) -> EtatQuete` (ou `null` si jamais
  enregistrée)
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)`

### `personnage.gd` → classe globale `Personnage` (`extends RefCounted`)

**Modèle générique**, réutilisable pour le joueur ET un futur PNJ.
Plusieurs `Personnage` existeront en même temps (un par PNJ) : ce n'est
**pas** un singleton/autoload.

- `Personnage.new(nom := "Personnage", niveau := 1, pv_max := 20, mana_max := 10)`
- Identité : `obtenir_nom() / definir_nom(nom)`,
  `obtenir_niveau() / definir_niveau(niveau)`.
- PV : `obtenir_pv()`, `obtenir_pv_max()`, `definir_pv(valeur)` (absolu,
  borné à `[0, pv_max]`), `modifier_pv(delta)` (relatif — dégâts si
  négatif, soin si positif), `definir_pv_max(valeur)`, `est_vivant()`.
- `Personnage.depuis_classe(nom, id_classe)` : valeurs et capacités de la
  classe. `obtenir_classe()`, `restaurer_tout()`.
- `depenser_mana(cout) -> bool` : ce qu'une attaque doit appeler ; refuse s'il
  n'y a pas assez de mana.
- Mana : les mêmes méthodes (`obtenir_mana`, `definir_mana`,
  `modifier_mana`, `definir_mana_max`), bornée à `[0, mana_max]`.
- Signaux, émis à chaque changement (pour que l'interface s'abonne au lieu
  d'interroger le modèle à chaque frame) :
  `nom_change(nom)`, `niveau_change(niveau)`, `pv_change(pv, pv_max)`,
  `mana_change(mana, mana_max)`.
- `equipement : Equipement` et `sorts : CarnetSorts` — accès direct,
  déjà créés par `_init()`.
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)`.

**Important pour l'interface** : ne modifiez jamais `_points_de_vie` *etc.*
de l'extérieur (ils sont privés, préfixés `_`). Passez toujours par
`modifier_pv()` / `definir_pv()` *etc.*, qui garantissent les bornes
`[0, max]` et émettent le signal correspondant.

### `joueur.gd` (`extends Node`, PAS de `class_name`, autoload "Joueur")

Le joueur = un `Personnage` + ce qui lui est propre.

- `personnage : Personnage`, `inventaire : Inventaire`,
  `quetes : GestionnaireQuetes` — accès direct.
- `talents : Talents` (`talents.gd`) — points, branches et effets de l'arbre ;
  `capacite(id)` rend ce que lance vraiment un sort, arme et talents compris.
- `equiper(emplacement: String, id_objet: String) -> bool` — **c'est ici**
  qu'est garantie la règle « équiper sort l'objet de l'inventaire » :
  refuse si l'objet n'est pas dans l'inventaire ; si l'emplacement était
  déjà occupé, l'ancien objet retourne dans l'inventaire avant.
- `desequiper(emplacement: String) -> bool` — rend l'objet à l'inventaire.
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)`.
- `signal coup_donne(cible, sort, voulu, pris, evite, critique)` — une fois par ennemi touché
  par le héros. Les chiffres de dégâts l'écoutent ; tout ce qui réagit à ses coups
  doit faire de même. Pour frapper un ennemi : `CoupDonne.porter(cible, degats)`
  (`coup_donne.gd`) ou `Explosion.blesser()`, jamais `cible.subir_degats()`
  directement (`test_coup_donne.gd` le vérifie), après `Debug.annoncer_coup(sort)`.

Pas de `class_name` **volontairement** : ce script est l'autoload "Joueur".
Si on lui donnait aussi un `class_name Joueur`, Godot aurait deux symboles
globaux nommés "Joueur" en conflit. Un test crée le sien avec :

```gdscript
const Joueur := preload("res://scripts/joueur.gd")
var joueur := Joueur.new()
```

### `sauvegarde.gd` (`extends Node`, PAS de `class_name`, autoload "Sauvegarde")

Le jeu l'appelle tout seul (voir l'en-tête du script).

- `sauvegarder(position: Vector3, joueur: Joueur) -> bool`
- `charger(joueur: Joueur) -> Dictionary` — remplit `joueur` et renvoie
  `{"existe": bool, "reussite": bool, "raison": String, "position": Vector3}`.
  `raison` vaut `"aucune_sauvegarde"`, `"fichier_illisible"`,
  `"aucune_partie"` (perdue : il ne reste que le compte), `"json_invalide"`,
  `"version_incompatible"` ou `"structure_invalide"`
  quand `reussite` est faux — jamais de plantage, quel que soit l'état du
  fichier.
- `const VERSION_SAUVEGARDE := 5` (la 5 sépare la partie en cours, `partie`, de ce qui restera d'une partie à l'autre, `compte` ; les versions 1 à 4 se relisent encore et sont converties au chargement ; avant la 3, niveau gardé, expérience à 0 ; avant la 4, les noms d'objets deviennent des identifiants, un nom introuvable est retiré et écrit dans les journaux). Avec les caractéristiques, c'est la 6 : chaque objet de qualité a une tendance, celle de l'arme en main pour les objets d'avant. Elle se relit aussi système éteint. `const CHEMIN_SAUVEGARDE := "user://sauvegarde.json"`. En jeu, chaque carte a son fichier (`scripts/cartes.gd`) : `ouvrir_carte()` le relit, `fermer_carte()` remet le `Joueur` à neuf avant d'en ouvrir une autre.
- `var chemin` : le fichier utilisé, `CHEMIN_SAUVEGARDE` par défaut. Un test doit
  le changer avant tout accès, pour ne pas toucher à la partie du joueur.

Écriture **atomique** : `sauvegarder()` écrit d'abord dans
`<chemin>.tmp`, puis renomme ce fichier en
`sauvegarde.json`. Une coupure de courant pendant l'écriture laisse soit
l'ancienne sauvegarde intacte, soit le `.tmp` à moitié écrit — jamais la
sauvegarde finale corrompue.

Une valeur abîmée est ignorée, sans coûter le reste. Une quantité absurde (plus de
`Inventaire.QUANTITE_MAX`, un million) est ramenée à cette borne, dans le sac, au coffre
et au sol. Dans les deux cas le fichier d'origine est d'abord copié à côté
(`*.abime-<date>`) et la copie vérifiée : tant qu'elle manque, rien ne l'écrase. Le
journal de partie le dit : `[sauvegarde] quantité absurde : dague ×… (sac), ramené à 1000000`.

#### Format du fichier

```json
{
	"version": 5,
	"partie": { "position": { "x": 12.5, "y": 0.0, "z": -8.25 }, "joueur": { }, "places_sac": [ ], "au_sol": [ ] },
	"compte": {
		"coffre": [ { "cle": "epee:rare", "quantite": 1 }, { } ],
		"talents": { "version": 2, "utilise": 0, "arbres": [ ["roulade", "souplesse"], [], [] ] }
	}
}
```

`joueur` est ce que renvoie `Joueur.vers_dictionnaire()`. `places_sac` et `coffre`
ont la forme de `Inventaire.cases()`. `au_sol` liste les objets jetés :
`{"cle", "quantite", "position": [x, y, z]}`. `talents` : les arbres enregistrés, un
identifiant par point dans l'ordre où ils ont été mis, et le numéro de l'arbre utilisé
(0 : le premier). Tous manquent quand ils ne servent pas.

**Effacer la partie** passe par `perdre_la_partie()` : elle retire `partie` du fichier
et garde `compte`, donc le coffre et les arbres de talents, sauf avec
`coffre_perdu_a_la_mort`. Sac et coffre sont écrits dans le même fichier, d'un
seul coup : un objet passé de l'un à l'autre n'est ni doublé ni perdu.

**Les cadeaux de départ** (`fournis` dans `butin.json` : arc, arbalète, hache de
bûcheron, pioche) sont donnés une seule fois par partie. `joueur.cadeaux` note ceux qui l'ont
été : rangés, jetés ou vendus, ils ne reviennent pas. Une partie neuve a une note vide,
donc les redonne une fois. Une sauvegarde sans cette note n'en reçoit que ce qu'elle n'a
nulle part : sac, équipement, sol ou coffre.

**Un système éteint n'efface rien** : hache, pioche, longue-vue, objets des emplacements
éteints et maison restent dans la sauvegarde. Ils ne servent pas, et tout remarche quand le
système est rallumé. Le cadeau de départ n'est pas redonné : l'outil n'est jamais parti.
Pour qu'un objet disparaisse d'une carte, le nommer dans `retires` (`butin.json` de la
carte) : toute sauvegarde qui en a le perd en s'ouvrant, où qu'il soit rangé.

Un fichier refusé ou en partie abîmé est toujours gardé en copie `*.abime-*`.

## Enregistrement en autoload (fait)

Ces deux lignes sont dans la section `[autoload]` de `project.godot` :

```
[autoload]

Joueur="*res://scripts/joueur.gd"
Sauvegarde="*res://scripts/sauvegarde.gd"
```

Rien d'autre ne doit être autoloadé : `Inventaire`, `Equipement`, `Sort`,
`CarnetSorts`, `EtatQuete`, `GestionnaireQuetes` et `Personnage` sont des
**types** (ils ont un `class_name`), utilisables partout dans le projet
sans import ni autoload, avec `NomDeLaClasse.new(...)`. Une fois les
autoloads posés, le code du jeu accède aux données via `Joueur.personnage.obtenir_pv()`,
`Joueur.inventaire.ajouter(...)`, `Sauvegarde.sauvegarder(position_du_joueur, Joueur)`, etc.,
depuis n'importe quel script, sans `preload`.

## Les PNJ (`pnj.gd`, `ennemi.gd`)

Un PNJ est décrit par une entrée de `scripts/bdd/data/pnjs.json` (voir
`scripts/bdd/README.md`, « Ajouter un monstre »). Sa scène ne reçoit que son
identifiant.

- `pnj.gd` (`scenes/pnj.tscn`) : base commune — modèle, animations,
  `Personnage`. Groupe `pnj`.
- `pnj_amical.gd` : un habitant peut avoir des `gestes` (`bonjour`, `travail` : noms de
  clips de son modèle) ; `faire("bonjour")` joue le geste puis revient au repos.
- `ennemi.gd` (`scenes/ennemi.tscn`) : ajoute le combat. Groupe `ennemis`.
  À plus de `distance_abandon` mètres de son poste (50 pour le squelette), ou
  quand le joueur meurt, il rentre ; frappé pendant le retour, il ne répond pas
  et retrouve ses PV à 5 m du poste (**provisoire**).
- `reapparition.gd` : fait disparaître le corps puis revenir un nouvel ennemi au
  poste de départ, quand le joueur est à 10 m ou plus.

Comme `joueur.gd`, ils **composent** un `Personnage` au lieu d'en hériter.

**Ce que la sauvegarde ne garde pas** : `sauvegarde.gd` ne sérialise que
le `Joueur`, pas les PNJ. Un PNJ repart de son gabarit (ses stats de
départ écrites dans `pnjs.json`) à chaque lancement du jeu, il n'est pas
persisté. Si un jour il faut mémoriser qu'un PNJ précis est mort, ou
qu'un dialogue a déjà été vu, ce sera une entrée simple ajoutée au JSON
de sauvegarde (ex. `"monde": {"pnj_morts": ["gobelin_pont"]}`), pas une
sérialisation complète de chaque PNJ.

## Ranger son morceau dans la sauvegarde (sans toucher à sauvegarde.gd)

Un système qui a quelque chose à garder le range lui-même, une fois, quand il démarre :

```gdscript
var sauvegarde := get_node("/root/Sauvegarde")
sauvegarde.ranger("histoire", func() -> Variant: return memoire.vers_dictionnaire(),
	func(lu: Variant) -> void: memoire.charger_dictionnaire(lu))                 # perdu avec le héros
sauvegarde.ranger("mur_des_noms", ecrire_le_mur, lire_le_mur, sauvegarde.COMPTE)  # gardé, avec le coffre
```

- `ecrire()` rend ce qui s'écrit en JSON (dictionnaire, liste, texte, nombre, booléen), ou `null` : rien.
- `lire(valeur)` est appelée à chaque partie relue, et tout de suite si elle l'est déjà. `valeur` est ce
  qu'`ecrire()` a rendu, relu en JSON (les entiers deviennent des flottants), ou `null` : absent, abîmé
  ou héros neuf. Elle vérifie tout : un fichier abîmé ne doit rien casser.
- Écrit sous `partie.morceaux.<nom>` ou `compte.morceaux.<nom>`. Le morceau d'un système absent de cette
  version est gardé tel quel. À la mort qui fait tout perdre, la partie neuve n'a aucun morceau de partie ;
  le signal `heros_tombe(joueur)` part juste avant, pour qu'un morceau du compte retienne ce héros.
- `oublier_morceau(nom)` quand le système s'en va. Preuve : `test_sauvegarde_morceaux.gd`.

## Lancer les tests

```bash
godot --headless -s res://scripts/test_donnees.gd
```

(remplacer `godot` par le chemin du binaire si besoin). Affiche `[OK]`/`[ECHEC]`
pour chaque vérification et un bilan `X / Y tests réussis` à la fin ; sort
avec le code 1 si un test a échoué, 0 sinon. Les lignes `WARNING`/`ERROR`
qui apparaissent au milieu de la sortie sont **attendues** : ce sont les
cas volontairement invalides testés (quantité négative, emplacement
inconnu, JSON corrompu...), qui doivent être refusés proprement — pas des
échecs.

Ce fichier reste dans le dépôt : c'est le seul moyen de vérifier ce socle
sans interface graphique.

### Une valeur de la carte d'essai change aussi Jeanzantest

Jeanzantest lit `data/`, puis `data/essai/`, puis `data/jeanzantest/`. Toute valeur changée dans
`data/essai/` et absente de son dossier devient donc la sienne. `test_jeanzantest_herite.gd` compare ce
qu'elle reprend à `bdd/jeanzantest_herite.json` et rougit au moindre écart. Ce n'est pas voulu pour elle :
écrire sa valeur d'avant dans `data/jeanzantest/`. C'est voulu : mettre dans la liste les lignes qu'il affiche.
Il ne regarde pas les valeurs communes (`data/`), ni les places d'ennemis.

## Squelettes variés et bulle (`ennemi.gd`, `bulle_ennemis.gd`)

Dans `pnjs.json`, un ennemi peut porter des objets (`equipement`) et tirer
(`attaque`, mêmes clés qu'une capacité « projectile », plus `distance_min`).
Une arme portée qui a un `"objet"` (sa fiche dans `objets.json`) se tient comme
dans les mains du héros : `arme_en_main.gd` lit la `rotation_degres` et la
`tenue` de cette fiche, pour le héros, le bûcheron et les PNJ. Le sabre des
squelettes suit ainsi l'épée, que la rotation ne change pas : elle est
symétrique. Une nouvelle arme : lancer `test_sens_des_armes.gd`, qui dit si son
tranchant ou son avant est du bon côté.
Les postes viennent de `main.tscn` et de `postes_ennemis.json`, calculé par
`outils/placer_ennemis.gd` (réglages : `placement_ennemis.json`). Seuls les
ennemis proches existent dans la scène (`bulle_monde.gd`). Tout est provisoire.

## Le loup (`loup.json`)

`loup_de_la_carte.gd` pose le sauvetage, ou le compagnon s'il est déjà dans la partie ;
`loup.gd` le fait suivre, mordre, tomber et se relever. Dans `loup.json` :

- `modele`, `taille`, `animations` : changer de loup ne touche pas au code ;
- `allure_des_clips_m_s` : la vitesse pour laquelle ses pas sont faits (au-delà, ils s’accélèrent) ;
- `sauvetage` : l'endroit et ceux qui le gardent (`pnjs.json`) ;
- `suit` : sa place à côté du héros, ses allures, quand il réapparaît près de lui ;
- `morsure` : sa part des dégâts du héros, et ce qu'il retient ;
- `vie` : combien de coups avant de tomber.

Il n'est pas dans le groupe « ennemis » et n'a aucun calque de collision : ni les
ennemis, ni les sorts, ni la caméra ne le voient. Pour une autre carte : la ligne
`loup_compagnon` de `systemes_reserves.json`, puis son `systemes.json`.

## Météorites et infernal (`meteorites.gd`, `infernal.gd`, système `meteorites`)

- Une carte s'en sert quand trois choses sont faites : son nom est à la ligne
  `meteorites` de `systemes_reserves.json`, le système est allumé dans son
  `systemes.json`, et `scenes/essais/meteorites.tscn` est posé dans sa scène. Ses
  réglages : `meteorites.json` dans son dossier de données.
- **Dans une vague** (`vagues.json`, `renforts_vague`), par exemple contre un château,
  deux infernaux à la vague 6, puis toutes les trois vagues :

```json
{ "vague": 6, "toutes_les": 3, "nombre": 2, "ennemi": "infernal",
  "systeme": "meteorites", "arrivee": "meteorite",
  "ou": [{ "x": 60, "z": 0, "rayon": 5 }, { "x": 90, "z": 0, "rayon": 3 }] }
```

  `ou` : les endroits où elles tombent, à tour de rôle (devant les murs, dans la
  cour) ; sans lui, à quelques pas du joueur. Chaque infernal prend la place de
  `poids_vague` squelettes, puis marche vers le joueur comme les autres.
- Tout ennemi de `pnjs.json` peut arriver ainsi. S'il a une fonction `sortir()`, elle
  est appelée quand il apparaît dans le cratère.
- **Par son nom, sur n'importe quelle carte, sans allumer aucun système** : `"infernal": 1`
  dans un paquet d'`assauts.json` (`"ennemis": {"squelette_guerrier": 5, "infernal": 1}`),
  ou `Apparition.creer("infernal")` dans un script. Il arrive alors à pied. Pareil pour
  `"elephant_guerre"`. Essayé par `test_geants_par_nom.gd`.
- **Sorti de terre** : un ennemi nommé dans `sorties` (`assauts.json`, l'infernal aujourd'hui)
  ne marche pas avec son paquet. Le sol rougit `annonce_s` secondes sur la route, à
  `avant_porte_m` de la porte, puis il apparaît là (`sortie_de_terre.gd`). S'il a une
  fonction `sortir()`, elle est appelée.
- L'infernal de la carte d'essai a un autre corps (`outils/infernal_lave/`), et la clé `feu`
  de `essai/pnjs.json` choisit la couleur de ses fentes et de ses flammes : `"couleur": "vert"` ou `"orange"` ;
  `selon_l_origine` en donne une autre selon d'où il vient (`"vague": "orange"`).
  `flammes.nombre` (72), `etincelles`, `fumees` et `lueur_m` règlent ce qu'il coûte à dessiner.
  `geste_porte` nomme le geste en boucle de son modèle pour franchir une porte.
- L'infernal se règle dans sa fiche (`pnjs.json`, clé `infernal`) : sa zone, son coup,
  son recul, sa chaleur. Son modèle sort de `outils/fabriquer_infernal.py`.
- Sa vitesse et sa vie de la carte d'essai (`essai/pnjs.json`) y restent, comme celles du
  chevalier mort et du golem d'os : `"pnjs.infernal": ["essai"]` dans
  `systemes_reserves.json`. Une carte qui reprend ses réglages, comme Jeanzantest, lit la
  fiche commune ; pour la changer chez elle, une ligne dans son propre `pnjs.json`.
- Son coup s'annonce par une zone rouge ; avec le système `infernal_sol_fendu` (carte
  d'essai seulement), par le sol qui se fend (matière `feu` d'`effets_zone.json`).

## Un géant au hasard dans les vagues (`geants_vague.gd`, système `geants_vague`)

Tout est dans `geants_vague.json` : la première vague, la chance par vague, les
géants possibles et combien de petits squelettes chacun remplace. Une carte met ses
différences dans son dossier. Un géant ne vient que si son propre système
(`elephants_guerre`, `meteorites`) est allumé sur la carte.

Pour Jeanzantest, les trois systèmes sont permis (`"jeanzantest?"` dans
`systemes_reserves.json`), mais éteints. Pour les allumer, dans son dossier :

- `systemes.json` : `"geants_vague": true, "elephants_guerre": true, "meteorites": true` ;
- `elephants_guerre.json` : `{"postes": []}`, sinon celui de la carte d'essai est posé aussi ;
- `meteorites.json` : `{"toutes_les_s": 0}`, sinon il en tombe une toutes les 90 s ;
- `geants_vague.json` : `{"sauf_vagues": [7]}`, pour laisser une vague tranquille ;
- `pnjs.json` : `niveaux_donnes`, `experience_donnee` et `points_de_vie` de
  `elephant_guerre` et `infernal`, car les squelettes n'y donnent pas de niveaux.

Et dans `styles.json`, sous `ennemis`, les familles `elephant` et `infernal`, pour que
leur vie suive le niveau du héros comme celle des squelettes. `test_geants_chateau.gd`
joue Jeanzantest avec toutes ces lignes.

Ses vagues attaquent un château : elles sont faites de paquets, et le géant ne peut pas
y remplacer de petits. Il vient à côté (`geant_du_chateau.gd`), « chateau_apres_s » secondes
après l'alerte, et la vague l'attend pour finir. L'éléphant suit une des routes de la
vague et s'arrête devant la porte ; « tetu » : il ne s'occupe du héros que s'il est
frappé. L'infernal tombe près du héros.

Un autre script peut faire pareil : ajouter un ennemi à `composition` pendant
`vague_preparee`, et dire comment il arrive avec `faire_arriver()` (`vagues.gd`).

## L'éléphant de guerre (`elephant.gd`)

Un ennemi de `pnjs.json` (`elephant_guerre`) : vie, butin et retour au poste sont
ceux de tous. Sa charge est sous la clé `"elephant"` de sa fiche : temps
d'annonce, vitesse, longueur, dégâts en part de la vie du héros, durée de
l'étourdissement selon la fin de la course (héros touché, manqué, mur).

Pour en poser sur une carte :

1. ajouter le nom de la carte à la ligne `elephants_guerre` de `systemes_reserves.json` ;
2. allumer le système `elephants_guerre` (`systemes.json` du dossier de la carte) ;
3. écrire `elephants_guerre.json` dans ce même dossier, par exemple
   `{"postes": [{"x": 178, "z": 40, "cap_degres": -90}]}`.

Ses archers sont sous `"equipage"` : quel tireur de `pnjs.json`, leur `nombre` (0 : aucun ;
trois places dans la nacelle, `places_m`, en mètres : côté, hauteur, avant), et le temps
entre deux tirs, en multiple du leur (`cadence`). Quand l'éléphant meurt, ils tombent avec
lui : `"a_pied": true`, ils se relèvent et se battent, et une vague ne finit pas sans eux ;
`false`, la chute les tue.

`corps_long.gd` tient le héros et les autres ennemis hors d'un corps long ;
`bousculade.gd` projette quelqu'un. Le modèle se refait avec `outils/elephant/`.

## Le gobelin voleur (`voleur.gd`)

Il ne se bat pas : il guette, court au héros, prend un objet du sac et s'enfuit. Qui
fait quoi :

- `voleur.gd` : ce qu'il décide (guetter, voler, fuir, ne jamais rester coincé) ;
- `gobelin_voleur.gd` : dans quelle vague il vient, les messages, le journal ;
- `larcin.gd` (`Joueur.larcin`) : l'objet volé. Le voleur ne porte rien lui-même : l'objet
  est au sac, dans le larcin, ou chez le marchand, jamais à deux endroits. Le voleur tué,
  il reste dans le larcin (`larcin.corps`) jusqu'à la fouille (`butin_joueur.gd`), et le
  corps attend avec lui. Partie quittée ou héros mort avant : il retourne au sac ;
- `signes_voleur.gd`, `terrier.gd`, `or_au_sol.gd` : ce qu'on voit.

Réglages : `gobelin_voleur.json` (quand il vient, ce qu'il prend, sa fuite, la bourse) ;
sa vie et son modèle sont dans `pnjs.json`. `"prend": "or"` lui fait prendre une part de
la bourse au lieu d'un objet.

Pour une carte :

1. ajouter son nom à la ligne `gobelin_voleur` de `systemes_reserves.json` ;
2. allumer le système `gobelin_voleur` dans son `systemes.json` ;
3. écrire ses terriers dans son `gobelin_voleur.json` : `{"terriers": [{"x": 40, "z": -25}]}`,
   sur un sol où un chemin mène. `test_voleur.gd` le vérifie.

Système `elephant_sauvage` (carte d'essai ; Jeanzantest a le droit de l'allumer) : la clé
`"sauvage"` de la même fiche remplace ces réglages, un par un. C'est son corps
(`modele`), l'étourdissement contre un mur (6 s) et la distance où il s'arrête devant la
pierre (`marge_mur_m`), et le plafond de sa charge (`degats_part_max`, 25 % de la vie,
force de la vague comprise).
Dans la clé `charge` d'une fiche, `"malgre_l_armure": true` fait perdre la même part de la
vie à tout le monde : l'armure n'y peut rien, le bouclier et l'esquive si. Éteint sans elle.
`elephant_sauvage_vue.gd` montre le reste : la terre qui se fend devant lui au lieu du
couloir rouge (matière `terre` d'`effets_zone.json`), la poussière et les éclats de
pierre au lieu des étoiles.
Le modèle sort de `outils/elephant/fabriquer_sauvage.py`.

## Ton fantôme (`fantomes.json`)

Le héros mort attend là où il est tombé. `registre_fantomes.gd` le note dans le
`compte` de la sauvegarde, que la mort n'efface pas ; `fantomes_de_la_carte.gd` le
pose et suit le défi ; `fantome_combat.gd` le fait combattre. Dans `fantomes.json` :

- `combien_max` : au-delà, le plus faible s'efface (niveau, puis qualité) ;
- `place`, `attente` : où il se tient, de quelle distance on le défie ;
- `combat`, `parade`, `dash` : sa vie en secondes de coups, ses pauses, ses réactions ;
- `sorts` : ce qu'il sait faire de chaque sort du héros. `part` est la part de la vie
  d'un héros de son niveau que le coup enlève. Un sort absent d'ici, il ne le lance pas :
  un nouveau sort du héros demande donc une ligne ;
- `allure` : sa couleur, sa brume, et ce qu'on lui voit en main si le héros est mort sans
  arme (`sans_arme`). Sinon il porte les armes du héros, avec leur `modele_realiste`
  (`objets.json`).

Il n'existe que là où la mort fait tout perdre (`tout_perdu_a_la_mort`) : depuis que la carte
d'essai ramène au château, il ne s'y montre plus, même dans une partie d'avant. Pour une autre
carte : son nom à la ligne `ton_fantome` de `systemes_reserves.json`, et le système
allumé dans son `systemes.json`.

## Les murs qui se cassent (`mur_cassable.gd`)

Un pan droit du château se fissure à chaque coup, puis s'ouvre jusqu'au sol, à droite
ou à gauche du contrefort selon l'endroit frappé. Les ennemis, petits et gros, passent
alors par la brèche. Aucune position ne change. Rien n'est enregistré : le mur est
entier au prochain chargement de la carte (sauf ceux de `chateau_cassable.gd`, plus bas).

Pour une carte :

1. ajouter son nom à la ligne `murs_cassables` de `systemes_reserves.json` ;
2. allumer le système `murs_cassables` dans son `systemes.json` ;
3. nommer les pans dans son `murs_cassables.json` : `{"murs": ["Mur_Nord_1", "Mur_Sud_2"]}`
   (les pans droits de `chateau.tscn` ; les coins et la porte ne se cassent pas).
   `"coups"` : 3 par défaut.

L'éléphant charge tout seul un mur cassable qui le sépare du héros, à moins de
`siege_m`. Si le héros est à plus de `siege_heros_m` et qu'un chemin mène à lui, il
contourne. Autre chose peut frapper un mur : `MurCassable.de(corps).encaisser(1, point, direction)`.

## Le château qui se casse et se répare (`chateau_cassable.gd`)

Système `chateau_cassable`, réservé à la carte d'essai, réglé dans
`chateau_cassable.json`. Il rend cassables les pans nommés dans `"pans"`, pose les
portes (`porte_du_chateau.gd`) et la cloche (`cloche.gd`) dans la cour. Aucune place
n'est écrite dans le code : pour un autre château, seules les données changent.

- **Portes** : une ligne chacune dans `"portes"`. `pan` : le mur qui la porte ;
  `arche_m` : où percer l'arche (`arche_chateau.gd`), à tant de mètres du milieu du pan.
  Sans cette clé, la porte est au milieu d'une entrée déjà ouverte. Le côté dehors se
  déduit de `"centre"`, le milieu de la cour.
- **Un autre château** : sa scène garde les noms des pans de `chateau.tscn` et donne ses
  propres cotes en métadonnées, sur chaque pan. `porte` : les clés de sa porte qui
  changent (`arche_faite` : true si le modèle a déjà l'arche). `profil_m` : l'épaisseur du
  mur selon la hauteur. `image_m` : la taille de son image de pierre. Voir `mur_cassable.gd`.
- **Ouvrir, fermer** : F ou clic droit. Fermée, les ennemis y viennent quand même et la
  frappent (`forcer()`) : seul, l'un d'eux met `tient_s` secondes à l'enfoncer. Si une
  brèche ou une porte ouverte rallonge leur chemin de moins de `detour_m`, ils la
  préfèrent. Abîmée mais debout, elle se remet seule après `se_refait_s`.
- **Éléphant** : il ne passe par aucune porte. La moitié de pan qui en porte une ne se
  casse pas (`casse_ici()`) : il va percer l'autre.
- **Réparer** (`a_reparer.gd`) : clic droit, hors combat, contre `par_coup` pierres par
  coup reçu, ou `reparer` bûches pour une porte.
- **Sauvegarde** : `Sauvegarde.chateau`, dans la partie. La mort qui fait tout perdre
  refait le château.
- **Son de la cloche** : `"son"` est vide. Y écrire le nom d'un évènement de `sons.json`.

Ce qui s'ouvre après le calcul de la carte des chemins (brèche, porte) est dans le groupe
`Navigation.OUVERTURES` et appelle `ouvrir_passage()` ou `fermer_passage()`.

## Le nécromancien (`necromancien.gd`)

Il reste à distance, derrière un des siens, et lance deux sorts annoncés : relever les
squelettes tombés, et un crâne qui s'abat là où va le héros. Qui fait quoi :

- `necromancien.gd` : ce qu'il décide (sa place, ses sorts, ce qui les coupe) ;
- `necromanciens.gd` : qui se relève, ce que fait sa mort ;
- `signes_necromancien.gd` : ce qu'on voit. Le sol prévient avec la ligne `necromancien`
  de `effets_zone.json`.

Ses vagues : sa ligne dans « renforts_vague » (`vagues.json`).

Réglages : `necromancien.json` (durée et recharge des sorts, `maximum` de relevés) ;
sa vie, sa vitesse et son modèle sont dans `pnjs.json`. Un relevé est un squelette neuf
dont la mort reste « en sursis » (`retenir_mort`, `ennemi.gd`) : ni niveau, ni butin, ni
quête. Un autre ennemi peut entrer ainsi dans une vague : `vagues.adopter(ennemi, celui_qui_l_amène)`.

Pour une carte : ajouter son nom à la ligne `necromancien` de `systemes_reserves.json`,
puis allumer le système dans son `systemes.json`.

## La gare et le train (`gare.gd`, `voyage.gd`, `gare.json`, système `gare`)

`gare.json` : `destinations` (la carte, son nom, ce que dit le chauffeur ; `{etat}` y
devient l'état de la partie de l'autre carte), vitesses en m/s, durées en secondes.
`trace` : la voie et le quai. `train` : les voitures, de la tête à la queue, avec leur
modèle ; leur taille se mesure toute seule. `decor` : les objets du quai. Chacun se
remplace en entier dans `essai/gare.json`. Une seule destination :
son avertissement s'affiche tout de suite ; plusieurs : d'abord la liste. Le chauffeur
est le PNJ `pnj_chauffeur` (`"chauffeur": true` dans `pnjs.json`).

À bord, le nœud Player porte la méta `position_a_ecrire` : c'est elle que
`sauvegarde.gd` écrit, pas la place dans le wagon. Au départ c'est le quai ; à
l'arrivée, l'ancienne place, jusqu'à la descente.

Deux sortes de voie (`voie.gd`). `"boucle": false`, carte de jeu : une impasse, le train
arrive la locomotive devant et repart en reculant. `"boucle": true`, carte d'essai : il
n'y va que dans un sens. Les rails sont partout au-dessus du sol : à revoir si le terrain
change au sud du château. La gare de la carte de jeu ne change qu'avec l'accord du game
designer : `test_gare.gd` vérifie ses nombres.

Pour ne presque rien coûter de loin (`vue_de_loin.gd`) : `loin` et `loin_m` donnent à une
voiture, au quai ou à un objet une version simple et sans ombre au-delà de cette distance ;
`visible_m` cache un petit objet. Un modèle changé : refaire sa version simple avec
`python3 outils/gare/loin.py assets/gare`. Galerie fermée, son intérieur ne se dessine pas.

Dans le journal de partie : `[train]` départ vers, départ refusé, descente en route,
retour au quai (demandé, ou l'autre carte ne s'ouvre pas), carte changée (avec la durée du
tunnel), à quai, et qui se tenait sur la voie quand le train s'est arrêté (il est posé à côté).

## Boss, créatures neutres, étourdissement

- **Neutre** (`"attitude": "neutre"` dans `pnjs.json`) : ne se bat que si on le
  blesse, et redevient calme en rentrant. `est_neutre()` dit s'il l'est encore.
- **Boss** (`"rang": "boss"`, réglages sous la clé `"boss"`) : `scripts/boss.gd`,
  scène `scenes/boss.tscn`. Sa ronde est la propriété `circuit` de la scène qui
  le pose (vide : il reste sur place). `scenes/essais/boss_dragon.tscn` le pose
  autour du lac ; elle est écrite par `outils/tracer_circuit_boss.gd`.
- **Étourdissement** : `Etourdissement.appliquer(joueur, secondes)`
  (`scripts/etourdissement.gd`), pour toute attaque ou sort. Avec le système
  `touche_5_etourdi` (la seule Jeanzantest), le sort de la touche 5 part quand même,
  à son coût et à sa recharge ordinaires, et met fin à l'étourdissement (`lever()`).
- **Étourdi, sans étoiles** (système `etourdi_sans_etoiles`, la seule carte d'essai) :
  `scripts/signe_etourdi.gd`, pour le héros, un ennemi ou un boss. Le corps titube, la
  tête tombe et se secoue, de la matière en retombe, son souffle court se voit ; rien ne
  flotte au-dessus de lui. Pour le héros, `scripts/vue_troublee.gd` brouille un peu l'image
  (`vue`). Une matière de plus : une ligne dans `matieres` de `etourdi.json`, et la famille de
  l'ennemi dans `familles`. Un corps à part appelle lui-même
  `SigneEtourdi.montrer(self, secondes, {"matiere": "sable", "ampleur": 3.0})` ; les
  autres options sont en tête du script.
- **Dangers communs** : `scripts/effets_danger.gd` (zones au sol, poussière,
  flammes) et `CombatJoueur.tuer()` (mort en un coup).

Système `herse` (la seule Jeanzantest) : la herse de la porte du château. Durée, taille de la
foule qui l'use au plus vite, place et distances : `herse.json`. Sons : `herse_tombe`,
`herse_coup` et `herse_casse`.

Système `foule_qui_presse` (les mines ; Jeanzantest a le droit de l'allumer) : la foule d'une
vague agrippe le héros, le renverse et devient féroce (`scripts/foule_qui_presse.gd`). Réglages :
`assauts.json`, clé `foule_qui_presse`. La force de ses coups : `Danger.coup_de_foule()`.
Le script ne montre rien : il émet un signal à chaque moment (`bientot_agrippe`, `agrippe`,
`libere`, `alerte`, `renverse`, `releve`, `feroce`, `calme`). `scripts/foule_signes.gd` les écoute :
textes, cercle rouge, bras tendus, yeux, touches allumées, sons, cause de la mort. Réglages : clé
`signes`. Sons : `foule_grogne`, `foule_feroce`, `foule_hurle`, à écrire dans les sons de la carte.
Yeux : clé `yeux` des `habits` (`mines/assauts_ennemis.json`).
Tant qu'il est là, le bruit d'un coup et la secousse passent une fois par dixième de seconde
(`scripts/coups_groupes.gd`). Ailleurs, chaque coup garde les siens.
Éteint, les vagues frappent comme avant, huit à la fois.

`recompense_x` (`assauts.json`) multiplie l'expérience et le butin de chaque ennemi, vague par
vague : une carte qui en envoie moins au début garde la même récompense.

Système `reveil_blanc` : cinq sorts dès le niveau 1, le coup ultime au niveau 10
(`niveaux_au_reveil`, dans `styles.json`). Éteint, ils arrivent un par un.

`mur_de_feu_hauteur_m` (`reglages.json`) : jusqu'où le mur de feu du dragon vert brûle,
monte et bloque. À 0, c'est `hauteur_feu_m` de `dragon_attaques.json`, qui reste aussi la
hauteur des flaques du piqué. 2 m sur la seule Jeanzantest. En pente, cette hauteur se
compte depuis le plus haut des deux points du tronçon : elle est donc un minimum.

`ile_du_sommet_rayon_m` (`reglages.json`) : rayon de la dernière île volante, qui est alors
sans arbre ni rocher. À 0, elle garde sa taille d'origine (14 m). 22 m sur la seule Jeanzantest.

Système `dragon_sur_l_ile` (la seule Jeanzantest) : le dragon vert se pose sur cette île au
lieu de se combattre en vol. Durées, forme à frapper, couleurs, recul de la caméra et
attaques une fois posé (`combat`) : `dragon_ile.json`. Vie : `dragon_ile`,
dans `combat_final` d'`assauts.json`. Mesurer un combat entier au robot, pour les trois
styles : `outils/mesurer_dragon_sol.gd`.

## Le corps des gardiens des îles (système `gardiens_realistes`)

La seule carte d'essai. `gardiens_realistes.json` remplace les monstres de `gardiens_iles.json` :

- `emplacements` : qui peut sortir. `gardien` est une créature du fichier, un ancien monstre
  (`gardien_ogre`…) ou `""`. `ile` vaut `null` (tirée au sort) ou le numéro de l'île qu'il garde.
  Un tirage par partie : six îles gardées, six créatures, jamais deux fois la même. Il est gardé
  dans la sauvegarde (`Sauvegarde.lieux`) et écrit au journal (`[gardiens] nouveau tirage : …`).
- `gardiens` : les créatures. `comme` dit de quel ancien monstre elle reprend le combat, `sans`
  ce qu'elle n'en garde pas, `fiche` son nom, son modèle et ses gestes, `corps` sa taille et
  l'allure de ses pas. Deux créatures peuvent reprendre le même combat.
- `apparition` : où s'ouvre leur portail, loin des ponts et hors des arbres
  (`apparition_gardien.gd`, `test_apparition_gardiens.gd`).
- `poursuite` : le joueur tombé de l'île, le gardien saute après lui et se bat en bas
  (`poursuite_gardien.gd`, `test_gardien_qui_suit.gd`).
- `degats_part` : ce que retire le coup de chaque combat, armure comptée
  (`test_coups_des_gardiens.gd`). Une créature a celui de son ancien monstre.
- `vie_part` : par combien se multiplie la vie calculée pour `combat_s`, combat par combat.
  Réglé pour qu'un gardien tienne 8 à 13 s, à l'épée comme au bâton (`test_gardiens.gd`).

Attaques, durées et vitesse restent dans `gardiens_iles.json` et `pnjs.json`. **En ajouter
une** : une entrée, un emplacement, et un modèle qui regarde vers +Z, pieds au sol, avec ces gestes :

- `repos`, `poursuite` et `tourne` (facultatif) tournent en boucle. `marche_m_s` et
  `tourne_rad_s` disent pour quelle allure ils sont faits : le jeu les accélère ou les
  ralentit selon la vitesse réelle, et les pieds ne glissent pas.
- `attaque` se termine quand ça touche. Aussi long que `annonce_s`, il montre toute l'annonce.
- `touche` commence et finit sur la même pose : il s'ajoute au geste en cours
  (`sursaut.gd`), sans l'arrêter. N'y mettre que les os qui sursautent, jamais les pieds.
- `mort` dure `mort_s`.

Pour le test, un os `appui_p…` ou `appui_m…` marque chaque point qui touche le sol.

Code : `gardien_realiste.gd`. Tests : `test_gardiens_realistes.gd`, `test_tirage_gardiens.gd`.

## Contrôles des ennemis (système `controles`)

Repousser, étourdir, ralentir, interrompre : `scripts/controles_ennemi.gd`, un
composant créé sur l'ennemi à la première demande ; ce qu'on voit et entend est
dans `signes_controles.gd`. Durées, répétitions et chocs : `controles.json`.
- **Depuis un script** : `ennemi.repousser(direction, metres)`,
  `ennemi.etourdir(secondes)` ; le reste par `ControlesEnnemi.de(ennemi)`
  (`null` : pas concerné). `repoussable()` à faux : il résiste à tout.
- **Depuis un sort** : `recul` (m), `etourdit_s` et `interrompt` dans
  `capacites.json`, sans code.
- **Petit recul** (`petit_recul_m`) : jamais refusé, il ne compte pas comme un
  contrôle.
- **Coup annoncé** : la clé `geste_annonce` d'un PNJ (`pnjs.json`,
  `scripts/coup_annonce.gd`). `parable` : cercle jaune (lumière or pâle avec `effets_heros`), le bouclier l'arrête ;
  sinon rouge, il faut s'écarter. `suite` : les coups d'un chef, joués l'un après
  l'autre ; chacun ne donne que les clés qui changent. `puis_s` : secondes avant le
  suivant (sinon `cadence_attaque`). `geste` : son animation, dont l'instant de frappe est
  dans `frappes` (`animations.json`). `nom` : son nom au journal de partie.
- **Le héros** : un ennemi ordinaire passe par `Etourdissement.sonner()`, court
  et jamais coup sur coup (`heros` dans `controles.json`).
- **Deux clés de plus dans `geste_annonce`** : `debut_m`, il peut partir de cette
  distance, avant le contact ; `ouvert_x`, manqué, il laisse l'ennemi ouvert, et chaque
  coup reçu est multiplié d'autant.

Allumé sur la carte d'essai. Éteint, `repousser()` et `etourdir()` ne font rien.

## Combats dynamiques (système `combats_dynamiques`)

Rythme et impact des combats ; réglages dans `combats_dynamiques.json`, vue d'ensemble
en tête de `scripts/combats_dynamiques.gd`.
- **Touche retenue** (`touches_retenues.gd`) : une case de la barre pressée jusqu'à
  `retenue_s` trop tôt part dès que possible. Seules les touches (`lancer_case()`) sont
  retenues : un script qui appelle `lancer()` garde sa réponse immédiate.
- **Dash** : il coupe toute attaque, sauf contre un boss. Pas encore portée, elle est rendue.
- **Coup simple** : `part_epee` et `part_distance` multiplient l'intervalle et les dégâts
  de `reglages.json`. Les dégâts par seconde ne changent pas.
- **Gestes** : `animation_chevalier.gd` a deux places par couche de coup ; le suivant se
  fond dans le précédent, vif jusqu'à la frappe, puis plus lent jusqu'au coup d'après.
- **Impact** (`impact_dynamique.gd`) : `arret_sur_coup.gd` est un « geste » d'`ennemi.gd`.
  Le temps du jeu ne s'arrête pas, et un coup d'ennemi déjà parti n'est jamais retardé.
- **Secousse** : tout passe par `SecousseCamera.secouer(arbre, metres)` ; la plus forte
  l'emporte. Aucune si une zone est annoncée au sol.
- **Boss** : `CombatsDynamiques.combat_de_boss()` éteint l'arrêt et la secousse, et rend au héros son ancien rythme (`rythme_vif()`) : coups espacés, et le dash attend la fin du geste. La durée de ces combats est réglée dessus. La barre du château ne compte pas (`d_un_boss`).

Mesurer : `outils/mesurer_combats.gd` (`-- sans` pour comparer). Tester :
`scripts/test_combats_dynamiques.gd`. Réservé à la carte d'essai : une carte qui reprend
ses réglages ne l'a pas.

## Squelettes plus vifs (système `ennemis_agressifs`)

`scripts/conduite_vive.gd`, réglé par « ennemis » dans `combats_dynamiques.json`. C'est un
« geste » d'`ennemi.gd`, posé sur la famille « squelette ».
- **Bond** : de loin, annoncé au sol (`signes_coup_annonce.gd`), que le
  bouclier arrête. Il partage la limite de deux cercles à la fois avec les gros coups.
- **Tour** : entre deux coups, il tourne autour du héros. Celui qui est visé reste devant,
  les autres passent sur les flancs, jamais dans le dos.
- **Second coup** : un coup sur deux en appelle un autre, puis il souffle plus longtemps.
  Le nombre de coups par minute change à peine.
- **Esquive** : devant un coup simple à l'épée seulement ; un gros coup touche toujours.

Tester : `scripts/test_ennemis_agressifs.gd`. Mesurer : `outils/mesurer_combats.gd`.
Réservé à la carte d'essai.

## Effets des coups du héros (système `effets_heros`)

Ce qu'on voit d'un coup d'épée, d'une flèche, d'un carreau, d'un dash, d'une parade et
d'un impact. Tout est décrit dans `effets_heros.json` : un effet est une liste de morceaux
facultatifs (`eclat`, `etincelles`, `debris`, `poussiere`), une traînée est un ruban.
Rien n'y touche au jeu.
- **Réutiliser** : `EffetsHeros.jouer(monde, "parade", point, sens)`. Un nouvel effet
  s'ajoute dans le fichier, sans code.
- **Matière touchée** : `matieres` relie le début d'un identifiant de `pnjs.json` à
  `impact_os`, `impact_decor`... Sinon `impact_corps`. Un boss frappé de près le montre
  aussi, par le signal `coup_donne` : il n'a rien à brancher.
- **Gros coup annoncé** (`annoncer()`) : la même annonce en relief que celle des boss, en
  pierre (`scenes/effets_zone/annonce.tscn`, réglages dans `effets_zone.json`). Au bord
  exact de ce qui touche : une lumière or pâle, parer ; une braise déchirée, s'écarter.
- **Ennemi choisi** (`marqueur_cible.json`, `marqueur_cible.gd`) : une couronne en relief à
  ses pieds, à la place du cercle rouge. Une ligne par `famille` de `pnjs.json` donne sa
  matière (`os`, `sol_tasse`, `cendre`, `vent`, `vide`) ; sans ligne, `neutre`.
  `clarte` : ce qu'elle garde de sa couleur la nuit. `elargit` : pour un corps plus long que
  large, comme l'éléphant, sinon elle reste cachée sous son ventre.
  Elle ne grandit pas et n'a ni braise ni or : ce n'est jamais une annonce.
- **Traînée d'un tir** : selon le geste de l'arme (`tirs.par_geste`), « `_fort` » pour le
  tir puissant. Feu et foudre gardent leur propre dessin.
- **Coût** : chaque morceau est un seul dessin, animé par la carte graphique
  (`scripts/effets_heros/*.gdshader`) ; jamais plus de `maximum` effets à la fois. Les
  shaders se compilent à l'arrivée du héros (`prechauffer()`).

Tester : `scripts/test_effets_heros.gd`, `scripts/test_marqueur_cible.gd`. Réservé à la carte d'essai.

## Coups d'adresse (systèmes `esquive_parfaite` et `mise_a_mort`)

Ce qui récompense un geste réussi au bon moment ; réglages dans `coups_d_adresse.json`.
- **Coup évité de justesse** (`coup_evite.gd`) : le seul endroit qui le reconnaît. Chaque
  coup annoncé appelle `CoupEvite.juger(...)` à l'instant du choc. Un nouveau coup annoncé
  doit l'appeler aussi. Ce qui le récompense écoute son signal `evite`.
- **Esquive parfaite** (`esquive_parfaite.gd`) : le prochain sort à incantation part tout de
  suite, sauf ceux de la liste `jamais` (le soin). Sans un tel sort dans la barre, la
  recharge de la touche 1 est rendue.
- **Mise à mort** (`mise_a_mort.gd`) : la touche du sort `a_la_place_de` lance la capacité
  `mise_a_mort`, ou `mise_a_mort_pied` avec une arme à distance. Leur champ `acheve` dit que
  l'ennemi n'y survit pas. Ce que rien n'ébranle (`repoussable()`) ne s'achève pas.
- **Ce qu'on voit** (`signes_adresse.gd`) : effets et traînées d'`effets_heros.json`, liseré
  d'acier autour des cases.

Tester : `scripts/test_coups_d_adresse.gd`. Réservés à la carte d'essai.

## Arc et arbalète (système `armes_a_distance`)

Un objet `"combat": "distance"` (`objets.json`) fait que la capacité de mêlée
d'une case est remplacée par celle qui la « remplace » (`tir_rapide`,
`tir_puissant`) ; sur la carte d'essai, `1` donne le tir puissant et l'attaque
automatique devient le tir simple (rythme : `auto_attaque_intervalle_distance_s`
dans `reglages.json`). Sa `tenue` passe par `changer_de_tenue` de
`animation_chevalier.gd`, seul endroit qui choisit l'animation selon l'arme.
`repos` et `haut` sont la pose basse, sans combat ; `visee` la remplace pendant
un `tir` et `duree_visee` secondes après (`animations.json`). Un PNJ, lui, reste
toujours en `visee`. Avec `deux_mains`, le bouclier équipé garde ses
effets et se range dans le dos. Quand le rôdeur pare, les deux échangent leur place :
l'arme au dos, le bouclier au bras (`butin_joueur.gd`) ; le chevalier ne bouge rien. `charges_requises` (`capacites.json`, 0 =
éteint) : tirs au but avant le tir puissant. Allumé sur la seule carte d'essai.

`explication` (`capacites.json`) : la phrase de l'info-bulle, montrée avec le système
`styles` seulement. `{distance}`, `{duree}` ou un autre champ y est remplacé par la
valeur de la capacité.

## Une fiche de sort qui change (système `quatre_coups`)

`si_systeme` (`capacites.json`) : `{"nom_du_systeme": {"champ": valeur}}`, les champs qui
remplacent ceux de la fiche quand ce système est allumé ; `null` efface un champ. Pour une
carte qui prend les fiches d'une autre sans allumer ce système : elle garde les siennes.

`allumee` : les champs qui remplacent ceux de la fiche quand quatre coups de la touche 1 ont
allumé le sort. Les dégâts doublés et l'étourdissement réduit viennent en plus, de
`quatre_coups` dans `styles.json`. `explication_allumee` : la fin de la ligne « Allumée » de
l'info-bulle, avec les mêmes `{champ}` que `explication`. `compte` : ce que vaut un coup de
la touche 1 qui touche, 1 s'il manque.

`recul_par_couleur` : `{"commun": 0.0, ..., "legendaire": 1.5}`, en mètres. Il prend la place de
`recul` pour les coups de mêlée des styles, selon la couleur de l'arme en main.

Une fiche allumée porte `lancer`, le compte de cet appui : la vie déjà rendue, et à qui. Un
sort qui blesse le donne à `Debug.annoncer_coup(sort, lancer)` juste avant de frapper, sinon
les cartes « Soin » et « Soif de sang » ne reconnaissent pas ses coups. Ce qui vole le garde
avec lui : deux haches peuvent être en l'air à la fois.

`a_la_place` (`quatre_coups` dans `styles.json`) : `{"ancien": "nouveau"}`, un sort des styles
qui en remplace un autre quand le système est allumé. Le nouveau prend sa touche, son niveau et
ce que la tenue lui donne.

`systeme` (`ameliorations.json`) : la carte n'est proposée que si ce système est allumé.
`si_systeme` marche aussi pour une carte. `{max}` dans son `effet` : `soin_max_par_lancer`.

## Un numéro par objet (système `numeros_d_objets`)

Le jeu compte des objets : « 2 × `epee:rare:25` ». `exemplaires.gd` (autoload
`Exemplaires`) donne en plus un numéro à chacun, `#104`, et une fiche : où il est,
d'où il vient, tout ce qui lui est arrivé. Seulement ce qui ne s'empile pas
(`pile_max` 1) ; potions, bois et pièces restent comptés.

Les quantités du jeu font foi : ce module les lit et ne les change jamais. S'il se
trompe, un numéro est perdu, pas une épée. Il s'aligne à chaque
`Debug.noter_objet`, à chaque écriture de la partie et à l'ouverture d'une carte.
Un mouvement que personne ne note est donc rattrapé à la sauvegarde suivante, sans
sa raison (« déplacé », « disparu »).

```gdscript
var exemplaires := get_node("/root/Exemplaires")
exemplaires.numero_porte("arme")          # 104, 0 si rien
exemplaires.numeros("epee:rare", "sac")   # [98, 104] ; lieux : sac, coffre, sol, marchand
exemplaires.fiche(104)                    # sa fiche, même s'il n'existe plus
```

Ne passer que par ces fonctions : le jour où deux épées de même clé devront
vraiment différer (forge, arme unique), le numéro ira dans la sauvegarde sans
changer ceux qui les appellent.

Deux objets de même clé sont pareils pour le jeu : si l'un part, c'est le plus
ancien. À côté de la partie, et écrits avec elle : `sauvegarde_objets.json` (ceux
du joueur) et `sauvegarde_objets_finis.jsonl` (les autres). Les effacer ne coûte
aucun objet : ils reçoivent de nouveaux numéros, à partir du millier suivant. Une mort
qui fait tout perdre clôt les fiches (« perdu »), sauf celles du coffre.

```
python3 outils/lire_partie.py objet 104 <sauvegarde_objets.json ou dossier>
python3 outils/lire_partie.py objets <sauvegarde_objets.json ou dossier> [--sorte epee] [--lieu coffre] [--finis]
```

Test : `scripts/test_exemplaires.gd`.

## Déplacements fins (système `deplacements_fins`)

`player.gd` prend les réglages `fins_…` de `reglages.json` : rotation du héros et
du clavier, accroche au sol en descente, glissade contre un mur. Pour les jambes,
`animation_chevalier.gd` joue une seule foulée, à l'envers pour reculer, et
`bassin_course.gd` tourne le bassin vers la marche (`chevalier.deplacements_fins`
de `animations.json` ; il faut aussi `animations_vivantes`). Aucun fondu ne touche
la vitesse : seule la pose en a. `test_deplacements_fins.gd` le vérifie, et
`-- avant` le lance sans le système. Allumé sur la seule carte d'essai
(`systemes_reserves.json`) : une carte qui reprend ses réglages ne l'a pas d'office.

Tenir un arc ou viser est une pose où le bassin est de côté : `bassin_course.gd` tient
le dos comme dans cette pose, sauf pendant un saut, un dash ou un coup reçu.

## Rachat chez les marchands (système `rachat_marchand`)

`marchand.gd` garde les dernières ventes (`rachats_max` dans `marchand.json`),
communes aux marchands et écrites avec la sauvegarde. `reprendre` rend l'objet
au prix reçu. Ce qui s'empile et se vend d'affilée reste une seule ligne. La
liste repart de zéro avec la partie, à la mort. Allumé sur la seule carte d'essai.

## Tout vendre et protéger (système `tout_vendre`)

- `Marchand.a_vendre(sac)` dit ce que « Tout vendre » prendrait, `vendre_tout(sac)` le
  vend d'un coup. Restent dans le sac les objets protégés et les types d'objets de
  `tout_vendre_garde` (`marchand.json`). Un outil en main (la longue-vue), l'arme d'avant
  est dans le sac : `joueur.arme_en_attente()` la désigne, et elle reste aussi.
- `Marchand.blancs_a_vendre(sac, gardes)` ne prend que l'équipement blanc, et laisse un
  exemplaire de chaque clé de `gardes` : c'est le bouton de Gaspard sur Jeanzantest
  (système `vendre_les_blancs`, `fenetre_marchand.gd`).
- Dans `rachats`, les lignes d'une même grande vente portent le même `lot` : elles comptent
  pour une seule des `rachats_max` ventes, donc aucune ne pousse les autres dehors.
- La protection vaut pour une clé (`epee:rare:25`), pas pour un exemplaire :
  `Inventaire.est_protege(cle)` et `proteger(cle, oui)` du sac du joueur, les deux seules
  portes. La liste est écrite dans la partie (`joueur.proteges`). À la mort, elle ne garde
  que ce qui est au coffre personnel.

## La mort (systèmes `mort_animee` et `tout_perdu_a_la_mort`)

`retour_au_spawn.gd` joue la scène : chute, noir, « Tu es mort », retour au
départ. Durées : les `mort_*` de `reglages.json`. Avec `tout_perdu_a_la_mort`,
`Sauvegarde.perdre_la_partie(depart)` écrit une partie neuve dès la mort, puis
`recommencer()` recharge la carte derrière le noir. Avant de quitter la carte ou le
jeu, appeler `Sauvegarde.conclure()` : la mort en cours est payée (#260). Seuls
restent le coffre personnel et `Sauvegarde.compte` : ce qui doit survivre à la
mort va là. Allumé sur Jeanzantest, où `coffre_perdu_a_la_mort`
vide aussi le coffre et `compte`, sauf ce que nomme `COMPTE_GARDE` (le record des vagues) :
le signal `partie_finie` laisse le noter avant que la partie neuve s'écrive.
`niveaux_perdus_a_la_mort` et `equipement_perdu_a_la_mort`, plus doux, ne servent que si
`tout_perdu_a_la_mort` est éteint.

Carte d'essai et grand siège : `quete_refaite_a_la_mort`. Le héros se relève au château et garde
tout ; seule la quête en cours repart de sa première étape. `histoire/refaire_la_quete.gd` dit ce
qui revient en arrière (son en-tête) ; la place et les phrases sont dans `mort.json`.

- Au début de chaque quête, l'état de départ est retenu avec la partie (`Joueur.histoire.depart`).
- À la mort, `Sauvegarde.revenir_au_chateau()` écrit tout de suite la partie du réveil.
- Une étape qui prend quelque chose au héros le dit par `memoire().prendre("pain", 1)` (ou
  « pieces ») : il le retrouve si une mort lui fait refaire la quête.
- Un script de quête qui note un fait dans la mémoire du monde n'a rien à prévoir : ce qui est
  noté depuis le début de la quête s'efface avec elle.

## Habitants réalistes (système `habitants_realistes`, carte d'essai)

`apparences_habitants.json` donne à un habitant de `pnjs.json` un autre modèle et ses gestes ;
tout le reste de sa fiche ne bouge pas. Pour en habiller un de plus : une ligne dans ce fichier.

- **Gestes** : `repos`, et `parler` (facultatif), joué tant que sa fenêtre est ouverte. Si le
  modèle apporte un clip `Running_A`, il court avec ; sinon il prend celui de KayKit.
- **Au loin** : une maille `X` qui a sa version simple `X_loin` lui laisse la place à 15 m
  (`pnj_amical.gd`). La longue-vue montre toujours la vraie.
- **Lueur** (facultatif) : une petite lampe devant lui, sans ombre et éteinte au loin. La lanterne de
  Maëlle éclaire ainsi son visage.
- **Limites vérifiées** par `test_habitants_realistes.gd` : 33 000 triangles (40 000 pour
  Gaspard, voulu comme sur l'image choisie), 1,85 à 2,45 m, pieds
  au sol, un seul squelette ; la carte de jeu et Jeanzantest gardent les anciens modèles.
- **Licences** : pièce par pièce dans `assets/habitants/SOURCES.md`.
- Au journal, au chargement : `[habitant] Roland, maître d'armes sous son nouveau modèle, roland.glb`.

## Enchantements (système `enchantements`, carte d'essai)

Mélusine (`scenes/enchanteresse.tscn`) enchante une pièce portée. Règles dans
`enchantements.gd`, fenêtre dans `fenetre_enchanteresse.gd`, nombres dans
`bdd/data/enchantements.json`.

- **Dans la clé** : cinquième partie, `epee:rare:25:force:brulure`, ou
  `epee:commun:1::brulure` sans tendance. L'enchantement suit donc la pièce au sac, au
  coffre, au sol et dans la sauvegarde ; un nouveau remplace l'ancien. L'objet garde son
  numéro (`Exemplaires.transformer()`).
- **Armure, bijou, bouclier** : `points` × poids de l'emplacement × niveau, dans une des six
  caractéristiques. Rien n'est proposé tant que le système `caracteristiques` est éteint.
- **Arme** : un pouvoir, joué par `pouvoirs_arme.gd` quand un coup touche (`coup_porte`).
  Pour en ajouter un : une ligne dans la table, une fonction dans ce script. Un boss n'est
  jamais ralenti, et `test_enchanteresse.gd` mesure que son combat ne raccourcit pas de
  plus de 4 %.
- **Prix** : `part_du_prix` du prix d'achat de la pièce, et un équipement du sac, détruit.
  Un objet protégé ne se sacrifie pas, et rien ne se passe avant « Oui ».
- **Fenêtre** : à l'ouverture, la première pièce qu'il peut payer et le sacrifice le moins cher sont
  déjà choisis ; ce qui manque se lit sous le titre de sa colonne et à côté du bouton.
- Au journal : `[enchantement] Braise sur epee:rare:25#104 (arme), pour 2 or et bouclier`.

## Niveau du butin (système `butin_a_niveau`)

Un objet possédé se note par sa clé : `epee` (commun), `epee:rare`, `epee:rare:25`
(niveau 25 ; absent : niveau 1), et `epee:rare:25:force` avec les caractéristiques.
Un enchantement s'y ajoute à la fin.
Dégâts et armure = base × rareté ×
(1 + `gain_par_niveau_objet` × (niveau − 1)) ; le prix ne dépend pas du niveau.

Aucun objet ne dépasse le niveau maximum (`data/niveaux.json`) : `Butin.cle()`, qui
fabrique toutes les clés, s'y arrête, et `sauvegarde.gd` y ramène les objets d'une
ancienne partie sans en perdre un.

Pour donner au joueur un équipement qu'il trouve, une seule fonction :

```gdscript
var cle := Butin.creer_objet(joueur, "epee", "legendaire")  # joueur : l'autoload
joueur.inventaire.ramasser(cle)  # false si le sac est plein
```

Le niveau est celui du joueur. La rareté monte juste assez pour dépasser ce qu'il a de
mieux au même emplacement, porté, dans le sac ou au coffre personnel. Quand seul un légendaire y arriverait,
il ne l'obtient qu'avec la chance `chance_de_monter_en_legendaire` (`butin.json`, 0,1 :
une fois sur dix) ; sinon l'objet garde sa rareté. Système éteint : la clé simple.
Pour un objet promis d'avance (récompense au choix), `Butin.au_niveau()` donne le même
niveau sans toucher à la rareté.
L'appeler au moment de donner l'objet, pas avant : le joueur a pu s'améliorer.

Une arme au hasard : `Butin.tirer(Catalogue.reglages_butin()["armes"], rng)` donne son
`id` et sa `rarete`.

Avant `Butin.creer_objet`, la fouille passe par `Butin.trouvaille(joueur, trouve, rng)`,
qui choisit l'objet à donner (avec `Butin.piece_pour()`). Elle garde celui qui est tiré
s'il peut être meilleur que ce qu'a le joueur. Sinon, elle prend un objet pour l'emplacement le plus en
retard : un emplacement vide, puis celui où ce qu'il a de mieux est le plus loin du
légendaire de son niveau. À moins de 3 % d'écart, c'est le hasard. Un légendaire n'est
visé que si plus rien d'autre n'améliore. Une arme donnée ainsi est du style de l'arme en
main : arc ou arbalète, sinon épée, hache, dague ou bâton. Un équipement qui ne servirait
à rien n'est pas donné : à la place, une ligne de `tout_au_maximum` (`butin.json`, même
format que `pieces`), de l'argent ou une potion sur la carte d'essai. C'est le cas quand
tout est au maximum, et neuf fois sur dix quand seul un légendaire serait meilleur
(`chance_de_monter_en_legendaire`). Un progrès, même petit, reste un objet.
Liste vide : l'objet tiré, sans changer. Gaspard, Maëlle et les boutons de `F1` n'y passent pas.

Dans `categories` (`butin.json`) et `contenu` (`coffres.json`), une sorte peut avoir aussi un
`poids_sans_a_lancer` : il remplace son `poids` sur une carte où les objets à lancer
(système `objets_a_lancer`) sont éteints. La sorte `a_lancer` n'y est pas tirée.

Dans une table de butin (boss, gardiens), `{"liste": "armes", "poids": 4}` renvoie à cette
même liste : les six armes, autant de chaque, sans la recopier. `{"liste":
"equipements"}` : tout ce qui s'équipe sur la carte (`Catalogue.lister_equipements()`).
Une pièce ajoutée à `objets.json` y entre toute seule : chez son marchand, chez Maëlle et
dans les coffres de la carte d'essai, il n'y a aucune liste à compléter.

Les messages de butin (`butin_joueur.gd`, `message()`) : taille de l'écriture et nombre de
lignes au plus dans `reglages.json` (`messages_butin_taille`, `messages_butin_lignes`).

## Ce que vend le marchand (`marchand.json`)

- `stock` : une ligne est tirée au sort selon son `poids` (`taille_stock` tirages), ou en
  vente à chaque fois avec `"toujours": true` ; pour une `liste`, chacun de ses objets.
- `raretes_par_reputation` : une ligne de poids par palier, du premier au dernier. Vide :
  les chances de `raretes.json`, avec un peu plus de « peu commun » à chaque palier.
- `equipements` : à la place de l'équipement tiré au sort, `nombre` [min, max] objets de
  `stock`, tous différents, d'une seule `rarete` et à un seul `prix`, en cuivre (10000 pour
  1 or). Les potions ne changent pas, ni ce que le marchand donne pour un objet vendu.
  Vide : éteint. Allumé sur Jeanzantest : 2 ou 3 objets verts à 3 or.
- `legendaires` : un objet de cette liste, légendaire, à chaque nouveau stock. Vide partout.
- `prix_par_niveau` : ce que chaque niveau de l'objet ajoute au prix d'achat. Le prix de
  revente ne suit pas le niveau.
- Avec `butin_a_niveau`, ce qui s'équipe est au niveau du joueur à chaque visite.
- `au_moins` : ce qu'un étal brûlé garde à coup sûr, `{objet: nombre}`. Vide : éteint.
- Le stock change à chaque quête rendue, à chaque quête de l'histoire finie et entre deux des
  dix vagues. Un étal rebâti est de nouveau plein. Augmenter `edition` le refait aussi dans les
  parties déjà commencées.
- `rayons` (système `trois_marchands`, carte d'essai) : qui vend quoi. Le stock reste un
  seul, tiré d'un coup ; `marchand.articles_de(id_pnj)` en donne la part d'un personnage.
  Pour chaque PNJ, une liste d'emplacements (`arme`, `bouclier`...), `equipement` (tout ce
  qui s'équipe) ou `tout`. Le premier de la liste qui veut l'objet est le seul à le
  vendre : garder `tout` en dernier. Tous achètent tout, et les rachats sont communs.
- `qualites_par_piece` (système `deux_qualites`, éteint partout) : `{"arme": 2, "bouclier": 2}` met en vente chaque arme et chaque bouclier en deux qualités
  qui se suivent, sans dépasser ce que la réputation permet. Rien d'écrit pour un emplacement : une seule.
- `toujours` : ce que Gaspard a à chaque visite, si le système nommé est allumé. C'est là
  qu'on retrouve une hache de bûcheron ou une pioche perdue.

## La fenêtre du marchand (système `boutique_a_onglets`)

`fenetre_marchand.gd` fait le commerce : acheter, vendre, racheter, noter au journal.
C'est la fenêtre de la carte de jeu. Sur la carte d'essai, `main.gd` donne au même nœud
`boutique_onglets.gd`, qui en hérite et ne change que la présentation. La liste « Acheter »
(`rayon_marchand.gd`) et les récompenses de Maëlle (`choix_recompense.gd`) héritent toutes
deux de `liste_par_emplacement.gd` : colonnes, pièce portée en face, lignes, fond plein. Un
changement là vaut pour les deux fenêtres.

Après une vente ou un achat, seules les lignes et les cases qui changent sont refaites
(`montrer()`, `_montrer_rachats()`, `afficher()` de `grille_sac.gd`). Tout recréer figeait
le jeu près d'une demi-seconde. `test_boutique_onglets.gd` le vérifie, coffre compris.

## Seize emplacements d'équipement (système `equipement_16`)

Les emplacements sont dans `data/emplacements.json` : nom, sorte d'objet acceptée
(`accepte`), colonne du profil, et au besoin `systeme` (les douze nouveaux n'existent
que si `equipement_16` est allumé) et `pieces_du_modele` (parties du chevalier
montrées quand l'emplacement est occupé). Un objet désigne une sorte (`"emplacement":
"anneau"`) ; deux emplacements l'acceptent, `anneau_1` et `anneau_2`.

- `Joueur.equiper("anneau", cle)` remplit l'emplacement libre, sinon remplace le moins
  bon. `Joueur.equiper("anneau_2", cle)` vise celui-là.
- `pv_max` et `mana_max` (`objets.json`) s'ajoutent aux maximums, avec la rareté et le
  niveau de l'objet. Ils ne sont pas sauvegardés : `personnage.gd` les recompte. En
  mettant ou en enlevant un objet, la vie et la mana gardent leur part du maximum.
- `effet` (`objets.json`) fait d'un consommable une potion à effet : `duree_s`, `nom` (sous l'icône), puis
  `vitesse`, `degats`, `degats_recus` (des multiplicateurs) ou `pv_part_par_s`. Aucun code à changer pour une
  potion de plus. Les effets ne sont pas sauvegardés, et la mort les arrête (`effets_potions.gd`). Un seul à la
  fois avec le système `une_potion_a_la_fois` : le nouveau remplace l'ancien.
- Un coup qui prend une part de la vie part de `pv_max_sans_equipement()` : sinon un
  bijou de vie ne protégerait de rien.
- Un emplacement ne mélange pas armure et vie : `Butin.force` y compare les objets.
- Tant qu'un emplacement est vide, la protection trouvée est pour lui
  (`Butin.piece_pour`).
- Système éteint, ce qui est porté aux emplacements en plus reste dans la sauvegarde,
  sans effet.

Sur la carte d'essai, un point d'armure vaut 0,2 % et non 2 % : l'armure des trois
pièces d'avant (36 % en commun) est répartie entre dix.

## Le corps du héros (`heros_visible.gd`, `heros.json`)

Le système `heros_rodeur` montre le rôdeur à la place du chevalier. Il est réservé
à la carte d'essai (`systemes_reserves.json`) : une carte qui reprend ses réglages
garde son propre héros. Éteint (`F1`), rien ne touche au chevalier. Le corps est
décrit dans `heros.json` ; ses os portent les noms de KayKit (`hips`, `hand.r`...).

Le chevalier (`Knight`) reste le pilote : il joue tous les clips et porte les
points d'accroche, sans être dessiné. `RetargetModifier3D` (Godot) recopie ses
poses, puis `heros_visible.gd` pose le corps au sol et ramène `handslot.l`,
`handslot.r`, `chest` et `head` dessus. Donc :

- une nouvelle animation, ou un `SkeletonModifier3D` de plus sur le chevalier, est
  suivie sans rien faire ;
- une arme s'accroche comme avant, avec un `BoneAttachment3D` sur le chevalier ;
- pour lire où est une main ou la tête : `HerosVisible.pose(squelette, os)`.

| Clé de `heros.json` | Effet |
|---|---|
| `modele` | le fichier du corps |
| `echelle` | taille du corps (1,19 : 2,15 m de haut) |
| `echelle_objets` | taille de ce qu'il porte, par rapport au chevalier |
| `echelle_tete` | rapproche les étoiles de l'étourdissement de la tête |
| `portee_outils` | il se place plus près du tronc que le chevalier (part de `distance_au_tronc`) |
| `prises` (à la racine, pour tous les corps) | comment il tient ce qu'il a en main droite, si ce n'est pas comme le chevalier. Clé : le nom de l'outil, ou celui du modèle de l'arme (`hache` vaut aussi pour `hache_neant`) |
| `prises` : `repos`, `visee`, `sort` | sa pose quand l'arme est portée, en joue, ou quand il lance un sort. `main` : place de la main depuis l'épaule droite (m : gauche, haut, avant). `vers` : où pointe le manche. `balance` : part du balancement du bras qui reste (0 à 1) |
| `prises` : `gauche`, `paume` | place de la main gauche sur l'arme, depuis la droite (m, axes du modèle), et vers où se tourne son creux (Y : vers le haut, pour soutenir) |
| `prises` : `debout`, `garde` | pour un bouclier : il reste droit le long du buste ; en garde, `main` est la place de la main gauche depuis l'épaule gauche, `face` vers où il regarde |
| `prises` : `dos`, `garde` / `baisse` | pour un grand bouclier : son écart avec la place des autres dans le dos (m), et de combien il descend sous la main quand il pare (m) |
| `prises` : `dos_avec` | le même écart, pour une arme en particulier : avec l'arbalète, il se penche pour viser |
| `prises` : `au_creux` | pour ce qui n'a ni poignée ni sangle (le livre) : sa place dans la main gauche (`place` en mètres, `degres`) |
| `prises` : `penche` | il se penche pour frapper |
| `pierres` (à la racine) | la pierre qui luit au bout d'une arme (`pierre_du_baton.gd`), par nom de modèle : sa force au repos, au plus fort de son battement et pendant un sort (`lueur`, `lampe`), sa couleur, sa portée |
| `penche_max` | de combien il baisse la main en se penchant, au plus (m) |
| `bouclier_au_dos` | place du bouclier rangé, quelle que soit l'arme : `place` en mètres depuis le buste (côté, haut, arrière négatif), `degres` |
| `avance_bouclier` | le bouclier est tenu devant l'avant-bras, à cette distance (m) |
| `paume` | place du manche : vers les doigts, puis vers le creux de la main |
| `doigts_degres` | pli des doigts, main pleine ou vide |
| `appuis` | par os, distance jusqu'au bord du corps : il ne flotte ni ne s'enfonce |
| `arme_au_dos` | où une arme rangée touche le dos (m, depuis le buste) ; sans elle, comme le chevalier |
| `cape` | os de la cape et réglages de ses ressorts (`raideur`, `freinage`, `poids`), `corps` : ce qu'elle ne traverse pas, `dos` : comment un objet rangé la retient (`cape_heros.gd`) |

Deux corps au choix : `rodeur`, et celui que nomme la clé `realiste` quand le système
`heros_realiste` est allumé (carte d'essai seulement).

## Passer une scène (`passer_la_scene.gd`, `passer_les_scenes.json`, système `passer_les_scenes`)

Maintenir Espace une seconde pendant une scène joue sa fin très vite, derrière un voile
noir : tout finit où la scène l'aurait laissé. Le héros et les ennemis sont arrêtés pendant
ce temps. Une nouvelle scène : appeler `proposer(self)` dans `_ready()`, `fin(self)` à la
fin, et écrire `scene_a_passer()`, qui rend son nom tant qu'elle se joue. Ce qui se pare ou
s'esquive n'est pas une scène : ne pas le rendre passable.

## Le planeur (`planeur.gd`, `planeur.json`, système `planeur`)

Seulement ce que l'on voit du vol plané ; vitesses, chute et piqué restent dans
`vol.json`. La pose n'est pas un clip : c'est un angle par os, compté depuis les
bras en croix, `[vers l'avant, vers l'intérieur]`. Elle va donc à tous les corps
du héros, et l'aile se place d'elle-même entre ses deux mains.

| Clé de `planeur.json` | Effet |
|---|---|
| `vol` | remplace ces valeurs de `vol.json` : corps à 80°, 130° en plein piqué |
| `inclinaison_mains_libres` | le corps quand il se bat en vol, l'aile dans le dos |
| `inclinaison_pose`, `hauteur_pose` | sous cette hauteur (m), il se relève jusqu'à cet angle |
| `centre_du_corps` | hauteur du point autour duquel il se couche (m) |
| `nez_releve_max` | l'aile ne se cabre pas plus que cet angle |
| `attache_dos` | où l'aile se fixe au dos, depuis le buste : vers le haut, vers l'arrière (m) |
| `secondes_prise` | temps pour lâcher ou reprendre la barre |
| `pose`, `battement` | les angles, et les jambes qui bougent dans le vent |

La forme de l'aile est dans `outils/fabriquer_planeur.py`, qui réécrit
`assets/planeur/planeur.glb`.

## L'œuf de dragon (`oeuf_dragon.json`)

`oeuf_de_la_carte.gd` suit l'œuf, de la chute du dragon volant à l'éclosion ;
`dragon_allie.gd` est le dragon qui en sort. L'étape (`porte`, `couve`, `petit`, `grand`)
et le temps qui reste sont dans la partie (`joueur.gd`, `dragon`). Dans `oeuf_dragon.json` :

- `oeuf` : le temps devant le feu, la distance pour agir, le modèle
  (fabriqué par nous), sa hauteur et sa `lueur`, froid puis brûlant ;
- `feux` : où sont les feux de camp ;
- `grandit` : le temps, et l'envergure au début et à la fin ;
- `modele` : la scène, son envergure et la hauteur du corps à l'échelle 1, l'os de la gueule, et
  ses `gestes` (clip, vitesse) : `vol`, et `repos` s'il sait se tenir au sol (il se pose alors
  quand le héros s'arrête) ;
- `suit` : sa place à côté du héros ;
- `monte` : vitesses, plafond, distance gardée avec les îles fermées, place du héros ;
- `souffle` : sa part des dégâts du héros, son attente, sa portée.

En selle, `vol_plane.gd` est dans l'état `MONTURE` : c'est la monture qui déplace le héros
(`conduire`), et `combat_joueur.gd` lui passe toutes les touches de sorts (`attaquer`).
Une autre monture n'a qu'à répondre à ces fonctions et appeler `enfourcher(self)`.

## Piloter au regard, dash en vol (`vol_combat_vif.gd`, bloc `vif` de `vol.json`, système `vol_combat_vif`)

Carte d'essai seulement, planeur et vol de combat. Le dash en vol est celui de
`capacites.json` : même distance, même attente, même coût. Angles en degrés depuis
l'horizon. Le planeur garde ses vitesses, au début de `vol.json`.

| Clé de `vif` | Effet |
|---|---|
| `zone_planeur`, `zone_combat` | `pique` (vers le bas) et `montee` (vers le haut) : où ils commencent, avec entre les deux la zone neutre ; `…_plein` : où ils donnent toute leur vitesse |
| `facteur_avance`, `facteur_freine`, `chute_avance` | ce que « avancer » et « reculer » font à la vitesse, et ce qu'aller plus vite coûte au planeur (m/s) |
| `part_descendre` | la touche « descendre » vaut cette part d'un plein piqué |
| `chute_pique`, `montee_max`, `vitesse_max` | en combat, les plus grandes vitesses vers le bas, vers le haut et à plat (m/s) |
| `part_regagnee` | en combat, part de la hauteur piquée que l'on remonte en dépensant cette vitesse |
| `reactivite`, `frein`, `ralentissement` | prise du piqué, puis perte de vitesse en freinant et sans piquer (m/s par seconde) |
| `vue_pique_degres` | de combien la vue s'ouvre à pleine vitesse |
| `penche_pique_degres`, `penche_montee_degres` | en combat, le corps suit la trajectoire |
| `penche_dash_degres`, `roulis_dash_degres`, `onde_dash_m` | le corps se couche du côté du dash ; de combien les filets d'air ondulent (m) |
| `rappel_s` | en combat, durée du rappel des touches |
| `sans_elan`, `plus_de_montee`, `explications_par_vol` | ce qu'on dit quand « sauter » ne peut pas faire monter, et combien de fois par vol |
| `double_appui` | fermer la voile du planeur : durée d'un appui bref, délai du second, calme demandé avant |

## Les cartes du héros (`ameliorations.json`, système `ameliorations`)

Une ligne par carte. `agit_sur` dit ce qu'elle change (les noms sont en tête de `styles.gd`).

- `multiplie` : l'effet en blanc, 1.12 pour +12 %. Les autres couleurs multiplient l'écart
  par le `multiplicateur` de `raretes.json`, au pour cent près.
- `valeurs` : pour une carte qui ajoute, ses cinq effets, de commun à légendaire.
- `limite` : ce que toutes ses prises réunies ne dépassent jamais. Une seule prise
  légendaire doit rester en dessous (`test_cartes_couleurs.gd`).
- `maximum` : nombre de prises à la fois ; `par_partie` : combien de fois elle peut servir.
- `rarete_fixe` : toujours cette couleur, avec l'effet de base. `poids` : 1 par défaut.
- `chance` : sa propre chance de sortir, un nombre ou `"orange"`.
- `style` et `sorts` : sa classe, et les sorts sans lesquels elle dort.
- `seulement_eveillee` : jamais tirée tant qu'elle dort. Déjà dans un choix en attente,
  elle y reste, comme les autres.

Les chances de couleur et le prix de la relance sont dans `styles.json` (`cartes`).

## Couper du bois (`bucheron.gd`, `arbres.gd`, `bois.json`)

Clic droit bref sur un tronc avec la hache de bûcheron dans le sac. Portée,
nombre de coups, bûches selon la taille (petit, moyen, grand), chute, fumée et repousse se règlent
dans `data/bois.json`, comme ce qu'il reste de l'arbre avant le dernier coup
(`reste_avant_chute`, il rapetisse à chaque coup ; `pierre.json` a le sien) et le geste : `delai_impact`, `distance_au_tronc` et
`profil_degres` vont avec son `animation`, à revoir ensemble
(`test_armes_en_main.gd` vérifie que la lame entre dans le tronc). Le prix de la
bûche (en cuivre) est sa `valeur` dans `objets.json` ; sur la carte d'essai, elle et sa pile (`pile_max`) sont dans `essai/objets.json`. Tout accès aux arbres passe par `arbres.gd`. Les arbres coupés
ne sont pas sauvegardés (le bois, si). Valeurs provisoires. Système `bois` :
allumé sur la seule carte d’essai (`data/essai/systemes.json`).

## Miner les gros rochers (`mineur.gd`, `pierre.json`, `scenes/essais/rochers.tscn`)

`mineur.gd` hérite de `bucheron.gd` : mêmes clic, refus, coups, sac plein, carte
des chemins et retour. `data/pierre.json` a les mêmes réglages que `bois.json`,
plus `debut_du_geste` et `vitesse_geste` (le clip `Pickaxing` de KayKit contient
deux coups, on en joue un), `fente`, `ouverture_degres` et `gravats`.
`distance_au_tronc` va du héros à la pierre. Un seul outil sert à la fois (groupe
`metiers`). Système `pierre`, sur la seule carte d'essai.

Un rocher est un `StaticBody3D` dont le nom commence par « Rocher », avec un
dessin `Mesh`, une `Collision` convexe et le calque du décor : il arrête les tirs
des deux camps, la caméra et les ennemis. Pour en ajouter un, en copier un autre
dans la scène ; `test_pioche.gd` vérifie qu'il ne gêne rien (passage du futur
train, ronde de Cethiel, postes d'ennemis, tour à pied). Les petits cailloux du
décor ne se minent pas : sur la carte d'essai on leur passe dessus. Les rochers
minés ne sont pas sauvegardés (les pierres, si).

## Les métiers (`metiers.gd`, `equarrisseur.gd`, `forgeron.gd`, `metiers.json`)

Système `metiers`, sur la seule carte d'essai. `metier_sur_place.gd` est la base des deux : rester
en place, s'arrêter si on bouge ou si on est touché, sans rien perdre. Le travail va tout seul au bout
(`geste_travail.gd`, `travail` : `coups` et `duree_s`), un panneau le dessine. **Aucun moment à saisir** :
l'intérêt vient des choix.

**Équarrisseur** — un corps se dépèce une fois, après la fouille, puis le joueur garde **une seule part**
(`panneau_choix_os.gd`). Une seule part possible : elle vient sans question.

| Clé | Sens |
|---|---|
| `facons` | façon de tuer → `matiere`, `dit` (écrit au-dessus du corps), `coups` (sorts sans `element` qui comptent aussi). L'élément du sort passe avant l'étourdissement |
| `rangs` | `points` pour l'atteindre, `quantite` d'os rares par corps |
| `os_longs_en_plus` | les os longs, toujours possibles : `quantite` du rang, plus ce nombre |
| `unique` | la part en plus à choisir pour ces familles, rangs et groupes |
| `points_par_corps` | points de métier |

**Forgeron** — `recettes` : `de` et `vers` (raretés), `par` (la matière, quand deux conviennent), `rang`
demandé, `matieres`, `points` gagnés. Plusieurs recettes pour une même pièce : le joueur choisit la qualité
visée, et la fenêtre annonce le résultat. Une recette de même couleur ne sert qu'à remettre la pièce au
niveau du héros. La forge réussit toujours. La clé de la pièce garde sa tendance et son enchantement.
`enclume.decor` est le nom d'une enclume du décor ; si la carte n'en a pas, le jeu pose la sienne à `place`.

Les points sont dans `Sauvegarde.compte["metiers"]` : la mort ne les efface pas. Les matières sont
des objets de type `materiau`, que « Tout vendre » laisse dans le sac. Un corps à dépecer reste `corps_reste_s`.

Le clic : `butin_joueur.gd` (`premier_sous`) répond `DEPOUILLE` quand rien d'autre n'est visé. Les corps du
combat final (groupe `hors_carte`) ne se dépècent pas.

## Qualités des outils (`outils.gd`, `qualites_outils.json`)

Système `outils_qualite`, sur la seule carte d'essai. La pioche et la hache de
bûcheron ont cinq qualités : pierre, cuivre, fer, or, cristal. Ce ne sont pas des
raretés d'équipement : autres noms, autres couleurs, pas de niveau, et
`Catalogue.lister_raretes()` ne les donne pas.

- Clé : `pioche` (pierre, la première), `pioche:cuivre`… Une partie d'avant garde
  donc ses outils. `Catalogue.obtenir_objet` et `obtenir_rarete` les connaissent.
- `vitesse` divise le temps entre le clic et le dernier coup : moins de coups, et un
  geste presque à la même vitesse (`_regler_le_rythme` dans `bucheron.gd`).
- Le meilleur du sac sert tout seul (`Outils.meilleur`).
- Gaspard : `marchand_par_reputation`, une ligne par palier. Il ne reprend un outil
  que s'il en reste un aussi bon dans le sac.
- Trouvés : `chance_sur_un_corps` et `chance_dans_un_coffre`, tirées à part du butin.
  L'outil tombe par terre, en plus, et il est toujours meilleur que ceux du sac.
- Un outil de plus : une ligne dans `outils` (son système, puis son identifiant), avec
  `"type": "outil"` dans `objets.json`.

## Construire une maison (`construction.gd`, `plan_maison.gd`, `maison.gd`, `construction.json`)

- `couts` : ce que prend chaque pièce, `{"objet": nombre}`. Reprendre une pièce rend tout.
- `zones_interdites` : des rectangles du sol, `x` et `z` de début et de fin. `nom` finit
  la phrase « Trop près … ».
- `portee`, `pieces_max`, `marche` (hauteur du plancher), `denivele_max` (pente sous une
  case), `loin_des_ennemis`, `loin_des_pnj` : en mètres, sauf le nombre de pièces.

Le monde est quadrillé en cases de 2,67 m, toujours les mêmes. Un sol ou un toit remplit
une case, un mur ou une porte est sur un bord. Pour une nouvelle pièce : l'ajouter à
`PIECES` et à `refus()` dans `plan_maison.gd`, à `MODELES`, `_ready()` et `_boites()` dans `maison.gd`,
à `NOMS` dans `bandeau_construction.gd`, et lui donner un coût.

`attaque` sert au système `maison_attaquee` (`maison_attaquee.gd`, réservé à la carte
d'essai). Allumé, une pièce close n'est plus un abri : les ennemis la cassent pour atteindre
le héros. Un boss, lui, renonce toujours.

- `tient_s` : temps qu'un ennemi seul met à casser une porte ou un mur. À deux, moitié moins.
- `se_refait_s` : une pièce abîmée se remet seule après ce temps sans coup. Tombée, elle est
  perdue avec ses matériaux, et le toit qui ne tient plus avec elle.
- `detour_m` : ils préfèrent la porte au mur, et un trou aux deux, s'il rallonge leur chemin
  de moins que ça. Une porte ouverte ne les arrête pas.
- `charge_heros_m` : une charge d'éléphant casse une pièce d'un coup, si le héros est à moins
  que ça. Loin de lui, rien ne se casse.

Système `lit_et_coffre` (réservé à la carte d'essai) : deux pièces de plus, une de
chaque par maison, posées sur un sol (`MEUBLES` dans `plan_maison.gd` et `maison.gd`).

- `lit` (`lit_de_maison.gd`) : après une mort, on repart d'à côté, sauf si la place est prise.
- `coffre` : le même contenu que le coffre du château. Avec `maison_attaquee`, il a une vie
  (`garde_du_coffre.gd`, réglages dans `attaque.coffre`). `part` : combien d'ennemis entrés
  s'en prennent à lui plutôt qu'au héros, ici un sur deux. `heros_m` : le héros plus loin que
  ça, ils le laissent. `mission` : voir `missions.json`. Détruit, il ne perd rien : on le
  reconstruit et tout y est encore. Celui du château n'est jamais touché.

Système `meubles_maison` (réservé à la carte d'essai) : `armoire` (dos à un mur, elle s'y met seule),
`brasero` et `lustre` (sous un toit), dans `scenes/meubles/`. `meubles_max` : combien de chaque, pour
les lumières. Un mur ou un toit cassé emporte ce qui tenait à lui.

La maison est dans `compte["maison"]` de la sauvegarde, à part de la partie : elle reste
après la mort, et quand le système est éteint. Système `construction`, sur la seule carte
d'essai.

## Longue-vue de MJ (`longue_vue.gd`, `vol_mj.gd`, `longue_vue.json`, système `longue_vue`)

**Qui a laquelle** : `fournis` donne « longue_vue ». Le maître du jeu reçoit la divine, chaque
joueur la simple (`longue_vue_commune`) : `Joueur.sa_longue_vue()`, d'après `maitre_du_jeu.gd`.
Une seule, comptée dans le sac, portée, au sol et au coffre ; plus nulle part, elle revient à
l'ouverture de la carte, ou dès l'appui sur V, qui la reprend aussi au coffre
(`_rappeler_la_longue_vue()`) ; sac plein, elle va à sa place dans le profil. Un joueur ne peut ni la
vendre, ni la jeter, ni en racheter une. Une divine dans une partie de joueur en est retirée à
la lecture (`sauvegarde.gd`). Journal : `[longue_vue] au départ : …`, `[longue_vue] divine refusée…`.
Jeanzantest n'a ni l'une ni l'autre.

Un objet de type `outil` à l'emplacement `arme`, donné une fois par partie
(`fournis` dans `butin.json`), donc aussi à la partie neuve qui suit une mort. Il ne
se vend pas et n'est dans aucune table de butin. Avec lui, ni coup ni sort.

`joueur.gd` retient l'arme qu'il remplace (`personnage.arme_rangee`, sauvegardée) :
`reprendre_l_arme()` la remet en main. `personnage.arme_de_combat()` est l'arme qui
compte pour la force du joueur ; la longue-vue n'y change rien.

- `vol_mj.gd` : le vol. Longue-vue en main, on marche et on saute normalement ;
  « sauter » tenu `appui_envol` secondes décolle. Tout se traverse sauf le terrain
  (calque `SOL`), mais en descendant on se pose sur le premier sol : île, pont, toit.
  Les ennemis croient le joueur mort et rien ne le blesse, jusqu'au retour au sol.
- `camera_rig.gd` : longue-vue en main, la souris fait comme avec une arme, curseur
  visible. En vol, le clic gauche maintenu tourne aussi le héros
  (`gauche_tourne_le_heros`). Le curseur ne se cache que pendant la visée (`vue_libre`).
- `longue_vue.gd` : un clic droit plus court que `attente_visee` est rendu au jeu, au
  point du curseur (sans rien à cet endroit : le corps à portée le plus proche est
  fouillé). Tenu : la visée, avec une deuxième caméra ; le jeu garde la sienne. Le jeu
  entier est en pause, comme pendant la saisie du terminal, et reprend au relâchement
  (ou à la fin de la remarque, si elle dure plus longtemps). `bulle_ennemis.gd` (`montrer_autour()`) fait quand même apparaître,
  immobiles, les ennemis du point visé. `duree_visee` : le temps d'y aller et d'en
  revenir. `crans_au_depart` : le zoom de la première visée ; il est ensuite gardé. Le
  zoom multiplie la taille à l'écran : l'angle se ferme jusqu'à 1 degré, puis la
  caméra avance vers le point visé ; dans l'autre sens elle recule et s'élève.
  `noms` associe un bout de nom de nœud au nom affiché.
  À l'ouverture, la carte est relevée peu à peu pour nommer ce que touche le point rouge :
  `releve_ms_par_image`, le temps que ce travail prend au plus sur chaque image.

Le clic gauche ouvre la saisie du terminal ; Échap n'envoie rien. Pendant la visée,
chaque message du terminal reçoit `point_vise` (x, y, z),
`objet_vise` (nom et chemin du nœud), `position_camera` et `zoom`.

Allumé sur la seule carte d'essai. Valeurs provisoires (#243).

Une carte peut poser certains ennemis ailleurs : `deplacements_ennemis.json`
(vide) et sa différence dans `essai/`. Sur la carte d'essai, cela dégage la porte
et les murs du château. Les deux fichiers sont écrits par
`outils/deplacer_ennemis.gd`, à relancer après `placer_ennemis.gd` (les noms
`PosteNNN` suivent l'ordre de `postes_ennemis.json`).

Une carte peut aussi grossir les groupes : `renforts_ennemis.json` (vide) et sa
différence dans `jeanzantest/`, écrits par `outils/renforcer_les_groupes.gd`, à
relancer en dernier.
