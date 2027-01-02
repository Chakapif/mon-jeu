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
##   "nuit"    : à « approche_m » des ruines, la nuit tombe, la porte s'entrouvre, les
##               ombres passent (« ombres »), une seule s'arrête devant le héros
##               (« soeur »), puis la porte se referme et le jour revient. Quinze secondes
##               au plus, de la nuit qui tombe à l'étape finie (« fin_s »).
## « suite » : ce qui est dit, une phrase après l'autre ; « quand » : [« porte », « soeur »,
## « fin »] dit à quel moment de la nuit la phrase vient (sinon, dès le début).

const Ruines := preload("res://scripts/histoire/acte2a/ruines_sous_la_neige.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Passage := preload("res://scripts/boss_final/ossature/passage.gd")
const CielSombre := preload("res://scripts/ciel_sombre.gd")
const OMBRE := preload("res://scripts/histoire/acte2a/ombre.gdshader")
const OMBRE_FOND := preload("res://scripts/histoire/acte2a/ombre_fond.gdshader")
const PAS_DU_SOL := 2.0     # m : entre deux mesures du sol, devant la porte
const Apparition := preload("res://scripts/apparition.gd")

var ruines: Ruines
var _arche: Node3D
var _arche_prete := false
var _ciel: CielSombre
# La nuit
var _nuit := -1.0           # secondes depuis la tombée de la nuit ; < 0 : pas encore
var _moments := {}          # ce qui a déjà eu lieu cette nuit
var _ombres: Node3D         # un MultiMeshInstance3D par silhouette
var _chemins: Array = []    # {"foule", "rang", "depart", "vitesse", "cap", "cote", "taille", "phase"}
var _hauteurs: PackedFloat32Array = []  # le sol devant la porte, mesuré une fois
var _sol := Rect2i()
var _soeur: Node3D
var _gestes: AnimationPlayer
var _place := Vector3.ZERO  # où elle s'arrête (repère des ruines)
var _matieres_soeur: Array[ShaderMaterial] = []
var _lampe: OmniLight3D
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
		mort.add_to_group(&"de_l_histoire")
		carte.add_child(mort)
		mort.deplacer_poste(Vector3(monde.x, _au_sol(monde) + 0.1, monde.z))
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
	_faire_passer()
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


## La matière d'une ombre : d'abord sa place devant ce qui est derrière elle, puis sa
## couleur. Sans le premier passage, on verrait son dos et ses bras au travers d'elle.
func _matiere(image: Texture2D = null) -> ShaderMaterial:
	var fond := ShaderMaterial.new()
	fond.shader = OMBRE_FOND
	fond.render_priority = -1
	var dessus := ShaderMaterial.new()
	dessus.shader = OMBRE
	fond.next_pass = dessus
	if image != null:
		fond.set_shader_parameter("image", image)
		dessus.set_shader_parameter("image", image)
	return fond


func _preparer_les_ombres() -> void:
	var o: Dictionary = etape.get("ombres", {})
	var nombre := int(o.get("nombre", 60))
	_mesurer_le_sol(float(o.get("loin_m", 26.0)))
	_ombres = Node3D.new()
	_ombres.name = "Ombres"
	_ombres.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placées à chaque image
	ruines.add_child(_ombres)
	var modele := (load(str(o["modele"])) as PackedScene).instantiate()
	var formes: Array[Mesh] = []
	for corps: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		formes.append(corps.mesh)
	modele.free()
	var matiere := _matiere()
	var foules: Array[MultiMesh] = []
	for k in formes.size():
		var foule := MultiMesh.new()
		foule.transform_format = MultiMesh.TRANSFORM_3D
		foule.use_colors = true
		foule.mesh = formes[k]
		foule.instance_count = ceili(float(nombre - k) / formes.size())
		var vue := MultiMeshInstance3D.new()
		vue.multimesh = foule
		vue.material_override = matiere
		vue.layers = Ruines.SANS_NEIGE  # la neige du sol les peignait tout en blanc
		vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ombres.add_child(vue)
		foules.append(foule)
	_chemins.clear()
	var de := float(o.get("premiere_s", 1.0))
	var a := float(o.get("derniere_s", 11.5))
	var ouverture := deg_to_rad(float(o.get("eventail_deg", 90.0))) / 2.0
	var large := float(o.get("largeur_m", 2.6)) / 2.0
	for i in nombre:
		var cote := _tirage.randf_range(-1.0, 1.0)
		_chemins.append({"foule": foules[i % foules.size()], "rang": i / foules.size(),
			"depart": lerpf(de, a, float(i) / maxf(nombre - 1, 1)) + _tirage.randf_range(-0.2, 0.2),
			"vitesse": _tirage.randf_range(float(o.get("vitesse_min", 1.5)), float(o.get("vitesse_max", 2.3))),
			"cap": clampf(cote + _tirage.randf_range(-0.5, 0.5), -1.0, 1.0) * ouverture, "cote": cote * large,
			"taille": _tirage.randf_range(0.93, 1.06), "phase": _tirage.randf_range(0.0, TAU)})
	_faire_passer()
	noter("%d ombres vont passer, %d silhouettes" % [nombre, formes.size()])


## Le sol devant la porte, mesuré une fois : un rayon par ombre et par image coûtait cher.
func _mesurer_le_sol(loin: float) -> void:
	var n := ceili(loin / PAS_DU_SOL) + 1
	_sol = Rect2i(-n, 0, 2 * n + 1, n + 1)
	_hauteurs.resize(_sol.size.x * _sol.size.y)
	for z in _sol.size.y:
		for x in _sol.size.x:
			_hauteurs[z * _sol.size.x + x] = ruines.au_sol(Vector2(_sol.position.x + x, z) * PAS_DU_SOL)


func _sol_mesure(ici: Vector2) -> float:
	var p := (ici / PAS_DU_SOL - Vector2(_sol.position)).clamp(Vector2.ZERO, Vector2(_sol.size - Vector2i(2, 2)))
	var x := int(p.x)
	var z := int(p.y)
	var l := _sol.size.x
	return lerpf(lerpf(_hauteurs[z * l + x], _hauteurs[z * l + x + 1], p.x - x),
		lerpf(_hauteurs[(z + 1) * l + x], _hauteurs[(z + 1) * l + x + 1], p.x - x), p.y - z)


# Elles sortent de la porte, s'écartent en éventail et s'en vont vers le sud, sans un
# regard. Le héros sur leur chemin : elles passent au travers. Autour de la sœur, et entre
# elle et le héros, elles laissent la place.
func _faire_passer() -> void:
	if _ombres == null:
		return
	var o: Dictionary = etape.get("ombres", {})
	var seuil := ruines.to_local(ruines.seuil())
	var loin := float(o.get("loin_m", 26.0))
	var ecart := float(o.get("ecart_de_la_soeur_m", 2.0))
	var restent := clampf((float(etape.get("nuit", {}).get("fin_s", 14.5)) - _nuit) / float(o.get("partent_en_s", 1.5)), 0.0, 1.0)
	var elle := Vector2.ZERO
	var jusque := Vector2.ZERO
	var la := _soeur != null and is_instance_valid(_soeur) and heros() != null
	if la:
		elle = Vector2(_soeur.position.x, _soeur.position.z)
		var h := ruines.to_local(heros().global_position)
		jusque = Vector2(h.x, h.z)
		jusque += (jusque - elle).normalized() * 7.0  # et derrière lui : la caméra
	for c: Dictionary in _chemins:
		var foule: MultiMesh = c["foule"]
		var t := _nuit - float(c["depart"])
		var fait := t * float(c["vitesse"])
		if t < 0.0 or fait > loin:
			foule.set_instance_color(c["rang"], Color(1, 1, 1, 0))
			foule.set_instance_transform(c["rang"], Transform3D(Basis.from_scale(Vector3.ONE * 0.001), seuil))
			continue
		var cap := float(c["cap"]) * clampf(fait / 6.0, 0.0, 1.0)
		var ici := Vector2(seuil.x + float(c["cote"]), seuil.z) + Vector2(sin(cap), cos(cap)) * fait
		ici.x += sin(_nuit * 0.9 + float(c["phase"])) * 0.12
		if la:
			var pres := Geometry2D.get_closest_point_to_segment(ici, elle, jusque)
			var d := ici.distance_to(pres)
			if d < ecart:
				var cote := (ici - pres) / d if d > 0.01 else Vector2.RIGHT
				ici = pres + cote * lerpf(ecart * 0.7, ecart, d / ecart)
		var haut := _sol_mesure(ici) + absf(sin(t * 3.4 + float(c["phase"]))) * 0.035  # son pas
		var presence := clampf(t / 0.8, 0.0, 1.0) * clampf((loin - fait) / 4.0, 0.0, 1.0) * restent
		foule.set_instance_color(c["rang"], Color(1, 1, 1, presence))
		foule.set_instance_transform(c["rang"], Transform3D(
			Basis(Vector3.UP, cap + sin(t * 1.7 + float(c["phase"])) * 0.07).scaled(Vector3.ONE * float(c["taille"])), Vector3(ici.x, haut, ici.y)))


# --- La sœur d'Isaure --------------------------------------------------------------------

func _faire_venir_la_soeur() -> void:
	if heros() == null:
		return
	var s: Dictionary = etape.get("soeur", {})
	_soeur = (load(str(s["modele"])) as PackedScene).instantiate() as Node3D
	_soeur.name = "SoeurDIsaure"
	_soeur.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_matieres_soeur.clear()
	for corps: MeshInstance3D in _soeur.find_children("*", "MeshInstance3D", true, false):
		corps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		corps.layers = Ruines.SANS_NEIGE
		for k in corps.mesh.get_surface_count():
			var avant := corps.mesh.surface_get_material(k) as BaseMaterial3D
			var matiere := _matiere(avant.albedo_texture if avant != null else null)
			var dessus := matiere.next_pass as ShaderMaterial
			dessus.set_shader_parameter("teinte", Color(str(s.get("teinte", "e9eeff"))))
			dessus.set_shader_parameter("corps", float(s.get("corps", 0.95)))
			dessus.set_shader_parameter("eclat", float(s.get("eclat", 0.5)))
			for m: ShaderMaterial in [matiere, dessus]:
				m.set_shader_parameter("efface", Vector2(0.2, 0.6))  # elle, on la voit de tout près
			corps.set_surface_override_material(k, matiere)
			_matieres_soeur.append_array([matiere, dessus])
	_lampe = OmniLight3D.new()
	_lampe.light_color = Color(str(s.get("lueur", "cfdcff")))
	_lampe.omni_range = float(s.get("lueur_portee_m", 4.5))
	_lampe.position = Vector3(0.0, 1.5, 0.7)
	_soeur.add_child(_lampe)
	ruines.add_child(_soeur)
	_soeur.global_position = ruines.seuil()
	_soeur.scale = Vector3.ONE * float(s.get("taille_m", 1.72)) / maxf(_haut_de(_soeur), 0.1)
	_gestes = _soeur.find_children("*", "AnimationPlayer", true, false)[0]
	_gestes.get_animation("marche").loop_mode = Animation.LOOP_LINEAR
	_gestes.play("marche")
	_montrer_la_soeur(0.0)
	noter("une ombre sort de la file et vient vers le héros : la sœur d'Isaure")


func _haut_de(corps: Node3D) -> float:
	var haut := 0.0
	for m: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		haut = maxf(haut, m.get_aabb().end.y)
	return haut


func _montrer_la_soeur(part: float) -> void:
	for m in _matieres_soeur:
		m.set_shader_parameter("presence", part)
	_lampe.light_energy = float(etape.get("soeur", {}).get("lueur_energie", 1.1)) * part


## Devant le héros, du côté de la porte, un peu de côté (il ne la cache pas), loin des pierres.
func _place_degagee() -> Vector3:
	var s: Dictionary = etape.get("soeur", {})
	var h := ruines.to_local(heros().global_position)
	var ici := Vector2(h.x, h.z)
	var seuil := ruines.to_local(ruines.seuil())
	var vers := (Vector2(seuil.x, seuil.z + 2.0) - ici).normalized()
	for angle: float in [36.0, -36.0, 50.0, -50.0, 15.0, -15.0, 75.0, -75.0, 100.0, -100.0]:
		var p := ici + vers.rotated(deg_to_rad(angle)) * float(s.get("arret_m", 3.0))
		if p.y >= seuil.z + 1.5 and _loin_des_pierres(p):
			return Vector3(p.x, 0.0, p.y)
	return Vector3(seuil.x, 0.0, seuil.z + 5.0)  # il est derrière la porte : elle l'attend devant


func _loin_des_pierres(p: Vector2) -> bool:
	for pierre: Dictionary in _reglages_des_ruines().get("pierres", []):
		var couchee := pierre.has("couche_deg") and float(pierre.get("hauteur_m", 0.0)) > 2.0
		if p.distance_to(Vector2(float(pierre.get("x", 0.0)), float(pierre.get("z", 0.0)))) < (3.5 if couchee else 2.0):
			return false
	return true


# Elle vient vers le héros, s'arrête face à lui, montre sa main gauche, puis reprend son
# chemin et se défait. Loin de lui à « arrete_s », elle s'arrête où elle est.
func _faire_marcher_la_soeur(delta: float) -> void:
	if _soeur == null or not is_instance_valid(_soeur) or heros() == null:
		return
	var s: Dictionary = etape.get("soeur", {})
	var h := heros().global_position
	if not _moments.has("arretee"):
		_montrer_la_soeur(clampf((_nuit - float(etape.get("nuit", {}).get("soeur_s", 2.2))) / 0.8, 0.0, 1.0))
		_place = _place_degagee()  # il marche : elle le suit
		var reste := Vector2(_place.x - _soeur.position.x, _place.z - _soeur.position.z)
		var temps := float(s.get("arrete_s", 8.0)) - _nuit
		if reste.length() > 0.15 and temps > 0.0:
			var vitesse := clampf(reste.length() / temps, float(s.get("vitesse_min", 1.2)), float(s.get("vitesse_max", 2.8)))
			var pas := reste.limit_length(vitesse * delta)
			_soeur.position += Vector3(pas.x, 0.0, pas.y)
			_soeur.global_position.y = _au_sol(_soeur.global_position)
			_gestes.speed_scale = vitesse / 1.5
			_tourner_la_soeur(ruines.to_global(_place) if reste.length() > 1.0 else h, delta)
			return
		_moments["arretee"] = _nuit
		_gestes.speed_scale = 1.0
		_gestes.play("montre", 0.3)
		get_node("/root/Joueur").histoire.noter("vu:soeur_isaure_ombre")
		noter("l'ombre s'arrête devant le héros, à %.1f m, %.1f s après la tombée de la nuit, et montre sa main gauche" % [
			Vector2(h.x - _soeur.global_position.x, h.z - _soeur.global_position.z).length(), _nuit])
		_dire_le_moment("soeur")
	var depuis_arret := _nuit - float(_moments["arretee"]) - float(s.get("montre_s", 4.3))
	if depuis_arret <= 0.0:
		_tourner_la_soeur(h, delta)
		return
	# Elle s'en va avec les autres, et se défait.
	if not _moments.has("repart"):
		_moments["repart"] = true
		_gestes.play("marche", 0.5)
	var loin := depuis_arret / float(s.get("part_en_s", 1.8))
	_tourner_la_soeur(_soeur.global_position + ruines.global_basis.z * 5.0, delta)
	_soeur.global_position += ruines.global_basis.z * float(s.get("repart_m_s", 1.3)) * delta
	_soeur.global_position.y = _au_sol(_soeur.global_position)
	_montrer_la_soeur(maxf(1.0 - loin, 0.0))
	if loin >= 1.0:
		_soeur.queue_free()
		_soeur = null
		noter("l'ombre qui s'était arrêtée est partie")


func _tourner_la_soeur(vers: Vector3, delta: float) -> void:
	var d := ruines.to_local(vers) - _soeur.position
	if Vector2(d.x, d.z).length() > 0.05:
		_soeur.rotation.y = lerp_angle(_soeur.rotation.y, atan2(d.x, d.z), 1.0 - exp(-5.0 * delta))


func _au_sol(point: Vector3) -> float:
	var ici := ruines.to_local(point)
	return ruines.to_global(Vector3(ici.x, ruines.au_sol(Vector2(ici.x, ici.z)), ici.z)).y
