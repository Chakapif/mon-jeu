extends SceneTree
## =============================================================================
## test_soldats_du_siege.gd — Nos soldats du rempart frappent vraiment, et ne gagnent pas seuls
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_soldats_du_siege.gd
## Un poste, une longue file à l'échelle, le héros loin qui ne fait rien : combien de temps le
## poste tient avec ses six hommes, puis avec des hommes qui ne blessent personne. Leurs coups
## portent quand la lame passe, et le journal en fait une ligne regroupée. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _dit(morceau: String) -> Array[String]:
	return _lignes.filter(func(l: String) -> bool: return morceau in l)


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	_heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	var regles: Dictionary = _nuit.reglages["defenseurs"]
	# Pour régler : « -- frappe=0.1 arc=0.08 releve=15 seul » essaie d'autres nombres, sans le reste.
	var essai := {}
	for arg: String in OS.get_cmdline_user_args():
		if "=" in arg:
			essai[arg.get_slice("=", 0)] = arg.get_slice("=", 1).to_float()
	if essai.has("frappe"):
		regles["frappe_part"] = essai["frappe"]
	if essai.has("arc"):
		regles["arc"]["part"] = essai["arc"]
	if essai.has("releve"):
		regles["renforts"]["releve_s"] = essai["releve"]
	if "seul" in OS.get_cmdline_user_args():
		var r := await _tenir_seuls()
		print("REGLAGE %s : %.0f s, %d tués (%.1f par minute), %d renforts" % [essai, r["s"], r["tues"], r["tues"] / maxf(r["s"] / 60.0, 0.01), r["renforts"]])
		quit(0)
		return
	var avec := await _tenir_seuls()
	_verifier(_dit("les nôtres, ces").size() > 0, "le journal regroupe leurs coups : « %s »" % (_dit("les nôtres, ces")[0] if _dit("les nôtres, ces").size() > 0 else ""))
	var par_minute: float = avec["tues"] / maxf(avec["s"] / 60.0, 0.01)
	# Choix provisoire : un poste tenu par les nôtres seuls tue vraiment, cinq par minute au moins.
	_verifier(par_minute >= 5.0, "seuls, ils tuent pour de vrai : %d tués en %.0f s, %.1f par minute" % [avec["tues"], avec["s"], par_minute])
	_verifier(_dit("laisse, sans hasard").is_empty(), "ceux qu'ils abattent ne laissent rien à fouiller (%d)" % _dit("laisse, sans hasard").size())
	_verifier(avec["tombes"] > 0, "ils prennent des coups et tombent : %d à terre" % avec["tombes"])
	var chutes := _dit("un défenseur tombe à")
	_verifier(chutes.size() > 0 and chutes.all(func(l: String) -> bool: return "achevé par" in l and ("frappé par" in l or "aucun coup" in l) and ("le héros à" in l or "sans héros" in l)),
		"le journal dit qui l'achève, qui l'a frappé et ce qu'il faisait : « %s »" % (chutes[0] if chutes.size() > 0 else ""))
	_verifier(avec["renforts"] > 0 and avec["renforts"] <= int(regles["renforts"]["nombre"]), "la réserve monte prendre la place des tombés : %d renforts partis, pas plus que la réserve (%d)" % [avec["renforts"], int(regles["renforts"]["nombre"])])
	var frappe: float = regles["frappe_part"]
	var arc: float = regles["arc"]["part"]
	regles["frappe_part"] = 0.0
	regles["arc"]["part"] = 0.0
	var sans := await _tenir_seuls()
	regles["frappe_part"] = frappe
	regles["arc"]["part"] = arc
	# Encore avec eux, la nuit reprise comme pour « sans » : la première se joue sur une nuit neuve.
	var encore := await _tenir_seuls()
	print("SOLDATS : seul, le poste tient %.0f s puis %.0f s avec ses hommes, %.0f s s'ils ne blessaient personne" % [avec["s"], encore["s"], sans["s"]])
	# Le temps que tient un poste change trop d'une fois à l'autre (de 77 à 300 s, où l'essai s'arrête) : ce sont les
	# ennemis abattus qui disent si leurs coups comptent.
	var arme: float = encore["tues"] / maxf(encore["s"] / 60.0, 0.01)
	var inoffensif: float = sans["tues"] / maxf(sans["s"] / 60.0, 0.01)
	_verifier(arme >= 5.0 and arme > 5.0 * inoffensif, "ce sont leurs coups qui abattent : %.1f tués par minute, %.1f s'ils ne blessaient personne" % [arme, inoffensif])
	_verifier(avec["s"] >= 45.0, "seuls, ils tiennent le temps que le héros arrive (%.0f s)" % avec["s"])
	await _sans_le_heros()
	print("SOLDATS DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# La nuit entière, le héros à l'abri devant la salle, qui ne fait rien : ils se battent, mais ne la gagnent pas sans lui.
func _sans_le_heros() -> void:
	var fin := []
	_nuit.finie.connect(func(tenu: bool) -> void: fin.append(tenu))
	_nuit.recommencer()
	fin.clear()
	var depuis := _lignes.size()
	while fin.is_empty() and _nuit.heure < 14.0 * 60.0:
		_heros.global_position = Vector3(0, 7.1, 74)
		await _images(10)
		root.get_node("Joueur").personnage.restaurer_tout()
	var pris := _lignes.slice(depuis).filter(func(l: String) -> bool: return "est pris : son feu s'éteint" in l)
	_verifier(fin == [false], "sans le héros, la nuit est perdue avant l'aube, à %d:%02d ; %d poste(s) pris sans lui" % [int(_nuit.heure) / 60, int(_nuit.heure) % 60, pris.size()])


# Le poste du milieu, une file sans fin, personne pour aider : jusqu'à ce que le feu soit pris.
func _tenir_seuls() -> Dictionary:
	_nuit.recommencer()
	await _images(10)
	_nuit._passer(_nuit.Acte.ECHELLES)
	_nuit._attente_echelle = 100000.0
	_heros.global_position = Vector3(0, 0.05, 40)
	var poste: Node3D = _nuit.postes[1]
	poste.dresser(200)
	var depuis := _lignes.size()
	var debut: float = _nuit.heure
	var tenu_s := 0.0
	# Le poste débordé, ils peuvent enfoncer la grande porte par-dedans : la nuit repart, et ce poste n'existe plus.
	while is_instance_valid(poste) and not poste.est_pris and _nuit.heure < debut + 300.0:
		tenu_s = _nuit.heure - debut
		await _images(30)
		_nuit._attente_echelle = 100000.0
		root.get_node("Joueur").personnage.restaurer_tout()
	var lignes := _lignes.slice(depuis)
	var pris: bool = not is_instance_valid(poste) or poste.est_pris
	var compte := {"s": tenu_s, "lances": 0, "tues": 0, "tombes": 0,
		"renforts": lignes.filter(func(l: String) -> bool: return "un renfort monte" in l).size(),
		"arrives": 0 if not is_instance_valid(poste) else poste.defenseurs.filter(func(h: Node3D) -> bool: return h.has_method("monter_a") and h.etat != h.Etat.COURT and h.global_position.distance_to(poste.global_position) < 8.0 and h.place.distance_to(h.global_position) < 0.5).size()}
	for l: String in lignes:
		if "les nôtres, ces" in l:
			for morceau: String in l.get_slice(" s : ", 1).split(" ; "):
				var mots := morceau.split(" ")
				if "nos lances" in morceau:
					compte["lances"] += int(morceau.get_slice(": ", 1).get_slice(" ", 0))
				if "tués" in morceau:
					compte["tues"] += int(morceau.get_slice("coups, ", 1).get_slice(" ", 0))
				if "tombés des nôtres" in morceau:
					compte["tombes"] += int(mots[mots.size() - 1])
	print("   le poste %s après %.0f s (%d coups de lance, %d tués, %d des nôtres à terre, %d renforts partis, %d à leur place sur le mur)" % [
		"est pris" if pris else "tient encore", compte["s"], compte["lances"], compte["tues"], compte["tombes"], compte["renforts"], compte["arrives"]])
	return compte


func _images(n: int) -> void:
	for i in n:
		await physics_frame
