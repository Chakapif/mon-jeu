# Vérification du projet

`outils/verifier.sh` est la seule commande à lancer pour savoir si le projet
est en bon état. Elle ne modifie rien, elle répond juste "oui" (code de
sortie 0) ou "non" (code de sortie 1).

## Lancer

```
outils/verifier.sh
```

Il faut une commande `godot` (Godot 4.8) trouvable dans le PATH. Si ce n'est
pas le cas, indique le chemin exact :

```
GODOT_BIN=/chemin/vers/Godot_v4.8-stable_linux.x86_64 outils/verifier.sh
```

Premier lancement un peu plus long (Godot importe tout, ~20 s). Les suivants
sont rapides (import incrémental) si rien n'a changé côté assets.

## Ce qu'elle vérifie, dans l'ordre

1. **Import du projet** — Godot importe tous les fichiers (modèles,
   textures, scènes...) ; on compte les erreurs et les avertissements. Une
   erreur ici veut dire qu'un asset est cassé ou mal configuré.
2. **Chargement de `scenes/main.tscn`** — la scène principale doit pouvoir se
   charger et s'instancier (pas de ressource manquante, pas de structure
   cassée).
3. **Démarrage du jeu (300 images)** — le jeu tourne réellement, sans
   fenêtre, pendant 300 images. Une erreur ici est presque toujours un bug
   dans un script qui ne se déclenche qu'en jouant (`_ready`, `_process`,
   une référence à un nœud qui n'existe pas, etc.).
4. **Tests automatiques** — tous les fichiers nommés `test_*.gd` trouvés
   n'importe où dans le dépôt sont exécutés un par un. Chacun affiche ses
   propres `[OK]` / `[ECHEC]` et se termine par un code de sortie (0 = tout
   est passé, 1 = au moins un échec).
5. **Syntaxe de tous les `.gd`** — chaque script du projet est relu par
   Godot pour détecter une erreur de syntaxe, même dans un fichier qui n'est
   chargé par aucune scène et qu'aucun test ne touche.
6. **Invariants du monde** — `outils/verifier_monde.gd` contrôle la
   géométrie : zones interdites, objets qui flottent ou s'enfoncent,
   arbres et collisions, pentes, caméra au démarrage. Aucun contrôle ne doit
   être « IGNORE » : un nœud renommé ou un fichier absent fait échouer.

## Plusieurs lancements à la fois

Après l'import, les contrôles sont indépendants. Trois Godot tournent en même
temps par défaut :

```
outils/verifier.sh --paralleles 1   # l'un après l'autre
outils/verifier.sh --paralleles 4
```

Le bilan s'affiche dans le même ordre quel que soit ce nombre. Les durées sont
celles de chaque lancement ; celle de la syntaxe en est la somme.

- Chaque lancement a son propre dossier `user://` (`XDG_DATA_HOME`, sous
  Linux) : aucun test ne lit la sauvegarde d'un autre, ni la tienne.
- Sous 1,5 Go de mémoire libre, le suivant attend (`VERIF_MEMOIRE_MIN_MO`).
- Un test qui chronomètre quelque chose porte la ligne `# verification: seul` :
  il tourne sans rien à côté.

## Ce qui fait échouer un test

- un code de sortie différent de 0 ;
- une ligne `SCRIPT ERROR:` dans son journal, même si le code de sortie est 0
  (une erreur de script saute des contrôles sans les compter) ;
- une limite de temps dépassée (le test n'a jamais appelé `quit()`).

Une ligne `ERROR:` seule ne fait pas échouer un test : certains en provoquent
exprès (`test_donnees.gd` lit un JSON volontairement cassé).

Chaque lancement de Godot est limité à 600 s. Sur une machine lente :

```
VERIF_DELAI=1200 outils/verifier.sh
```

## Ajouter un test

Pas besoin de toucher à `verifier.sh`. Il suffit de créer un fichier nommé
`test_quelque_chose.gd`, où tu veux dans le dépôt, sur ce modèle :

```gdscript
extends SceneTree

func _initialize() -> void:
	var ok := (1 + 1 == 2)  # ta vérification ici
	if ok:
		print("[OK] 1 + 1 == 2")
		quit(0)
	else:
		printerr("[ECHEC] 1 + 1 != 2")
		quit(1)
```

Le fichier sera trouvé et lancé automatiquement au prochain `verifier.sh`.

## Lire un échec

Chaque contrôle affiche `OK` ou `ECHEC` sur sa ligne, avec un résumé chiffré.
En cas d'échec, des lignes `->` juste en dessous montrent le message
d'erreur de Godot (souvent `SCRIPT ERROR: ...` ou `ERROR: ...`), avec le
fichier et la ligne en cause — pas besoin de lire le reste du GDScript pour
comprendre quel fichier est fautif. Dès qu'un seul contrôle échoue, le
script se termine avec le code de sortie 1 (0 si tout est vert).

Les journaux des dix dernières passes sont gardés, vertes ou non, dans
`~/.cache/mon-jeu-tests/journaux/<commit>-<heure>/` (`VERIF_JOURNAUX` pour
changer). Le dossier s'affiche à la fin.

## Réutiliser une passe comme preuve

`resume.txt` donne le résultat, le commit, son arbre git, l'état de la copie,
la durée et le bilan de chaque contrôle. Une passe dispense d'en refaire une
quand les trois sont réunis :

- `resultat : VERT` ;
- `copie : propre` (au début comme à la fin, sans fichier non suivi) ;
- `arbre :` égal à `git rev-parse <commit à vérifier>^{tree}` : le contenu est
  le même, même si le commit diffère.

## Avant de committer

Il n'y a pas de hook pré-commit automatique (volontairement : on ne veut
rien imposer). Lance `outils/verifier.sh` à la main quand tu veux vérifier
ton travail avant un commit ou un push.
