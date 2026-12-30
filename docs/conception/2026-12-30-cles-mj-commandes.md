# Clés MJ : les commandes du chat et de la porte MCP

Première passe, **lue dans le code** (`Commandes.ajouter`, `_ajouter(arbre, …)`), pas encore dans le jeu qui tourne :
des commandes posées par les mondes ou en boucle peuvent manquer (celles marquées « vue seulement dans un bouton »).
La liste complète, carte par carte : `godot --headless --path . -s res://outils/lister_commandes.gd -- res://commandes.json`
(pas lancée ce soir : serveur chargé).

« Change la partie » : non si la commande déclare `lecture` ou `hors_partie` ; dans le doute (rien déclaré), oui,
comme `Commandes.change_la_partie()`. « Bouton livré » : sa ligne est dans `a_tester.json` ou une fiche d'essai.
« Proposé » : libre (aide, `/histoire_passer`, `/stop`, capture et chat) ou MJ. Un bouton livré marche pour tous par sa ligne exacte.

| Commande | Change la partie | Bouton livré | Proposé | Où |
|---|---|---|---|---|
| `/aide` | oui | non | libre | terminal_test.gd |
| `/avion` | oui | non | MJ | soldat/avion.gd |
| `/barre` | oui | non | MJ | commandes_sorts.gd |
| `/benkei` | oui | fiche | MJ (bouton : permis) | actions_essai.gd |
| `/boucle` | oui | à tester/essai | MJ (bouton : permis) | boss_final/ossature/essai_mj.gd |
| `/capture` | non | non | libre | terminal_test.gd |
| `/cethiel` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |
| `/chrono` | oui | non | MJ | boss_final/ossature/essai_mj.gd |
| `/degats` | oui | fiche | MJ (bouton : permis) | regle_degats.gd |
| `/degats_tableau` | oui | fiche | MJ (bouton : permis) | regle_degats.gd |
| `/dragons` | oui | fiche, à tester/essai | MJ (bouton : permis) | duel_dragons/duel_dragons.gd |
| `/element` | oui | non | MJ | boss_final/ossature/essai_mj.gd |
| `/ennemi` | oui | fiche | MJ (bouton : permis) | actions_essai.gd |
| `/ennemis_appeler` | oui | fiche | MJ (bouton : permis) | actions_essai.gd |
| `/ennemis_retirer` | oui | non | MJ | actions_essai.gd |
| `/essai_ajouter` | oui | non | MJ | actions_essai.gd |
| `/essai_cocher` | oui | non | MJ | actions_essai.gd |
| `/essai_retirer` | oui | non | MJ | actions_essai.gd |
| `/essais_lire` | oui | non | MJ | actions_essai.gd |
| `/etat` | oui | non | MJ | actions_essai.gd |
| `/facon` | oui | fiche, à tester/essai | MJ (bouton : permis) | facons_de_jouer.gd |
| `/fantome` | oui | fiche | MJ (bouton : permis) | fantomes_de_la_carte.gd |
| `/fenetre` | oui | fiche | MJ (bouton : permis) | actions_essai.gd |
| `/garlon` | oui | fiche | MJ (bouton : permis) | actions_essai.gd |
| `/garm` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |
| `/geant` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |
| `/geste` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |
| `/heros` | oui | non | MJ | actions_essai.gd |
| `/histoire` | oui | à tester/essai | MJ (bouton : permis) | histoire/histoire.gd |
| `/histoire_choix` | oui | non | MJ | histoire/histoire.gd |
| `/histoire_passer` | oui | non | libre | histoire/histoire.gd |
| `/hostile` | oui | non | MJ | soldat/soldat_du_futur.gd |
| `/immortel` | oui | non | MJ | terminal_test.gd |
| `/infernal` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |
| `/kill` | non | non | libre | terminal_test.gd |
| `/lieu` | oui | fiche, à tester/essai, à tester/grand_siege | MJ (bouton : permis) | grand_siege/carte.gd |
| `/longue_vue` | oui | fiche, à tester/essai | MJ (bouton : permis) | terminal_test.gd |
| `/longue_vue_commune` | oui | non | MJ | terminal_test.gd |
| `/loup` | oui | non | MJ | loup_de_la_carte.gd |
| `/lumiere` | oui | non | MJ | actions_essai.gd |
| `/message` | non | non | libre | terminal_test.gd |
| `/meteorite` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |
| `/monde` | oui | fiche | MJ (bouton : permis) | actions_essai.gd |
| `/montrer` | oui | fiche | MJ (bouton : permis) | actions_essai.gd |
| `/mur` | oui | à tester/essai | MJ (bouton : permis) | vue seulement dans un bouton |
| `/necromancien` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |
| `/niveau` | oui | non | MJ | commandes_styles.gd |
| `/nuit` | oui | à tester/grand_siege | MJ (bouton : permis) | grand_siege/carte.gd |
| `/objet_changer` | oui | non | MJ | actions_essai.gd |
| `/objet_donner` | oui | fiche, à tester/essai | MJ (bouton : permis) | actions_essai.gd |
| `/objet_retirer` | oui | non | MJ | actions_essai.gd |
| `/objets_plafonner` | oui | non | MJ | actions_essai.gd |
| `/p` | non | non | libre | terminal_test.gd |
| `/phase` | oui | à tester/essai | MJ (bouton : permis) | boss_final/ossature/essai_mj.gd |
| `/plateforme` | oui | fiche, à tester/essai | MJ (bouton : permis) | boss_final/ossature/essai_mj.gd |
| `/plongeon` | oui | fiche | MJ (bouton : permis) | plongeon.gd |
| `/porte` | oui | non | MJ | chateau_cassable.gd |
| `/poser` | oui | fiche | MJ (bouton : permis) | actions_essai.gd |
| `/print` | non | non | libre | terminal_test.gd |
| `/reglage` | oui | non | MJ | actions_essai.gd |
| `/reglages` | oui | non | MJ | actions_essai.gd |
| `/rempart` | oui | non | MJ | tour_des_remparts.gd |
| `/rocher` | oui | non | MJ | rochers_roulants.gd |
| `/sort_ranger` | oui | non | MJ | actions_essai.gd |
| `/souris` | oui | non | MJ | actions_essai.gd |
| `/stop` | non | non | libre | terminal_test.gd |
| `/style` | oui | non | MJ | commandes_styles.gd |
| `/systeme` | oui | non | MJ | panneau_f1.gd |
| `/talent_mettre` | oui | non | MJ | actions_essai.gd |
| `/talents` | oui | non | MJ | commandes_sorts.gd |
| `/talents_lire` | oui | à tester/essai | MJ (bouton : permis) | actions_essai.gd |
| `/teleporter` | oui | non | MJ | actions_essai.gd |
| `/ulti` | oui | non | MJ | commandes_styles.gd |
| `/vague` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |
| `/voleur` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |
| `/vorndrak` | oui | fiche | MJ (bouton : permis) | vue seulement dans un bouton |

76 commandes : 70 changent la partie, 34 servent à un bouton livré.
