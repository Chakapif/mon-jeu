extends Node3D
## =============================================================================
## construction.gd — Construire une maison : H, puis on pose des pièces
## =============================================================================
## Système « construction », créé par main.gd. H ouvre et ferme le mode. Dedans :
##   1 à 4             choisir la pièce (sol, mur, porte, toit) ; 5 et 6, avec le système
##                     « lit_et_coffre » : un lit, d'où l'on repart après une mort, et un
##                     coffre, le même que celui du château ; puis, avec « meubles_maison »,
##                     une armoire, un brasero et un lustre
##   la souris         montre où : aperçu vert (possible) ou rouge (et pourquoi)
##   R                 tourner la pièce
##   clic gauche bref  poser ; clic droit bref : reprendre, matériaux rendus
## Ces touches et ces clics ne font alors rien d'autre ; glisser tourne toujours la
## caméra. Un coup reçu ferme le mode : on retrouve ses sorts.
##
## Les règles de la maison sont dans plan_maison.gd, son dessin dans maison.gd,
## l'affichage du mode dans bandeau_construction.gd. Ici : ce que le monde permet,
## et ce que cela coûte. Le plan est dans Sauvegarde.compte, à part de la partie :
## comme le coffre personnel, la maison reste après la mort.
##
## Réglages : scripts/bdd/data/construction.json.

const Appui := preload("res://scripts/appui.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const Maison := preload("res://scripts/maison.gd")
const MaisonAttaquee := preload("res://scripts/maison_attaquee.gd")
const Bandeau := preload("res://scripts/bandeau_construction.gd")
const Calques := preload("res://scripts/calques.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const PlaceDeMaison := preload("res://scripts/place_de_maison.gd")
const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const REGLAGES := "res://scripts/bdd/data/construction.json"
const CLE_COMPTE := "maison"
const GROUPE := &"fenetres_ouvertes"  # Échap ferme le mode, pas le jeu
const APPUI_BREF := 300       # ms, comme dialogue.gd
const MESURES := 4            # hauteurs du terrain relevées par côté de case
const HAUT_DEDANS := 12.0     # du plancher au faîte du plus grand toit
const SOUS_TERRE := 0.3       # le soubassement s'enfonce, pas de jour dessous
const COULEUR_OUI := Color(0.3, 1.0, 0.4, 0.45)
const COULEUR_NON := Color(1.0, 0.25, 0.2, 0.45)
const COULEUR_REFUS := Color(1.0, 0.5, 0.4)

var reglages := Monde.donnees(REGLAGES)
var piece := "sol"
var tour := 0
var maison := Maison.new()

var _pieces: Array = Plan.PIECES.duplicate()
var _joueur: CharacterBody3D
var _donnees: Node
var _dialogue: Node
var _messages: Node
var _sauvegarde: Node
var _bandeau: CanvasLayer
var _fantome := MeshInstance3D.new()
var _peinture := StandardMaterial3D.new()
var _formes := {}               # pièce -> dessin de l'aperçu
var _voiles := {}               # [matière, possible] -> la même, en transparence
var _souris := Vector2(-1, -1)
var _appuis := {}               # bouton -> {"duree", "point", "chemin"}
var _vise: Variant = null       # place montrée, ou null
var _raison := ""               # pourquoi pas là ; "" : on peut poser
var _pv := 0


func _init() -> void:
	name = "Construction"


func configurer(joueur: CharacterBody3D, dialogue: Node, messages: Node) -> void:
	_joueur = joueur
	_dialogue = dialogue
	_messages = messages


func _ready() -> void:
	_donnees = get_node("/root/Joueur")
	_sauvegarde = get_node("/root/Sauvegarde")
	reglages["zones_interdites"] = MarcheVersLeNord.zones(reglages["zones_interdites"])
	var perdues := maison.plan.lire(_sauvegarde.compte.get(CLE_COMPTE))
	if perdues > 0:
		push_warning("construction.gd : %d pièce(s) illisible(s) dans la maison enregistrée" % perdues)
	if Catalogue.systeme_actif("maison_attaquee"):
		maison.attaque = MaisonAttaquee.new()
		maison.attaque.maison = maison
		maison.attaque.reglages = reglages["attaque"]
		maison.attaque.tombee.connect(_sur_piece_tombee)
		maison.attaque.coffre_attaque.connect(func() -> void:
			_messages.message("Ton coffre est attaqué !", COULEUR_REFUS))
		maison.add_child(maison.attaque)
	add_child(maison)
	if maison.habits != null:
		get_node("/root/Debug").noter("maison", "allure : %s, %d pièces relues" % [maison.habits.fiche["nom"], maison.plan.pieces.size()])
	if Catalogue.systeme_actif("lit_et_coffre"):
		_pieces.append_array(Plan.UNIQUES)
	if Catalogue.systeme_actif("meubles_maison"):
		_pieces.append_array(Plan.DECOR)
	_bandeau = Bandeau.new(_pieces)
	add_child(_bandeau)
	_bandeau.visible = false
	_peinture.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_peinture.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_peinture.cull_mode = BaseMaterial3D.CULL_DISABLED
	_fantome.material_override = _peinture
	_fantome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fantome.visible = false
	add_child(_fantome)
	_donnees.personnage.pv_change.connect(_sur_pv_change)
	_donnees.inventaire.change.connect(_annoncer)
	if not maison.plan.pieces.is_empty():
		# Le terrain n'a de collisions qu'après une image de physique. main.gd nous crée avant
		# Sauvegarde.suivre() : le héros enregistré dedans n'est pas encore posé.
		get_tree().physics_frame.connect(_remettre_en_place, CONNECT_ONE_SHOT)


# La carte a pu changer depuis la dernière partie (place_de_maison.gd). Ce qui était dans
# un bâtiment déplacé le suit. Le fichier d'avant est gardé à côté.
func _remettre_en_place() -> void:
	var fiches: Array = PlaceDeMaison.new(self).remettre()
	if fiches.is_empty():
		return
	var bouge := false
	for fiche: Dictionary in fiches:
		var ou := Plan.centre(Plan.sol(fiche["cases"][0]))
		var ecart: Vector3 = fiche["ecart"]
		get_node("/root/Debug").noter("maison", "en (%.0f ; %.0f), %s : %s" % [ou.x, ou.z, fiche["raison"],
			"déplacée de (%.1f ; %.1f ; %.1f)" % [ecart.x, ecart.y, ecart.z] if fiche["fait"] else "aucune place trouvée, rien n'a changé"])
		if not fiche["fait"]:
			_messages.message("La carte a changé sous ta maison. Rien n'est perdu, mais je n'ai pas trouvé où la remettre.", COULEUR_REFUS)
			continue
		bouge = true
		_sauvegarde.suivre_le_batiment(func(point: Vector3) -> bool:
			return fiche["cases"].has(Plan.case_de(point)) and point.y > fiche["y"] - 1.0 and point.y < fiche["y"] + HAUT_DEDANS, ecart)
		var loin := Vector2(ecart.x, ecart.z).length()
		_messages.message("La carte a changé : ta maison est %s. Rien n'est perdu." % (
			"remise à la hauteur du sol" if loin < 0.1 else "à %.0f m de son ancienne place" % loin), Color.WHITE)
	if bouge:
		_sauvegarde.garder_une_copie("maison-deplacee")
		_enregistrer()


# --- Le mode ------------------------------------------------------------------

func actif() -> bool:
	return is_in_group(GROUPE)


func ouvrir() -> bool:
	if actif() or not _donnees.personnage.est_vivant():
		return false
	if _en_vol():
		_messages.message("Pose-toi et range la longue-vue pour construire", COULEUR_REFUS)
		return false
	if _dialogue != null and _dialogue.est_ouvert():
		_dialogue.fermer()
	add_to_group(GROUPE)
	_pv = _donnees.personnage.obtenir_pv()
	_appuis.clear()
	_bandeau.visible = true
	_annoncer()
	return true


func fermer() -> void:
	if not actif():
		return
	remove_from_group(GROUPE)
	_vise = null
	_fantome.visible = false
	_bandeau.visible = false


# Longue-vue de MJ en main, la souris tourne la vue et le clic droit vise.
func _en_vol() -> bool:
	var vol := _joueur.get_node_or_null("VolPlane")
	var mj := _joueur.get_node_or_null("VolMJ")
	return vol != null and vol.actif() or mj != null and (mj.tenue or mj.actif())


func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if actif() and pv < _pv:
		fermer()
		_messages.message("Tu es attaqué : construction arrêtée", COULEUR_REFUS)
	_pv = pv


# La pièce de la touche d'une case de sorts (sort_1 à sort_9), ou -1.
func _rang(touche: InputEvent) -> int:
	for i in 9:
		if touche.is_action_pressed("sort_%d" % (i + 1)):
			return i
	return -1


# Après l'interface : une lettre écrite dans le terminal n'ouvre pas le mode.
func _shortcut_input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	# Alt + chiffre reste à la barre d'objets.
	if touche == null or not touche.pressed or touche.echo or touche.ctrl_pressed or touche.alt_pressed:
		return
	if touche.is_action_pressed("construire"):
		if actif():
			fermer()
		else:
			ouvrir()
	elif not actif():
		return
	elif touche.is_action_pressed("pause"):
		fermer()
	elif _rang(touche) >= 0:
		if _rang(touche) < _pieces.size():
			choisir(_pieces[_rang(touche)])
	elif touche.is_action_pressed("construire_tourner"):
		tour = (tour + 1) % 4
	else:
		return
	get_viewport().set_input_as_handled()


func choisir(nom: String) -> void:
	piece = nom
	_annoncer()


# _input voit la souris partout, même pendant que la caméra tourne.
func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_souris = evenement.position
		for bouton in _appuis:
			_appuis[bouton]["chemin"] += evenement.relative.length()


# La caméra a déjà vu le relâchement (_input) : le garder ici empêche seulement de
# choisir une cible, de parler, de couper ou de fouiller.
func _unhandled_input(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic == null or not clic.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if clic.pressed:
		if actif():
			var debut := Appui.new()
			debut.commencer()
			_appuis[clic.button_index] = {"duree": debut, "point": clic.position, "chemin": 0.0}
		return
	var appui: Dictionary = _appuis.get(clic.button_index, {})
	_appuis.erase(clic.button_index)
	if not actif() or appui.is_empty():
		return
	get_viewport().set_input_as_handled()
	# Les deux boutons ensemble font avancer, un appui long ou qui glisse tourne.
	if not _appuis.is_empty() or not appui["duree"].bref(APPUI_BREF) \
			or appui["chemin"] > Catalogue.reglage("souris_seuil_rotation_px"):
		return
	_souris = appui["point"]
	if clic.button_index == MOUSE_BUTTON_LEFT:
		_viser()
		if _vise != null:
			poser(piece, _vise)
	else:
		var ou: Variant = _piece_sous(_souris)
		if ou != null:
			reprendre(ou)


func _process(delta: float) -> void:
	for bouton in _appuis:
		_appuis[bouton]["duree"].avancer(delta)


func _physics_process(_delta: float) -> void:
	if not actif():
		return
	if not _donnees.personnage.est_vivant() or _en_vol():
		fermer()
		return
	_viser()
	_montrer_l_apercu()
	_bandeau.dire(_raison if _vise != null else "")


# --- Où l'on montre -----------------------------------------------------------

func _viser() -> void:
	_vise = null
	_raison = ""
	var camera := get_viewport().get_camera_3d()
	if camera == null or _souris.x < 0.0:
		return
	# Les murs et le toit déjà posés ne cachent pas la case derrière eux.
	var touche := _rayon(camera, _souris, maison.corps_a_ignorer(true))
	if touche.is_empty():
		return
	_vise = Plan.place(piece, touche["position"])
	_raison = refus(piece, _vise)


func _piece_sous(point: Vector2) -> Variant:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var touche := _rayon(camera, point, [])
	return maison.place_de(touche["collider"]) if not touche.is_empty() else null


func _rayon(camera: Camera3D, point: Vector2, exclus: Array[RID]) -> Dictionary:
	var depart := camera.project_ray_origin(point)
	exclus.append(_joueur.get_rid())
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		depart, depart + camera.project_ray_normal(point) * 60.0, Calques.OBSTACLES, exclus))


func _montrer_l_apercu() -> void:
	_fantome.visible = _vise != null
	if _vise == null:
		return
	if piece in ["mur", "porte"]:
		_fantome.mesh = maison.apercu(piece, _vise)
	else:
		if not _formes.has(piece):
			_formes[piece] = _forme_de_l_apercu(piece)
		_fantome.mesh = _formes[piece]
	_peindre_l_apercu(_raison.is_empty())
	var y: Variant = maison.plan.niveau(_vise)
	if y == null:
		y = _mesurer(_vise)["y"]
	if piece in ["mur", "porte"]:
		_fantome.transform = maison.repere(_vise, maison.plan.dehors(_vise, tour % 2 == 1), y)
	elif piece in Plan.MEUBLES:
		_fantome.transform = maison.repere_du_meuble(piece, _vise, _tour_de(piece, _vise), y)
	else:
		_fantome.transform = Transform3D(Basis.IDENTITY, Plan.centre(_vise) + Vector3.UP * (y as float))


# Le kit d'origine se peint d'une seule couleur. Les habits réalistes gardent leurs matières,
# en transparence, à peine teintées : habits_maison.json, « apercu ».
func _peindre_l_apercu(possible: bool) -> void:
	_peinture.albedo_color = COULEUR_OUI if possible else COULEUR_NON
	if maison.habits == null:
		return
	_fantome.material_override = null
	for i in _fantome.mesh.get_surface_count():
		_fantome.set_surface_override_material(i, _voile(_fantome.mesh.surface_get_material(i), possible))


func _voile(matiere: StandardMaterial3D, possible: bool) -> StandardMaterial3D:
	var cle := [matiere, possible]
	if not _voiles.has(cle):
		var apercu: Dictionary = maison.habits.apercu
		var c: Array = apercu["possible" if possible else "refuse"]
		var teinte := Color(c[0], c[1], c[2])
		var voile := StandardMaterial3D.new() if matiere == null else matiere.duplicate() as StandardMaterial3D
		voile.albedo_color *= Color.WHITE.lerp(teinte, float(apercu["teinte"]))
		voile.albedo_color.a = float(apercu["opacite"])
		voile.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		voile.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS  # sinon l'autre face se voit à travers
		voile.emission_enabled = true  # de nuit aussi, vert et rouge se distinguent
		voile.emission = teinte
		voile.emission_energy_multiplier = float(apercu["lueur"])
		if matiere == null:  # le toit : de simples triangles
			voile.cull_mode = BaseMaterial3D.CULL_DISABLED
		_voiles[cle] = voile
	return _voiles[cle]


func _forme_de_l_apercu(nom: String) -> Mesh:
	if nom == "sol" and maison.habits != null:
		return maison.habits.maillage(maison.habits.fiche["sol"])
	if nom == "sol":
		var dalle := BoxMesh.new()
		dalle.size = Vector3(Plan.CASE, 0.16, Plan.CASE)
		return dalle
	var st := SurfaceTool.new()
	if nom in Plan.MEUBLES:
		var place: AABB = Maison.MEUBLES[nom]
		var bloc := BoxMesh.new()
		bloc.size = place.size
		st.append_from(bloc, 0, Transform3D(Basis.IDENTITY, place.get_center()))
		return st.commit()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t: Dictionary in Maison.triangles_du_toit({Vector2i.ZERO: true}):
		for point: Vector3 in t["points"]:
			st.add_vertex(point + Vector3(-Plan.CASE / 2.0, Maison.HAUT_TOIT, -Plan.CASE / 2.0))
	st.generate_normals()
	return st.commit()


# --- Ce que le monde permet ---------------------------------------------------

# L'armoire se met d'elle-même dos au mur le plus proche du tour demandé.
func _tour_de(nom: String, ou: Vector3i) -> int:
	return maxi(maison.plan.dos_au_mur(Vector2i(ou.x, ou.y), tour), 0) if nom == "armoire" else tour


## Pourquoi on ne peut pas poser cette pièce là ; "" si on peut.
func refus(nom: String, ou: Vector3i) -> String:
	var plan := maison.plan
	var raison := plan.refus(nom, ou)
	if not raison.is_empty():
		return raison
	if plan.pieces.size() >= int(reglages["pieces_max"]):
		return "Maximum atteint : %d pièces" % int(reglages["pieces_max"])
	var permis := int(reglages["meubles_max"].get(nom, plan.pieces.size() + 1))
	if plan.pieces.values().filter(func(p: Dictionary) -> bool: return p["piece"] == nom).size() >= permis:
		return "Maximum atteint : %d" % permis
	var milieu := Plan.centre(ou)
	var ecart := Vector2(milieu.x - _joueur.global_position.x, milieu.z - _joueur.global_position.z)
	if ecart.length() > float(reglages["portee"]):
		return "Trop loin"
	if nom == "sol":
		raison = _refus_du_lieu(ou)
		if raison.is_empty():
			raison = _mesurer(ou)["refus"]
	if raison.is_empty():
		raison = _refus_des_presents(nom, ou)
	if raison.is_empty() and not _ce_qui_manque(nom).is_empty():
		raison = "Il te manque : " + _ce_qui_manque(nom)
	return raison


# Les endroits à garder libres, pour tout le monde.
func _refus_du_lieu(ou: Vector3i) -> String:
	var milieu := Plan.centre(ou)
	var ici := Vector2(milieu.x, milieu.z)
	var case := Rect2(ici - Vector2.ONE * Plan.CASE / 2.0, Vector2.ONE * Plan.CASE)
	for zone: Dictionary in reglages["zones_interdites"]:
		if case.intersects(Rect2(zone["x"][0], zone["z"][0], zone["x"][1] - zone["x"][0], zone["z"][1] - zone["z"][0])):
			return "Trop près %s" % zone["nom"]
	for poste: Vector3 in _postes():
		if Vector2(poste.x, poste.z).distance_to(ici) < float(reglages["loin_des_ennemis"]):
			return "Trop près d'un endroit où des ennemis se tiennent"
	for pnj: Node3D in get_tree().get_nodes_in_group("pnj_amicaux"):
		if Vector2(pnj.global_position.x, pnj.global_position.z).distance_to(ici) < float(reglages["loin_des_pnj"]):
			return "Trop près de quelqu'un"
	for iles: Node3D in get_tree().get_nodes_in_group("iles_volantes"):
		for contour in PlaceDeCombat.emprise_escalier(iles):
			if _touche_le_contour(ici, contour, float(reglages["loin_des_pnj"])):
				return "Trop près de l'escalier des îles"
	for metier in get_tree().get_nodes_in_group("metiers"):
		if metier.revient_dans(case.grow(0.5)):
			return "Un arbre ou un rocher va revenir ici"
	return ""


static func _touche_le_contour(ici: Vector2, contour: PackedVector3Array, marge: float) -> bool:
	var coins := PackedVector2Array()
	for coin in contour:
		coins.append(Vector2(coin.x, coin.z))
	for i in coins.size():
		var proche := Geometry2D.get_closest_point_to_segment(ici, coins[i], coins[(i + 1) % coins.size()])
		if proche.distance_to(ici) < marge:
			return true
	return Geometry2D.is_point_in_polygon(ici, coins)


# Là où des ennemis vivent ou passent, même s'ils ne sont pas encore apparus.
func _postes() -> Array:
	var tous := []
	for bulle in get_tree().get_nodes_in_group("postes_ennemis"):
		tous.append_array(bulle.obtenir_postes().map(func(p: Dictionary) -> Vector3: return p["position"]))
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if "poste" in ennemi:
			tous.append(ennemi.poste)
		if "circuit" in ennemi:
			tous.append_array(Array(ennemi.circuit))
	return tous


## Le terrain sous une case : {"y": dessus du sol à y poser, "bas": pied de son
## soubassement, "refus"}. Collé à un autre sol, il se met à la même hauteur.
func _mesurer(ou: Vector3i) -> Dictionary:
	var case := Plan.cases_de(ou)[0]
	var milieu := Plan.centre(Plan.sol(case))
	var voisins := maison.plan.niveaux_voisins(case)
	var repere_y: float = voisins[0] if not voisins.is_empty() else _joueur.global_position.y
	var espace := get_world_3d().direct_space_state
	var exclus := maison.corps_a_ignorer()
	exclus.append(_joueur.get_rid())
	var haut := -INF
	var bas := INF
	var gene := false
	for i in MESURES + 1:
		for j in MESURES + 1:
			var point := milieu + Vector3(float(i) / MESURES - 0.5, 0.0, float(j) / MESURES - 0.5) * Plan.CASE
			point.y = repere_y
			var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				point + Vector3.UP * 8.0, point + Vector3.DOWN * 12.0, Calques.OBSTACLES, exclus))
			if touche.is_empty():
				continue
			haut = maxf(haut, touche["position"].y)
			bas = minf(bas, touche["position"].y)
			gene = gene or not _est_le_terrain(touche["collider"])
	if haut == -INF:
		return {"y": repere_y, "bas": repere_y, "refus": "Il n'y a pas de terrain ici"}
	var y: float = snappedf(haut + float(reglages["marche"]), 0.01)
	var raison := ""
	if voisins.size() > 1:
		raison = "Les sols voisins ne sont pas à la même hauteur"
	elif gene:
		raison = "Quelque chose gêne ici"
	elif bas < PlaceDeCombat.NIVEAU_EAU + 0.1:
		raison = "Trop près de l'eau"
	if voisins.size() == 1:
		if haut > voisins[0] - 0.02 and raison.is_empty():
			raison = "Le terrain monte trop pour continuer ce sol"
		y = voisins[0]
	if y - bas > float(reglages["denivele_max"]) and raison.is_empty():
		raison = "Le terrain est trop en pente"
	return {"y": y, "bas": snappedf(bas - SOUS_TERRE, 0.01), "refus": raison}


static func _est_le_terrain(noeud: Node) -> bool:
	while noeud != null and noeud.name != "Terrain":
		noeud = noeud.get_parent()
	return noeud != null


# Le volume que la pièce va prendre : ni décor, ni personne dedans. Et personne
# ne doit se retrouver muré par cette pièce.
func _refus_des_presents(nom: String, ou: Vector3i) -> String:
	var y: float = _mesurer(ou)["y"] if nom == "sol" else maison.plan.niveau(ou)
	var forme := BoxShape3D.new()
	var place := Transform3D(Basis.IDENTITY, Plan.centre(ou) + Vector3.UP * y)
	var masque := Calques.OBSTACLES | Calques.PERSONNAGES
	var exclus := maison.corps_a_ignorer()
	match nom:
		"sol":
			# Un peu de large : un tronc contre le mur le traverserait.
			forme.size = Vector3(Plan.CASE + 0.6, Maison.HAUT_MUR, Plan.CASE + 0.6)
			place.origin.y += Maison.HAUT_MUR / 2.0 + 0.05
			exclus.append(_joueur.get_rid())  # il monte dessus (poser)
		"toit":
			forme.size = Vector3(Plan.CASE, 1.0, Plan.CASE)
			place.origin.y += Maison.HAUT_TOIT + 0.5
		"lit", "coffre", "armoire", "brasero", "lustre":
			var meuble: AABB = Maison.MEUBLES[nom]
			forme.size = meuble.size
			place = maison.repere_du_meuble(nom, ou, _tour_de(nom, ou), y).translated_local(meuble.get_center() + Vector3.UP * 0.05)
		_:
			forme.size = Vector3(Plan.CASE, Maison.HAUT_MUR - 0.2, Maison.EPAISSEUR_MUR)
			if ou.z == Plan.BORD_X:
				place.basis = Basis(Vector3.UP, PI / 2.0)
			place.origin.y += Maison.HAUT_MUR / 2.0 + 0.1
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = forme
	demande.transform = place
	demande.collision_mask = masque
	demande.exclude = exclus
	for touche in get_world_3d().direct_space_state.intersect_shape(demande, 32):
		if touche["collider"] is CharacterBody3D:
			return "Quelqu'un est là"
		if not _est_le_terrain(touche["collider"]):
			return "Quelque chose gêne ici"
	return "Quelqu'un est enfermé dedans" if _enfermerait(nom, ou) else ""


func _enfermerait(nom: String, ou: Vector3i) -> bool:
	if not nom in ["mur", "porte"]:
		return false
	var plan := maison.plan
	var avant := plan.fermees()
	plan.pieces[ou] = {"piece": nom, "tour": 0}
	var apres := plan.fermees()
	plan.pieces.erase(ou)
	for present: Node3D in get_tree().get_nodes_in_group("ennemis") + get_tree().get_nodes_in_group("pnj_amicaux"):
		var case := Plan.case_de(present.global_position)
		if apres.has(case) and not avant.has(case) and (not present.has_method("est_vivant") or present.est_vivant()) \
				and absf(present.global_position.y - float(plan.niveau(Plan.sol(case)))) < Maison.HAUT_MUR:
			return true
	return false


# --- Poser, reprendre ---------------------------------------------------------

## Pose une pièce. Renvoie false, avec un message, si ce n'est pas possible.
func poser(nom: String, ou: Vector3i) -> bool:
	var raison := refus(nom, ou)
	if not raison.is_empty():
		_refuser(raison)
		return false
	var fiche := {"piece": nom, "tour": _tour_de(nom, ou)}
	if nom == "sol":
		var sol := _mesurer(ou)
		fiche["y"] = sol["y"]
		fiche["bas"] = sol["bas"]
	elif nom in ["mur", "porte"]:
		fiche["tour"] = maison.plan.dehors(ou, tour % 2 == 1)
	var cout: Dictionary = reglages["couts"][nom]
	for objet: String in cout:
		_donnees.inventaire.retirer(objet, int(cout[objet]))
		get_node("/root/Debug").noter_objet("construit (%s)" % nom, objet, int(cout[objet]))
	maison.plan.pieces[ou] = fiche
	if nom == "sol":
		_monter_dessus(Plan.cases_de(ou)[0], fiche)
	_enregistrer()
	_son("coupe_bois" if cout.has("buche") else "coup_de_pioche", Plan.centre(ou) + Vector3.UP * maison.plan.niveau(ou))
	return true


## Reprend une pièce, matériaux rendus. Renvoie false, avec un message, sinon.
func reprendre(ou: Vector3i) -> bool:
	var raison := maison.plan.refus_de_reprendre(ou)
	var milieu := Plan.centre(ou)
	if raison.is_empty() and Vector2(milieu.x - _joueur.global_position.x,
			milieu.z - _joueur.global_position.z).length() > float(reglages["portee"]):
		raison = "Trop loin"
	if raison.is_empty() and maison.attaque != null and maison.attaque.abimee(ou):
		raison = "C'est abîmé : attends que ça se remette"
	if raison.is_empty() and not _place_au_sac([maison.plan.pieces[ou]]):
		raison = "Ton sac est plein"
	if not raison.is_empty():
		_refuser(raison)
		return false
	_rendre(maison.plan.pieces[ou]["piece"])
	maison.plan.pieces.erase(ou)
	_enregistrer()
	_son("butin", milieu + Vector3.UP * _joueur.global_position.y)
	return true


## Retire toute la maison (F1). Les matériaux sont rendus si le sac peut les
## prendre ; sinon rien ne change et on renvoie false.
func tout_reprendre() -> bool:
	if not _place_au_sac(maison.plan.pieces.values()):
		_refuser("Ton sac est trop plein pour reprendre toute la maison")
		return false
	for fiche: Dictionary in maison.plan.pieces.values():
		_rendre(fiche["piece"])
	maison.plan.pieces.clear()
	_enregistrer()
	return true


func _rendre(nom: String) -> void:
	var cout: Dictionary = reglages["couts"][nom]
	for objet: String in cout:
		_donnees.inventaire.ajouter(objet, int(cout[objet]))
		get_node("/root/Debug").noter_objet("repris (%s)" % nom, objet, int(cout[objet]))


func _place_au_sac(fiches: Array) -> bool:
	var total := {}
	for fiche: Dictionary in fiches:
		var cout: Dictionary = reglages["couts"][fiche["piece"]]
		for objet: String in cout:
			total[objet] = total.get(objet, 0) + int(cout[objet])
	return total.keys().all(func(objet: String) -> bool:
		return _donnees.inventaire.peut_recevoir(objet, total[objet]))


func _ce_qui_manque(nom: String) -> String:
	var manque := []
	var cout: Dictionary = reglages["couts"][nom]
	for objet: String in cout:
		var reste := int(cout[objet]) - int(_donnees.inventaire.compter(objet))
		if reste > 0:
			manque.append(Bandeau.texte_materiau(objet, reste))
	return ", ".join(manque)


# Celui qui se tient là où monte le sol se retrouve dessus, pas dedans.
func _monter_dessus(case: Vector2i, fiche: Dictionary) -> void:
	for present: Node3D in get_tree().get_nodes_in_group("joueur"):
		var y: Variant = Maison.dessus(case, fiche["y"], fiche["bas"], present.global_position)
		if y != null and present.global_position.y < y:
			present.global_position.y = y + 0.05
			present.reset_physics_interpolation()


func _enregistrer() -> void:
	maison.redessiner()
	_sauvegarde.compte[CLE_COMPTE] = maison.plan.vers_liste()
	_sauvegarde.demander_sauvegarde()
	_annoncer()


# Cassée par un ennemi : les matériaux sont perdus.
func _sur_piece_tombee(piece: String, perdues: int) -> void:
	_enregistrer()
	if piece == "coffre":
		_messages.message("Ton coffre est détruit. Reconstruis-le : tout y est encore", COULEUR_REFUS)
		return
	var texte := "La porte de ta maison est tombée" if piece == "porte" else "Un mur de ta maison est tombé"
	_messages.message(texte + (", avec ce qui tenait dessus" if perdues > 1 else ""), COULEUR_REFUS)


func _refuser(raison: String) -> void:
	_messages.message(raison, COULEUR_REFUS)
	_son("refus", _joueur.global_position)


func _annoncer() -> void:
	if actif():
		_bandeau.montrer(piece, reglages["couts"], _donnees.inventaire,
			maison.plan.pieces.size(), int(reglages["pieces_max"]))


func _son(evenement: String, ou: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, ou)
