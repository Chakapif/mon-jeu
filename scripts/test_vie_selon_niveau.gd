extends SceneTree
## =============================================================================
## test_vie_selon_niveau.gd — Cethiel dure deux minutes, le dragon vert trois vols
## =============================================================================
##   godot --headless --path . -s res://scripts/test_vie_selon_niveau.gd
##
## Calcul sur les données de la carte d'essai, aux niveaux 1, 10, 30 et 60.

const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Cible := preload("res://scripts/dragon_cible.gd")
const NIVEAUX := [1, 10, 30, 60]

var _echecs := 0


func _initialize() -> void:
	var capacites := {}
	for fichier in ["res://scripts/bdd/data/capacites.json", "res://scripts/bdd/data/essai/capacites.json"]:
		for fiche in _lire(fichier):
			capacites.get_or_add(fiche["id"], {}).merge(fiche, true)
	var par_niveau := 0.1
	for classe in _lire("res://scripts/bdd/data/essai/classes.json"):
		par_niveau = classe.get("gain_degats_par_niveau", par_niveau)
	var dragon: Dictionary = _lire("res://scripts/bdd/data/dragon_combat.json")
	var au_sol_s: float = _lire("res://scripts/bdd/data/dragon_attaques.json")["pique"]["au_sol_s"]
	var part := VieSelonNiveau.reglage("part_reelle")
	for niveau in NIVEAUX:
		var fiches: Array = []
		for fiche in capacites.values():
			if fiche.has("degats"):
				var copie: Dictionary = fiche.duplicate()
				copie["degats"] = roundi(fiche["degats"] * (1.0 + par_niveau * (niveau - 1)))
				fiches.append(copie)
		var contact := VieSelonNiveau.reglage("part_contact")
		var possible := _possible(fiches, 120.0, contact)
		var deux_minutes := part * possible.x + contact * possible.y
		var pv := roundi(deux_minutes)
		var duree := pv / (deux_minutes / 120.0)
		_verifier(duree >= 105.0 and duree <= 135.0,
				"niveau %d : Cethiel %d PV, %.0f s à chaque combat" % [niveau, pv, duree])
		var en_vol := VieSelonNiveau.reglage("part_contact_en_vol")
		var degats := _possible(fiches, VieSelonNiveau.reglage("dragon_vol_s"), en_vol)
		var vol := degats.x + en_vol * degats.y
		var a_70 := VieSelonNiveau.reglage("dragon_part_du_vol") * degats.x + en_vol * degats.y
		var vie := roundi(3.0 * a_70)
		var vols := _vols(dragon, vie, vol, 0, 0.0)
		var a_la_part := _vols(dragon, vie, a_70 + 1.0, 0, 0.0)
		_verifier(vols == 3 and a_la_part == 3,
				"niveau %d : dragon %d PV, 3 vols à 70 %% (%d) comme à 100 %% (%d), sans coup au sol"
				% [niveau, vie, a_la_part, vols])
		# Un piqué toutes les 10 s, sur la montée (105 s) et le combat au sol.
		var sol := _possible(fiches, au_sol_s, contact)
		var coup := part * sol.x + contact * sol.y
		for cas in [["sans coup au sol", 0], ["avec les piqués", int((105.0 + 120.0) / 10.0)]]:
			vols = _vols(dragon, vie, part * degats.x + en_vol * degats.y, cas[1], coup)
			# Une montée par vol, et Cethiel à relever avant chacun.
			print("niveau %d, joueur à %d %%, %s : %d vols, environ %.0f min"
					% [niveau, roundi(part * 100.0), cas[0], vols, vols * (120.0 + 105.0 + 30.0) / 60.0])
			_verifier(vols >= 3, "niveau %d : jamais moins de trois vols" % niveau)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# x : la barre ; y : l'auto-attaque au contact permanent, quand son système est
# allumé sur la carte d'essai.
func _possible(fiches: Array, duree: float, contact: float) -> Vector2:
	var barre := fiches.filter(func(f): return f["id"] != VieSelonNiveau.AUTO)
	var systemes: Dictionary = _lire("res://scripts/bdd/data/essai/systemes.json")
	var auto := {}
	if systemes.get(VieSelonNiveau.SYSTEME_AUTO, false):
		for f in fiches:
			if f["id"] == VieSelonNiveau.AUTO:
				auto = f
	var compte := {}
	var total := VieSelonNiveau.enchainer(barre, duree, compte, contact * auto["degats"]
			/ auto["delai_recharge"] if not auto.is_empty() else 0.0)
	var seule := 0.0
	if not auto.is_empty():
		seule = VieSelonNiveau.auto_attaques(auto["degats"], auto["delai_recharge"],
				duree - compte.get("incantation_s", 0.0))
	return Vector2(total, seule)


# Vols jusqu'à la mort : avant chacun, « piques » coups au sol de « coup » dégâts.
func _vols(dragon: Dictionary, vie: int, par_vol: float, piques: int, coup: float) -> int:
	var cible: CharacterBody3D = Cible.new({"points_de_vie": vie})
	cible.touchable = true
	var vols := 0
	while cible.personnage.obtenir_pv() > 0 and vols < 20:
		var sol: Array = dragon["paliers_au_sol_sixiemes"]
		cible.plancher = maxi(roundi(vie * float(sol[mini(vols, sol.size() - 1)]) / 6.0), 1)
		for i in piques:
			cible.subir_degats(roundi(coup))
		var air: Array = dragon["paliers_en_vol_sixiemes"]
		cible.plancher = roundi(vie * float(air[mini(vols, air.size() - 1)]) / 6.0)
		cible.subir_degats(roundi(par_vol))
		vols += 1
	cible.free()
	return vols


func _lire(chemin: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(chemin))


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
