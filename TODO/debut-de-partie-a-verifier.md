# Le nouveau début de Jeanzantest : à vérifier avant la fusion

Les tests tournent sans image : personne n'a encore vu ce début à l'écran.

## À regarder en jeu, sur Jeanzantest

- [ ] Les trois équipements au départ : l'arme couchée, sa tenue derrière (une image, elle n'a pas de modèle), le nom du style au-dessus.
- [ ] On comprend tout seul qu'il faut en prendre un, et lequel F va prendre quand on est entre deux.
- [ ] Le message « Te voilà chevalier : cinq sorts, touches 1 à 5 », sans rien d'autre par-dessus.
- [ ] Une partie déjà commencée se rouvre comme avant.
- [ ] Après la vague 1, la colonne dorée de la Rivière : la voit-on depuis la cour du château et depuis la porte, de jour, à 200 m ?
  Elle s'efface à moins de 24 m, pour ne pas couvrir le combat.
- [ ] La flèche dorée au bord de l'écran et le crâne doré au bord de la minimap : clairs, sans gêner le combat.
- [ ] Les deux lignes à gauche : « La Rivière, au nord-est : l'Ogre des cimes », puis le temps avant la vague 2.
- [ ] La vague 2 part seule après deux minutes : est-ce clair, ou est-ce une surprise ? Seul le temps affiché à gauche prévient.
- [ ] Au retour auprès de Luthien : sa phrase sur les cadeaux gardés, puis deux armes et deux questions l'une après l'autre.

## À lancer au coucher

- [ ] `test_jeanzantest.gd` : long, changé pour les cinq sorts dès le niveau 1 et la fin des trois squelettes, jamais lancé depuis.
- [ ] `test_restart.gd`, `test_quitter_la_vague.gd`, `test_cethiel_au_reveil.gd`, `test_combat_du_lac.gd`, `test_sorts.gd` et
  `test_fiches_essais.gd` : ils ne parlent plus de la quête des trois squelettes, pas relancés depuis.
- [ ] `test_assaut.gd` : deux nouvelles données dans la partie écrite (le coin ouvert, les cadeaux dus), une phrase de plus pour Luthien.
- [ ] `test_plaisirs.gd` : la flèche des trois derniers sert aussi au coin ouvert, en doré.
- [ ] La liste complète des tests.
- [ ] À la réunion avec la carte des mines (`"comme": "jeanzantest"`) : `reveil_blanc` et `epreuves` sont réservés à Jeanzantest,
  les mines gardent donc un sort de plus aux niveaux 2, 4, 6, 8 et 10, et leur quête des trois squelettes.

## Réglages, dans `scripts/bdd/data/styles.json`

`niveaux_au_reveil` : le niveau de chaque sort, pour l'arme puis pour la tenue.
