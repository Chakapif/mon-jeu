# Le nouveau début de Jeanzantest : à vérifier avant la fusion

Les tests tournent sans image : personne n'a encore vu ce début à l'écran.

## À regarder en jeu, sur Jeanzantest

- [ ] Les trois équipements au départ : l'arme couchée, sa tenue derrière (une image, elle n'a pas de modèle), le nom du style au-dessus.
- [ ] On comprend tout seul qu'il faut en prendre un, et lequel F va prendre quand on est entre deux.
- [ ] À gauche, « Avant le combat : Choisis ton équipement : un seul, là où tu t'es réveillé », et « F : choisir » sur les objets : assez clair ?
  Rien n'empêche encore de parler à Luthien d'abord. Dans ce cas, la ligne revient après la vague.
- [ ] L'info-bulle de la cuirasse, dans le sac et chez Gaspard : « (sauf les gardiens des quatre coins) », sans déborder.
- [ ] Le message « Te voilà chevalier : cinq sorts, touches 1 à 5 », sans rien d'autre par-dessus.
- [ ] Une partie déjà commencée se rouvre comme avant.
- [ ] Après la vague 1, la colonne dorée de la Rivière : la voit-on depuis la cour du château et depuis la porte, de jour, à 200 m ?
  Elle s'efface à moins de 24 m, pour ne pas couvrir le combat.
- [ ] La flèche dorée au bord de l'écran et le crâne doré au bord de la minimap : clairs, sans gêner le combat.
- [ ] Les deux lignes à gauche : « La Rivière, au nord-est : l'Ogre des cimes », puis le temps avant la vague 2.
- [ ] La vague 2 part seule après deux minutes : est-ce clair, ou est-ce une surprise ? Seul le temps affiché à gauche prévient.
- [ ] Au retour auprès de Luthien : sa phrase sur les cadeaux gardés, puis deux armes et deux questions l'une après l'autre.

### Le combat contre l'Ogre des cimes (`/epreuve 1` y mène tout de suite)

- [ ] Comprend-on tout seul qu'il faut attirer les squelettes sous sa massue ? Ils se figent sous des étoiles 0,8 s avant le coup.
- [ ] La massue touche-t-elle le sol au moment du coup, et reste-t-elle bien plantée dans le sol pendant les 3 s ?
- [ ] « Massue coincée ! » en doré au-dessus de lui : lisible, sans cacher sa barre de vie ni le nombre de ses dégâts.
- [ ] La sortie de la zone : un cercle de squelettes empêche-t-il de sortir à temps, avec chaque tenue ?
- [ ] La terre rougit à dix endroits 1,5 s avant les renforts : assez visible au milieu du combat ?
- [ ] Sous la moitié de sa vie, il frappe toutes les 2,2 s : dur, ou trop dur ?
- [ ] Le héros fuit au-delà de 22 m du centre : l'Ogre et sa foule rentrent, sans rester bloqués contre un arbre ou une berge.
- [ ] Quand c'est l'Ogre qui écrase dix squelettes, « COUP DE FOULE » ne s'écrit pas et le record ne bouge pas : est-ce ce qu'on veut ?

### Le saut de l'Ogre, dans son coin (`/epreuve 1 moitie` : déjà sous la moitié de sa vie)

- [ ] Le signal, une demi-seconde : un « ! » sur l'Ogre, un sur le héros, tout son corps qui s'éclaire, un cri. Le voit-on en pleine foule ?
- [ ] « ! » doré au-dessus de la moitié de sa vie, rouge en dessous : comprend-on que le rouge prend la moitié de la vie ?
- [ ] 0,9 s pour répondre en tout, le signal puis le vol : trop court, ou trop long ?
- [ ] Comprend-on tout seul que c'est la touche 3 ? Rien ne le dit pendant le combat, ni quand on est sonné sans mourir. À l'écran de fin,
  les deux phrases de Luthien sur le saut le disent, mais elles ne sortent que 6 fois sur 10, jamais sur un record ni avant la vague 1.
- [ ] Le geste : il s'accroupit, saute, retombe accroupi, puis « Sonné ! » avec des étoiles pendant 3 s.
- [ ] La carte « Géant » garde sa réduction, même sur ce saut. Est-ce voulu ?
- [ ] Tirer de l'extérieur du coin (plus de 22 m du centre) : il saute jusqu'au héros dans les 6 s qui suivent un coup reçu, puis il
  rentre. Un bond de 30 ou 40 m : est-ce clair, ou trop surprenant ? Qui s'éloigne sans le frapper ne risque rien.
- [ ] La touche 5 pressée pendant un tir de l'elfe compte : le saut est arrêté, et l'esquive part juste après. Cela se comprend-il ?
  Le test presse la touche 1 une fois. La touche 1 gardée enfoncée à l'arc, puis la 3 ou la 5 au cri : pas encore essayé.
- [ ] Le héros rentre derrière la herse baissée pendant le signal : le saut s'arrête là, même en l'air, et l'Ogre retombe dehors.

Mesuré avec l'ancienne massue (32 %), par un robot qui évitait toujours la massue et ne ratait que le saut. Tenue blanche, niveau 2, six
combats par ligne (deux par tenue), réponse 0,3 s après le signal :

| Le robot | Sauts évités par la touche 3 | Arrêtés par la touche 5 | Reçus | Combats gagnés | Durée des combats gagnés |
|---|---|---|---|---|---|
| garde sa touche 3 pour le saut et répond toujours | 26 | 0 | 0 | 6 sur 6 | 50 à 77 s |
| garde sa touche 3, rate un signal sur deux | 14 | 1 | 10 | 5 sur 6 | 54 à 93 s |
| se sert de sa touche 3 dès qu'elle est prête | 6 | 4 | 17 | 4 sur 6 | 62 à 98 s |
| ne répond jamais | 0 | 3 | 22 | 3 sur 6 | 87 à 126 s |

- [ ] À voir en jouant : qui répond à tous les sauts ne trouve pas l'Ogre plus dur, chaque saut évité lui donne 3 s pour frapper.
  S'il est encore trop facile pour elle : `signal_s` à 0,3 dans `scripts/bdd/data/epreuves.json`, soit 0,7 s pour répondre (pas mesuré).

La massue prend 18 % de la vie, avant armure, au lieu de 32 %. À LUI DIRE avant l'essai : c'est un chiffre de la fiche validée.
Mesuré par un robot qui rate un signal sur deux, massue comme saut, tenue et arme blanches, trois combats par case. Le chevalier se bat
au corps à corps, les deux autres reculent en tirant :

| Tenue | Niveau 2, une carte : gagnés | Durée | Niveau 7, six cartes : gagnés | Durée |
|---|---|---|---|---|
| Chevalier | 2 sur 3 | 39 à 55 s | 1 sur 3 | 36 à 55 s |
| Elfe | 1 sur 3 | 114 à 129 s | 2 sur 3 | 94 à 114 s |
| Magicien | 1 sur 3 | 76 à 120 s | 1 sur 3 | 74 à 114 s |

De l'extérieur du coin, niveau 7, six cartes, sans jamais répondre : l'elfe gagne 1 combat sur 2 et le magicien 2 sur 2, en 119 à 134 s,
avec 0 à 50 % de vie au plus bas. Avant, l'elfe y gagnait sans danger (91 à 100 % de vie).

- [ ] Tirer de l'extérieur reste un peu plus sûr : la foule n'y vient pas et la massue presque jamais. Assez dur ?
- [ ] Une arme violette rend l'Ogre bien plus facile : l'elfe et le magicien gagnent alors sans répondre (mesuré avant ces corrections).
  Sa vie suit le niveau, jamais l'arme : c'est dans la fiche validée.

### L'Ogre pas battu à temps (`/epreuve 1 depart` y mène tout de suite)

- [ ] 30 s après la vague 2, il disparaît de son coin dans la poussière, même en plein combat, et les siens tombent. Seule la phrase
  « L'Ogre des cimes perd patience : il marche sur le château ! » le dit. Rien ne prévient avant : est-ce injuste quand il était presque mort ?
- [ ] Ses squelettes qui tombent à ce moment-là rapportent leur expérience, comme quand il est battu. Est-ce voulu ?
- [ ] À gauche : « L'Ogre des cimes marche sur le château ». Sans flèche, il est un point rouge parmi les autres sur la carte : le retrouve-t-on ?
- [ ] Devant la herse, puis dans la cour : passe-t-il sans se coincer au milieu de toute la foule ? Voit-on sa zone sous les squelettes ?
- [ ] Dans la cour, son saut quand le héros est sur un mur, dans un escalier ou derrière une porte.
- [ ] Battu dans la cour, ses trois objets sont au milieu des combats. F fouille d'abord les corps : arrive-t-on à en prendre un ?
- [ ] La vague ne finit pas sans lui. Toute la foule abattue, comprend-on qu'on l'attend ?

Mesuré sans image, vague 2, le héros absent et personne d'abattu, compté depuis le départ de la vague : il part à 30 s, la foule casse
la herse à 51 s, il est à la porte à 67 s, dans la cour à 70 s, et le château tombe à 97 s.
Foule abattue : il casse la herse d'un coup, et le château perd 93 points sur 1 000 en 10 s, soit 1 min 48 pour tomber (calculé).
Les gardiens des trois autres coins font le même trajet, de 36 à 38 s jusqu'à la porte. Le combat au château, lui, n'a pas été mesuré.

### Les trois objets de l'Ogre

- [ ] Ils tombent de son corps, et on ne peut les prendre qu'au bout d'une seconde et demie : F sert aussi à fouiller les squelettes.
- [ ] On comprend qu'il n'y en a qu'un à prendre, et pour quelle classe est chacun (« Chevalier », « Elfe », « Magicien » au-dessus).
- [ ] L'arme va dans le sac, la main est déjà prise. « Ouvre ton sac (B), clic droit pour l'équiper » : assez clair, assez long à l'écran ?
- [ ] Un corps à fouiller tout près : F le fouille d'abord, l'objet se prend à l'appui suivant. Les deux textes « F » s'affichent
  ensemble : est-ce clair ? Sac plein, le corps ne bloque pas : l'appui suivant prend quand même l'objet.
- [ ] Partir sans choisir, puis revenir bien plus tard : ils sont encore là. Le crâne doré reste sur la carte, et à gauche la ligne
  « L'Ogre des cimes est vaincu : prends un objet », même pendant les vagues. Sans colonne ni flèche.
- [ ] Sur la grande carte, ce crâne s'appelle « Trois objets à prendre » : lisible, et entier au bord de la carte ?

### Quitter, mourir, recommencer

- [ ] Mourir contre l'Ogre de la Rivière : une phrase de mini-boss (« Il était gros, lent, et annoncé »). Celle de l'île reste
  pour les gardiens des îles et ceux des vagues 20, 40 et 60.
- [ ] Quitter en plein combat, puis rouvrir : l'Ogre blessé et ses dix squelettes ne bougent pas pendant 3 s. Est-ce que cela se comprend, sans aucun mot à l'écran ?
- [ ] Sa foule revient entière, même si on en avait tué la moitié avant de quitter.
- [ ] Quitter pendant la marche de l'Ogre, puis rouvrir : il est au même endroit avec la même part de vie. Si le héros a gagné
  des niveaux entre-temps, sa vie entière est recomptée, un peu plus haute. Déjà le cas dans son coin.

Mesuré par un robot avant le saut, avec l'ancienne massue (32 %), tenue blanche, niveau 2, trois combats par case. Avec la massue à 18 %,
il faut 8 coups pour tuer un chevalier et 6 pour une elfe ou un magicien (calculé) :

| Tenue | Foule attirée exprès | Sans chercher l'astuce | Astuce éteinte | Coups de massue pour mourir |
|---|---|---|---|---|
| Chevalier | 49 à 61 s | 62 à 74 s | 156 à 161 s | 5 |
| Elfe | 76 à 93 s | 67 à 81 s | 126 à 130 s | 4 |
| Magicien | 48 à 63 s | 78 à 92 s | 137 à 142 s | 4 |

- [ ] À voir en jouant : l'elfe ne gagne rien à attirer la foule exprès, elle tire de loin et la foule reste loin de l'Ogre.
- [ ] À voir en jouant : même sans la chercher, l'astuce fait environ 40 % du travail, la foule suit le héros aux pieds de l'Ogre.
- [ ] Le robot qui rate une sortie sur quatre meurt 7 fois sur 12, le plus souvent avant 50 s. Assez dur, ou trop ?

## À lancer au coucher

- [ ] `test_cethiel_au_reveil.gd`, `test_combat_du_lac.gd` et `test_sorts.gd` : ils ne parlent plus de la quête des trois squelettes,
  pas relancés depuis.
- [ ] `test_assaut.gd` : trois nouvelles données dans la partie écrite (le coin ouvert, les cadeaux dus, les objets au sol), une
  phrase de plus pour Luthien.
- [ ] `test_depart_seul.gd` : 35 contrôles bons le 30/12, mais encore rouge, à corriger. Déjà le cas avant les finitions :
  - deux erreurs de script : le test appelle « Accepter » alors que la fenêtre de Luthien est fermée. En jeu, le bouton n'est plus là.
  - parfois « deux cadeaux : deux armes » échoue : par chance, Luthien ajoute une tenue avec son arme, et le test en compte trois.
- [ ] Le gardien en marche : `test_gardien_en_marche.gd` en entier (ses cinq groupes sont verts, lancés un par un), `test_assaut.gd`, `test_combat_du_lac.gd`.
- [ ] Le saut de l'Ogre : `test_saut_de_l_ogre.gd` en entier (ses cinq groupes sont verts, lancés un par un), `test_coups_nommes.gd`,
  `test_brute.gd`, `test_ecran_bilan.gd`. `test_gardiens_de_vague.gd` et `test_gardiens_des_coins.gd` sont verts, relancés après la massue à 18 %.
- [ ] Depuis la réunion avec l'elfe, le dragon posé et le château qui s'abîme : `test_saut_de_l_ogre.gd`, `test_gardiens_des_coins.gd` et
  `test_gardien_en_marche.gd` sont verts, relancés. `test_gardiens_de_vague.gd` et tous les autres de cette liste restent à lancer.
- [ ] Le système « combats_dynamiques » est éteint sur Jeanzantest. Si on l'allume un jour, une touche peut attendre dans
  `touches_retenues.gd`, que le saut ne regarde pas : le groupe `-- frappes` de `test_saut_de_l_ogre.gd` doit alors être relancé.
- [ ] `test_elfe.gd` et `test_elephant.gd` : deux corrections reprises d'ailleurs, vertes là-bas, pas relancées ici.
- [ ] `test_plaisirs.gd` : la flèche des trois derniers sert aussi au coin ouvert, en doré.
- [ ] `test_six_sorts.gd` : la jauge du coup ultime ne compte plus un ennemi marqué « sans_jauge ».
- [ ] `test_couleur_des_armes.gd` et `test_sorts.gd` : les 50 % contre les gros passent par une condition de plus.
- [ ] La liste complète des tests.
- [ ] À la réunion avec la carte des mines (`"comme": "jeanzantest"`) : `reveil_blanc` et `epreuves` sont réservés à Jeanzantest,
  les mines gardent donc un sort de plus aux niveaux 2, 4, 6, 8 et 10, et leur quête des trois squelettes.

## Réglages, dans `scripts/bdd/data/styles.json`

`niveaux_au_reveil` : le niveau de chaque sort, pour l'arme puis pour la tenue.
