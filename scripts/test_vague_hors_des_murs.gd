extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_vague_hors_des_murs.gd — Une vague ne naît jamais à l'intérieur du château
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vague_hors_des_murs.gd
## Les portes percées, la vague va aux étals. Le héros, parti au loin, revient : elle paraissait au
## milieu du marché, sur l'étal qu'elle visait. Elle doit paraître dehors. Aucune place dehors : elle
## ne vient pas, réessaie, puis s'en va sans bloquer la suivante. Fabriqué : la vague est appelée,
## les portes percées par leur fonction, et le temps du monde poussé à la main. Code 1 si échec.

const Naissance := preload("res://scripts/naissance_ennemis.gd")
const FAITES := 12

var _nes: Array[Vector3] = []


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	await _rouvrir()
	_vagues.ennemi_venu.connect(func(e: Node3D) -> void: _nes.append(e.global_position))
	var chateau := get_first_node_in_group("chateau_cassable")
	for porte: Node3D in chateau.portes.values():
		if porte.ouverte:  # ouverte, elle ne prend aucun coup
			porte.basculer()
		porte.encaisser(99, porte.global_position, Vector3.BACK)
	_verifier(ChateauFrappe.bilan(self)[0] > 0, "un passage est ouvert dans les murs")

	print("\n-- Le héros revient, elle est aux étals --")
	await _elle_arrive(true)
	_verifier(Naissance.dans_l_enceinte(_seule._but()), "elle vise l'intérieur du château, en %s" % _seule._but().snappedf(0.1))
	_placer(DEVANT)
	await _vivre_un_peu(6.0)
	_verifier(_seule.presente and not _nes.is_empty(), "le héros revenu, elle paraît (%d)" % _nes.size())
	_aucun_dedans()
	await _l_arreter()

	print("\n-- Aucune place dehors --")
	var cotes: Array = _seule.reglages["cotes"]
	_seule.reglages["cotes"] = cotes.map(func(c: Dictionary) -> Dictionary: return c.merged({"x": 90.0, "z": 0.0}, true))
	await _elle_arrive()
	_nes.clear()
	_placer(DEVANT)
	await _vivre_un_peu(6.0)
	_verifier(_nes.is_empty() and not _vagues.en_cours(), "toutes les places refusées : personne ne naît (%d)" % _nes.size())
	_aucun_dedans()
	var reste := float(Catalogue.reglages_horloge()["evenements"]["vagues"]["reste_s"])
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.ATTENTE, reste + 30.0)
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE and _horloge.en_cours() == "", "elle s'en va, l'horloge n'est pas bloquée")

	print("\n-- La suivante --")
	_seule.reglages["cotes"] = cotes
	await _elle_arrive()
	_nes.clear()
	_placer(DEVANT)
	await _vivre_un_peu(6.0)
	_verifier(not _nes.is_empty() and _nes.size() <= _vagues._nombre, "elle vient, seule (%d sur %d)" % [_nes.size(), _vagues._nombre])
	_aucun_dedans()
	_verifier(_nb >= FAITES - 1, "tout a été vérifié : %d sur %d" % [_nb + 1, FAITES])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


# Appelée le héros au loin, elle a fini sa marche : là où elle frappe, sans être en scène.
func _elle_arrive(frappe := false) -> void:
	_placer(LOIN)
	Horloge.imposee = 1
	var refus: String = _horloge.appeler("vagues")
	Horloge.imposee = -1
	_seule._garde["intention"] = "porte"
	if _seule._garde["fiches"].is_empty():
		_seule._garde["fiches"] = _vagues.composer(maxi(_seule.numero(), 1))
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.LA, 200.0)
	_avancer_jusqu_a(func() -> bool: return false, float(_seule.reglages["marche_s"]) + 2.0)
	if frappe:  # avant son premier coup, elle garde la porte qu'elle visait ; après, elle va aux étals
		_avancer_jusqu_a(func() -> bool: return int(_seule._garde["coups"]) > 0, 60.0)
	await _secondes(0.5)
	for fiche: Dictionary in _seule._garde["fiches"]:
		fiche.erase("lieu")  # les éclaireurs gardent la leur : ici, toutes sont à trouver
	_nes.clear()
	print("   portes et murs ouverts %s, étals %d, appelée %s, intention %s, coups %d" % [ChateauFrappe.bilan(self),
		get_first_node_in_group(&"etals_pilles").etals.size(), _horloge.appele("vagues"), _seule.intention(), _seule._garde["coups"]])
	_verifier(refus == "" and _horloge.etat("vagues") == Horloge.LA and not _seule.presente, "elle est au château, sans le héros « %s »" % refus)


func _vivre_un_peu(secondes: float) -> void:
	for i in int(secondes * 2.0):
		_horloge.avancer(0.5)
		await _secondes(0.5)


func _aucun_dedans() -> void:
	var dedans := _nes.filter(func(ou: Vector3) -> bool: return Naissance.dans_l_enceinte(ou))
	_verifier(dedans.is_empty(), "aucun n'est né à l'intérieur des murs (%d) %s" % [dedans.size(), dedans.map(func(v: Vector3) -> Vector3: return v.snappedf(0.1))])


func _l_arreter() -> void:
	_vagues.commande(PackedStringArray(["stop"]))
	await _secondes(1.0)
