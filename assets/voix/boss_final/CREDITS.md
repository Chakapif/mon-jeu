# Voix des esprits : d'où elles viennent

**Voix de synthèse, provisoires**, en attendant les vraies. Faites avec Supertonic 3
(Supertone Inc., https://huggingface.co/Supertone/supertonic-3, modèle sous licence OpenRAIL-M,
qui demande de dire que ces voix sont faites par une machine), puis rendues plus graves, passées
dans un écho de pierre et un souffle (`outils/voix/synthese.py`, réglages dans `outils/voix/esprits.json`).
Aucune voix d'une vraie personne n'est imitée : seules les voix toutes faites du modèle servent.
Les phrases viennent de `docs/conception/2026-12-27-phrases-esprits.md`.

Pour mettre la vraie voix : déposer un fichier du même nom (`<esprit>/<erreur>_<1, 2 ou 3>.ogg`),
puis retirer `esprit/erreur` de « provisoires » dans `scripts/bdd/data/boss_final/commun.json`.

| Esprit | Voix du modèle | Phrases faites |
|---|---|---|
| Vent (`air/`) | F1, plus grave, écho | 14 erreurs, trois phrases chacune : `aile`, `bascule`, `chute`, `etreinte`, `explosion`, `hors_du_roc`, `jaillissement`, `meme_couleur`, `pique`, `rafale`, `rayon`, `regard`, `sol_efface`, `tentacule` |
| Eau (`eau/`) | F2, plus grave, écho | 9 erreurs, trois phrases chacune : `avale`, `boule`, `courant_devie`, `eclair`, `encre`, `fantome_griffon`, `griffe`, `lances`, `traversee` |
| Feu (`feu/`) | M2, plus grave, écho | 5 erreurs, trois phrases chacune : `lave`, `oeuf`, `ombre`, `plumes`, `sans_boucle` |
| Terre (`terre/`) | M1, plus grave, écho | 5 erreurs, trois phrases chacune : `acide`, `case`, `dos`, `implosion`, `trou` |
| Foudre (`foudre/`) | M3, plus grave, écho | 3 erreurs, trois phrases chacune : `chute`, `grand_eclair`, `pylones` |
