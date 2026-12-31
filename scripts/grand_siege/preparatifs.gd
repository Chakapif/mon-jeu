extends Node3D
## =============================================================================
## preparatifs.gd — Avant l'assaut : cinq choses à faire, du temps pour trois
## =============================================================================
## Le feu du signal (l'aube vient plus tôt), les étais de la porte, les pierres au-dessus
## d'elle, l'huile du poste du milieu, la barricade de la cour. Rien ne dit lesquelles choisir.
## Ce qui est prêt sert ensuite : une pierre se jette sur le bélier, l'huile brûle une échelle.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")

const TROP_TARD := "trop tard : l'assaut a commencé"

var nuit: Node3D
var faits: Array[String] = []

var _regles: Dictionary
var _signal: Node3D
var _pierres: Array[Node3D] = []
var _chaudron: Node3D
var _barricade: Node3D
var _versee := false


func _ready() -> void:
	name = "Preparatifs"
	_regles = nuit.reglages["preparatifs"]
	var bucher := Forteresse.poser(self, "brasero", _ou("signal"))
	bucher.scale = Vector3.ONE * 1.6
	_signal = Flamme.poser(bucher, Vector3(0, 0.75, 0), 1.7, 16.0, 3.4)
	_signal.force = 0.0
	# Une seule zone pour le feu : l'allumer pendant l'attente, attendre une autre nuit à l'aube.
	_offrir("signal", bucher, Vector3(1.6, 2.2, 1.6), 4.0, func() -> void: _signal.force = 1.0, {
		"texte": func() -> String: return "attendre une autre nuit" if nuit.acte == nuit.Acte.AUBE else "",
		"action": func() -> bool:
			nuit.recommencer.call_deferred()
			return true,
		"refus": func() -> String: return "le feu du signal brûle déjà"})
	_etayer_par_la_porte()
	var tas := _place("pierres")
	for i in int(_regles["pierres"]["nombre"]):
		var bloc := Forteresse.vue("bloc")
		bloc.position = Vector3(-0.95 + i * 0.95, 0.02, -2.0)
		bloc.rotation.y = i * 1.3
		bloc.visible = false
		tas.add_child(bloc)
		_pierres.append(bloc)
	_offrir("pierres", tas, Vector3(3.4, 2.0, 1.8), 3.2, func() -> void:
		for bloc in _pierres:
			bloc.visible = true)
	var bord := Node3D.new()
	bord.position = Vector3(0, 0, -2.0)
	tas.add_child(bord)
	var jeter = ZoneACliquer.poser(bord, Vector3(3.2, 1.4, 1.2), 3.4, _texte_des_pierres, _jeter)  # sans type : ses membres à elle
	jeter.refus = _refus_des_pierres
	_chaudron = Forteresse.poser(self, "chaudron", _ou("huile"))
	# Une seule zone pour le chaudron : le remplir pendant l'attente, le verser une fois plein.
	_offrir("huile", _chaudron, Vector3(1.95, 1.75, 1.25), 3.0, func() -> void: pass,
		{"texte": _texte_de_l_huile, "action": _verser, "refus": _refus_de_l_huile})
	var lieu := _place("barricade")
	_offrir("barricade", lieu, Vector3(5.0, 2.0, 2.4), 4.2, _dresser_la_barricade)
	add_to_group(Navigation.CONSTRUCTIONS)


func fait(nom: String) -> bool:
	return nom in faits


func _ou(nom: String) -> Vector3:
	var p: Array = _regles[nom]["ou"]
	return Vector3(p[0], p[1], p[2])


func _place(nom: String) -> Node3D:
	var place := Node3D.new()
	place.position = _ou(nom)
	add_child(place)
	return place


# Possible pendant l'attente seulement, une fois. [param ensuite] (« texte », « action »,
# « refus », « trop_tard ») : ce que la même zone offre une fois préparé, ou à un autre moment
# de la nuit, et ce qu'elle dit quand rien ne s'y fait.
func _offrir(nom: String, objet: Node3D, taille: Vector3, portee: float, resultat: Callable, ensuite := {}) -> void:
	var zone = ZoneACliquer.poser(objet, taille, portee, Callable(), Callable())  # sans type : ses membres à elle
	_brancher(zone, nom, resultat, ensuite)


# Une seule zone pour la grande porte : celle de porte.gd (remettre un étai au bélier) offre
# aussi de l'étayer pendant l'attente, et s'étend sur la place de l'attente, devant elle.
func _etayer_par_la_porte() -> void:
	var zone = nuit.porte.find_children("ZoneACliquer", "", true, false)[0]  # sans type : ses membres à elle
	var etai := {"texte": zone.texte, "action": zone.action,
		"trop_tard": func() -> String: return "" if nuit.belier_la() else TROP_TARD}
	var devant: float = zone.to_local(to_global(_ou("etayer"))).z  # la place de l'attente, devant la porte
	var forme: CollisionShape3D = zone.find_children("", "CollisionShape3D", false, false)[0]
	var boite: BoxShape3D = forme.shape
	# Elle s'arrête au bois de la porte : du dehors, on n'étaie pas (sa portée ne passe plus au
	# travers, test_clic_du_siege.gd).
	var fond: float = zone.to_local(nuit.porte.to_global(Vector3(0, 0, 0.15))).z
	var bord := devant + 1.0
	boite.size.z = bord - fond
	zone.position.z += (fond + bord) / 2.0
	_brancher(zone, "etayer", func() -> void: nuit.porte.poser_des_etais(int(nuit.reglages["porte"]["etaye"])), etai)


func _brancher(zone, nom: String, resultat: Callable, ensuite: Dictionary) -> void:
	var possible := func() -> bool: return nuit.attente() and not fait(nom)
	var preparer := func() -> String: return _regles[nom]["texte"] if possible.call() and not nuit.effort.occupe() else ""
	var apres := func() -> String: return ensuite["texte"].call() if ensuite.has("texte") else ""
	zone.texte = func() -> String: return preparer.call() if preparer.call() != "" else apres.call()
	zone.action = func() -> bool:
		if preparer.call() == "":
			return ensuite["action"].call() if apres.call() != "" else false
		return nuit.effort.commencer(_regles[nom]["texte"], float(_regles[nom]["s"]), possible, func() -> void:
			faits.append(nom)
			resultat.call()
			nuit.noter("préparé : %s" % _regles[nom]["texte"]))
	zone.refus = func() -> String: return _refus_du_preparatif(nom, ensuite)


# Pourquoi rien ne se fait : ce qui est dit à portée à la place du texte, et au clic.
func _refus_du_preparatif(nom: String, ensuite: Dictionary) -> String:
	if nuit.effort.occupe():
		return ""  # déjà à l'ouvrage : rien à dire
	if fait(nom):
		return ensuite["refus"].call() if ensuite.has("refus") else ""
	if nuit.attente():
		return ""
	return ensuite["trop_tard"].call() if ensuite.has("trop_tard") else TROP_TARD


# --- Les pierres -----------------------------------------------------------------------

func pierres() -> int:
	return _pierres.filter(func(p: Node3D) -> bool: return p.visible).size()


func _peut_jeter() -> bool:
	return pierres() > 0 and nuit.belier.frappe()


func _texte_des_pierres() -> String:
	return "pousser une pierre sur le bélier" if _peut_jeter() and not nuit.effort.occupe() else ""


func _refus_des_pierres() -> String:
	if pierres() == 0:
		return "plus de pierres ici" if fait("pierres") else ""  # sinon, la zone de l'attente le dit
	if not nuit.belier.frappe():
		return "le bélier n'est pas sous les pierres"
	return ""


func _jeter() -> bool:
	return nuit.effort.commencer("pousser une pierre", float(nuit.reglages["jeter_s"]), _peut_jeter, func() -> void:
		var bloc: Node3D = _pierres.filter(func(p: Node3D) -> bool: return p.visible)[0]
		bloc.visible = false
		var chute := Forteresse.vue("bloc")
		add_child(chute)
		chute.global_position = bloc.global_position + Vector3(0, 0.9, -1.2)
		var tombe := create_tween()
		tombe.tween_property(chute, "position:y", 3.6, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tombe.parallel().tween_property(chute, "position:z", chute.position.z - 1.4, 0.75)
		tombe.parallel().tween_property(chute, "rotation:x", -3.0, 0.75)
		tombe.tween_callback(nuit.belier.ecraser)
		tombe.tween_property(chute, "position:y", -1.5, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tombe.tween_callback(chute.queue_free))


# --- L'huile ---------------------------------------------------------------------------

func _peut_verser() -> bool:
	return fait("huile") and not _versee and nuit.postes[1].echelle == nuit.postes[1].Echelle.POSEE


func _texte_de_l_huile() -> String:
	return "verser l'huile sur l'échelle" if _peut_verser() and not nuit.effort.occupe() else ""


func _refus_de_l_huile() -> String:
	if _versee:
		return "l'huile est déjà versée"
	if nuit.postes[1].echelle != nuit.postes[1].Echelle.POSEE:
		return "aucune échelle posée sous le chaudron"
	return ""


## Même avec des ennemis en haut : c'est tout l'intérêt de l'huile.
func _verser() -> bool:
	return nuit.effort.commencer("verser l'huile", 0.7, _peut_verser, func() -> void:
		_versee = true
		var poste: Node3D = nuit.postes[1]
		create_tween().tween_property(_chaudron.get_node("Modele"), "rotation:x", deg_to_rad(-24.0), 0.4)
		for i in 5:
			var feu := Flamme.poser(poste, Vector3(randf_range(-0.4, 0.4), 0.4 - i * 2.6, -2.5 - i * 0.8), 1.8, 9.0 if i % 2 == 0 else 0.0)
			feu.create_tween().tween_property(feu, "force", 0.0, 5.0).set_ease(Tween.EASE_IN)
			get_tree().create_timer(5.2, false).timeout.connect(feu.queue_free)
		poste.renverser()
		poste.repos = maxf(poste.repos, 25.0)
		nuit.noter("l'huile brûle l'échelle du milieu"))


# --- La barricade ----------------------------------------------------------------------

func _dresser_la_barricade() -> void:
	_barricade = Forteresse.poser(self, "barricade", _ou("barricade"))
	var cible := CibleDeMission.poser(_barricade, "la barricade", int(_regles["barricade"]["vie"]), 1.6)
	nuit.suite.cible_barricade = cible
	cible.detruite.connect(func(_de: Node3D) -> void:
		nuit.noter("la barricade cède")
		_barricade.queue_free()
		_barricade = null
		Navigation.refaire(self))
	Navigation.refaire(self)


## Pour la carte des chemins (navigation_ennemis.gd) : les ennemis contournent la barricade.
func ajouter_aux_chemins(geometrie: NavigationMeshSourceGeometryData3D) -> void:
	if _barricade == null:
		return
	var c := _ou("barricade")
	geometrie.add_projected_obstruction(PackedVector3Array([c + Vector3(-3.3, 0, -1.2), c + Vector3(3.3, 0, -1.2),
		c + Vector3(3.3, 0, 1.4), c + Vector3(-3.3, 0, 1.4)]), c.y - 0.5, 3.0, true)


func cacher_aux_chemins(_cachee: bool) -> void:
	pass
