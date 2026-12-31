extends "res://outils/pilote_alpha.gd"
## essai_talents.gd — Le pilote place-t-il tous ses points, met-il Soin dans sa barre, s'en sert-il ? ESSAI CIBLÉ.
##   godot --headless --path . -s res://outils/pilote_combats_essai/essai_talents.gd -- traversee=arbalete partie=res://<partie d'un pilote> reprise=essai
## Déclaré : la vie est baissée à 40 % par le code, une fois, pour l'essai du soin. Le reste, touches et souris.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | talents et soin, vie baissée à 40 %% par le code (déclaré) | NE PROUVE PAS UNE QUÊTE")
	var talents = _joueur_commun.get("talents")
	var avant: int = talents.points_restants()
	await _placer_les_points()
	await _placer_les_points()
	var barre: Array = _hud().emplacements_sorts.map(func(e) -> String: return str(e.sort_actuel.get("id", "")) if e.sort_actuel is Dictionary else "")
	var pris: Array = talents.talents().filter(func(t: Dictionary) -> bool: return talents.rang(str(t["id"])) > 0).map(func(t: Dictionary) -> String: return str(t["id"]))
	print("TALENTS | %d à placer, %d restent ; pris : %s" % [avant, talents.points_restants(), ", ".join(PackedStringArray(pris))])
	print("TALENTS | barre : %s" % ", ".join(PackedStringArray(barre)))
	var p = _personnage()
	p.definir_pv(roundi(p.obtenir_pv_max() * 0.4)) if p.has_method("definir_pv") else p.recevoir_degats(roundi(p.obtenir_pv() - p.obtenir_pv_max() * 0.4))
	await _attendre(3.0)
	var pv: int = p.obtenir_pv()
	var lance := await _se_soigner_d_un_sort(0.9)
	await _attendre(1.0)
	var bon: bool = talents.points_restants() == 0 and "soin" in barre and lance and p.obtenir_pv() > pv + p.obtenir_pv_max() * 0.2
	print("TALENTS | soin lancé : %s, vie %d → %d sur %d" % ["oui" if lance else "non", pv, p.obtenir_pv(), p.obtenir_pv_max()])
	print("TALENTS | %s" % ("VERT" if bon else "ROUGE"))
	quit(0 if bon else 1)
