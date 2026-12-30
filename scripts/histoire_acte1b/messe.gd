extends Node3D
## =============================================================================
## messe.gd — Quête 6, « L'église noire » : le prêtre, ses fidèles, le registre
## =============================================================================
## Histoire de la carte d'essai (scripts/histoire_acte1b/). Réglages : « eglise » de
## data/essai/histoire/acte1b/lieux.json. L'église elle-même est un lieu (chantier-eglise-noire) ;
## ici, devant sa porte, ce que la quête y ajoute :
##   - le prêtre (un nécromancien) dit sa messe à ses fidèles, devant un autel et ses
##     cierges. Pendant la messe, personne n'est un ennemi : ni cible, ni barre de vie, ni
##     arme ; ils sont en rangs, tournés vers l'autel. Le héros trop près, ou l'un d'eux
##     frappé : la messe est rompue, ils se lèvent ;
##   - si le navire a emporté la sœur d'Isaure, elle est au premier rang ;
##   - le prêtre à terre, son registre reste là : des noms, des maisons, des heures.
## Au journal, « [histoire] » : passage : prêtre abattu, registre lu ; messe : …

const GesteTenu := preload("res://scripts/histoire_acte1b/geste_tenu.gd")
const Phare := preload("res://scripts/histoire_acte1b/phare.gd")
const Apparition := preload("res://scripts/apparition.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const AnimationsKayKit := preload("res://scripts/animations_kaykit.gd")
const GestesRepris := preload("res://scripts/lieux/gestes_repris.gd")
const CorpsReuni := preload("res://scripts/corps_reuni.gd")

const QUETE := "06_l_eglise_noire"
const LIEU := "eglise_noire"  # le lieu de l'église (scripts/lieux/eglise/), s'il est sur la carte

## Recueilli : la tête et le buste baissés, par-dessus le geste qu'il joue.
class Recueilli extends SkeletonModifier3D:
	var tete := 0.5
	var buste := 0.15

	func _process_modification_with_delta(_delta: float) -> void:
		var squelette := get_skeleton()
		for os_et_angle in [["head", tete], ["chest", buste]]:
			var os := squelette.find_bone(os_et_angle[0])
			if os >= 0:
				squelette.set_bone_pose_rotation(os,
					squelette.get_bone_pose_rotation(os) * Quaternion(Vector3.RIGHT, float(os_et_angle[1])))


var reglages: Dictionary
var pretre: CharacterBody3D
var fideles: Array[CharacterBody3D] = []
var registre: GesteTenu
var _dite := false
var _passages := {}
var _placee := false
var _registre_ici := Vector3.INF   # sous la lampe de l'église, si elle est là
var en_messe := false               # ils prient : personne n'est un ennemi
var _en_rangs := 0                  # combien prient, prêtre compris
var _autel: Node3D


func _init(les_reglages: Dictionary) -> void:
	name = "Messe"
	add_to_group(&"histoire_messe")  # /lieu parvis (emmene_moi.json)
	reglages = les_reglages


func _ready() -> void:
	var fiche: Dictionary = reglages["eglise"]
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(float(fiche["x"]), 80.0, float(fiche["z"])))
	global_position = Vector3(float(fiche["x"]), float(y) if y != null else 0.0, float(fiche["z"]))


## Appelé par acte1b.gd deux fois par seconde : l'étape en cours de la quête 6 ("" :
## elle n'est pas en cours) et le héros.
func suivre(etape: String, heros: Node3D) -> void:
	if etape == "" or heros == null:
		return
	if not _placee:
		_se_placer()
	var memoire = get_node("/root/Joueur").histoire
	var loin := heros.global_position.distance_to(global_position)
	if _dite and etape in ["eglise", "messe"] and not is_instance_valid(pretre) and not memoire.est_mort("pretre"):
		_oublier()  # la quête reprise du début (un essai) : une autre messe
	if etape in ["eglise", "messe"] and not _dite and loin < float(reglages["eglise"]["vient_m"]) * 3.0:
		_dire_la_messe()
	if en_messe:
		_troubler(heros)
	if etape == "messe" and memoire.est_mort("pretre"):
		_passage("pretre", "prêtre abattu")
	if etape == "registre":
		if registre == null:
			_poser_le_registre(_registre_ici if _registre_ici != Vector3.INF else global_position)
		if registre.fini:
			_passage("registre", "registre lu")


# L'église là : la messe sur son parvis, devant la porte ; le registre au fond, sous la lampe.
# Il faut entrer pour le lire.
func _se_placer() -> void:
	_placee = true
	var eglise: Node3D = null
	for lieu: Node in get_tree().get_nodes_in_group(&"lieux_vivants"):
		if str(lieu.get("id")) == LIEU:
			eglise = lieu
	if eglise == null:
		_noter("messe : pas d'église sur cette carte, la messe est dite en %s" % get_node("/root/Debug").lieu(global_position))
		return
	var fiche: Dictionary = eglise.get("fiche") if eglise.get("fiche") is Dictionary else {}
	var nef: Dictionary = fiche.get("nef", {})
	var porte_x := float(nef.get("porte", {}).get("x", 0.0))
	var devant := float(nef.get("largeur_m", 11.0)) / 2.0 + float(reglages["eglise"].get("parvis_m", 10.0))
	var parvis := eglise.to_global(Vector3(porte_x, 0.0, devant))
	var sol: Variant = PlaceDeCombat.terrain(self, Vector3(parvis.x, parvis.y + 30.0, parvis.z))
	global_position = Vector3(parvis.x, float(sol) if sol != null else parvis.y, parvis.z)
	var lampe: Array = fiche.get("lampe", {}).get("place_m", [9.0, 2.3, 0.0])
	_registre_ici = eglise.to_global(Vector3(float(lampe[0]) - 1.6, 1.2, 0.0))
	_noter("messe : sur le parvis de l'église, en %s ; le registre sous la lampe, en %s" % [
		get_node("/root/Debug").lieu(global_position), get_node("/root/Debug").lieu(_registre_ici)])


# Ils sont à genoux devant lui, en rangs. Il leur tourne le dos à la porte.
func _dire_la_messe() -> void:
	_dite = true
	var fiche: Dictionary = reglages["eglise"]
	var memoire = get_node("/root/Joueur").histoire
	if not memoire.est_mort("pretre"):
		pretre = _lever(fiche["pretre"], Vector3.ZERO)
		pretre.mort.connect(_sur_mort_du_pretre)
	for fidele: Dictionary in fiche["fideles"]:
		fideles.append(_lever(fidele, Vector3(float(fidele["x"]), 0.0, float(fidele["z"]))))
	var emportee: bool = memoire.valeur("choix:soeur", "") == "emportee" and not memoire.est_mort("soeur_isaure")
	if emportee:
		var soeur := _lever(fiche["soeur"], Vector3(float(fiche["soeur"]["x"]), 0.0, float(fiche["soeur"]["z"])))
		soeur.mort.connect(func() -> void:
			memoire.noter("mort:soeur_isaure")
			memoire.noter("porte:anneau")
			_noter("messe : la sœur d'Isaure est à terre, l'anneau à son doigt"))
		fideles.append(soeur)
	_batir_l_autel()
	en_messe = true
	if pretre != null:
		_recueillir(pretre, Vector3(0.0, 0.0, 1.0), false)
	for fidele in fideles:
		_recueillir(fidele, Vector3(0.0, 0.0, -1.0), true)  # en rangs : tous vers l'autel
	_en_rangs = _ceux_de_la_messe().size()
	_noter("messe : le prêtre %s, %d fidèles%s, en %s" % ["est là" if pretre != null else "est déjà mort",
		fideles.size(), ", la sœur d'Isaure au premier rang" if emportee else "", get_node("/root/Debug").lieu(global_position)])


# Pendant la messe : en coulisses (ni visé, ni montré), il ne voit personne, tourné vers
# [param sens] ; un fidèle n'a pas d'arme en main, et se tient tête basse.
func _recueillir(mort: CharacterBody3D, sens: Vector3, fidele: bool) -> void:
	mort.set_meta("messe_voit_m", mort.distance_detection)
	mort.set_meta("messe_fidele", fidele)
	mort.distance_detection = 0.0
	mort.add_to_group(Coulisses.GROUPE)
	mort.set_meta("messe_cap", atan2(sens.x, sens.z))


# Chaque image, tant qu'ils prient : tournés vers l'autel, la barre et l'arme cachées (le
# modèle et la barre s'installent après leur arrivée).
func _process(_delta: float) -> void:
	if not en_messe:
		return
	for mort in _ceux_de_la_messe():
		var barre := mort.get_node_or_null("BarreVie") as Node3D
		if barre != null:
			barre.visible = false
		if mort.get("modele_racine") != null:
			mort.modele_racine.global_rotation.y = float(mort.get_meta("messe_cap", 0.0)) + float(mort.get("decalage_orientation"))
			if mort.get_meta("messe_fidele", false):
				_desarmer(mort, true)
				_prier(mort)


# Ses armes sont des morceaux du modèle (Arme, Bouclier), réunis avec le reste en un seul
# corps (corps_reuni.gd) : sans armes, ce sont les morceaux d'origine qui se montrent, sauf
# elles. [param oui] faux : le corps réuni revient, armes comprises.
func _desarmer(mort: CharacterBody3D, oui: bool) -> void:
	for os: Skeleton3D in mort.modele_racine.find_children("*", "Skeleton3D", true, false):
		var reuni := os.get_node_or_null(CorpsReuni.NOM) as MeshInstance3D
		for morceau: Node in os.get_children():
			if not morceau is MeshInstance3D or morceau == reuni:
				continue
			var arme := str(morceau.name).begins_with("Arme") or str(morceau.name).begins_with("Bouclier")
			if morceau.has_meta(CorpsReuni.MARQUE):
				morceau.visible = oui and not arme
			elif arme:
				morceau.visible = not oui
		if reuni != null:
			reuni.visible = not oui


# Debout, immobile, les bras le long du corps : le repos KayKit d'un homme, repris sur ces
# corps (gestes_repris.gd) ; la tête et le buste baissés par-dessus (Recueilli). Sans ce
# geste, il garde son repos, tête baissée quand même.
func _prier(mort: CharacterBody3D) -> void:
	var fiche: Dictionary = reglages["eglise"].get("priere", {})
	var geste := str(fiche.get("geste", ""))
	var lecteur := mort.get("lecteur") as AnimationPlayer
	if geste == "" or lecteur == null:
		return
	if not mort.has_meta("messe_geste"):
		mort.set_meta("messe_geste", "")
		var squelettes: Array[Node] = mort.modele_racine.find_children("*", "Skeleton3D", true, false)
		if not squelettes.is_empty():
			var recueilli := Recueilli.new()
			recueilli.name = "Recueilli"
			recueilli.tete = float(fiche.get("tete_rad", 0.5))
			recueilli.buste = float(fiche.get("buste_rad", 0.15))
			squelettes[0].add_child(recueilli)
		if not lecteur.has_animation_library("messe") and AnimationsKayKit.charger(lecteur, mort.modele_racine, "messe",
				[geste], [geste], [str(fiche["fichier"])], false):
			_mettre_le_bassin(lecteur.get_animation_library("messe"), mort.modele_racine)
		if lecteur.has_animation("messe/" + geste):
			mort.set_meta("messe_geste", "messe/" + geste)
	var joue := str(mort.get_meta("messe_geste"))
	if joue != "" and lecteur.current_animation != joue:
		lecteur.play(joue, 0.4)


# Comme gestes_repris.gd : rotations gardées, le bassin à la longueur de ses jambes.
func _mettre_le_bassin(gestes: AnimationLibrary, modele: Node) -> void:
	var os: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	var hanches := os.find_bone(GestesRepris.HANCHES)
	if hanches < 0:
		return
	var bassin := os.get_bone_rest(hanches).origin
	for nom in gestes.get_animation_list():
		var geste := gestes.get_animation(nom)
		for piste in range(geste.get_track_count() - 1, -1, -1):
			var sorte := geste.track_get_type(piste)
			if sorte == Animation.TYPE_SCALE_3D or sorte == Animation.TYPE_POSITION_3D \
					and geste.track_get_path(piste).get_concatenated_subnames() != GestesRepris.HANCHES:
				geste.remove_track(piste)
			elif sorte == Animation.TYPE_POSITION_3D:
				for cle in geste.track_get_key_count(piste):
					var ecart: Vector3 = geste.track_get_key_value(piste, cle) - GestesRepris.BASSIN_D_ORIGINE
					geste.track_set_key_value(piste, cle, bassin + ecart * bassin.y / GestesRepris.BASSIN_D_ORIGINE.y)


func _ceux_de_la_messe() -> Array[CharacterBody3D]:
	var tous: Array[CharacterBody3D] = []
	for mort in fideles + [pretre]:
		if is_instance_valid(mort) and mort.est_vivant():
			tous.append(mort)
	return tous


# Le héros trop près, ou l'un d'eux frappé : la messe est rompue.
func _troubler(heros: Node3D) -> void:
	var trouble := float(reglages["eglise"].get("trouble_m", 6.0))
	for mort in _ceux_de_la_messe():
		if mort.global_position.distance_to(heros.global_position) < trouble:
			_rompre("le héros s'approche")
			return
		if mort.personnage.obtenir_pv() < mort.personnage.obtenir_pv_max():
			_rompre("%s est frappé" % get_node("/root/Debug").id_de(mort))
			return
	if _ceux_de_la_messe().size() < _en_rangs:
		_rompre("l'un d'eux est tombé")


func _rompre(pourquoi: String) -> void:
	en_messe = false
	for mort in _ceux_de_la_messe():
		mort.remove_from_group(Coulisses.GROUPE)
		mort.distance_detection = float(mort.get_meta("messe_voit_m", 20.0))
		var barre := mort.get_node_or_null("BarreVie") as Node3D
		if barre != null:
			barre.visible = true
		if mort.get("modele_racine") != null and mort.get_meta("messe_fidele", false):
			_desarmer(mort, false)
			if mort.has_meta("messe_geste"):
				mort.lecteur.play(str(mort.bibliotheque_animations) + "/" + str(mort.anim_repos), 0.3)
				mort.remove_meta("messe_geste")
			for recueilli in mort.modele_racine.find_children("Recueilli", "SkeletonModifier3D", true, false):
				recueilli.queue_free()
	_noter("messe : rompue, %s ; ils se lèvent" % pourquoi)


# L'autel devant le prêtre : un bloc de pierre sur une marche, un drap noir qui pend devant,
# des cierges à demi fondus. De chaque côté des rangs, de grands cierges sur des chandeliers
# de fer.
func _batir_l_autel() -> void:
	if _autel != null:
		return
	_autel = Node3D.new()
	_autel.name = "Autel"
	add_child(_autel)
	var fiche: Dictionary = reglages["eglise"]
	var images: Dictionary = fiche.get("matieres", {})
	var pierre := Phare._matiere([0.3, 0.29, 0.28], images.get("pierre", []))
	var drap := StandardMaterial3D.new()
	drap.albedo_color = Color(0.09, 0.03, 0.035)
	drap.roughness = 1.0
	_autel_bloc(Vector3(2.6, 0.18, 1.5), Vector3(0.0, 0.09, 1.0), pierre)  # la marche
	_autel_bloc(Vector3(1.8, 0.86, 0.75), Vector3(0.0, 0.18 + 0.43, 1.0), pierre)
	_autel_bloc(Vector3(1.95, 0.08, 0.85), Vector3(0.0, 1.08, 1.0), pierre)  # la table, qui déborde
	_autel_bloc(Vector3(1.2, 0.02, 0.86), Vector3(0.0, 1.13, 1.0), drap)
	_autel_bloc(Vector3(1.2, 0.62, 0.02), Vector3(0.0, 0.82, 1.44), drap)  # pend devant, vers les rangs
	var cire := StandardMaterial3D.new()
	cire.albedo_color = Color(0.78, 0.72, 0.6)
	cire.roughness = 0.6
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 6
	for x in [-0.78, -0.62, -0.5, 0.5, 0.64, 0.8]:
		_cierge(Vector3(x, 1.12, 0.85 + hasard.randf_range(-0.1, 0.12)), hasard.randf_range(0.08, 0.32), 0.045, cire, hasard)
	var fer := StandardMaterial3D.new()
	fer.albedo_color = Color(0.07, 0.065, 0.06)
	fer.metallic = 0.6
	fer.roughness = 0.55
	var cierges: Array = fiche.get("cierges", [[-3.2, 1.2], [3.2, 1.2], [-3.2, 6.0], [3.2, 6.0]])
	for i in cierges.size():
		var pied := Vector3(float(cierges[i][0]), 0.0, float(cierges[i][1]))
		_chandelier(pied, fer)
		_cierge(pied + Vector3.UP * 1.22, hasard.randf_range(0.35, 0.5), 0.06, cire, hasard, 1.4 if i < 2 else 0.6)
	var lueur := OmniLight3D.new()  # tous les cierges de l'autel
	lueur.light_color = Color(1.0, 0.7, 0.42)
	lueur.light_energy = float(fiche.get("autel_lumiere", 2.6))
	lueur.omni_range = 10.0
	lueur.shadow_enabled = true
	lueur.position = Vector3(0.0, 1.6, 0.9)
	_autel.add_child(lueur)
	for piece: Node3D in _autel.get_children():  # chaque pied sur la pente
		var bas: Variant = PlaceDeCombat.terrain(self, to_global(Vector3(piece.position.x, 30.0, piece.position.z)))
		if bas != null:
			piece.position.y += float(bas) - global_position.y
	_noter("messe : l'autel et %d cierges, en %s" % [6 + cierges.size(), get_node("/root/Debug").lieu(global_position)])


func _autel_bloc(taille: Vector3, centre: Vector3, matiere: Material) -> MeshInstance3D:
	var bloc := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = taille
	bloc.mesh = boite
	bloc.material_override = matiere
	bloc.position = centre
	_autel.add_child(bloc)
	return bloc


# Un pied de fer à trois branches, une tige, une coupelle : le cierge se pose dessus.
func _chandelier(pied: Vector3, fer: Material) -> void:
	var chandelier := Node3D.new()
	chandelier.position = pied
	_autel.add_child(chandelier)
	var tige := MeshInstance3D.new()
	var barre := CylinderMesh.new()
	barre.top_radius = 0.018
	barre.bottom_radius = 0.028
	barre.height = 1.2
	tige.mesh = barre
	tige.material_override = fer
	tige.position.y = 0.6
	chandelier.add_child(tige)
	for k in 3:
		var branche := MeshInstance3D.new()
		var patte := BoxMesh.new()
		patte.size = Vector3(0.03, 0.03, 0.34)
		branche.mesh = patte
		branche.material_override = fer
		branche.rotation = Vector3(-0.5, TAU * k / 3.0, 0.0)
		branche.position = Vector3(sin(TAU * k / 3.0), 0.0, cos(TAU * k / 3.0)) * 0.14 + Vector3.UP * 0.08
		chandelier.add_child(branche)
	var coupelle := MeshInstance3D.new()
	var plat := CylinderMesh.new()
	plat.top_radius = 0.11
	plat.bottom_radius = 0.06
	plat.height = 0.04
	coupelle.mesh = plat
	coupelle.material_override = fer
	coupelle.position.y = 1.21
	chandelier.add_child(coupelle)


# Un cierge à demi fondu : la cire coulée sur un flanc, la flamme. [param lumiere] > 0 :
# il éclaire autour de lui.
func _cierge(pied: Vector3, haut: float, rayon: float, cire: Material, hasard: RandomNumberGenerator, lumiere := 0.0) -> void:
	var cierge := Node3D.new()
	cierge.position = pied
	_autel.add_child(cierge)
	var corps := MeshInstance3D.new()
	var bout := CylinderMesh.new()
	bout.top_radius = rayon * 0.92
	bout.bottom_radius = rayon
	bout.height = haut
	bout.radial_segments = 12
	corps.mesh = bout
	corps.material_override = cire
	corps.position.y = haut / 2.0
	cierge.add_child(corps)
	for k in hasard.randi_range(2, 4):  # la cire coulée
		var coulure := MeshInstance3D.new()
		var goutte := CapsuleMesh.new()
		goutte.radius = rayon * 0.28
		goutte.height = maxf(hasard.randf_range(0.25, 0.6) * haut, goutte.radius * 2.2)
		coulure.mesh = goutte
		coulure.material_override = cire
		var a := hasard.randf() * TAU
		coulure.position = Vector3(cos(a), 0.0, sin(a)) * rayon * 0.95 + Vector3.UP * (haut - goutte.height / 2.0)
		cierge.add_child(coulure)
	var flaque := MeshInstance3D.new()
	var plat := CylinderMesh.new()
	plat.top_radius = rayon * 1.8
	plat.bottom_radius = rayon * 2.0
	plat.height = 0.015
	flaque.mesh = plat
	flaque.material_override = cire
	cierge.add_child(flaque)
	var flamme := MeshInstance3D.new()
	var feu_forme := SphereMesh.new()
	feu_forme.radius = rayon * 0.55
	feu_forme.height = rayon * 2.2
	flamme.mesh = feu_forme
	var feu := StandardMaterial3D.new()
	feu.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	feu.albedo_color = Color(1.0, 0.82, 0.5)
	feu.emission_enabled = true
	feu.emission = Color(1.0, 0.7, 0.35)
	feu.emission_energy_multiplier = 6.0
	flamme.material_override = feu
	flamme.position.y = haut + rayon * 1.1
	cierge.add_child(flamme)
	if lumiere > 0.0:
		var lueur := OmniLight3D.new()
		lueur.light_color = Color(1.0, 0.68, 0.4)
		lueur.light_energy = lumiere
		lueur.omni_range = 6.0
		lueur.position.y = haut + 0.15
		cierge.add_child(lueur)


func _oublier() -> void:
	if is_instance_valid(pretre):
		pretre.queue_free()
	pretre = null
	for fidele in fideles:
		if is_instance_valid(fidele):
			fidele.queue_free()
	fideles.clear()
	if is_instance_valid(registre):
		registre.get_parent().queue_free()
	registre = null
	_dite = false
	en_messe = false
	_passages.clear()
	_noter("messe : reprise du début")


func _lever(fiche: Dictionary, place: Vector3) -> CharacterBody3D:
	var mort := Apparition.creer(str(fiche["pnj"]))
	mort.set_meta("origine", "l'église noire")
	var ou := to_global(place)
	var sol: Variant = PlaceDeCombat.terrain(self, ou + Vector3.UP * 30.0)
	mort.position = Vector3(ou.x, (float(sol) if sol != null else ou.y) + 0.1, ou.z)
	get_parent().add_child(mort, true)
	mort.reapparition = 0.0
	if fiche.has("nom") and mort.get("personnage") != null:
		mort.personnage.definir_nom(str(fiche["nom"]))
	return mort


func _sur_mort_du_pretre() -> void:
	var la := pretre.global_position if is_instance_valid(pretre) else global_position
	get_node("/root/Joueur").histoire.noter("mort:pretre")
	_noter("messe : le prêtre est à terre, en %s" % get_node("/root/Debug").lieu(la))
	pretre = null
	_passage("pretre", "prêtre abattu")
	_poser_le_registre(_registre_ici if _registre_ici != Vector3.INF else la)


# Un pupitre, un livre ouvert. Il faut le temps de lire.
func _poser_le_registre(la: Vector3) -> void:
	if registre != null:
		return
	var sol: Variant = PlaceDeCombat.terrain(self, la + Vector3.UP * 2.0)  # sous un toit : pas de plus haut
	var pose := Vector3(la.x, float(sol) if sol != null else la.y, la.z)
	var pupitre := Node3D.new()
	pupitre.name = "Registre"
	add_child(pupitre)
	pupitre.global_position = pose
	var fiche_registre: Dictionary = reglages["eglise"]["registre"]
	var chemin := str(fiche_registre.get("modele", ""))
	var modele: Variant = load(chemin) if chemin != "" and ResourceLoader.exists(chemin) else null
	if modele is PackedScene:
		var lutrin: Node3D = (modele as PackedScene).instantiate()
		pupitre.add_child(lutrin)
		var boite: AABB = Phare._boite_de(lutrin)
		if boite.size.y > 0.01:
			lutrin.scale = Vector3.ONE * float(fiche_registre.get("haut_m", 1.25)) / boite.size.y
		lutrin.position.y = -boite.position.y * lutrin.scale.y
	if pupitre.get_child_count() == 0:
		var boite := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(0.6, 1.1, 0.4)
		boite.mesh = cube
		boite.position.y = 0.55
		pupitre.add_child(boite)
	var fiche: Dictionary = reglages["eglise"]["registre"]
	registre = GesteTenu.new("le registre", "lire le registre", float(fiche["tenir_s"]), float(fiche["portee_m"]), Vector3(1.0, 1.4, 1.0))
	pupitre.add_child(registre)
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(1.0, 0.72, 0.42)
	lumiere.light_energy = 0.8
	lumiere.omni_range = 4.0
	lumiere.position.y = 1.6
	pupitre.add_child(lumiere)
	_noter("messe : le registre est posé en %s" % get_node("/root/Debug").lieu(pose))


func _passage(cle: String, texte: String) -> void:
	if _passages.has(cle):
		return
	_passages[cle] = true
	_noter("passage : %s" % texte)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)
