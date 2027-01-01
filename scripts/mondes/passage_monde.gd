extends Node
## =============================================================================
## passage_monde.gd — Emmener le héros dans un autre monde, puis le ramener
## =============================================================================
##     const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
##     PassageMonde.de(heros).partir(heros, "gnipa")   # faux si c'est refusé
##     PassageMonde.de(heros).partir(heros, "gnipa", true)   # par une commande ou un bouton d'essai
##     PassageMonde.de(heros).revenir(heros)
##
## Par une commande, la visite est un essai (« essai ») : un combat gagné là-bas ne compte pas pour
## l'histoire. Par une porte du jeu, il compte. Le monde porte la marque de lieu_vivant.gd (REJOUE).
##
## Un autre monde est une scène à part, posée très loin dans la même carte et
## retirée au retour : le héros garde tout (niveau, sac, quêtes, recharges). Pendant
## la visite, la carte de départ est cachée et arrêtée : rien n'y bouge et elle ne
## coûte plus rien à dessiner.
##
## Les mondes sont dans data/mondes.json : « scene », « place » (où la poser),
## « ambiance » (ressource Environment : ciel, brume), « portail » (couleur du retour),
## « systeme » (au choix : éteint, ce monde n'existe pas sur la carte).
##
## Ce que la scène d'un monde contient, en enfants directs de sa racine :
##   Marker3D « Arrivee » et « Retour » (obligatoires, avant = -Z, au sol), « Boss » ;
##   sa propre DirectionalLight3D, mais PAS de WorldEnvironment.
## Son script peut avoir, au choix :
##   entrer(heros)            le héros vient d'arriver
##   sortir(heros)            il va repartir
##   retour_permis() -> bool  faux : le portail de retour reste éteint
##
## Mourir là-bas suit la règle de la carte. Si le héros se retrouve ailleurs (mort,
## retour au départ), la carte de départ revient d'elle-même.
##
## Revenir par le portail, là où la carte a son abri (retour_sur.gd, carte d'essai) : la carte se
## montre derrière l'écran noir, mais rien n'y bouge avant que l'image soit revenue. Le héros a
## alors ses secondes sans danger, écrites à l'écran. Sans abri, la carte repart dès qu'il est reposé.

signal parti(heros: Node3D, nom: String)
signal revenu(heros: Node3D, nom: String)

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Portail := preload("res://scripts/boss_final/ossature/passage.gd")

const DONNEES := "res://scripts/bdd/data/mondes.json"
const NOM := "PassageMonde"
const REJOUE := &"rejoue_par_le_bouton"  # lue par ecoute_du_jeu.gd
const DUREE_VOILE := 0.35     # secondes pour noircir l'écran, puis pour l'éclaircir
const TROP_LOIN := 450.0      # m : le héros n'est plus dans ce monde
const SOUS_LE_MONDE := 20.0   # m sous l'origine du monde : il est tombé (avant hors_carte.gd)
## Ceux-là servent partout : ils restent allumés pendant la visite. Pas la bulle des
## ennemis : elle porte ceux de la carte, qui tomberaient à travers un sol arrêté.
const SERVICES := ["res://scripts/lancer_objets.gd", "res://scripts/facons_de_jouer.gd"]

## Le nom du monde où est le héros, "" sur la carte de départ.
var nom := ""
var monde: Node3D
var portail: Portail
## Vrai si une commande a mené ici ; garde sa valeur au retour, pour ceux qui écoutent « revenu ».
var essai := false

var _heros: CharacterBody3D
var _sortie: Transform3D
var _en_route := false
var _essai_voulu := false
var _caches: Array = []   # [nœud, visible, process_mode] de la carte de départ
var _heros_arrete: Array = []   # [process_mode, disable_mode] du héros, le temps que l'image revienne
var _voile: ColorRect


static func de(noeud: Node) -> Node:
	var racine := noeud
	while racine.get_parent() != noeud.get_tree().root:
		racine = racine.get_parent()
	var passage := racine.get_node_or_null(NOM)
	if passage == null:
		passage = (load("res://scripts/mondes/passage_monde.gd") as GDScript).new()
		passage.name = NOM
		racine.add_child(passage)
	return passage


static func mondes() -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	if not lu is Dictionary:
		return {}
	for cle: String in lu.keys():
		if lu[cle] is Dictionary and lu[cle].has("systeme") and not Catalogue.systeme_actif(lu[cle]["systeme"]):
			lu.erase(cle)
	return lu


func ailleurs() -> bool:
	return nom != ""


## D'où il est parti, tant qu'il est ailleurs : c'est là que la partie reprendra
## (sauvegarde.gd). Ce monde-ci n'existe plus une fois la carte rouverte.
func place_de_depart() -> Vector3:
	return _sortie.origin


## Vrai si le voyage commence ; il se finit derrière un écran noir. [param par_essai] : voir en tête.
func partir(heros: CharacterBody3D, vers: String, par_essai := false) -> bool:
	var fiche: Dictionary = mondes().get(vers, {})
	var refus := _refus(heros, fiche)
	if refus != "":
		_noter("départ refusé vers « %s » : %s" % [vers, refus])
		return false
	_en_route = true
	_essai_voulu = par_essai
	_arreter_ce_qui_tue()
	_aller(heros, vers, fiche)
	return true


## Une commande vient de relancer le combat sur place : à partir d'ici, c'est un essai.
func marquer_essai() -> void:
	essai = true
	if monde != null:
		monde.set_meta(REJOUE, true)


func revenir(heros: CharacterBody3D) -> bool:
	if not ailleurs() or _en_route or heros != _heros:
		return false
	_en_route = true
	_arreter_ce_qui_tue()
	_rentrer()
	return true


# Changer de monde n'a pas à tuer : L'Abandon du Tisseombre s'arrête là, au prix ordinaire.
func _arreter_ce_qui_tue() -> void:
	get_tree().call_group(&"tisseombre", &"partir", "changement de monde")


func _refus(heros: CharacterBody3D, fiche: Dictionary) -> String:
	if fiche.is_empty():
		return "monde inconnu"
	if not ResourceLoader.exists(fiche["scene"]):
		return "scène absente (%s)" % fiche["scene"]
	if _en_route:
		return "déjà en voyage"  # pendant le passage seulement : arrivé, il peut repartir
	if ailleurs() and fiche.get("scene", "") == monde.scene_file_path:
		return "déjà là"
	if not OutilsJoueur.vivant(heros):
		return "héros mort"
	var boss := get_tree().get_first_node_in_group("boss_final")
	if boss != null and boss.en_cours():
		return "combat final en cours"
	return ""


# D'un monde à l'autre : on quitte le premier derrière l'écran noir, et le retour mène
# toujours là d'où il était parti de la carte.
func _aller(heros: CharacterBody3D, vers: String, fiche: Dictionary) -> void:
	await _noircir(1.0)
	var debut := Time.get_ticks_msec()
	if ailleurs():
		_quitter_le_monde()
	else:
		_sortie = Transform3D(Basis(Vector3.UP, heros.cap + PI), heros.global_position)
	_heros = heros
	var place: Array = fiche["place"]
	monde = (load(fiche["scene"]) as PackedScene).instantiate()
	monde.position = Vector3(place[0], place[1], place[2])
	essai = false
	if _essai_voulu:
		marquer_essai()
	get_parent().add_child(monde)
	nom = vers
	_cacher_la_carte()
	_poser_l_ambiance(str(fiche.get("ambiance", "")))
	OutilsJoueur.poser(heros, _marque("Arrivee"))
	_poser_le_portail(fiche.get("portail", {}))
	if monde.has_method("entrer"):
		monde.entrer(heros)
	_noter("arrivé dans « %s » en %d ms" % [nom, Time.get_ticks_msec() - debut])
	parti.emit(heros, nom)
	# Le sol vient d'être posé : un pas de physique avant de montrer.
	await get_tree().physics_frame
	await _noircir(0.0)
	_en_route = false


func _rentrer() -> void:
	await _noircir(1.0)
	var abri := get_tree().get_first_node_in_group(&"retour_sur")
	if abri == null:
		_quitter_le_monde()
		OutilsJoueur.poser(_heros, _sortie)
		await get_tree().physics_frame
		await _noircir(0.0)
		_en_route = false
		return
	# Ce qui était en train de frapper au départ ne finit pas son geste dans le noir.
	_quitter_le_monde(true)
	OutilsJoueur.poser(_heros, _sortie)
	_arreter_le_heros()
	await _noircir(0.0)
	if is_instance_valid(abri):
		abri.proteger("retour d'un autre monde", false, true)
	_relancer_la_carte()
	# Le sol vient de revenir : un pas de physique avant que le héros ne s'y appuie.
	await get_tree().physics_frame
	_relancer_le_heros()
	_en_route = false


# Rend la carte de départ et retire le monde, sans déplacer le héros. [param arretee] : elle se
# montre, mais rien n'y bouge avant _relancer_la_carte().
func _quitter_le_monde(arretee := false) -> void:
	if not ailleurs():
		return
	var quitte := nom
	if monde.has_method("sortir"):
		monde.sortir(_heros)
	nom = ""
	monde.queue_free()
	monde = null
	portail = null
	for etat: Array in _caches:
		if is_instance_valid(etat[0]):
			etat[0].visible = etat[1]
	if not arretee:
		_relancer_la_carte()
	_montrer_les_cartes(true)
	_camera().environment = null
	_noter("revenu de « %s »" % quitte)
	revenu.emit(_heros, quitte)


func _relancer_la_carte() -> void:
	for etat: Array in _caches:
		if is_instance_valid(etat[0]):
			etat[0].process_mode = etat[2]
	_caches.clear()


# Le sol de la carte arrêtée ne porte rien : le héros ne bouge pas non plus. Son corps reste
# dans le monde, comme dans passer_la_scene.gd : il ne « sort » de nulle part.
func _arreter_le_heros() -> void:
	if _heros.process_mode == Node.PROCESS_MODE_DISABLED:
		return  # une scène qu'on passe le tient déjà (passer_la_scene.gd) : c'est elle qui le rendra
	_heros_arrete = [_heros.process_mode, _heros.disable_mode]
	_heros.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	_heros.process_mode = Node.PROCESS_MODE_DISABLED


func _relancer_le_heros() -> void:
	if _heros_arrete.is_empty() or not is_instance_valid(_heros):
		return
	_heros.process_mode = _heros_arrete[0]
	_heros.disable_mode = _heros_arrete[1]
	_heros_arrete.clear()


func _physics_process(_delta: float) -> void:
	if not ailleurs() or _en_route:
		return
	if not is_instance_valid(_heros):
		return
	var ici := monde.to_local(_heros.global_position)
	if Vector2(ici.x, ici.z).length() > TROP_LOIN:
		_noter("le héros n'est plus dans « %s »" % nom)
		_quitter_le_monde()
	elif ici.y < -SOUS_LE_MONDE:
		_noter("tombé sous « %s », remis à l'arrivée" % nom)
		OutilsJoueur.poser(_heros, _marque("Arrivee"))
	elif portail != null:
		portail.verrouille = monde.has_method("retour_permis") and not monde.retour_permis()


# --- La carte de départ --------------------------------------------------------

func _cacher_la_carte() -> void:
	for enfant in get_parent().get_children():
		if enfant is Node3D and enfant != monde and not enfant.is_in_group("joueur") and not _est_un_service(enfant):
			_caches.append([enfant, enfant.visible, enfant.process_mode])
			enfant.visible = false
			enfant.process_mode = Node.PROCESS_MODE_DISABLED
	_montrer_les_cartes(false)


func _est_un_service(noeud: Node) -> bool:
	var code := noeud.get_script() as Script
	return code != null and code.resource_path in SERVICES


# La minicarte et la grande carte montreraient la forêt.
func _montrer_les_cartes(oui: bool) -> void:
	var minicarte := get_tree().get_first_node_in_group("zone_minimap")
	if minicarte != null:
		minicarte.visible = oui
	var grande := get_parent().get_node_or_null("Carte")
	if grande != null:
		grande.interdite = not oui


# --- Le monde ------------------------------------------------------------------

func _marque(voulue: String) -> Transform3D:
	var marque := monde.get_node(voulue) as Marker3D
	return marque.global_transform


func _poser_l_ambiance(chemin: String) -> void:
	if chemin == "" or not ResourceLoader.exists(chemin):
		return
	var ambiance := (load(chemin) as Environment).duplicate() as Environment
	ambiance.fog_height += monde.position.y  # réglée depuis le sol du monde
	_camera().environment = ambiance


func _camera() -> Camera3D:
	return _heros.camera_rig.spring_arm.get_node("Camera3D")


func _poser_le_portail(fiche: Dictionary) -> void:
	portail = Portail.new()
	portail.name = "PortailDeRetour"
	portail.couleur = Color(str(fiche.get("couleur", "#9fd4ff")))
	monde.add_child(portail)
	portail.global_transform = _marque("Retour")
	portail.traverse.connect(func(heros: Node3D) -> void: revenir(heros))
	portail.ouvrir()


# --- L'écran -------------------------------------------------------------------

func _noircir(jusqu_a: float) -> void:
	if _voile == null:
		var calque := CanvasLayer.new()
		calque.layer = 90
		add_child(calque)
		_voile = ColorRect.new()
		_voile.color = Color.BLACK
		_voile.modulate.a = 0.0
		_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
		calque.add_child(_voile)
	var fondu := create_tween()
	fondu.tween_property(_voile, "modulate:a", jusqu_a, DUREE_VOILE)
	await fondu.finished


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("monde", texte)
