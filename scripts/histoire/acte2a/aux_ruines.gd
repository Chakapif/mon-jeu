extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## aux_ruines.gd — Quête 8, le chien de la porte : les ruines, Garm, la nuit des ombres
## =============================================================================
## Les ruines (ruines_sous_la_neige.gd) sont décrites dans la fiche de la quête,
## « ruines ». Chaque étape a son « mode » :
##   "arriver" : fait à « rayon_m » du milieu des ruines. « devant_la_porte » : [{"pnj",
##               "place": [x, z]}], des morts qui grattent la porte (repère des ruines) ; ils
##               se retournent quand le héros approche, comme tous les ennemis.
##   "garm"    : une arche s'ouvre devant les ruines (« arche » : place, couleur) et mène
##               au monde « monde » (mondes.json). La fiche finit l'étape par « trace ».
##   "nuit"    : à « approche_m » des ruines, la nuit tombe, la porte s'entrouvre, des
##               centaines d'ombres passent (« ombres »), une seule s'arrête devant le
##               héros (« soeur »), puis la porte se referme et le jour revient.
## « suite » : ce qui est dit, une phrase après l'autre ; « quand » : [« porte », « soeur »,
## « fin »] dit à quel moment de la nuit la phrase vient (sinon, dès le début).

const Ruines := preload("res://scripts/histoire/acte2a/ruines_sous_la_neige.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Passage := preload("res://scripts/boss_final/ossature/passage.gd")
const CielSombre := preload("res://scripts/ciel_sombre.gd")
const OMBRE := preload("res://scripts/histoire/acte2a/ombre.gdshader")
const Apparition := preload("res://scripts/apparition.gd")

var ruines: Ruines
var _arche: Node3D
var _arche_prete := false
var _ciel: CielSombre
# La nuit
var _nuit := -1.0           # secondes depuis la tombée de la nuit ; < 0 : pas encore
var _moments := {}          # ce qui a déjà eu lieu cette nuit
var _ombres: MultiMeshInstance3D
var _chemins: Array = []    # [départ (s), vitesse, écart (rad), balancement]
var _soeur: Node3D
var _bras: Node3D
var _soeur_depuis := -1.0
var _tirage := RandomNumberGenerator.new()


func _reglages_des_ruines() -> Dictionary:
	return Recit.quete(id_quete).get("ruines", {})


func _poser(carte: Node) -> void:
	if not carte is Node3D or _reglages_des_ruines().is_empty():
		return
	ruines = Ruines.poser(carte as Node3D, _reglages_des_ruines()) as Ruines
	_arche = null
	_ciel = null
	_ombres = null
	_soeur = null
	if _nuit >= 0.0:
		noter("la nuit des ombres reprend du début : la carte a été rouverte")
	_nuit = -1.0
	_moments = {}
	if str(etape.get("mode", "")) == "garm":
		_ouvrir_l_arche()
	if str(etape.get("mode", "")) == "arriver":
		_faire_gratter_la_porte(carte as Node3D)


func _faire_gratter_la_porte(carte: Node3D) -> void:
	var porte := ruines.to_global(Vector3(0.0, 0.0, 0.0))
	for quoi: Dictionary in etape.get("devant_la_porte", []):
		var ici := vecteur(quoi.get("place", [0, 2]))
		var monde := ruines.to_global(Vector3(ici.x, 0.0, ici.z))
		var mort := Apparition.creer(str(quoi.get("pnj", "squelette_guerrier")))
		mort.name = "GratteLaPorte%d" % etape.get("devant_la_porte", []).find(quoi)
		carte.add_child(mort)
		mort.global_position = Vector3(monde.x, _au_sol(monde) + 0.1, monde.z)
		mort.look_at(Vector3(porte.x, mort.global_position.y, porte.z), Vector3.UP, true)
		noter("un mort gratte la porte des ruines : %s en (%.0f, %.0f)" % [quoi.get("pnj", ""), monde.x, monde.z])


func _vivre(delta: float) -> void:
	if ruines == null or not is_instance_valid(ruines):
		_carte = null  # refaire
		return
	match str(etape.get("mode", "")):
		"arriver":
			if a_son_tour() and distance_a(ruines.global_position) <= float(etape.get("rayon_m", 20.0)):
				finir("ruines sous la neige")
		"garm":
			if _arche != null and distance_a(_arche.global_position) > 3.5:
				_arche_prete = true
		"nuit":
			_vivre_la_nuit(delta)


func _a_la_fin() -> void:
	_nettoyer()


# L'histoire peut aussi retirer ce nœud sans attendre (carte rouverte, retour d'un autre
# monde) : rien de ce qu'il a posé ne reste derrière lui.
func _exit_tree() -> void:
	_nettoyer()


func _nettoyer() -> void:
	if _ciel != null and is_instance_valid(_ciel) and _ciel.is_inside_tree() and not _ciel.is_queued_for_deletion():
		_ciel.eclaircir(2.0)
	_ciel = null
	if _arche != null and is_instance_valid(_arche) and _arche.is_inside_tree():
		_arche.fermer()
		_arche.queue_free()
		noter("l'arche des ruines s'éteint")
	_arche = null
	for posee: Node in [_ombres, _soeur]:
		if posee != null and is_instance_valid(posee):
			posee.queue_free()
	_ombres = null
	_soeur = null


# --- Garm ------------------------------------------------------------------------------

func _ouvrir_l_arche() -> void:
	var a: Dictionary = etape.get("arche", {})
	var place := vecteur(a.get("place", [0, 0, 12]))
	var ancienne := ruines.get_node_or_null("ArcheDeGarm")
	if ancienne != null:
		ancienne.name = "ArcheDeGarmRetiree"
		ancienne.queue_free()
	_arche = Passage.new()
	_arche.name = "ArcheDeGarm"
	_arche.couleur = Color(str(a.get("couleur", "b9c7ff")))
	_arche.lieu = str(a.get("voit", "neant"))
	ruines.add_child(_arche)
	_arche.position = Vector3(place.x, ruines.au_sol(Vector2(place.x, place.z)), place.z)
	_arche.rotation.y = deg_to_rad(float(a.get("tour_deg", 0.0)))
	_arche.ouvrir()
	_arche.traverse.connect(_sur_l_arche)
	_arche_prete = distance_a(_arche.global_position) > 3.5
	noter("l'arche des ruines est ouverte, vers « %s »" % etape.get("monde", ""))


func _sur_l_arche(qui: Node3D) -> void:
	if not _arche_prete or not a_son_tour() or not qui is CharacterBody3D:
		return
	_arche_prete = false
	var monde := str(etape.get("monde", "cour_de_garm"))
	var parti: bool = PassageMonde.de(qui).partir(qui as CharacterBody3D, monde)
	noter("le héros passe l'arche des ruines vers « %s » : %s" % [monde, "parti" if parti else "refusé (raison au journal)"])


# --- La nuit des ombres ----------------------------------------------------------------

func _vivre_la_nuit(delta: float) -> void:
	if _nuit < 0.0:
		if a_son_tour() and distance_a(ruines.global_position) <= float(etape.get("approche_m", 30.0)):
			_tomber_la_nuit()
		return
	_nuit += delta
	var n: Dictionary = etape.get("nuit", {})
	if not _moments.has("porte") and _nuit >= float(n.get("porte_s", 6.0)):
		_moments["porte"] = true
		ruines.ouvrir_la_porte(float(n.get("ouvre_s", 7.0)))
		_dire_le_moment("porte")
	_faire_passer(delta)
	if not _moments.has("soeur") and _nuit >= float(n.get("soeur_s", 40.0)):
		_moments["soeur"] = true
		_faire_venir_la_soeur()
	_faire_marcher_la_soeur(delta)
	if not _moments.has("ferme") and _nuit >= float(n.get("ferme_s", 75.0)):
		_moments["ferme"] = true
		ruines.fermer_la_porte(float(n.get("ferme_en_s", 5.0)))
		_dire_le_moment("fin")
	if not _moments.has("jour") and _nuit >= float(n.get("jour_s", 82.0)):
		_moments["jour"] = true
		if _ciel != null:
			_ciel.eclaircir(float(n.get("jour_en_s", 6.0)))
		noter("le jour revient sur les ruines")
	if _nuit >= float(n.get("fin_s", 90.0)):
		finir("ombres")


func _tomber_la_nuit() -> void:
	_nuit = 0.0
	_tirage.seed = 8  # la même nuit pour tous : l'ordre des ombres ne change pas
	noter("la nuit tombe sur les ruines")
	var carte := get_tree().current_scene
	var monde := carte.find_children("*", "WorldEnvironment", true, false)
	var soleil := carte.find_children("*", "DirectionalLight3D", true, false)
	if not monde.is_empty() and not soleil.is_empty():
		_ciel = CielSombre.new()
		_ciel.entre_eclairs = 0.0
		var n: Dictionary = etape.get("nuit", {})
		_ciel.intensite_ciel = float(n.get("ciel", 0.08))
		_ciel.intensite_soleil = float(n.get("soleil", 0.05))
		_ciel.teinte = Color(str(n.get("teinte", "6f7fb0")))
		ruines.add_child(_ciel)
		_ciel.environnement = _ciel.get_path_to(monde[0])
		_ciel.soleil = _ciel.get_path_to(soleil[0])
		_ciel.assombrir(float(n.get("tombe_en_s", 5.0)))
	_preparer_les_ombres()
	_dire_le_moment("")


func _dire_le_moment(moment: String) -> void:
	var phrases: Array = etape.get("suite", []).filter(func(p: Dictionary) -> bool: return str(p.get("quand", "")) == moment)
	if not phrases.is_empty():
		lancer_la_suite(phrases)


func _preparer_les_ombres() -> void:
	var o: Dictionary = etape.get("ombres", {})
	var nombre := int(o.get("nombre", 240))
	var forme := CapsuleMesh.new()
	forme.radius = float(o.get("rayon_m", 0.26))
	forme.height = float(o.get("taille_m", 1.75))
	var matiere := ShaderMaterial.new()
	matiere.shader = OMBRE
	forme.material = matiere
	var foule := MultiMesh.new()
	foule.transform_format = MultiMesh.TRANSFORM_3D
	foule.use_colors = true
	foule.mesh = forme
	foule.instance_count = nombre
	_ombres = MultiMeshInstance3D.new()
	_ombres.multimesh = foule
	_ombres.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ruines.add_child(_ombres)
	_chemins.clear()
	var de := float(o.get("premiere_s", 9.0))
	var a := float(o.get("derniere_s", 66.0))
	var ouverture := deg_to_rad(float(o.get("eventail_deg", 70.0)))
	for i in nombre:
		_chemins.append([lerpf(de, a, float(i) / maxf(nombre - 1, 1)) + _tirage.randf_range(-0.4, 0.4),
			_tirage.randf_range(float(o.get("vitesse_min", 1.1)), float(o.get("vitesse_max", 1.6))),
			_tirage.randf_range(-ouverture, ouverture) * 0.5, _tirage.randf_range(0.0, TAU)])
		foule.set_instance_color(i, Color(1, 1, 1, 0))
		foule.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO))
	noter("%d ombres vont passer" % nombre)


# Elles sortent de la porte, s'écartent en éventail et s'en vont vers le sud, sans un
# regard. Le héros sur leur chemin : elles passent au travers.
func _faire_passer(_delta: float) -> void:
	if _ombres == null:
		return
	var o: Dictionary = etape.get("ombres", {})
	var foule := _ombres.multimesh
	var seuil := ruines.to_local(ruines.seuil())
	var loin := float(o.get("loin_m", 48.0))
	var haut := float(o.get("taille_m", 1.75)) / 2.0
	for i in _chemins.size():
		var c: Array = _chemins[i]
		var t := _nuit - float(c[0])
		if t < 0.0 or t * float(c[1]) > loin + 4.0:
			foule.set_instance_color(i, Color(1, 1, 1, 0))
			continue
		var fait := t * float(c[1])
		var cap := float(c[2]) * clampf(fait / 6.0, 0.0, 1.0)
		var ici := seuil + Vector3(sin(cap), 0.0, cos(cap)) * fait
		ici.x += sin(_nuit * 0.9 + float(c[3])) * 0.12
		ici.y = ruines.au_sol(Vector2(ici.x, ici.z)) + haut
		var presence := clampf(t / 1.5, 0.0, 1.0) * clampf((loin + 4.0 - fait) / 4.0, 0.0, 1.0)
		foule.set_instance_color(i, Color(1, 1, 1, presence))
		foule.set_instance_transform(i, Transform3D(Basis(Vector3.UP, cap), ici))


func _faire_venir_la_soeur() -> void:
	var s: Dictionary = etape.get("soeur", {})
	_soeur = Node3D.new()
	var corps := MeshInstance3D.new()
	var forme := CapsuleMesh.new()
	forme.radius = float(s.get("rayon_m", 0.24))
	forme.height = float(s.get("taille_m", 1.68))
	var matiere := ShaderMaterial.new()
	matiere.shader = OMBRE
	matiere.set_shader_parameter("bord", Color(str(s.get("bord", "dfe6ff"))))
	forme.material = matiere
	corps.mesh = forme
	corps.position.y = forme.height / 2.0
	_soeur.add_child(corps)
	_bras = Node3D.new()
	_bras.position = Vector3(float(s.get("epaule_m", [0.22, 1.35])[0]), float(s.get("epaule_m", [0.22, 1.35])[1]), 0.0)
	var bras := MeshInstance3D.new()
	var long := CapsuleMesh.new()
	long.radius = 0.06
	long.height = float(s.get("bras_m", 0.68))
	long.material = matiere
	bras.mesh = long
	bras.position.y = -long.height / 2.0
	_bras.add_child(bras)
	_soeur.add_child(_bras)
	ruines.add_child(_soeur)
	_soeur.global_position = ruines.seuil()
	_soeur_depuis = 0.0
	noter("une ombre sort de la file et vient vers le héros")


# Elle vient droit sur le héros, s'arrête à « arret_m », lève le bras vers sa main
# gauche et la montre, puis reprend son chemin et se défait.
func _faire_marcher_la_soeur(delta: float) -> void:
	if _soeur == null or not is_instance_valid(_soeur) or heros() == null:
		return
	_soeur_depuis += delta
	var s: Dictionary = etape.get("soeur", {})
	var h := heros()
	var cible := h.global_position
	var vers := Vector3(cible.x - _soeur.global_position.x, 0.0, cible.z - _soeur.global_position.z)
	var montre := float(s.get("montre_s", 9.0))
	if not _moments.has("arretee"):
		if vers.length() > float(s.get("arret_m", 1.7)) and _soeur_depuis < float(s.get("vient_au_plus_s", 30.0)):
			var pas := vers.normalized() * float(s.get("vitesse", 1.5)) * delta
			_soeur.global_position += pas
			_soeur.global_position.y = _au_sol(_soeur.global_position)
			_soeur.look_at(Vector3(cible.x, _soeur.global_position.y, cible.z), Vector3.UP)
			return
		_moments["arretee"] = _soeur_depuis
		get_node("/root/Joueur").histoire.noter("vu:soeur_isaure_ombre")
		noter("l'ombre s'arrête devant le héros, à %.1f m, et montre sa main gauche" % vers.length())
		_dire_le_moment("soeur")
	var depuis_arret := _soeur_depuis - float(_moments["arretee"])
	# Le bras se lève vers la main gauche du héros.
	var main := h.global_position + h.global_transform.basis.x * -0.35 + Vector3.UP * 0.95
	var levee := clampf(depuis_arret / 2.0, 0.0, 1.0) * (1.0 - clampf((depuis_arret - montre) / 1.5, 0.0, 1.0))
	if levee > 0.0 and _bras.global_position.distance_to(main) > 0.05:
		var vise := Basis.looking_at(main - _bras.global_position, Vector3.UP) * Basis(Vector3.RIGHT, PI / 2.0)
		_bras.global_basis = _soeur.global_basis.slerp(vise.orthonormalized(), levee)
	if depuis_arret > montre + 1.5:
		# Elle s'en va avec les autres, et se défait.
		var loin := (depuis_arret - montre - 1.5) / 6.0
		_soeur.global_position += ruines.global_basis.z * float(s.get("repart_m_s", 1.3)) * delta
		_soeur.global_position.y = _au_sol(_soeur.global_position)
		_soeur.scale = Vector3.ONE * maxf(1.0 - loin, 0.01)
		if loin >= 1.0:
			_soeur.queue_free()
			_soeur = null
			noter("l'ombre qui s'était arrêtée est partie")


func _au_sol(point: Vector3) -> float:
	var ici := ruines.to_local(point)
	return ruines.to_global(Vector3(ici.x, ruines.au_sol(Vector2(ici.x, ici.z)), ici.z)).y
