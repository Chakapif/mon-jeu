extends Node3D
## =============================================================================
## derniere_charge.gd — La dernière charge : le roi mène les derniers cavaliers dans l'armée
## =============================================================================
## Le mur est tombé, l'armée a envahi la cour, tout semble perdu. Le seigneur des morts abattu
## (le duel vient avant, dans la cour), le roi part à cheval avec les derniers cavaliers ; le héros est en selle derrière lui (vol_plane.gd,
## enfourcher() : ce nœud est sa monture, conduire() à chaque image). Ils traversent l'armée en
## renversant ce qu'ils touchent, jusqu'au milieu. Là, encerclés : le cheval du héros s'abat, il se
## bat à pied ; d'autres morts viennent toujours, les cavaliers tombent un à un. Quand il n'en
## reste presque plus, le cor sonne au loin : c'est la charge de la crête (charge.gd), retenue
## jusque-là, qui part et brise l'armée. Le héros qui tombe là perd la nuit, comme ailleurs (nuit.gd).
##
## Posé par carte.gd sous la nuit. Réglages : data/mondes/grand_siege/derniere_charge.json.
## Le bouton « Y aller » d'« À tester » : /derniere_charge. Tout s'écrit au journal, sous [siege].
##
## Corps : les cavaliers de la charge de l'aube (dessinés d'une seule fois, comme dans charge.gd),
## le roi compris, en attendant le sien ; le cheval du héros est celui de Mesh2Motion (CC0).

const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Charge := preload("res://scripts/grand_siege/charge.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const Mission := preload("res://scripts/mission.gd")
const AnimationsKayKit := preload("res://scripts/animations_kaykit.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Calques := preload("res://scripts/calques.gd")
const CAVALIER := preload("res://scripts/grand_siege/cavalier.gdshader")
const DONNEES := "res://scripts/bdd/data/mondes/grand_siege/derniere_charge.json"
const SIMULATION := "res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_Simulation.glb"
const ASSIS := "Sit_Chair_Idle"
const TAILLE := 1.2      # comme ceux de la crête
const FONDU_S := 0.25

enum Phase { ATTEND, TRAVERSE, ENCERCLES, COR, FINIE }

signal partie          # le roi part
signal encercles
signal cor             # la charge de la crête part

var nuit: Node3D
var reglages: Dictionary
var phase := Phase.ATTEND
var roi := "le roi"
## Les cavaliers encore en selle, le roi compris (le roi est le 0 et ne tombe pas).
var debout: Array[int] = []

var _chemin := Curve3D.new()
var _long := 0.0
var _tete := 0.0          # m parcourus par le roi
var _vitesse := 0.0
var _ecart := 0.0         # le héros, de côté
var _depuis := 0.0        # dans la phase
var _prochain_renfort := 0.0
var _prochaine_chute := 0.0
var _autour: Array[CharacterBody3D] = []
var _gestes: Dictionary
var _tas: MultiMesh
var _matiere: ShaderMaterial
var _poses := []           # par cavalier : {"ou", "cap", "phase", "image", "quoi", "depuis", "fondu", "a_terre"}
var _cheval: Node3D
var _lecteur_cheval: AnimationPlayer
var _en_selle := false
var _joueur: CharacterBody3D
var _charge_d_alors: Node3D   # la charge de la crête de cette nuit-là ; une autre, la nuit est repartie
var _attente := -1.0          # depuis la chute du seigneur


func _init() -> void:
	name = "DerniereCharge"


func _ready() -> void:
	nuit = get_parent()
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	roi = _nom_du_roi()
	Commandes.ajouter("derniere_charge", "la dernière charge : la nuit repart juste avant que %s mène les derniers cavaliers" % roi, aller)
	_annoncer.call_deferred()  # la nuit est prête après ses enfants


func _annoncer() -> void:
	nuit.noter("la dernière charge attend la chute du seigneur des morts (%d cavaliers avec %s)" % [int(reglages["cavaliers"]), roi])


func _exit_tree() -> void:
	Commandes.oublier("derniere_charge")


func _nom_du_roi() -> String:
	var r: Dictionary = reglages["roi"]
	var fiche: Variant = JSON.parse_string(FileAccess.get_file_as_string(r["fichier"])) if FileAccess.file_exists(r["fichier"]) else null
	var lui: Variant = fiche.get(r["cle"]) if fiche is Dictionary else null
	return str(lui.get("nom", r["sinon"])) if lui is Dictionary else str(r["sinon"])


## /derniere_charge : la nuit repart juste avant (nuit.gd, _repartir), comme les autres moments.
func aller(_mots: PackedStringArray = PackedStringArray()) -> String:
	if get_node("/root/Sauvegarde").en_visite():
		return "Pas pendant le vrai siège."
	_remettre()
	var m: Dictionary = reglages["moment"].duplicate()
	m["a_part"] = true
	var dit: String = nuit._repartir("la dernière charge", m)
	if nuit.suite.attend_le_seigneur() or not nuit.suite.chef_abattu():
		nuit.suite._seigneur_venu = true  # le duel a eu lieu : il est tombé dans la cour
		nuit.noter("essai : le seigneur des morts est déjà tombé dans la cour")
	return dit


# Une nuit neuve, ou repartie : tout revient comme avant.
func _remettre() -> void:
	if _en_selle:
		_joueur.get_node("VolPlane").arreter("la nuit repart")
	phase = Phase.ATTEND
	_attente = -1.0
	_charge_d_alors = null
	if nuit.horloge != null:
		nuit.horloge.visible = true
	_tete = 0.0
	_vitesse = 0.0
	_ecart = 0.0
	_autour.clear()
	for enfant in get_children():
		enfant.queue_free()
	_tas = null
	_cheval = null
	debout.clear()
	_poses.clear()


func _physics_process(delta: float) -> void:
	if phase != Phase.ATTEND and nuit.charge != _charge_d_alors:
		_remettre()  # la nuit est repartie
	match phase:
		Phase.ATTEND:
			_attente = _attente + delta if _peut_partir() else -1.0
			if _attente >= float(reglages["apres_le_seigneur_s"]):
				_partir()
		Phase.TRAVERSE:
			_traverser(delta)
		Phase.ENCERCLES, Phase.COR:
			_tenir(delta)
	if phase != Phase.ATTEND and phase != Phase.FINIE:
		nuit.horloge.visible = false  # nuit.gd la remontre à chaque acte
		_poser_les_cavaliers(delta)
		if nuit.acte == Nuit.Acte.AUBE or nuit.acte == Nuit.Acte.PERDU:
			_finir()


func _peut_partir() -> bool:
	var charge: Node3D = nuit.charge
	var lui: CharacterBody3D = nuit.heros()
	return charge != null and charge.attendue() and not charge.commencee and lui != null \
		and lui.get_node("CombatJoueur").est_vivant() and nuit.en_cours() and nuit.suite.mur_tombe \
		and nuit.suite.chef_abattu() and not _se_releve() \
		and nuit.suite.aube_s() - nuit.heure >= float(reglages["au_plus_tard_avant_l_aube_s"])


func _se_releve() -> bool:
	var retour: Node = get_tree().get_first_node_in_group("retour_au_spawn")
	return retour != null and retour.en_cours()


# --- Le départ ---------------------------------------------------------------------------

func _partir() -> void:
	_joueur = nuit.heros()
	var charge: Node3D = nuit.charge
	# La charge de la crête attend le cor : elle ne vient plus à son heure.
	charge._venue["avant_l_aube_s"] = -1.0e9
	_charge_d_alors = charge
	# Aucun compte : ni l'heure de l'aube à l'écran, ni ses annonces.
	nuit.horloge.visible = false
	nuit._annonces = nuit.reglages["heure"]["annonces"].size()
	var regles_charge: Dictionary = nuit.reglages["charge"]
	if nuit.armee.front > -float(regles_charge["cour_envahie_m"]) + 1.0:
		nuit.armee.avancer(-float(regles_charge["cour_envahie_m"]), float(regles_charge["envahir_en_s"]))
		charge._envahie = true
		nuit.noter("l'armée entre dans la cour basse")
	_tracer()
	_preparer_les_cavaliers()
	_preparer_le_cheval()
	phase = Phase.TRAVERSE
	_depuis = 0.0
	_vitesse = 0.0
	conduire(0.0)  # en selle d'abord : la selle n'est pas un saut (vol_plane.gd, _emmene)
	if not _joueur.get_node("VolPlane").enfourcher(self):
		nuit.noter("la dernière charge part sans le héros : il ne peut pas monter")
	else:
		_en_selle = true
		_asseoir(true)
	_dire("depart")
	nuit.son("cri_de_la_charge")
	nuit.son("galop")
	nuit.noter("la dernière charge : %s part à cheval avec %d cavaliers, le héros derrière lui, %.0f m jusqu'au milieu de l'armée" % [
		roi, debout.size() - 1, _long])
	partie.emit()


# Le chemin, à la hauteur du sol (le premier point du sol trouvé sous chaque point).
func _tracer() -> void:
	_chemin = Curve3D.new()
	_chemin.bake_interval = 1.0
	var points: Array = reglages["trajet"]
	for i in points.size():
		var p: Array = points[i]
		_chemin.add_point(_au_sol(float(p[0]), float(p[1])))
	_long = _chemin.get_baked_length()


func _au_sol(x: float, z: float) -> Vector3:
	var espace := get_world_3d().direct_space_state
	var demande := PhysicsRayQueryParameters3D.create(Vector3(x, 30.0, z), Vector3(x, -30.0, z))
	demande.collide_with_areas = false
	demande.collision_mask = Calques.DECOR | Calques.SOL
	if is_instance_valid(_joueur):
		demande.exclude = [_joueur.get_rid()]
	var vu := espace.intersect_ray(demande)
	return Vector3(x, (vu["position"].y if not vu.is_empty() else nuit.hauteur(x, z)) + 0.05, z)


## La place sur le chemin, à [param m] mètres du départ, et [param cote] mètres de côté.
func _sur_le_chemin(m: float, cote: float) -> Transform3D:
	m = clampf(m, 0.0, _long - 0.01)
	var ici := _chemin.sample_baked(m)
	var devant := _chemin.sample_baked(minf(m + 1.5, _long)) - _chemin.sample_baked(maxf(m - 1.5, 0.0))
	devant.y = 0.0
	if devant.length() < 0.1:
		devant = Vector3.FORWARD
	var base := Basis.looking_at(-devant.normalized())  # les modèles regardent vers +z
	var a_droite := base.x
	return Transform3D(base, ici + a_droite * cote)


# --- Traverser ---------------------------------------------------------------------------

func _traverser(delta: float) -> void:
	_depuis += delta
	var pleine := float(reglages["vitesse_m_s"])
	var reste := _long - _tete
	_vitesse = move_toward(_vitesse, minf(pleine, sqrt(2.0 * 6.0 * maxf(reste, 0.0))), 7.0 * delta)
	_tete = minf(_tete + _vitesse * delta, _long)
	var milieu := _chemin.sample_baked(maxf(_tete - 4.0, 0.0))
	nuit.armee.s_ouvrir(milieu, float(reglages["trou_m"]))
	_renverser()
	if reste <= 0.3:
		_etre_encercles()


# Ce qu'ils touchent tombe ; le seigneur des morts, non.
func _renverser() -> void:
	if _vitesse < 4.0:
		return
	var portee := float(reglages["renverse_m"])
	var places: Array[Vector3] = []
	for k in debout:
		places.append(_poses[k]["ou"])
	if _en_selle:
		places.append(_joueur.global_position)
	for ennemi: CharacterBody3D in nuit.vivants().duplicate():
		if ennemi == nuit.suite.seigneur:
			continue
		for p: Vector3 in places:
			if p.distance_to(ennemi.global_position) < portee:
				Mission.blesser(ennemi, 100000000, "cavaliers", "la dernière charge")
				break


# --- Encerclés -----------------------------------------------------------------------------

func _etre_encercles() -> void:
	phase = Phase.ENCERCLES
	_depuis = 0.0
	_vitesse = 0.0
	var e: Dictionary = reglages["encerclement"]
	_prochaine_chute = nuit.hasard.randf_range(float(e["chute_s"][0]), float(e["chute_s"][1]))
	_prochain_renfort = 0.0
	if _en_selle:
		_joueur.get_node("VolPlane").arreter("son cheval s'abat au milieu de l'armée")
	if is_instance_valid(_lecteur_cheval) and _lecteur_cheval.has_animation("cheval/mort"):
		_lecteur_cheval.play("cheval/mort", 0.2)
	_dire("encercles")
	nuit.noter("la dernière charge est arrêtée au milieu de l'armée : encerclés, %d cavaliers debout avec %s" % [debout.size() - 1, roi])
	encercles.emit()


func _tenir(delta: float) -> void:
	_depuis += delta
	var e: Dictionary = reglages["encerclement"]
	var centre := _chemin.sample_baked(_long)
	nuit.armee.s_ouvrir(centre, float(reglages["trou_m"]))
	# D'autres morts viennent, toujours.
	_autour.assign(_autour.filter(func(x: Node) -> bool: return is_instance_valid(x) and x.est_vivant()))
	_prochain_renfort -= delta
	if _prochain_renfort <= 0.0 and _autour.size() < int(e["autour_max"]) and not nuit.charge.a_choque:
		_prochain_renfort = float(e["renfort_s"])
		var angle: float = nuit.hasard.randf() * TAU
		var ou := centre + Vector3(cos(angle), 0.0, sin(angle)) * float(e["apparait_m"])
		ou = _au_sol(ou.x, ou.z) + Vector3.UP * 0.3
		_autour.append(nuit.creer_un_soldat(ou, "autour de la dernière charge"))
	if phase != Phase.ENCERCLES:
		return
	# Les cavaliers tombent l'un après l'autre ; le roi tient.
	_prochaine_chute -= delta
	if _prochaine_chute <= 0.0 and debout.size() - 1 > int(e["reste"]):
		_prochaine_chute = nuit.hasard.randf_range(float(e["chute_s"][0]), float(e["chute_s"][1]))
		var qui: int = debout[1 + nuit.hasard.randi() % (debout.size() - 1)]
		debout.erase(qui)
		_poses[qui]["a_terre"] = 0.0
		nuit.son("defenseur_tombe", _poses[qui]["ou"])
		nuit.noter("un cavalier tombe au milieu de l'armée : %d debout autour de %s, %d morts autour d'eux" % [
			debout.size() - 1, roi, _autour.size()])
	if debout.size() - 1 <= int(e["reste"]) or _depuis >= float(e["tenir_s"]):
		_sonner_le_cor()


func _sonner_le_cor() -> void:
	phase = Phase.COR
	nuit.noter("la dernière charge a tenu %.0f s au milieu de l'armée, %d cavaliers debout avec %s : la charge de la crête part" % [
		_depuis, debout.size() - 1, roi])
	_dire("cor")
	nuit.charge.commencer()  # son cor sonne au loin, sur la crête (charge.gd, COR)
	cor.emit()


func _finir() -> void:
	nuit.noter("la dernière charge finit : %s vivant, %d cavaliers debout%s" % [roi, debout.size() - 1,
		"" if nuit.acte == Nuit.Acte.AUBE else ", la nuit est perdue"])
	phase = Phase.FINIE
	if _en_selle:
		_joueur.get_node("VolPlane").arreter("la nuit est finie")


# --- Le héros en selle (vol_plane.gd) -------------------------------------------------------

## Une image en selle : il suit le roi, et s'écarte de côté avec les touches.
func conduire(delta: float) -> void:
	if not _joueur.get_node("CombatJoueur").est_vivant():
		_joueur.get_node("VolPlane").arreter("le héros est mort")
		return
	var place := _sur_le_chemin(_tete - float(reglages["heros_derriere_m"]), 0.0)
	var voulue: Vector3 = _joueur.direction_demandee()
	_ecart = clampf(_ecart + voulue.dot(place.basis.x) * float(reglages["tourne_m_s"]) * delta,
		-float(reglages["ecart_max_m"]), float(reglages["ecart_max_m"]))
	place = _sur_le_chemin(_tete - float(reglages["heros_derriere_m"]), _ecart)
	var cheval: Dictionary = reglages["cheval"]
	var selle: Array = cheval["selle_m"]
	if is_instance_valid(_cheval):
		_cheval.global_transform = Transform3D(place.basis.rotated(Vector3.UP, deg_to_rad(float(cheval["cap_degres"]))), place.origin)
	_joueur.global_position = place.origin + place.basis * Vector3(selle[0], selle[1], selle[2])
	_joueur.velocity = Vector3.ZERO
	_joueur.knight.rotation = Vector3(0.0, place.basis.get_euler().y, 0.0)


## Appelé par vol_plane.gd quand il descend, quelle qu'en soit la cause.
func quitter_la_selle(pourquoi: String) -> void:
	if not _en_selle:
		return
	_en_selle = false
	_asseoir(false)
	nuit.noter("le héros descend de cheval : %s" % pourquoi)


func _asseoir(oui: bool) -> void:
	var lecteur := _joueur.get_node("AnimationPlayer") as AnimationPlayer
	if oui:
		if not lecteur.has_animation("selle/" + ASSIS):
			AnimationsKayKit.charger(lecteur, _joueur.knight, "selle", [ASSIS], [ASSIS], [SIMULATION])
		lecteur.play("selle/" + ASSIS, 0.15)


func _preparer_le_cheval() -> void:
	var c: Dictionary = reglages["cheval"]
	_cheval = (load(c["modele"]) as PackedScene).instantiate()
	_cheval.name = "ChevalDuHeros"
	add_child(_cheval)
	_lecteur_cheval = AnimationPlayer.new()
	_cheval.add_child(_lecteur_cheval)
	_lecteur_cheval.root_node = NodePath("..")
	var gestes := AnimationLibrary.new()
	for nom: String in c["gestes"]:
		var scene: Node = (load(c["gestes"][nom]) as PackedScene).instantiate()
		var lui: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
		if lui != null and not lui.get_animation_list().is_empty():
			var anim := (lui.get_animation(lui.get_animation_list()[0]) as Animation).duplicate() as Animation
			anim.loop_mode = Animation.LOOP_NONE if nom == "mort" else Animation.LOOP_LINEAR
			gestes.add_animation(nom, anim)
		scene.free()
	_lecteur_cheval.add_animation_library("cheval", gestes)
	if _lecteur_cheval.has_animation("cheval/course"):
		_lecteur_cheval.play("cheval/course")
	else:
		nuit.noter("le cheval du héros n'a pas son geste de course")
	_cheval.global_transform = _sur_le_chemin(0.0, 0.0)


# --- Les cavaliers, dessinés d'une fois (comme charge.gd) -----------------------------------

func _preparer_les_cavaliers() -> void:
	_gestes = JSON.parse_string(FileAccess.get_file_as_string(Charge.GESTES))
	var modele: Node = (load(Charge.PIECES + "pres.glb") as PackedScene).instantiate()
	var maille: Mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	modele.free()
	var n := int(reglages["cavaliers"]) + 1
	_tas = MultiMesh.new()
	_tas.transform_format = MultiMesh.TRANSFORM_3D
	_tas.use_colors = true
	_tas.use_custom_data = true
	_tas.mesh = maille
	_tas.instance_count = n
	_tas.custom_aabb = AABB(Vector3(-200, -40, -200), Vector3(400, 120, 400))
	var fiche: Dictionary = _gestes["pres"]
	var image := Monde.image(nuit.MONDE, "cavaliers_pres.exr")
	image.convert(Image.FORMAT_RGBAH)
	_matiere = ShaderMaterial.new()
	_matiere.shader = CAVALIER
	_matiere.set_shader_parameter("gestes", ImageTexture.create_from_image(image))
	_matiere.set_shader_parameter("lignes", int(fiche["lignes"]))
	var main := int(fiche["points"])
	_matiere.set_shader_parameter("la_main", Vector2i(main % int(_gestes["large"]), main / int(_gestes["large"])))
	var vue := MultiMeshInstance3D.new()
	vue.name = "Cavaliers"
	vue.multimesh = _tas
	vue.material_override = _matiere
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vue)
	debout.clear()
	_poses.clear()
	for i in n:
		_tas.set_instance_color(i, Color.WHITE)
		debout.append(i)
		_poses.append({"ou": Vector3.ZERO, "phase": nuit.hasard.randf(), "image": 0, "quoi": "galop", "depuis": 0,
			"fondu": 1.0, "a_terre": -1.0})


# Le roi devant ; derrière lui, deux par deux, de part et d'autre du héros. Encerclés : en cercle,
# face au dehors, le roi au milieu.
func _poser_les_cavaliers(delta: float) -> void:
	if _tas == null:
		return
	var horloge := Time.get_ticks_msec() / 1000.0
	_matiere.set_shader_parameter("horloge", horloge)
	_matiere.set_shader_parameter("vent", clampf(_vitesse / float(reglages["vitesse_m_s"]), 0.0, 1.0))
	var centre := _chemin.sample_baked(_long)
	var autres := int(reglages["cavaliers"])
	for i in _poses.size():
		var pose: Dictionary = _poses[i]
		var t: Transform3D
		if phase == Phase.TRAVERSE:
			var rang := (i + 1) / 2
			var cote := 0.0 if i == 0 else (1.0 if i % 2 == 1 else -1.0) * float(reglages["de_cote_m"])
			t = _sur_le_chemin(_tete - rang * float(reglages["derriere_m"]), cote)
		else:
			var angle := TAU * float(i - 1) / maxf(autres, 1)
			var ou := centre if i == 0 else centre + Vector3(cos(angle), 0.0, sin(angle)) * float(reglages["encerclement"]["rayon_m"])
			ou = Vector3(ou.x, _chemin.sample_baked(_long).y, ou.z)
			var dehors := (ou - centre) if i != 0 else Vector3.FORWARD
			t = Transform3D(Basis.looking_at(-dehors.normalized() if dehors.length() > 0.1 else Vector3.BACK), ou)
		pose["ou"] = t.origin
		var quoi := "galop" if phase == Phase.TRAVERSE and _vitesse > 0.8 else "attente"
		_poser_un(i, pose, t, quoi, delta)


func _poser_un(i: int, pose: Dictionary, t: Transform3D, quoi: String, delta: float) -> void:
	var fiche: Dictionary = _gestes["gestes"][quoi]
	if quoi != pose["quoi"]:
		pose["quoi"] = quoi
		pose["depuis"] = pose["image"]
		pose["fondu"] = 0.0
	pose["phase"] += delta / float(fiche["duree_s"]) * (clampf(_vitesse / 13.0, 0.5, 1.15) if quoi == "galop" else 1.0)
	var combien := int(fiche["images"])
	var image := fposmod(pose["phase"], 1.0) * combien
	var a := int(fiche["debut"]) + int(image) % combien
	var b := int(fiche["debut"]) + (int(image) + 1) % combien
	var m := image - int(image)
	pose["image"] = a
	if pose["fondu"] < 1.0:
		pose["fondu"] = minf(pose["fondu"] + delta / FONDU_S, 1.0)
		b = a
		a = pose["depuis"]
		m = pose["fondu"]
	var taille := TAILLE
	var base := t.basis
	if pose["a_terre"] >= 0.0:  # tombé : il bascule et s'enfonce dans la foule
		pose["a_terre"] = minf(pose["a_terre"] + delta / 0.8, 1.0)
		base = base.rotated(base.x, pose["a_terre"] * 1.4)
		taille = TAILLE * (1.0 - pose["a_terre"] * 0.999)
	_tas.set_instance_transform(i, Transform3D(base.scaled(Vector3.ONE * taille), t.origin))
	_tas.set_instance_custom_data(i, Color(a, b, m, 0.0 if quoi == "galop" else 1.0))


# --- Dire ----------------------------------------------------------------------------------

func _dire(cle: String) -> void:
	var texte := str(reglages["phrases"].get(cle, "")).replace("{roi}", roi)
	if texte == "":
		return
	nuit.noter("à l'écran : « %s »" % texte)
	if nuit.etat_porte != null:
		nuit.etat_porte.dire(texte)


func _heure(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]
