# Banc d'essai de performance — tentative du 26/12/2026 (bureau virtuel 2)

Résultat en une phrase : **aucune mesure réelle n'a pu être obtenue**. La mécanique
du banc est validée de bout en bout en `--headless`, mais l'unique lancement avec
fenêtre autorisé pour cette tâche s'est arrêté net, sans crash détecté côté noyau,
dans les ~60-90 secondes suivant le démarrage, bien avant la fin du préchauffage
(annoncé à 5+ minutes). Aucune des 12 variantes n'a été mesurée.

## 1. Ce qui a été repris et corrigé

Le banc d'essai (`scripts/bench.gd`, `scenes/bench.tscn`) vient du commit `9bea8f1`
sur `chantier-mesure`. Avant le premier run `--headless` dans ce worktree neuf, les
nœuds `ForestFar` et `Terrain` étaient introuvables à l'exécution (avertissements
« a été modifié depuis une instance, mais a disparu » + récupération automatique de
`main.tscn`), alors qu'ils sont bien présents dans le fichier. Cause : le cache
d'import Godot (`.godot/`) n'existe pas encore dans un worktree fraîchement créé —
chaque worktree a son propre cache, gitignoré. Correction : lancer une passe
d'import complète avant toute mesure :

```
godot --headless --import --path .
```

Après cette passe, un second run `--headless` retrouve tous les nœuds, sans aucun
avertissement. **Ce point est généralisable à tout futur worktree de ce projet** :
sans cet import préalable, même un lancement fenêtré « réussi » aurait mesuré un
terrain/une forêt partiellement absents, faussant toutes les variantes `*_off`.

## 2. Validation `--headless` (mécanique uniquement, chiffres factices)

Deux enchaînements complets des 14 variantes (12 fixes + `cumule_recommande` +
`base_final`) ont tourné sans erreur ni avertissement (après le correctif
d'import) : restauration d'état identique entre chaque variante, calcul de la
combinaison recommandée, écriture du rapport, contrôle de dérive. En
`--headless` le pilote de rendu est factice (~6,9 ms/image quel que soit le
réglage) : ces chiffres ne valident que l'enchaînement, pas une performance.

## 3. La tentative avec fenêtre — chronologie

- Lancement, détaché du contrôle de l'outil (`nohup` + `disown`), **sans aucun
  `timeout`** et sans qu'aucun signal ne lui ait été envoyé :
  `DISPLAY=:0 <godot> --path <worktree> res://scenes/bench.tscn --audio-driver Dummy`
- Une fenêtre réelle « Mon Jeu 3D » a bien été créée (confirmé par
  `/mnt/wslg/weston.log` : création de fenêtre à 17:13:40).
- Déplacement vers le bureau virtuel 2 réussi du premier coup
  (`VirtualDesktop.exe ... /GetDesktop:1 "/MoveWindowHandle:Mon Jeu 3D"` → code de
  sortie **1** = succès).
- Le moteur a atteint `_ready()` : `bench.gd : préchauffage en cours…` est bien
  apparu dans le journal, donc le rendu réel Forward+/llvmpipe a bien démarré.
- Dans les ~60 à 90 secondes suivantes, le processus a disparu de `/proc` sans
  avoir écrit la moindre ligne supplémentaire, ni la moindre mesure, ni le
  moindre rapport.

## 4. Diagnostic — et ses limites

- `dmesg` ne contient **aucune** entrée « fatal signal » pour le PID de ce
  processus : rien n'indique, côté noyau, un SIGSEGV/SIGABRT pour cette
  instance précise. (Le journal contient bien des crashs SIGABRT « potentially
  unexpected fatal signal 6 » touchant d'autres processus Godot/`timeout`, mais
  à des horodatages antérieurs à mon lancement — ce n'est pas mon processus.)
- `/mnt/wslg/weston.log` montre que la machine sert **en même temps** à de
  nombreux autres agents, sur d'autres worktrees du même projet : plusieurs
  fenêtres distinctes nommées « Mon Jeu 3D » ont été créées avant et après la
  mienne (16:31-16:32, 16:57, puis 17:13 = la mienne, puis 17:17 et 17:18 =
  d'autres, après la disparition de la mienne).
- Conséquence directe de ce partage : `config/name = "Mon Jeu 3D"` étant commun
  à tous les worktrees, **le titre de fenêtre et le dossier `user://` sont
  partagés entre tous les agents concurrents**. Les fichiers
  `bench_20261226_165002.txt`, `_165031.txt` et `_165417.txt` trouvés dans
  `user://` ne sont pas de ma session (seuls `_171012.txt` et `_171125.txt`
  correspondent à mes deux runs `--headless`, par horodatage exact). Les
  journaux internes Godot (`user://logs/godot*.log`) présents autour de mon
  horodatage appartiennent eux aussi à d'autres agents (tests de catalogue BDD,
  extraction de terrain) — ma propre instance n'a pas eu le temps d'en écrire
  un avant de disparaître.
- Conséquence pratique : la commande de déplacement de fenêtre cible **par
  titre**, sans garantie d'unicité si un autre agent avait, au même instant, sa
  propre fenêtre « Mon Jeu 3D » ouverte. Je ne peux pas exclure une interaction
  avec la mauvaise fenêtre, ni une déstabilisation par la charge CPU/mémoire
  disputée entre plusieurs instances Godot simultanées en rendu logiciel
  llvmpipe.
- Conclusion de diagnostic, avec prudence : la piste la plus probable est une
  interaction avec cet environnement multi-agents partagé (fenêtre, `user://`,
  ressources) plutôt qu'un défaut du banc d'essai lui-même — je ne peux pas
  l'affirmer avec certitude absolue.

## 5. Conséquence sur le livrable attendu

Conformément à la consigne (« un seul lancement avec fenêtre, pas de second
essai »), je me suis arrêté là, sans retenter. En particulier :

- **Aucune des 12 variantes n'a été mesurée en conditions réelles.**
- **Le pari du chantier-perf (passer de 4 à 2 cascades d'ombre) reste
  entièrement non vérifié** — ni confirmé, ni infirmé. Ce n'est pas un résultat
  négatif sur les ombres : c'est une absence totale de donnée. Personne ne doit
  interpréter ce rapport comme une validation, même partielle, de ce pari.
- Le contrôle de dérive base/`base_final` n'a pas pu être évalué sur une
  mesure réelle.

## 6. Ce qui est acquis malgré tout

- Le banc d'essai est mécaniquement validé bout en bout (14 variantes,
  restauration d'état, combinaison recommandée, rapport, remesure de
  contrôle), deux fois de suite, sans aucun avertissement.
- Le piège du cache d'import manquant dans un worktree neuf est identifié et
  corrigé — à refaire (`godot --headless --import --path .`) avant toute
  mesure dans un futur worktree.

## 7. Recommandation pour la suite

- Toute nouvelle tentative de lancement fenêtré nécessite une nouvelle
  autorisation explicite : celle-ci est épuisée.
- Avant de la redemander, s'assurer qu'aucun autre agent ne lance en même
  temps une fenêtre « Mon Jeu 3D » sur cette machine partagée.
- Envisager de ne pas déplacer la fenêtre vers le bureau virtuel 2 immédiatement
  (ou de le faire une fois le préchauffage bien engagé), au cas où ce
  déplacement serait en cause.
- Rappel matériel : rendu logiciel llvmpipe sur un Core i7-4810MQ (2014), sans
  accélération GPU. Même en cas de mesure réussie, seuls les **coûts relatifs**
  entre variantes auraient été informatifs ; les valeurs absolues ne disent
  rien de la machine cible (Quadro K2100M, 2013).
