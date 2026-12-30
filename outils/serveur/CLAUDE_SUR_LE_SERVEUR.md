# Faire travailler Claude sur le serveur

Un agent lancé sur un poste y prend de la mémoire et passe sa journée à envoyer et recevoir sur une ligne lente. Lancé sur le
serveur, il travaille là-bas : la ligne ne porte plus que des consignes, des lignes de journal et, à la fin, sa branche. Le poste
peut s'éteindre, l'agent continue.

Dans ce qui suit, `<serveur>` est le nom de la machine dans `~/.ssh/config`, `<dossier>` notre dossier là-bas. L'outil est
`outils/serveur/agents` (« agents » dans la suite ; `agents aide` donne toutes ses commandes). Les calculs, eux, passent par
[`nebula`](./NEBULA.md).

## Préparer, une seule fois

1. **Claude Code là-bas**, installé dans `~/.local/bin/claude`, avec ses propres réglages dans `<dossier>/claude` : ils ne se
   mélangent ni avec ceux d'un autre compte, ni avec ceux du poste. `agents` les trouve seul. Un petit lanceur dans `<dossier>`,
   exécutable, sert seulement à se connecter à la main (il n'a pas de cage : aucun travail ne passe par lui) :

   ```
   #!/bin/bash
   # claude-jeu : Claude Code avec les réglages du jeu, et eux seuls
   export CLAUDE_CONFIG_DIR="<dossier>/claude"
   exec claude "$@"
   ```
2. **Se connecter**, soi-même : `ssh -t <serveur> <dossier>/claude-jeu`, puis `/login`, suivre l'adresse affichée, et `/exit`. La
   connexion reste dans le dossier de réglages. Ce dossier vaut un mot de passe : il ne se copie pas et ne va jamais dans git.
3. **Le réglage du poste** : copier `reglage.exemple.json` dans `~/.config/mon-jeu/serveur.json` et le remplir : la commande de
   liaison, le dépôt, la commande de Claude, les droits (`permissions` : vide, aucun agent Claude ne part), et `mots_interdits`, les
   noms qui ne doivent jamais partir. Ce fichier reste sur le poste.
4. **Poser les scripts là-bas** : `nebula installer`.
5. **Essayer sans Claude** : `agents lancer essai <consigne.md> --essai <script.sh>`, puis `agents nouvelles`.

## Un agent, du début à la fin

| Étape | Commande |
|---|---|
| lancer, détaché | `agents lancer <sujet> <consigne.md>` (`--memoire 6`, `--fils 4`, `--depart <branche>`) |
| suivre tous les journaux | `agents nouvelles --attendre 1500` ; un deuxième lecteur ajoute `--pour <nom>` |
| voir qui vit | `agents voir` |
| lui écrire | `agents ecrire <sujet> "…"` ou `--fichier <f>` ; il lit ses consignes entre deux étapes |
| voir ce qui reste de l'abonnement | `agents limite` |
| savoir pourquoi il s'est arrêté | `agents compte-rendu <sujet>`, puis `agents sortie <sujet>` |
| le reprendre | `agents relancer <sujet> <consigne.md>` : même copie, même conversation |
| l'arrêter | `agents arreter <sujet>` |
| ramener sa branche | `agents rapatrier <sujet>` |
| partir d'une branche jamais envoyée | `agents branches <branche>`, puis `--depart <branche>` |
| voir les images à juger | `agents images` |
| ranger son dossier | `agents ranger <sujet>`, une fois la branche ramenée |

Une seule attente longue pour tout le monde vaut mieux que des appels répétés. La consigne doit suffire à quelqu'un qui ne sait
rien du sujet : ce qui est demandé, ce qui est déjà fait, les pièges, les essais à jouer. Les règles communes
(`consigne-depart.md`) sont ajoutées toutes seules.

## Où est son travail

Dans `<dossier>/agents/<sujet>/` :
- `copie/` : sa copie git, sur sa branche `chantier-<sujet>`, sans images ni modèles ;
- `consigne.md`, `consignes.jsonl` : ce qu'on lui a demandé ; `echanges/journal.txt` : ce qu'il raconte ;
- `resultats/<numéro>/` : ses essais, joués par la file commune sur la version complète du jeu.

Ses images à juger sont dans `<dossier>/images-agents/<sujet>/` et y restent.

## Comment son travail arrive sur GitHub

**Un agent n'envoie rien lui-même** : il ne voit aucun compte GitHub, et l'envoi est coupé dans sa copie. Son travail passe par le
poste. (Un envoyeur automatique, contrôlé et hors de sa cage, est en préparation à part ; il aura son propre mode d'emploi.)

1. L'agent enregistre (`git commit`) là-bas.
2. `agents rapatrier <sujet>` ramène la branche sur le poste. Un fichier privé la fait refuser. Ce qui n'est pas enregistré ne revient pas.
3. Quelqu'un la **relit en entier** sur le poste, `outils/depot/controler_branche.py chantier-<sujet>` compris.
4. `outils/poste/envoyer <copie>` l'envoie, puis la PR s'ouvre.

## Ce qu'un agent a le droit de faire

- Claude tourne en **mode automatique** (`auto`) : un contrôle regarde chaque action. Jamais le mode qui saute les vérifications ;
  l'outil le refuse.
- Il est dans une **cage** : il écrit dans son dossier et ses images, lit le dépôt, les outils et la banque, et ne voit rien d'autre
  de la machine. Une seconde cage entoure chacune de ses commandes. Sa mémoire et ses fils sont limités par le système.
- **Une commande refusée ne se refait pas autrement.** L'agent écrit la commande et le message exacts dans son journal, et continue le
  reste. Le lanceur la fait remonter ; seul l'utilisateur décide d'ouvrir un droit.
- Rien de privé dans une consigne : ni nom, ni adresse, ni parole citée, ni sauvegarde. L'outil refuse les clés, les fichiers privés et
  les `mots_interdits`, mais il ne remplace pas la relecture.

## Quand ça ne marche pas

| Ce qu'on voit | Pourquoi | Quoi faire |
|---|---|---|
| l'agent finit aussitôt, `compte-rendu` parle de limite | le compte a atteint la limite de son abonnement | attendre l'heure donnée par `agents limite`, puis `agents relancer` ; ne pas lancer d'autres agents en attendant |
| il demande `/login`, ou dit qu'il n'est pas connecté | la connexion n'est pas faite dans ce dossier de réglages, ou elle a expiré | refaire l'étape 2 de la préparation, puis `agents relancer` |
| « liaison coupée » | la ligne du poste | rien : les agents continuent, l'outil recommence seul ; une demande n'est jamais jouée deux fois |
| « Session open refused by peer » | trop de connexions à la fois | rien : `ssh` en ouvre une autre, rien n'est perdu |
| consignes « lues 0/1 » | l'agent attend un essai | attendre : `essai attendre` rend la main dès qu'une consigne arrive |
| `ranger` refuse | du travail n'est pas rapatrié, ou pas enregistré | le faire enregistrer, puis `agents rapatrier` ; `--abandon` efface tout, pour de bon |
| « réglage local absent » | `~/.config/mon-jeu/serveur.json` manque | étape 3 de la préparation |
| rien n'est lancé, « réessaie plus tard » | plus assez de mémoire, de disque ou de places d'agents | attendre, ou arrêter un agent fini |
| « disparu sans fin écrite » | le serveur a redémarré | `agents relancer` : la copie est intacte |
| `rapatrier` dit « a divergé » | la branche a aussi bougé sur le poste | elle est rangée à part, sous `refs/agents-serveur/` ; comparer avant de choisir |
