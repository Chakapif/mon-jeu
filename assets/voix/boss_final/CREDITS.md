# Voix des esprits : d'où elles viennent

**Voix de synthèse, provisoires**, en attendant les vraies. Faites avec Supertonic 3
(Supertone Inc., https://huggingface.co/Supertone/supertonic-3, modèle sous licence OpenRAIL-M,
qui demande de dire que ces voix sont faites par une machine), puis rendues plus graves, passées
dans un écho de pierre et un souffle (`outils/voix/synthese.py`, réglages dans `outils/voix/esprits.json`).
Aucune voix d'une vraie personne n'est imitée : seules les voix toutes faites du modèle servent.
Les phrases viennent de `docs/conception/2026-12-27-phrases-esprits.md`.

Pour mettre la vraie voix : déposer un fichier du même nom (`<esprit>/<erreur>_<1, 2 ou 3>.ogg`),
puis retirer `esprit/erreur` de « provisoires » dans `scripts/bdd/data/boss_final/commun.json`.

| Fichiers | Esprit | Voix du modèle |
|---|---|---|
| `air/chute_1.ogg` à `chute_3.ogg` | Vent | F1, plus grave, écho court |
