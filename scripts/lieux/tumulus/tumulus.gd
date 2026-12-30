extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## tumulus.gd — Le roi sans couronne : un tombeau noir, et un voleur dedans
## =============================================================================
## Un roi mort dort sur son trône, sa couronne sur les genoux. On la prend : la dalle tombe,
## les feux meurent, il se lève. Tout tient en une règle, jamais écrite nulle part : il va
## où est la couronne (roi.gd). On la porte, on la lance, on la pose sur un tombeau pour
## qu'il l'écrase, ou on la lui rend et il se rassoit.
##
## Sans nous : de temps en temps, une torche entre dans le couloir, un choc, le noir. Un
## voleur mort de plus reste à l'entrée. Chaque fois que le héros y meurt, un feu de plus
## brûle devant. Gagné : la pierre du faîte tombe, le jour entre, et trois offrandes
## attendent au pied du trône.

const Butte := preload("res://scripts/lieux/tumulus/butte.gd")
const Couronne := preload("res://scripts/lieux/tumulus/couronne.gd")
const Tombeau := preload("res://scripts/lieux/tumulus/tombeau.gd")
const Roi := preload("res://scripts/lieux/tumulus/roi.gd")
const Flamme := preload("res://scripts/lieux/flamme.gd")
const Obscurite := preload("res://scripts/lieux/obscurite.gd")
const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Butin := preload("res://scripts/butin.gd")
const Calques := preload("res://scripts/calques.gd")
const VOLEURS_MAX := 3

var butte: Node3D
var couronne: Node3D
var roi: CharacterBody3D
var cerveau: Node          # roi.gd
var tombeaux: Array[Node3D] = []

var _pret := false
var _dedans := Node3D.new()      # tout ce qui ne se voit pas de loin
var _image: Node3D               # celle de la couronne
var _feux_dehors: Array[Node3D] = []
var _feux_dedans: Array[Node3D] = []
var _dalle := StaticBody3D.new()
var _dalle_bouge: Tween
var _faite: MeshInstance3D
var _jour := Node3D.new()        # le rayon de lumière
var _offrandes: Array[Node3D] = []
var _voleurs: Array[Node3D] = []
var _torche: Node3D              # celle du pilleur
var _premier_garde := false      # le seul qui se lève avant l'appel
var _roule: Tween                # la couronne qui roule par terre
var _leve_dans := 0.0            # secondes avant le prochain garde
var _feu_bleu: Array[OmniLight3D] = []  # celui de la salle, celui du roi
var _feu_bleu_bouge: Tween
var _scene_faite := 0            # où en est la petite scène en cours
var _rend := -1.0                # secondes de F gardé pour lui rendre sa couronne ; -1 : rien


# --- Construire ------------------------------------------------------------------------------

func _se_placer() -> void:
	super()
	global_position.y += float(fiche["releve_m"])


func _preparer() -> void:
	_ecarter_les_arbres()
	_faucher_l_herbe()
	butte = Butte.new()
	add_child(butte)
	await butte.batir(fiche["butte"])
	Navigation.refaire(self)
	_dedans.name = "Dedans"
	add_child(_dedans)
	_meubler()
	_poser_la_couronne()
	_poser_la_dalle()
	_poser_le_faite()
	_dedans.add_child(_lampe_bleue(Vector3(0.0, 4.4, 0.0), "salle"))
	var noir := Obscurite.new()
	noir.part = _noir_ici
	noir.ambiante = fiche["ambiante"]
	add_child(noir)
	_pret = true
	_installer(etape)


# Rien n'est retiré de la carte : ils ne se voient plus et ne gênent plus.
func _ecarter_les_arbres() -> void:
	var loin := float(fiche["butte"]["rayon_m"]) + 1.0
	for decor: String in ["DecorsForest", "ForestFar"]:
		var foret := get_parent().find_child(decor, true, false)
		if foret == null:
			continue
		for arbre: Node in foret.get_children():
			if arbre is CollisionObject3D and Vector2(arbre.global_position.x - global_position.x,
					arbre.global_position.z - global_position.z).length() < loin:
				arbre.visible = false
				arbre.collision_layer = 0


# L'herbe suit le terrain, donc aussi sous la butte : son image du sol dit « pas ici ».
func _faucher_l_herbe() -> void:
	for lande: Node in get_tree().get_nodes_in_group("herbe_lande"):
		var matiere := lande.herbe.material_override as ShaderMaterial
		var masque: Image = (matiere.get_shader_parameter("masque") as Texture2D).get_image()
		if masque == null:
			continue
		var zone: Vector4 = matiere.get_shader_parameter("zone")
		var pas := Vector2(zone.z / masque.get_width(), zone.w / masque.get_height())
		var rayon := float(fiche["butte"]["rayon_m"]) - 1.0
		var ici := Vector2(global_position.x - zone.x, global_position.z - zone.y)
		for x in range(maxi(int((ici.x - rayon) / pas.x), 0), mini(ceili((ici.x + rayon) / pas.x), masque.get_width())):
			for y in range(maxi(int((ici.y - rayon) / pas.y), 0), mini(ceili((ici.y + rayon) / pas.y), masque.get_height())):
				if ((Vector2(x, y) + Vector2.ONE * 0.5) * pas).distance_to(ici) < rayon:
					var teinte := masque.get_pixel(x, y)
					teinte.g = 0.0
					masque.set_pixel(x, y, teinte)
		matiere.set_shader_parameter("masque", ImageTexture.create_from_image(masque))


func _meubler() -> void:
	var assise: Array = fiche["trone"]["assise_m"]
	var siege: MeshInstance3D = butte.pierre(Vector3(assise[0], assise[1], assise[2]))
	siege.position = Vector3(0.0, float(assise[1]) / 2.0, float(fiche["trone"]["z"]) - float(fiche["trone"]["recul_m"]))
	_dedans.add_child(siege)
	var dossier: MeshInstance3D = butte.rocher({"modele": "menhir_b", "x": 0.0, "y": -0.2, "z": float(fiche["trone"]["z"]) - 1.45,
		"tour_deg": 90, "echelle": 0.78, "etire": [0.55, 1.0, 1.0]})
	dossier.material_override = butte.matiere_de_roche(true)
	_dedans.add_child(dossier)
	for t: Dictionary in fiche["tombeaux"]:
		var tombeau := Tombeau.new()
		tombeau.position = Vector3(t["x"], 0.0, t["z"])
		tombeau.rotation_degrees.y = t["cap_deg"]
		_dedans.add_child(tombeau)
		tombeau.monter(butte)
		tombeaux.append(tombeau)
	for place: Array in fiche["feux"]["dehors"]:
		_feux_dehors.append(_foyer(self, place, 1.0, false))
	for place: Array in fiche["feux"]["dedans"]:
		_feux_dedans.append(_foyer(_dedans, place, 1.15, true))


# Un feu au creux d'un bloc : pas de torche réaliste parmi les modèles.
func _foyer(parent: Node3D, place: Array, taille: float, dessous: bool) -> Node3D:
	var foyer := Node3D.new()
	foyer.position = Vector3(place[0], place[1], place[2])
	parent.add_child(foyer)
	var socle: MeshInstance3D = butte.rocher({"modele": "bloc_c", "x": 0.0, "y": 0.1, "z": 0.0,
		"tour_deg": 40.0 * parent.get_child_count(), "echelle": 0.2})
	if dessous:
		socle.material_override = butte.matiere_de_roche(true)
	foyer.add_child(socle)
	foyer.set_meta("flamme", Flamme.poser(foyer, Vector3.UP * 0.5, taille))
	return foyer


# Le feu bleu du roi monte quand il se lève : on voit les murs et toute sa silhouette.
func _lampe_bleue(ou: Vector3, sorte: String) -> OmniLight3D:
	var r: Dictionary = fiche["feu_bleu"]
	var lampe := OmniLight3D.new()
	lampe.light_color = Color(str(r["couleur"]))
	lampe.omni_range = r[sorte]["portee_m"]
	lampe.omni_attenuation = 0.8
	lampe.light_energy = 0.0
	lampe.visible = false
	lampe.position = ou
	lampe.set_meta("energie", float(r[sorte]["energie"]))
	_feu_bleu.append(lampe)
	return lampe


func _monter_le_feu_bleu(allume: bool) -> void:
	if _feu_bleu_bouge != null:
		_feu_bleu_bouge.kill()
	_feu_bleu.assign(_feu_bleu.filter(func(l: Variant) -> bool: return is_instance_valid(l) and not l.is_queued_for_deletion()))
	_feu_bleu_bouge = create_tween().set_parallel()
	for lampe in _feu_bleu:
		lampe.visible = true
		_feu_bleu_bouge.tween_property(lampe, "light_energy", lampe.get_meta("energie") if allume else 0.0, fiche["feu_bleu"]["monte_s"])
	if not allume:
		for lampe in _feu_bleu:
			_feu_bleu_bouge.chain().tween_callback(lampe.hide)


func _poser_la_couronne() -> void:
	_image = Couronne.new(fiche["couronne_lampe"])
	couronne = ObjetPorte.creer("couronne", _image)
	_dedans.add_child(couronne)
	couronne.pris.connect(_sur_prise)
	couronne.pose.connect(_sur_pose)
	couronne.zone.action = prendre_la_couronne  # le clic droit passe par la même porte que le bouton
	add_child(_genoux())


# Sur ses genoux, elle se prend d'un clic sur tout le roi endormi : son corps ne la cache pas.
func _zone_de_la_couronne(sur_lui: bool) -> void:
	var forme := couronne.zone.get_child(0) as CollisionShape3D
	var taille := Vector3(1.6, 2.2, 1.6) if sur_lui else Vector3(1.1, 1.1, 1.1)
	(forme.shape as BoxShape3D).size = taille
	forme.position.y = taille.y / 2.0 - (0.9 if sur_lui else 0.0)


# Rendre la couronne : ses genoux sont un support comme un autre.
func _genoux() -> Node3D:
	var genoux := Genoux.new()
	genoux.name = "Genoux"
	genoux.lieu = self
	genoux.position = Vector3(0.0, 0.0, float(fiche["trone"]["z"]) + 0.6)
	return genoux


func _poser_la_dalle() -> void:
	var taille := Vector3(float(fiche["butte"]["couloir_m"][0]) + 0.5, float(fiche["butte"]["couloir_m"][1]) + 0.1, 0.55)
	_dalle.name = "Dalle"
	var image: MeshInstance3D = butte.pierre(taille)
	image.position.y = taille.y / 2.0
	_dalle.add_child(image)
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	forme.position.y = taille.y / 2.0
	_dalle.add_child(forme)
	_dedans.add_child(_dalle)
	_lever_la_dalle(0.0)


func _poser_le_faite() -> void:
	_faite = butte.rocher(fiche["butte"]["faite"])
	add_child(_faite)
	_jour.name = "Jour"
	_jour.visible = false
	add_child(_jour)
	var haut: float = fiche["butte"]["hauteur_m"]
	var lampe := SpotLight3D.new()
	lampe.position.y = haut
	lampe.rotation_degrees.x = -90.0
	lampe.spot_range = haut + 3.0
	lampe.spot_angle = 38.0
	lampe.light_energy = 5.0
	lampe.light_color = Color(1.0, 0.94, 0.82)
	_jour.add_child(lampe)
	var rayon := MeshInstance3D.new()
	var fut := CylinderMesh.new()
	fut.top_radius = float(fiche["butte"]["cheminee_m"]) * 0.85
	fut.bottom_radius = fut.top_radius * 1.7
	fut.height = haut
	fut.cap_top = false
	fut.cap_bottom = false
	rayon.mesh = fut
	rayon.position.y = haut / 2.0
	rayon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var clarte := StandardMaterial3D.new()
	clarte.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	clarte.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clarte.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	clarte.cull_mode = BaseMaterial3D.CULL_DISABLED
	clarte.albedo_color = Color(1.0, 0.93, 0.78, 0.1)
	rayon.material_override = clarte
	_jour.add_child(rayon)


# --- Les étapes -----------------------------------------------------------------------------

func _entrer_dans(nouvelle: String, _avant: String) -> void:
	_scene_faite = 0
	if _pret:
		_installer(nouvelle)


func _installer(quoi: String) -> void:
	_ouvrir_le_faite(quoi == "ouvert")
	_montrer_les_voleurs()
	for i in _feux_dehors.size():
		var brule: bool = quoi != "ouvert" and i < 2 + int(memoire.get("morts", 0))
		_feux_dehors[i].visible = brule
	match quoi:
		"dort":
			_rendormir()
		"se_referme":
			_lever_la_dalle(fiche["dalle"]["remonte_s"])
		"eveille":
			if not engage and not s_engager():
				passer_a("dort")
				return
			_reveiller()
		"ouvert":
			_ouvrir_la_tombe()


## Tout reprend sa place : le roi assis, sa couronne sur les genoux.
func _rendormir() -> void:
	for garde in get_tree().get_nodes_in_group(Roi.GARDES):
		garde.queue_free()
	for tombeau in tombeaux:
		tombeau.refermer()
	if is_instance_valid(roi):
		roi.queue_free()
	_lever_la_dalle(0.0)
	_reprendre_la_couronne(_sur_les_genoux())
	_zone_de_la_couronne(true)
	_rend = -1.0
	_image.briller(1.0)
	_faire_un_roi()
	for feu in _feux_dedans:
		feu.get_meta("flamme").allumer()
	_monter_le_feu_bleu(false)


func _faire_un_roi() -> void:
	roi = Apparition.creer(fiche["roi"]["pnj"])
	roi.name = "Roi"
	_dedans.add_child(roi)
	roi.add_child(_lampe_bleue(Vector3(0.0, 3.1, 0.0), "roi"))
	cerveau = Roi.new()
	cerveau.preparer(roi, couronne, self, global_transform * Transform3D(Basis.IDENTITY,
		Vector3(0.0, 0.02, float(fiche["trone"]["z"]) + float(fiche["trone"]["assise_m"][2]) / 2.0)))
	cerveau.rassis.connect(se_degager.bind(QUITTE))
	cerveau.acte_change.connect(_sur_acte)
	roi.mort.connect(_sur_mort_du_roi)
	roi.personnage.pv_change.connect(_sur_vie_du_roi)
	_premier_garde = false
	_leve_dans = 0.0


func _reveiller() -> void:
	_tomber_la_dalle()
	var delais: Array = fiche["feux"]["meurent_s"]
	for i in _feux_dedans.size():
		var flamme: Node3D = _feux_dedans[i].get_meta("flamme")
		get_tree().create_timer(delais[i % delais.size()], false).timeout.connect(func() -> void:
			if engage and is_instance_valid(flamme):
				flamme.eteindre(0.4)
				get_node("/root/Sons").jouer("bombe_fumigene_impact", flamme.global_position))


func _vivre(delta: float) -> void:
	if not _pret:
		return
	if heros != null:
		Porteur.de(heros)  # dès qu'il est là : sans lui, F ne prendrait pas la couronne
	_dedans.visible = distance_du_heros() < float(fiche["dedans_visible_m"])
	match etape:
		"eveille":
			_tenir_f(delta)
			if _scene_faite == 0 and depuis >= float(fiche["roi"]["se_leve_apres_s"]):
				_scene_faite = 1
				_monter_le_feu_bleu(true)
				cerveau.se_lever()
			if cerveau.acte == 2:
				_veiller(delta)
		"dort":
			couronne.prenable = calme()
		"pilleur":
			couronne.prenable = false
			_jouer_le_pilleur()


func _se_relacher(issue: String) -> void:
	if issue == GAGNE:
		passer_a("ouvert")
		return
	if issue == PERDU:
		memoire["morts"] = mini(int(memoire.get("morts", 0)) + 1, _feux_dehors.size() - 2)
	passer_a("se_referme")


# --- La couronne ----------------------------------------------------------------------------

func _sur_les_genoux() -> Vector3:
	var g: Array = fiche["trone"]["genoux_m"]
	return to_global(Vector3(g[0], g[1], float(fiche["trone"]["z"]) + g[2]))


# Où qu'elle soit : dans une main, en l'air, sur sa tête.
func _reprendre_la_couronne(point: Vector3) -> void:
	if _roule != null:
		_roule.kill()  # sinon sa fin la retirerait à qui l'a reprise entre-temps
	if couronne.porteur != null:
		couronne.porteur.poser(point)
	couronne.reparent(_dedans)
	couronne.se_poser(point, global_rotation.y)
	couronne.prenable = true


## Prendre la couronne : clic droit sur elle ou sur le roi endormi, ou un bouton. F passe par
## porteur.gd, qui revient au même. Faux, et la raison au journal, si elle ne se prend pas.
func prendre_la_couronne() -> bool:
	var raison := ""
	if heros == null:
		raison = "aucun héros"
	elif not couronne.prenable:
		raison = "elle ne se prend pas maintenant (étape « %s »)" % etape
	elif not couronne.libre():
		raison = "déjà en main ou en l'air"
	elif not Porteur.de(heros).prendre(couronne):
		raison = "les mains prises"
	if raison != "":
		noter("couronne refusée : %s" % raison)
	return raison == ""


func _sur_prise(_porteur: Node) -> void:
	_zone_de_la_couronne(false)
	noter("couronne prise, étape « %s », à %.1f m du roi, engagé depuis %.1f s" % [etape,
		heros.global_position.distance_to(roi.global_position) if heros != null and is_instance_valid(roi) else -1.0, duree if engage else 0.0])
	if etape == "dort":
		if s_engager():
			passer_a("eveille")


func _sur_pose(_point: Vector3) -> void:
	if engage and tombeau_sous(couronne) != null:
		regle("tombeau")


## Le tombeau encore entier sur lequel elle est posée, ou null.
func tombeau_sous(objet: Node3D) -> Node3D:
	if objet.libre():
		for tombeau in tombeaux:
			if tombeau.tient() and tombeau.place().distance_to(objet.global_position) < 0.9:
				return tombeau
	return null


## Celui-là, s'il veut bien l'écraser : il épargne la tombe d'un garde debout, et y reprend
## seulement sa couronne.
func tombeau_a_ecraser(objet: Node3D) -> Node3D:
	var tombeau := tombeau_sous(objet)
	return null if tombeau == null or tombeau.garde_debout() else tombeau


## Elle tombe de sa tête et roule jusqu'à [param vers], sans passer le mur.
func faire_rouler_la_couronne(vers: Vector3) -> void:
	var ici := to_local(vers)
	ici.y = 0.0
	ici = ici.limit_length(float(fiche["butte"]["salle_m"]) - 1.6)
	var depart := couronne.global_position
	couronne.reparent(_dedans)
	couronne.en_vol = true
	var but := to_global(ici)
	if _roule != null:
		_roule.kill()
	_roule = couronne.create_tween()
	_roule.tween_method(func(t: float) -> void:
		couronne.global_position = depart.lerp(but, t) + Vector3.UP * sin(t * PI) * 1.2
		couronne.rotation.x = t * TAU, 0.0, 1.0, 0.5)
	_roule.tween_callback(func() -> void:
		couronne.prenable = true
		couronne.se_poser(but)
		get_node("/root/Sons").jouer("objet_jete", but))


## Le roi s'écroule : elle tombe devant lui, éteinte, et ne sert plus à rien.
func eteindre_la_couronne(point: Vector3) -> void:
	var ici := to_local(point)
	ici.y = 0.0
	_reprendre_la_couronne(to_global(ici.limit_length(float(fiche["butte"]["salle_m"]) - 1.6)))
	couronne.prenable = false
	_image.briller(0.0)


## La lui rendre : il se rassoit, la dalle remonte. Le geste voulu est F gardé près de lui
## (_tenir_f) ; un bouton peut aussi l'appeler. Faux, et la raison au journal, si c'est refusé.
func rendre_la_couronne() -> bool:
	var raison := _refus_de_rendre()
	if raison != "":
		noter("couronne pas rendue : %s" % raison)
		return false
	regle("rendue")
	noter("couronne rendue après %.1f s de combat" % duree)
	_reprendre_la_couronne(_sur_les_genoux())
	couronne.prenable = false
	cerveau.rentrer()
	return true


## Pourquoi on ne peut pas la lui rendre en ce moment, "" si on peut.
func _refus_de_rendre() -> String:
	var r: Dictionary = fiche["rendre"]
	if not engage:
		return "aucun combat"
	if heros == null or Porteur.de(heros).porte() != couronne:
		return "le héros ne l'a pas en main"
	if duree < float(r["pas_avant_s"]):
		return "trop tôt, %.1f s de combat sur %.0f" % [duree, float(r["pas_avant_s"])]
	if cerveau.temps == cerveau.Temps.COINCE:
		return "son arme est prise, il ne la reçoit pas"
	if heros.global_position.distance_to(get_node("Genoux").place()) > float(r["pres_m"]):
		return "trop loin de son trône, à %.1f m" % heros.global_position.distance_to(get_node("Genoux").place())
	return ""


# F appuyé près de ses genoux (Genoux.recevoir) : gardé assez longtemps, elle est rendue.
func _commencer_a_rendre() -> void:
	var raison := _refus_de_rendre()
	if raison != "":
		noter("couronne pas rendue : %s" % raison)
		_dire("Trop tôt pour la lui rendre" if raison.begins_with("trop tôt") else "Il ne la reprend pas maintenant")
		return
	_rend = 0.0
	noter("couronne : F gardé pour la rendre")
	_dire("Garde F pour la lui rendre")


func _tenir_f(delta: float) -> void:
	if _rend < 0.0:
		return
	if not Input.is_action_pressed("fouiller") or heros == null or Porteur.de(heros).porte() != couronne:
		noter("couronne pas rendue : F lâché après %.1f s sur %.1f" % [_rend, float(fiche["rendre"]["garder_f_s"])])
		_rend = -1.0
		return
	_rend += delta
	if _rend >= float(fiche["rendre"]["garder_f_s"]):
		_rend = -1.0
		rendre_la_couronne()


func _dire(texte: String) -> void:
	var ciblage := heros.get_node_or_null("Ciblage") if heros != null else null
	if ciblage != null:
		ciblage.message(texte)


# --- Le combat ------------------------------------------------------------------------------

## La hauteur du sol sous ses pieds, dans le monde.
func sol_de_la_salle() -> float:
	return global_position.y


## Le roi vient d'abattre son arme là. Vrai s'il a écrasé un tombeau.
func frappe_ici(centre: Vector3, rayon: float) -> bool:
	for i in tombeaux.size():
		var tombeau: Node3D = tombeaux[i]
		if tombeau.tient() and not tombeau.garde_debout() and Vector2(tombeau.global_position.x - centre.x,
				tombeau.global_position.z - centre.z).length() < rayon * 0.75:
			var dessus := tombeau_sous(couronne) == tombeau
			tombeau.casser()
			_feu_pres_de(tombeau).allumer(1.2)
			regle("tombeau écrasé")
			if dessus:
				faire_rouler_la_couronne(tombeau.to_global(Vector3(2.4, 0.0, 0.0)))
			_compter_les_tombeaux()
			return true
	return false


# Un mort de moins : le feu d'à côté reprend. On voit ainsi où on en est.
func _feu_pres_de(tombeau: Node3D) -> Node3D:
	var pres: Node3D = _feux_dedans[0]
	for feu in _feux_dedans:
		if feu.position.distance_to(tombeau.position) < pres.position.distance_to(tombeau.position):
			pres = feu
	return pres.get_meta("flamme")


# Trop de tombeaux brisés, ou trop blessé : il appelle sa garde. Plus de tombeau : il est seul.
func _compter_les_tombeaux() -> void:
	var entiers := tombeaux.filter(func(t: Node3D) -> bool: return t.tient()).size()
	if entiers == 0:
		cerveau.acte_du = 3
	elif tombeaux.size() - entiers >= int(fiche["gardes"]["appel_apres_tombeaux"]):
		cerveau.acte_du = 2


func _sur_vie_du_roi(pv: int, pv_max: int) -> void:
	if not engage or pv <= 0:
		return
	var part := float(pv) / pv_max
	if part <= float(fiche["gardes"]["appel_sous"]):
		cerveau.acte_du = maxi(cerveau.acte_du, 2)
	elif part <= float(fiche["gardes"]["premier_sous"]) and not _premier_garde:
		_premier_garde = _lever_un_garde()


func _sur_acte(acte: int) -> void:
	if acte == 4:
		_coucher_les_gardes()
		_monter_le_feu_bleu(false)
	if acte != 2:
		return
	regle("garde appelée")
	for feu in _feux_dedans:
		var flamme: Node3D = feu.get_meta("flamme")
		if flamme.allumee:
			flamme.eteindre(0.5)
			get_node("/root/Sons").jouer("bombe_fumigene_impact", flamme.global_position)
	for tombeau in tombeaux:
		tombeau.ouvrir()
	_leve_dans = fiche["roi"]["appel_s"]


# Ses gardes se relèvent un par un, tant que leur tombeau n'est pas brisé.
func _veiller(delta: float) -> void:
	_leve_dans = maxf(_leve_dans - delta, 0.0)
	for tombeau in tombeaux:
		tombeau.attendre(delta)
	if _leve_dans <= 0.0 and _lever_un_garde():
		_leve_dans = fiche["gardes"]["tous_les_s"]


func _lever_un_garde() -> bool:
	var prets := tombeaux.filter(func(t: Node3D) -> bool: return t.peut_lever())
	var debout := tombeaux.filter(func(t: Node3D) -> bool: return t.garde_debout()).size()
	if prets.is_empty() or heros == null or debout >= int(fiche["gardes"]["debout_au_plus"]):
		return false
	# Le plus loin du héros : il le voit se lever avant de l'avoir sur le dos.
	prets.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(heros.global_position) > b.global_position.distance_to(heros.global_position))
	var pnjs: Array = fiche["gardes"]["pnjs"]
	var coup: Node = prets[0].lever(pnjs[tombeaux.find(prets[0]) % pnjs.size()], _dedans,
		fiche["gardes"]["se_releve_s"], fiche["gardes"]["coup"].merged({"lueur": fiche["lueur"], "sol_plat": true}), self)
	coup.peut = _rien_n_est_annonce
	coup.tombe.connect(func(touches: Array) -> void: regle("garde esquivé" if touches.is_empty() else "garde a touché"))
	regle("garde levé")
	return true


# Un seul coup à la fois : un garde attend que celui du roi, ou d'un autre, soit tombé.
func _rien_n_est_annonce() -> bool:
	return cerveau.tombe_dans() == INF and not un_garde_annonce()


## Le roi aussi attend qu'il soit tombé.
func un_garde_annonce() -> bool:
	return get_tree().get_nodes_in_group(Roi.GARDES).any(func(g: Node) -> bool:
		return g.get_node("CoupDeGarde").tombe_dans() < INF)


func _coucher_les_gardes() -> void:
	for garde: Node in get_tree().get_nodes_in_group(Roi.GARDES):
		if garde.est_vivant():
			garde.subir_degats(garde.pv_max * 10)


func rallumer_le_feu_bleu() -> void:
	_monter_le_feu_bleu(true)


func _sur_mort_du_roi() -> void:
	_coucher_les_gardes()
	# Différé : le coup qui l'a tué finit d'abord.
	se_degager.call_deferred(GAGNE)


# --- La dalle -------------------------------------------------------------------------------

func _tomber_la_dalle() -> void:
	_bouger_la_dalle(0.0, fiche["dalle"]["tombe_s"], fiche["dalle"]["attend_s"])
	_dalle_bouge.tween_callback(func() -> void:
		get_node("/root/Sons").jouer("coup_annonce_impact", _dalle.global_position))


func _lever_la_dalle(duree: float) -> void:
	_bouger_la_dalle(float(fiche["butte"]["couloir_m"][1]) + 0.05, duree, 0.0)


func _bouger_la_dalle(haut: float, duree: float, attente: float) -> void:
	if _dalle_bouge != null:
		_dalle_bouge.kill()
	var place := Vector3(0.0, haut, fiche["dalle"]["z"])
	if duree <= 0.0:
		_dalle.position = place
		_dalle.visible = haut <= 0.0
		return
	_dalle.visible = true
	_dalle_bouge = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_dalle_bouge.tween_interval(attente)
	_dalle_bouge.tween_property(_dalle, "position", place, duree).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	if haut > 0.0:
		_dalle_bouge.tween_callback(_dalle.hide)  # elle dépasserait du plafond


# --- Après ------------------------------------------------------------------------------------

func _ouvrir_le_faite(ouvert: bool) -> void:
	_jour.visible = ouvert
	if not ouvert:
		_faite.transform = butte.place(fiche["butte"]["faite"])


func _ouvrir_la_tombe() -> void:
	_lever_la_dalle(fiche["dalle"]["remonte_s"])
	couronne.prenable = true
	_monter_le_feu_bleu(false)
	_image.briller(0.35, 1.5)
	_choir_le_faite()
	_poser_les_offrandes()


# La pierre du faîte tombe au milieu de la salle, et le jour derrière elle.
func _choir_le_faite() -> void:
	var fin: Transform3D = _faite.transform
	fin.origin = Vector3(0.6, 0.25, 0.4)
	fin.basis = Basis(Vector3.FORWARD, 0.22) * fin.basis
	if depuis > 1.0 or not is_instance_valid(roi):  # partie relue : c'est fait depuis longtemps
		_faite.transform = fin
		return
	_faite.create_tween().tween_property(_faite, "transform", fin, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	get_tree().create_timer(0.6, false).timeout.connect(func() -> void:
		get_node("/root/Sons").jouer("rocher_casse", global_position)
		var choc: Node3D = Roi.CHOC.instantiate()
		choc.boss = "pierre"
		choc.geste = "aucun"
		choc.forme = "onde"
		add_child(choc)
		var rond: Array = choc.rond(3.0)
		choc.annoncer(global_transform, rond[0], rond[1], global_position)
		choc.frapper())


func _poser_les_offrandes() -> void:
	for ancienne in _offrandes:
		ancienne.queue_free()
	_offrandes.clear()
	if memoire.get("choisi", false):
		return
	var r: Dictionary = fiche["recompense"]
	for i in r["choix"].size():
		var place: Array = r["places"][i]
		var offrande := Node3D.new()
		offrande.position = Vector3(place[0], place[1], place[2])
		_dedans.add_child(offrande)
		var socle: MeshInstance3D = butte.pierre(Vector3(0.7, 0.45, 0.7))
		socle.position.y = 0.225
		offrande.add_child(socle)
		var lueur := OmniLight3D.new()
		lueur.light_color = Color(str(Catalogue.obtenir_rarete(r["rarete"]).get("couleur", "b070ff")))
		lueur.omni_range = 2.6
		lueur.light_energy = 1.6
		lueur.position.y = 0.9
		offrande.add_child(lueur)
		var id: String = r["choix"][i]
		var nom: String = Catalogue.obtenir_objet(id).get("nom", id)
		ZoneACliquer.poser(offrande, Vector3(0.9, 1.4, 0.9), 2.6,
			func() -> String: return "prendre : %s" % nom, _choisir_l_offrande.bind(id))
		_offrandes.append(offrande)


func _choisir_l_offrande(id: String) -> bool:
	var joueur := get_node("/root/Joueur")
	var cle := Butin.creer_objet(joueur, id, fiche["recompense"]["rarete"], tirage)
	if not joueur.inventaire.ramasser(cle):
		heros.get_node("Ciblage").message("Sac plein")
		return false
	get_node("/root/Sons").jouer("butin")
	memoire["choisi"] = true
	noter("offrande : %s" % cle)
	_garder()
	get_node("/root/Sauvegarde").demander_sauvegarde()
	_poser_les_offrandes()
	return true


# --- Sans nous ----------------------------------------------------------------------------------

# Quelqu'un entre, une torche à la main. De loin, on ne voit que sa lumière : aucun pillard
# réaliste parmi les modèles. Le héros tout près, la scène n'a pas lieu.
func _jouer_le_pilleur() -> void:
	if _scene_faite == 0:
		_scene_faite = 1
		if distance_du_heros() < float(fiche["rayon_m"]) + 2.0:
			passer_a("dort")
			return
		_torche = Flamme.poser(self, Vector3(0.0, 1.5, 24.0), 0.6, 9.0)
		_torche.suivre_son_porteur()
	if _torche == null:
		return
	if _scene_faite == 1:
		_torche.position = Vector3(sin(depuis * 2.1) * 0.25, 1.5 + sin(depuis * 7.0) * 0.05, lerpf(24.0, -2.0, minf(depuis / 8.0, 1.0)))
		if depuis >= 8.6:
			_scene_faite = 2
			_image.briller(5.0)
			get_node("/root/Sons").jouer("coup_annonce_impact", global_position)
	elif _scene_faite == 2 and depuis >= 8.9:
		_scene_faite = 3
		_image.briller(0.0)
		_torche.eteindre(0.15)
		for feu in _feux_dedans:
			feu.get_meta("flamme").eteindre(0.2)
	elif _scene_faite == 3 and depuis >= 12.0:
		_scene_faite = 4
		_torche.queue_free()
		_torche = null
		_image.briller(1.0, 1.5)
		memoire["voleurs"] = mini(int(memoire.get("voleurs", 0)) + 1, VOLEURS_MAX - 1)
		noter("un voleur de moins")
		_garder()


# Leur corps manque encore (« voleur_modele » vide) : la place reste libre.
func _montrer_les_voleurs() -> void:
	var modele: String = fiche["voleur_modele"]
	if modele == "" or not ResourceLoader.exists(modele):
		return
	var nombre := mini(1 + int(memoire.get("voleurs", 0)), fiche["pillards_morts"].size())
	while _voleurs.size() < nombre:
		var p: Dictionary = fiche["pillards_morts"][_voleurs.size()]
		var mort := (load(modele) as PackedScene).instantiate() as Node3D
		mort.position = Vector3(p["x"], 0.0, p["z"])
		mort.rotation_degrees.y = p["cap_deg"]
		add_child(mort)
		for lecteur: AnimationPlayer in mort.find_children("*", "AnimationPlayer", true, false):
			if lecteur.has_animation("Death_A"):
				lecteur.play("Death_A")
				lecteur.advance(lecteur.get_animation("Death_A").length)
				lecteur.pause()
		for oeil: Node3D in mort.find_children("*Eyes*", "MeshInstance3D", true, false):
			oeil.visible = false
		_voleurs.append(mort)


# --- Le noir --------------------------------------------------------------------------------------

func _noir_ici(ici: Vector3) -> float:
	var la := to_local(ici)
	if la.y < -1.0 or la.y > float(fiche["butte"]["couloir_m"][1]) + 2.0:
		return 0.0
	var salle: float = fiche["butte"]["salle_m"]
	if absf(la.x) > float(fiche["butte"]["couloir_m"][0]) and Vector2(la.x, la.z).length() > salle:
		return 0.0
	var part := clampf(inverse_lerp(salle + 4.0, salle - 0.5, la.z), 0.0, 1.0)
	return part * (0.55 if etape == "ouvert" else 1.0)


## Les genoux du roi, où l'on repose la couronne (porteur.gd, SUPPORTS).
class Genoux extends Node3D:
	var lieu: Node3D

	# Plus de clic droit pour la rendre : un second clic pour la prendre la rendait aussitôt.
	func _ready() -> void:
		add_to_group(Porteur.SUPPORTS)

	# F près de lui ne la pose pas à ses pieds : c'est le début du geste pour la rendre.
	func accepte(objet: Node3D) -> bool:
		return lieu.engage and objet == lieu.couronne

	func place() -> Vector3:
		return global_position + Vector3.UP

	func recevoir(_objet: Node3D) -> void:
		lieu._commencer_a_rendre()
