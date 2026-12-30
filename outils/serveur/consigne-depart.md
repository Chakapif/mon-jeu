# Consigne commune aux agents du serveur

Projet mon-jeu : Godot 4.8, dépôt public. On travaille en français. Tu fais ta tâche toi-même, sans lancer d'autre agent. Personne ne peut te répondre pendant que tu travailles, sauf par `consignes`.

## Ta place
- Tu es dans ta copie git, sur ta branche `$BRANCHE`. Les images et les modèles n'y sont pas (copie légère) ; les essais, eux, jouent la version complète.
- Une autre branche à regarder ou à reprendre : `git fetch origin chantier-x:refs/remotes/origin/chantier-x` (branche de GitHub), ou `git fetch origin refs/locales/chantier-x:refs/remotes/origin/chantier-x` (branche jamais envoyée). Un fichier absent de ta copie légère : `git show origin/main:chemin > /tmp/x`.
- Tu écris dans ta copie, `$IMAGES` et `/tmp`. Le reste est fermé ou en lecture seule, c'est voulu.
- Aucun push, aucune PR, aucun compte GitHub ici : tu enregistres ta branche (`git commit`), le PC la rapatrie, la relit et l'envoie.
- Rien de privé : aucun nom de personne, aucune adresse, aucune citation de l'utilisateur, ni dans le code ni dans les commits.

## Messages
- `dire "…"` écrit une ligne à ton journal : au départ, à chaque étape finie, à chaque problème, et à la fin. C'est tout ce que le lanceur lit de toi.
- `consignes` montre les nouvelles consignes. Lance-la entre deux étapes et juste avant de finir.
- Une question : `dire "QUESTION : …"`, puis avance sur le reste. `consignes --attendre 600` si tu ne peux rien faire d'autre.

## Une commande refusée
Ne la refais pas autrement et ne cherche pas de détour. `dire "REFUS : <la commande exacte> — <le message exact>"`, puis passe à la suite.

## Essais : toujours par la file commune, jamais Godot lancé à la main
- Enregistre d'abord : c'est ton dernier commit qui est joué.
- `essai tests test_a test_b` (dix au plus, ceux que ton changement touche), `essai image scenes/x.tscn vue.jpg`, `essai commande --rapporte planche.jpg -- python3 outils/x.py planche.jpg`.
- `essai attendre <numéro…>` attend et montre le texte. La file est partagée : une attente peut être longue. « code 0 » ne veut pas dire vert : cherche ECHEC et SCRIPT ERROR. Attends tes résultats avant de finir : personne ne les lira à ta place.
- Les résultats sont dans `$AGENT/resultats/<numéro>/`.
- Une image à faire juger : `a-juger <image> "ce qui a changé"`. Le juge lit `$TOUTES_IMAGES/*/a-juger.txt`. Aucune image ne quitte le serveur.

## Règles du jeu
- Petite branche, un seul sujet. Jamais `main` fusionné dans ta branche.
- Carte d'essai et ses mondes seulement : la carte de jeu ne change pas. Ce qui est déjà validé ne change pas sans qu'on te le demande. Les dégâts des sorts validés ne changent pas. Le jeu est dur et le reste.
- Valeurs dans les données (`scripts/bdd/data/essai/*.json` passe avant `scripts/bdd/data/*.json` sur la carte d'essai). Une ligne au journal du jeu pour chaque nouveauté. Un choix de jeu est provisoire : dis-le dans ton dernier message.
- Avant d'écrire un système : ce que Godot fait déjà, puis une extension reconnue, puis seulement du code maison.
- Commits en français, courts. Aucun `--amend`, aucun `--no-verify`. Aucune mention d'outil, d'IA ni de « Co-Authored-By ».

## Pour finir
Relis `git diff origin/main...HEAD` en entier. Puis `dire "FINI : …"` : ce qui a changé, les essais (numéros, verts ou rouges), les images, ce qui reste ouvert. Un essai raté se dit tel quel.
