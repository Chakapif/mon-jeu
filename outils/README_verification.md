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
2. **Chargement des scènes** — l'écran d'accueil, `scenes/main.tscn` (carte de
   jeu) et `scenes/essai.tscn` (carte d'essai) doivent pouvoir se charger et
   s'instancier (pas de ressource manquante, pas de structure cassée).
3. **Démarrage du jeu (300 images par scène)** — chacune des trois tourne
   réellement, sans fenêtre, pendant 300 images. Une erreur ici est presque toujours un bug
   dans un script qui ne se déclenche qu'en jouant (`_ready`, `_process`,
   une référence à un nœud qui n'existe pas, etc.).
4. **Tests automatiques** — tous les fichiers nommés `test_*.gd` trouvés
   n'importe où dans le dépôt sont exécutés. Chacun affiche ses propres
   `[OK]` / `[ECHEC]` et se termine par un code de sortie (0 = tout est passé,
   1 = au moins un échec).
5. **Syntaxe de tous les `.gd`** — chaque script du projet est relu par
   Godot pour détecter une erreur de syntaxe, même dans un fichier qui n'est
   chargé par aucune scène et qu'aucun test ne touche.
6. **Invariants du monde** — `outils/verifier_monde.gd` contrôle la
   géométrie : zones interdites, objets qui flottent ou s'enfoncent,
   arbres et collisions, pentes, caméra au démarrage. Aucun contrôle ne doit
   être « IGNORE » : un nœud renommé ou un fichier absent fait échouer.

## Plusieurs Godot à la fois

Sans rien demander, les lancements se font l'un après l'autre. Pour aller plus
vite, si l'ordinateur a assez de mémoire (près de 1 Go par Godot) :

```
outils/verifier.sh --paralleles 3
```

Les tests, la syntaxe et le monde tournent alors par trois. Le bilan est le même
et s'affiche dans le même ordre. Avec le lanceur `outils/godot-tour` dans `GODOT_BIN`,
c'est trois par défaut : il surveille la mémoire et fait attendre les suivants.
Un test qu'il n'a jamais pu lancer est compté en échec, « jamais lance ».

Pour garder les journaux même quand tout est vert, avec un `resume.txt` (commit,
copie propre ou non) : `VERIF_JOURNAUX=dossier outils/verifier.sh`.

## Les données de chaque test

Chaque test a son propre dossier `user://`, vide au départ : il ne lit ni la
sauvegarde d'un autre test, ni la tienne (sous Linux). Le dossier est gardé avec
les journaux si le test finit avec un code d'erreur. Si `XDG_DATA_HOME` est déjà défini, tous les
tests partagent ce dossier-là et passent l'un après l'autre.

## Ce qui fait échouer un test

- un code de sortie différent de 0 ;
- une ligne `SCRIPT ERROR:` dans son journal, même si le code de sortie est 0
  (une erreur de script saute des contrôles sans les compter) ;
- une ligne `ERROR:` qui n'est pas permise : le moteur a refusé ce que le jeu lui
  demandait, puis a continué ;
- une limite de temps dépassée (le test n'a jamais appelé `quit()`).

Les erreurs permises sont dans `outils/erreurs_permises.txt`, une par ligne, avec leur
raison : celles qu'un test provoque exprès, le bruit du moteur à la fermeture, et les
défauts connus, que le résultat rappelle tant qu'ils ne sont pas corrigés. Pour contrôler
un journal à part : `outils/erreurs_de_test.sh scripts/test_x.gd journal.log`.

Un test qui provoque une erreur exprès ajoute sa ligne à ce fichier.

Chaque lancement de Godot est limité à 600 s. Sur une machine lente :

```
VERIF_DELAI=1200 outils/verifier.sh
```

## Où les ennemis se coincent

À relancer après chaque changement de décor (un bâtiment, une gare, une arène).
Cet outil prend cinq à dix minutes : il n'est pas dans `verifier.sh`.

```
godot --headless --fixed-fps 60 --path . -s res://outils/balayer_chemins.gd
```

Il envoie des ennemis vers des points répartis sur toute la carte d'essai, îles
sorties, et classe les endroits où ils se coincent, du pire au moins grave.
Options (`--pas`, `--zone`, `--rapport`) : en tête du script. Le résultat
attendu est « 0 pas arrivés, 0 blocages ». `scripts/test_chemins.gd`, plus
court, est lancé avec les autres tests.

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

Si le test compte des secondes de jeu, écris dans son en-tête la commande avec
un pas de temps fixe. `verifier.sh` lit cette ligne et ajoute l'option ; sans
elle, un ordinateur chargé peut fausser le test :

```gdscript
## godot --headless --fixed-fps 60 --path . -s res://scripts/test_quelque_chose.gd
```

## Lire un échec

Chaque contrôle affiche `OK` ou `ECHEC` sur sa ligne, avec un résumé chiffré.
En cas d'échec, des lignes `->` juste en dessous montrent le message
d'erreur de Godot (souvent `SCRIPT ERROR: ...` ou `ERROR: ...`), avec le
fichier et la ligne en cause — pas besoin de lire le reste du GDScript pour
comprendre quel fichier est fautif. Dès qu'un seul contrôle échoue, le
script se termine avec le code de sortie 1 (0 si tout est vert).

Après un échec, les journaux complets sont gardés : leur dossier temporaire
s'affiche à la fin. Si tout est vert, il est supprimé.

## Avant de committer

Il n'y a pas de hook pré-commit automatique (volontairement : on ne veut
rien imposer). Lance `outils/verifier.sh` à la main quand tu veux vérifier
ton travail avant un commit ou un push.
