# Fabriquer une version joueurs

Le trajet à suivre est celui du code de `main`. [fabriquer.py](fabriquer.py) produit les archives. [release.py](release.py) prépare ensuite les fichiers de diffusion. La [version testeur](../version_testeur/LISEZMOI.md) a son propre script Windows et ses propres réglages.

## Image à la première ouverture

L’export démarre par défaut en Compatibility. Le choix automatique de qualité tient compte du nom de la carte graphique et de la capacité de la RAM du système. Un profil existant peut conserver un ancien réglage. Avant de comparer l’image avec F5, relever le périphérique, la qualité, la vue 3D et les ombres. Voir [les différences de rendu](../../docs/rendu.md).

## Avant de fabriquer

- Partir d’un worktree complet et propre. La sélection s’appuie sur les chemins suivis par Git, puis lit les fichiers du répertoire courant du projet. Des modifications locales sur ces chemins peuvent donc partir dans une archive. Relever le commit et la version voulue.
- Prévoir la place pour la copie de travail, le cache d’import, les modèles d’export et les archives. L’option `--travail` désigne le répertoire où créer le sous-dossier temporaire.
- Le programme attend Godot **4.8.stable**. Il lit `GODOT` ou cherche `godot`. Le [vérificateur des sources](../README_verification.md) utilise quant à lui `GODOT_BIN`.
- `MODELES_EXPORT` peut désigner un dossier ou l’archive officielle `.tpz`. À défaut, le script cherche les modèles installés pour cette version. Il compare les empreintes au [fichier SHA-512](modeles-4.8.stable.sha512). Conserver le moteur et les modèles de la même version.

**Créer un dossier de sortie vide pour chaque fabrication.** Si un contrôle est rouge, `--strict` supprime **tous les fichiers `*.zip` de ce dossier**, y compris ceux d’une autre fabrication. Exemple sous Linux depuis la racine du dépôt, avec une version générée par le script.

```bash
sortie="$(mktemp -d)" && python3 -I outils/livraison/fabriquer.py linux "$sortie" --strict
```

Les cibles sont `linux`, `windows` et `tous`. Pour une livraison identifiée, préciser `--version` avec la version retenue.

## Ce qui change dans la copie

1. Le script prépare un dossier temporaire, avec des liens physiques quand c’est possible. Éviter de modifier les sources pendant l’opération. Les [exclusions](dehors.txt) retirent notamment la banque, la documentation Markdown, les scénarios, les tests et les outils. L’exception `+ outils/terrain_modifications.json` conserve les corrections de terrain.
2. Les [préréglages](presets.cfg) activent la fonction Godot `joueurs`. La copie reçoit les réglages de version, les noms destinés au public et les crédits. Le script examine les références aux ressources dans les [dossiers de réserve](reserve.txt). [reserve.py](reserve.py) conserve les dépendances qu’il détecte, notamment les chemins construits par code. Une ressource absente du paquet peut être présente dans les sources.
3. Godot importe cette copie puis produit un exécutable et un fichier `.pck` par plateforme. Ce dernier contient les ressources du jeu. Le script inspecte le paquet, ajoute les fichiers d’accompagnement et écrit les archives et leurs empreintes. La copie temporaire disparaît à la fin.

## Lire un résultat

| Où regarder dans la sortie | Ce qu’on peut établir |
|---|---|
| `fabriquer.log` | Version du moteur, étapes, tailles, empreintes, contrôles rouges et cibles ratées |
| `godot-import.log` | Problème de ressource ou de dépendance dans la copie |
| `godot-linux.log`, `godot-windows.log` | Messages de l’exporteur de chaque plateforme demandée |
| `paquet/essai-paquet.log` | Déroulement de l’essai de l’archive Linux lorsqu’il a été lancé |

Une cible sans exécutable ou sans `.pck` est un échec. Sans `--strict`, des contrôles rouges peuvent laisser une archive et un code de retour 0. Lire aussi le journal. L’option `--sans-essai` désactive le passage dans l’archive Linux.

[essayer_paquet.sh](essayer_paquet.sh) extrait la version Linux dans un dossier neuf avec un profil séparé. Il utilise notamment `xvfb-run` pour l’affichage virtuel. Il pilote une partie, sa fermeture et sa reprise, puis vérifie des cartes et le sol des mondes sans rendu. Il reste à examiner le rendu sur matériel réel et le démarrage sur Windows. Un export Windows depuis Linux ne fournit pas ces résultats.

## Préparer la diffusion

[release.py](release.py) rassemble les deux archives, les notes issues de l’historique de `main`, la [notice à compléter automatiquement](INSTALLATION.md), les crédits et les sommes SHA-256. Relire `A-RELIRE.txt`, les notes et les fichiers retenus. Le script produit aussi `verser.sh` pour créer un brouillon GitHub. L’envoi de ce brouillon et sa publication sont des opérations séparées. Voir [l’inventaire des fonctionnalités accessibles](../../docs/inventaire_release.md).
