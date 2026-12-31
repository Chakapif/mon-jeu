#!/usr/bin/env python3
"""Écrit choix.json : quel clip pour quel emplacement (paquet 1). Une ligne par évènement :
nom, clips FSD50K ou fichiers du dépôt, réglages de fabrication, réglages du jeu."""
import json, os
G = lambda t: f"asetrate=44100*{t},aresample=44100"          # plus grave et plus lent (t < 1)
PIERRE = "aecho=0.8:0.6:55|95|160:0.35|0.25|0.15"            # un écho de pierre
LOIN = "lowpass=f=2600,aecho=0.8:0.7:180|320|520:0.4|0.3|0.2"
K = "assets/sons/kenney_rpg/"
CRI = {"volume_db": -2, "portee": 45, "hauteur": .08}
C = {
 # --- la cloche de la cour, et le grand siège
 "cloche_du_chateau": (["219047"], {"filtre": G(.8), "duree_s": 6}, {"volume_db": 0, "portee": 140}),
 "siege_cor_des_morts": (["361681"], {"filtre": G(.62) + "," + LOIN, "duree_s": 9}, {"volume_db": 0}),
 "siege_cor_du_mur": (["361680"], {"filtre": G(.85) + "," + PIERRE, "duree_s": 5}, {"volume_db": -2}),
 "siege_cor_des_secours": (["361677"], {"filtre": G(.85) + "," + LOIN, "duree_s": 7}, {"volume_db": -1}),
 "siege_cor_de_la_charge": (["361688"], {"filtre": G(.85) + "," + PIERRE, "duree_s": 7}, {"volume_db": 0}),
 "siege_cadence": (["373914", "373910"], {"filtre": G(.7) + "," + LOIN, "duree_s": 3}, {"volume_db": -3}),
 "siege_echelle": (["190020", "190025"], {"filtre": G(.6) + "," + PIERRE, "duree_s": 2}, {"volume_db": 0, "portee": 50, "hauteur": .08}),
 "siege_belier": (["256857", "336391"], {"filtre": G(.5) + "," + PIERRE, "duree_s": 2}, {"volume_db": 5, "portee": 110, "hauteur": .05}),
 "siege_porte_tombe": (["209772"], {"filtre": G(.7) + "," + PIERRE, "duree_s": 4}, {"volume_db": 5, "portee": 140}),
 "siege_pluie": (["334149"], {"boucle": True, "niveau_db": -24}, {"volume_db": -8, "bus": "Ambiance"}),
 "siege_poste_pris": (["428611"], {"filtre": G(.8), "duree_s": 4}, {"volume_db": 0, "portee": 110}),
 "siege_mur_tremble": (["93959"], {"filtre": G(.5) + ",lowpass=f=900," + PIERRE, "duree_s": 1.4}, {"volume_db": 4, "portee": 120, "hauteur": .05}),
 "siege_mur_tombe": (["132929"], {"filtre": G(.8), "duree_s": 7}, {"volume_db": 6, "portee": 170}),
 "siege_cloche_de_l_aube": (["394148"], {"filtre": G(.85), "duree_s": 12}, {"volume_db": -2}),
 "siege_cri_de_la_charge": (["323080", "323083", "402645"], {"filtre": G(.88) + "," + LOIN, "duree_s": 4}, {"volume_db": 0}),
 "siege_galop": (["392235", "392237"], {"duree_s": 7}, {"volume_db": 0}),
 "siege_choc_de_la_charge": (["232358"], {"filtre": G(.8), "duree_s": 3}, {"volume_db": 4, "portee": 90}),
 "siege_defenseur_tombe": (["85554", "198121"], {"filtre": G(.88), "duree_s": 2}, {"volume_db": -2, "portee": 50, "hauteur": .08}),
 "siege_herse_soulevee": (["171510"], {"filtre": G(.6) + "," + PIERRE, "duree_s": 4}, {"volume_db": 6, "portee": 130, "ton": 0.8}),  # 31/12 : bien plus fort, plus grave, entendu du rempart
 "siege_herse_retombe": (["336888"], {"filtre": G(.7) + "," + PIERRE, "duree_s": 3}, {"volume_db": 4, "portee": 90}),
 "siege_tonnerre": (["434352", "155833"], {"filtre": LOIN, "duree_s": 6}, {"volume_db": -4, "bus": "Ambiance"}),
 # --- les ennemis (paquet 2) : un cri quand ils voient le héros, un autre quand ils frappent
 # (sons_jeu.gd, cri_alerte_<famille> et cri_attaque_<famille> ; familles de pnjs.json)
 "cri_alerte_squelette": (["202102"], {"filtre": G(.9) + "," + PIERRE, "duree_s": 1.5}, CRI),
 "cri_attaque_squelette": (["166737"], {"filtre": G(.9), "duree_s": .8}, CRI),
 "cri_alerte_draugr": (["377337", "426229"], {"filtre": G(.8) + "," + PIERRE, "duree_s": 2}, CRI),
 "cri_attaque_draugr": (["186673"], {"filtre": G(.85), "duree_s": 1}, CRI),
 "cri_alerte_gardien": (["326743", "410343"], {"filtre": G(.8), "duree_s": 2.5}, {**CRI, "portee": 70}),
 "cri_attaque_gardien": (["186673"], {"filtre": G(.7), "duree_s": 1}, {**CRI, "portee": 60}),
 "cri_alerte_gobelin": (["202096"], {"duree_s": 1.5}, CRI),
 "cri_attaque_gobelin": (["202095"], {"duree_s": .8}, CRI),
 "cri_alerte_fantome": (["211604"], {"filtre": PIERRE, "duree_s": 2.5}, CRI),
 "cri_alerte_necromancien": (["400503"], {"filtre": G(.85) + "," + PIERRE, "duree_s": 2.5}, CRI),
 "cri_alerte_infernal": (["333010"], {"filtre": G(.8), "duree_s": 2}, {**CRI, "portee": 60}),
 "cri_attaque_infernal": (["410343"], {"filtre": G(.9), "duree_s": 1}, CRI),
 "cri_alerte_elephant": (["350424"], {"filtre": G(.8), "duree_s": 2.5}, {**CRI, "portee": 90}),
 "cri_alerte_dragonnet": (["121893"], {"filtre": G(.75), "duree_s": 1.5}, CRI),
 # --- le Soldat du futur
 "soldat_tir": (["391180", "371041", "388054"], {"duree_s": .9}, {"volume_db": -4, "hauteur": .04}),
 "soldat_douille": (["158993", "158997"], {"duree_s": 1.2, "niveau_db": -26}, {"volume_db": -8, "portee": 15, "hauteur": .1}),
 "soldat_vide": ([K + "metalClick.ogg"], {}, {"volume_db": -2}),
 "soldat_chargeur_retire": (["386203"], {"duree_s": .5}, {"volume_db": -6}),
 "soldat_chargeur_mis": ([K + "metalLatch.ogg"], {"filtre": G(.8)}, {"volume_db": -2}),
 "soldat_culasse": (["198952"], {"duree_s": .7}, {"volume_db": -3}),
 "soldat_impact_decor": (["267341", "96635", "96636"], {"duree_s": .9}, {"volume_db": -4, "portee": 70, "hauteur": .1}),
 "soldat_impact_corps": (["413292", "175345"], {"filtre": G(.8), "duree_s": .3}, {"volume_db": -2, "portee": 60, "hauteur": .1}),
 "soldat_tete": (["258179"], {"duree_s": .35}, {"volume_db": -8}),
 "soldat_goupille": (["386204"], {"filtre": G(1.4), "duree_s": .4}, {"volume_db": -6}),
 "soldat_grenade_rebond": (["54850"], {"duree_s": .5}, {"volume_db": -4, "portee": 30, "hauteur": .1}),
 "soldat_grenade_explosion": (["367622"], {"duree_s": 3}, {"volume_db": 4, "portee": 130, "hauteur": .04}),
 "soldat_or": (["352669"], {"duree_s": .8}, {"volume_db": -6, "portee": 60}),
 "soldat_fusil_leve": ([K + "beltHandle1.ogg"], {}, {"volume_db": -4}),
 "soldat_fusil_baisse": ([K + "beltHandle2.ogg"], {}, {"volume_db": -6}),
 "soldat_roulade": ([K + "cloth3.ogg"], {"filtre": G(.8)}, {"volume_db": -2}),
 "soldat_accroupi": ([K + "handleSmallLeather.ogg"], {}, {"volume_db": -6}),
 "soldat_avion_arrive": (["215447"], {"duree_s": 6}, {"volume_db": 0}),
 "soldat_avion_canon": (["162258"], {"duree_s": 1.5}, {"volume_db": -2, "hauteur": .04}),
 "soldat_avion_obus_impact": (["388329"], {"filtre": LOIN, "duree_s": 3}, {"volume_db": 2, "portee": 220, "hauteur": .06}),
 "soldat_avion_bombe": ([K + "metalPot1.ogg"], {"filtre": G(.55)}, {"volume_db": 0}),
 "soldat_avion_bombe_impact": (["353928"], {"filtre": G(.8), "duree_s": 5}, {"volume_db": 6, "portee": 300}),
 "soldat_avion_touche": (["337354"], {"duree_s": 1}, {"volume_db": -2}),
 # --- le Tisseombre
 "trait_du_vide": (["135508"], {"filtre": G(.7), "duree_s": 1.2}, {"volume_db": -6, "hauteur": .05}),
 "trait_du_vide_impact": (["413219"], {"filtre": G(.8), "duree_s": 1.2}, {"volume_db": -4, "portee": 40, "hauteur": .06}),
 "malediction": (["143902"], {"filtre": G(.75) + "," + PIERRE, "duree_s": 2.5}, {"volume_db": -4}),
 "dernier_mot": (["413220"], {"filtre": G(.55) + "," + PIERRE, "duree_s": 2.5}, {"volume_db": 0}),
 "forme_du_vide": (["257784"], {"filtre": G(.8) + "," + PIERRE, "duree_s": 4}, {"volume_db": -3}),
 "tisseombre_abandon": (["211707"], {"filtre": G(.7) + "," + PIERRE, "duree_s": 3}, {"volume_db": 0}),
 "tisseombre_alerte": (["238929"], {"filtre": "lowpass=f=700", "duree_s": 2.5}, {"volume_db": 2}),
 "tisseombre_coupe": (["135508"], {"filtre": "areverse," + G(.6), "duree_s": 1.2}, {"volume_db": -5}),
 "tisseombre_gagne": (["193809"], {"filtre": G(.8) + "," + PIERRE, "duree_s": 3}, {"volume_db": -4}),
 "tisseombre_epuise": (["317477"], {"filtre": G(.85), "duree_s": 3}, {"volume_db": -4}),
}
d = {n: {"clips": [c if "/" in c else ["dev", c] for c in clips], **fab, "jeu": jeu} for n, (clips, fab, jeu) in C.items()}
json.dump(d, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "choix.json"), "w", encoding="utf8"), ensure_ascii=False, indent=1)
print(len(d), "évènements,", sum(len(x["clips"]) for x in d.values()), "fichiers")
