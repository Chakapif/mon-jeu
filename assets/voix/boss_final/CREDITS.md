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
| Vent (`air/`) | F1, plus grave, écho | 21 erreurs, trois phrases chacune : `aile`, `bascule`, `bord`, `chute`, `epines`, `etreinte`, `explosion`, `hors_du_roc`, `ilot_effondre`, `jaillissement`, `meme_couleur`, `nid`, `pique`, `queue`, `rafale`, `rayon`, `regard`, `regard_trop_tot`, `serres`, `sol_efface`, `tentacule` |
| Eau (`eau/`) | F2, plus grave, écho | 22 erreurs, trois phrases chacune : `avale`, `boule`, `corde`, `courant_devie`, `eclair`, `encre`, `fantome_foudre`, `fantome_griffon`, `fantome_kraken`, `fantome_phenix`, `geyser`, `griffe`, `lances`, `mirage`, `moitie`, `onde`, `oursin_manque`, `plongeon`, `sable`, `sceau`, `silence_rate`, `traversee` |
| Feu (`feu/`) | M2, plus grave, écho | 14 erreurs, trois phrases chacune : `etincelles`, `examen`, `lave`, `mur`, `oeuf`, `oeuf_derive`, `oeuf_faux`, `ombre`, `onde`, `plumes`, `racines`, `sans_boucle`, `sorcier_debout`, `vague` |
| Terre (`terre/`) | M1, plus grave, écho | 10 erreurs, trois phrases chacune : `acide`, `bruit`, `case`, `colonne`, `dos`, `examen`, `implosion`, `orbe`, `silence`, `trou` |
| Foudre (`foudre/`) | M3, plus grave, écho | 6 erreurs, trois phrases chacune : `chute`, `examen`, `fil`, `grand_eclair`, `moities`, `pylones` |
