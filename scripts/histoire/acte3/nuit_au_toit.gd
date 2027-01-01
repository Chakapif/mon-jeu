extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## nuit_au_toit.gd — Quête 12, la fin : les derniers morts du siège trouvent la maison
## =============================================================================
## Étape « nuit » de 12_le_visiteur.json. Quelques morts (« viennent ») arrivent de la nuit autour
## de la maison, ou du héros s'il n'en a pas. Dedans, ils frappent la porte et les murs : c'est la
## règle du jeu (maison_attaquee.gd), rien n'est ajouté ici. Tous abattus, l'étape est faite.
## La carte rouverte ou le héros parti trop loin : ceux qui restent s'en vont, puis reviennent.

const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const UnToit := preload("res://scripts/histoire/acte3/un_toit.gd")

var _dans := 0.0
var _venus: Array = []
var _la := false
var _abattus := 0


func _au_debut() -> void:
	_dans = float(etape.get("viennent_dans_s", 20.0))


## Le milieu de la maison ; INF s'il n'y en a pas.
func _la_maison() -> Vector3:
	var sols := UnToit.pieces(get_node("/root/Sauvegarde").compte).filter(func(p: Dictionary) -> bool: return p["piece"] == "sol")
	if sols.is_empty():
		return Vector3.INF
	var somme := Vector3.ZERO
	for p: Dictionary in sols:
		somme += Plan.centre(Vector3i(p["place"][0], p["place"][1], p["place"][2]))
	return somme / sols.size()


## Le repère (ecran_histoire.gd) : la vraie maison, où qu'il l'ait bâtie.
func but_de_l_histoire() -> Variant:
	var maison := _la_maison()
	return maison if maison != Vector3.INF else null


func _vivre(delta: float) -> void:
	if _la:
		_surveiller()
		return
	_dans -= delta
	if _dans <= 0.0:
		_venir()


func _venir() -> void:
	var maison := _la_maison()
	var pres := maison != Vector3.INF and distance_a(maison) <= float(etape.get("maison_m", 60.0))
	var centre: Vector3 = maison if pres else heros().global_position
	_la = true
	_abattus = 0
	_ouvrir_les_petites_pieces(true)
	var viennent: Array = etape["viennent"]
	for i in viennent.size():
		var sens := Vector3.BACK.rotated(Vector3.UP, TAU * i / viennent.size() + 0.4)
		var ou: Vector3 = centre + sens * float(etape.get("rayon_m", 22.0))
		var mort := Apparition.creer(str(viennent[i]))
		mort.name = "NuitAuToit%d" % i
		mort.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd) : la nuit finie, le toit est tranquille
		mort.add_to_group(&"de_l_histoire")
		get_tree().current_scene.add_child(mort)
		mort.deplacer_poste(Vector3(ou.x, sol(ou.x, ou.z) + 0.1, ou.z))  # son poste est là, pas au centre du monde
		mort.distance_detection = 10000.0  # il a suivi ses traces : il vient, même si le héros attend dedans
		mort.mort.connect(func() -> void: _abattus += 1)
		_venus.append(mort)
	noter("la nuit : %d morts viennent autour %s, en (%.0f, %.0f)" % [viennent.size(), "de la maison" if pres else "du héros", centre.x, centre.z])
	dire(etape.get("ils_viennent", []))


func _surveiller() -> void:
	_venus = _venus.filter(func(e: Variant) -> bool: return is_instance_valid(e) and not e.is_queued_for_deletion() and e.est_vivant())
	if _venus.is_empty():
		if _abattus >= etape["viennent"].size():
			if UnToit.a_un_lit_dans(get_node("/root/Sauvegarde").compte):  # fini pendant la nuit, il compte
				deroulement.memoire().noter("fait:maison_batie")
			finir("la nuit au toit, %d morts abattus" % _abattus)
		else:
			_recommencer("il en manque")
	elif _venus.all(func(e: Node3D) -> bool: return distance_a(e.global_position) > float(etape.get("trop_loin_m", 90.0))):
		_recommencer("le héros est parti")


func _recommencer(pourquoi: String) -> void:
	noter("la nuit : %s, ils reviendront" % pourquoi)
	_a_la_fin()
	_la = false
	_dans = float(etape.get("viennent_dans_s", 20.0))


# Même une maison d'une case ne l'abrite pas, tant que la nuit dure (maison_attaquee.gd).
func _ouvrir_les_petites_pieces(oui: bool) -> void:
	for attaque: Node in get_tree().get_nodes_in_group(Navigation.OUVERTURES):
		if "petites_pieces" in attaque:
			attaque.petites_pieces = oui


func _exit_tree() -> void:
	_ouvrir_les_petites_pieces(false)


func _a_la_fin() -> void:
	_ouvrir_les_petites_pieces(false)
	for e: Variant in _venus:
		if is_instance_valid(e):
			e.queue_free()
	_venus.clear()
