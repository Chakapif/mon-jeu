extends Node
## =============================================================================
## sons_jeu.gd — Relie le jeu aux sons (enfant de l'autoload "Sons")
## =============================================================================
## Tout passe par les signaux et l'arbre des nœuds, pour ne pas disperser des
## appels dans les scripts du jeu :
##   - pas et saut : le mouvement du nœud du groupe "joueur" ;
##   - capacités et refus : signaux de combat_joueur.gd ;
##   - vol et arrivée des projectiles : projectile.gd ;
##   - vent du vol plané : signal vol_change de vol_plane.gd ;
##   - blessure, mort, niveau : signaux du Personnage du joueur ;
##   - ennemis (groupe "ennemis") : leurs points de vie, leur signal
##     coup_donne et, pour les pas, leur déplacement ;
##   - tout bouton fait "clic", tout Control nommé "Panneau…" fait un bruit
##     d'ouverture et de fermeture ;
##   - musique de combat et bruit de l'eau : vérifiés 4 fois par seconde.

const CoupsGroupes := preload("res://scripts/coups_groupes.gd")
const INTERVALLE_SURVEILLANCE := 0.25
const CELLULE_EAU := 4.0  # m : précision de la recherche de l'eau
const COUPS_PRES_M := 6.0

var en_combat := false
## Vrai : la carte joue sa propre musique (un grand combat), les deux autres se taisent.
var musique_a_part := false

var _sons: Node
var _personnage: Personnage
var _joueur: CharacterBody3D
var _pv := 0
var _pv_ennemis := {}  # identifiant d'instance -> derniers points de vie vus, et leur maximum
var _pas_ennemis := {}  # identifiant d'instance -> temps avant le prochain pas
var _cris_ennemis := {}  # identifiant d'instance -> instant du dernier cri (ms)
var _au_sol := true
var _avant_pas := 0.0
var _avant_surveillance := 0.0
var _calme := 0.0
var _points_eau := PackedVector2Array()
var _eau: MeshInstance3D
var _panneaux_changes := []  # ouvertures (true) et fermetures de cette image
var _vent: AudioStreamPlayer3D
var _ambiance_du_lieu := ""   # l'ambiance du monde où est le héros (mondes.json, « ambiance_son »)
var _mondes_lus = null        # mondes.json, lu une fois


func _ready() -> void:
	_sons = get_parent()
	_personnage = get_node("/root/Joueur").personnage
	_pv = _personnage.obtenir_pv()
	_personnage.pv_change.connect(_sur_pv_joueur)
	_personnage.niveau_monte.connect(_sur_niveau_monte)
	get_tree().node_added.connect(_sur_noeud_ajoute)


func _sur_noeud_ajoute(noeud: Node) -> void:
	if noeud.has_meta(&"sons"):
		return  # déjà branché (nœud déplacé dans l'arbre)
	if noeud is BaseButton and not noeud is EmplacementSort:
		noeud.set_meta(&"sons", true)
		noeud.pressed.connect(_sons.jouer.bind("clic"))
	elif noeud.has_signal("capacite_lancee"):
		noeud.set_meta(&"sons", true)
		noeud.connect("capacite_lancee", _sur_capacite_lancee)
		noeud.connect("mana_insuffisant", _sur_mana_insuffisant)
		noeud.connect("capacite_appliquee", _sur_capacite_appliquee)
		noeud.connect("capacite_refusee", _sur_capacite_refusee)
	elif noeud.has_signal("arrive"):
		noeud.set_meta(&"sons", true)
		noeud.connect("arrive", _sur_arrivee.bind(noeud))
		# Différé : on n'ajoute pas d'enfant à un nœud en train d'entrer.
		_lancer_vol.call_deferred(noeud)
	elif noeud.has_signal("vol_change"):
		noeud.set_meta(&"sons", true)
		noeud.connect("vol_change", _sur_vol.bind(noeud))
	elif noeud is MeshInstance3D and noeud.name == &"Eau":
		_eau = noeud
		_points_eau.clear()
	# Différé : les groupes sont remplis dans _ready(), et l'interface cache ses
	# panneaux au démarrage (ce qui ne doit pas faire de bruit).
	if noeud is CharacterBody3D or (noeud is Control and String(noeud.name).begins_with("Panneau")):
		noeud.set_meta(&"sons", true)
		_observer.call_deferred(noeud)


# Sans type : le nœud peut avoir été libéré entre-temps.
func _observer(noeud) -> void:
	if not is_instance_valid(noeud):
		return
	if noeud is Control:
		noeud.visibility_changed.connect(_sur_panneau.bind(noeud))
	elif noeud.is_in_group("ennemis") and _est_un_ennemi(noeud):
		var id: int = noeud.get_instance_id()
		var modele: Personnage = noeud.personnage
		_pv_ennemis[id] = Vector2i(modele.obtenir_pv(), modele.obtenir_pv_max())
		modele.pv_change.connect(_sur_pv_ennemi.bind(id))
		if noeud.has_signal("coup_donne"):
			noeud.connect("coup_donne", _sur_coup_ennemi.bind(id))
		if noeud.has_signal("etat_change"):
			noeud.connect("etat_change", _sur_etat_ennemi.bind(id))
		noeud.tree_exited.connect(_oublier_ennemi.bind(id))


# --- Joueur ------------------------------------------------------------------

func _trouver_joueur() -> CharacterBody3D:
	if not is_instance_valid(_joueur) or not _joueur.is_inside_tree():
		_joueur = get_tree().get_first_node_in_group("joueur") as CharacterBody3D
		_au_sol = true
	return _joueur


func _physics_process(delta: float) -> void:
	_suivre_les_pas(delta)
	_suivre_les_pas_ennemis(delta)
	_avant_surveillance -= delta
	if _avant_surveillance <= 0.0:
		_avant_surveillance = INTERVALLE_SURVEILLANCE
		surveiller(INTERVALLE_SURVEILLANCE)


func _suivre_les_pas(delta: float) -> void:
	var joueur := _trouver_joueur()
	if joueur == null:
		return
	var au_sol := joueur.is_on_floor()
	if _au_sol and not au_sol and joueur.velocity.y > 1.0:
		_sons.jouer("saut")
	_au_sol = au_sol
	var intervalle := float(_sons.reglages.get("intervalle_pas", 0.4))
	var allure := Vector2(joueur.velocity.x, joueur.velocity.z).length()
	# Au-delà de sa vitesse de course, le joueur glisse (dash) : pas de pas.
	if au_sol and allure > 0.5 and allure <= float(joueur.get("vitesse")) * 1.2:
		_avant_pas -= delta
		if _avant_pas <= 0.0:
			_avant_pas = intervalle
			_sons.jouer("pas")
	else:
		_avant_pas = intervalle * 0.5


func _sur_pv_joueur(pv: int, _pv_max: int) -> void:
	var avant := _pv
	_pv = pv
	if pv >= avant or _personnage.change_d_equipement or _trouver_joueur() == null:
		return
	if pv <= 0:
		_sons.jouer("joueur_mort")
	elif CoupsGroupes.laisse("joueur_blesse"):
		_sons.jouer("joueur_blesse")


func _sur_niveau_monte(_niveau: int) -> void:
	_sons.jouer("montee_niveau")


## Un sort s'entend en plusieurs temps. Son nom est l'identifiant de la
## capacité (ou son champ "son" dans capacites.json), et sons.json peut lui
## ajouter des évènements suffixés :
##   nom          au lancer (obligatoire)
##   nom_effet    quand l'effet se produit
##   nom_echo     juste après (le tonnerre), avec son "delai"
##   nom_vol      en boucle tant que le projectile vole
##   nom_impact   quand le projectile touche
func _sur_capacite_lancee(capacite: Dictionary) -> void:
	_sons.jouer(capacite.get("son", capacite.get("id", "")))


func _sur_capacite_appliquee(capacite: Dictionary) -> void:
	_jouer_l_effet(capacite.get("son", capacite.get("id", "")))


func _jouer_l_effet(nom: String, position = null) -> void:
	_jouer_si_prevu(nom + "_effet", position)
	_jouer_si_prevu(nom + "_echo", position)


func _jouer_si_prevu(evenement: String, position = null) -> void:
	if not _sons.evenements.has(evenement):
		return
	var delai := float(_sons.evenements[evenement].get("delai", 0.0))
	if delai > 0.0:
		get_tree().create_timer(delai).timeout.connect(_sons.jouer.bind(evenement, position))
	else:
		_sons.jouer(evenement, position)


func _sur_mana_insuffisant(_capacite: Dictionary) -> void:
	_sons.jouer("refus_mana")


func _sur_capacite_refusee(_capacite: Dictionary) -> void:
	_sons.jouer("refus")


# --- Vol plané ---------------------------------------------------------------

# Le vent souffle en boucle du décollage à la fin du vol.
# Réglage "vent_vol" : 0 = aucun son (carte de jeu).
func _sur_vol(en_vol: bool, vol: Node3D) -> void:
	if is_instance_valid(_vent):
		_vent.queue_free()
	_vent = _sons.attacher("vent_vol", vol) \
			if en_vol and Catalogue.reglage("vent_vol") > 0.0 else null


# Il souffle plus fort et plus aigu avec la vitesse d'un piqué.
func _process(_delta: float) -> void:
	if not is_instance_valid(_vent) or _vent.is_queued_for_deletion():
		return
	var fiche: Dictionary = _sons.evenements["vent_vol"]
	var jauge: float = _vent.get_parent().jauge()
	_vent.volume_db = float(fiche.get("volume_db", 0.0)) + float(fiche.get("pique_db", 0.0)) * jauge
	_vent.pitch_scale = float(fiche.get("ton", 1.0)) + float(fiche.get("pique_ton", 0.0)) * jauge


# --- Projectiles -------------------------------------------------------------

# Les tirs des squelettes portent leur identifiant : "tirs" donne le son.
func _nom_du_tir(projectile: Node) -> String:
	return _sons.reglages.get("tirs", {}).get(projectile.son, projectile.son)


# Sans type : le projectile peut avoir déjà disparu.
func _lancer_vol(projectile) -> void:
	if is_instance_valid(projectile) and projectile.is_inside_tree():
		var evenement := _nom_du_tir(projectile) + "_vol"
		if _sons.evenements.has(evenement):
			_sons.attacher(evenement, projectile)


func _sur_arrivee(point: Vector3, projectile: Node) -> void:
	_jouer_si_prevu(_nom_du_tir(projectile) + "_impact", point)


# --- Ennemis -----------------------------------------------------------------

func _sur_pv_ennemi(pv: int, pv_max: int, id: int) -> void:
	var avant: Vector2i = _pv_ennemis.get(id, Vector2i(pv, pv_max))
	_pv_ennemis[id] = Vector2i(pv, pv_max)
	var ennemi := instance_from_id(id) as Node3D
	# Un maximum qui change (niveau du héros) n'est pas un coup.
	if pv >= avant.x or pv_max != avant.y or ennemi == null or not ennemi.is_inside_tree():
		return
	var position := ennemi.global_position + Vector3.UP
	_sons.jouer("impact", position)
	# Les bruits d'os sont pour les squelettes, pas pour un boss.
	if not ennemi.is_in_group("boss"):
		_sons.jouer("ennemi_mort" if pv <= 0 else "ennemi_touche", position)


func _oublier_ennemi(id: int) -> void:
	_pv_ennemis.erase(id)
	_pas_ennemis.erase(id)
	_cris_ennemis.erase(id)


## Un cri quand l'ennemi voit le héros, un autre quand il lève son arme : il annonce le
## coup avant qu'il tombe. Par famille (pnjs.json) : cri_alerte_<famille>, cri_attaque_<famille>.
## Rien si l'évènement n'existe pas (aujourd'hui, seulement dans les sons provisoires).
## Un même ennemi ne crie pas plus d'une fois toutes les CRI_REPOS_MS.
const CRI_REPOS_MS := 2500
func _sur_etat_ennemi(ancien: int, nouveau: int, id: int) -> void:
	var ennemi := instance_from_id(id) as Node3D
	if ennemi == null or not ennemi.is_inside_tree() or ennemi.is_in_group("boss"):
		return
	var etats := _etats_de(ennemi.get_script())
	var quoi := ""
	if nouveau == etats.get("POURSUITE") and ancien in [etats.get("REPOS"), etats.get("MARCHE"), etats.get("RETOUR")]:
		quoi = "cri_alerte_"
	elif nouveau == etats.get("ATTAQUE"):
		quoi = "cri_attaque_"
	var donnees = ennemi.get("donnees")
	if quoi == "" or typeof(donnees) != TYPE_DICTIONARY:
		return
	var evenement: String = quoi + str(donnees.get("famille", ""))
	var maintenant := Time.get_ticks_msec()
	if _sons.evenements.has(evenement) and maintenant - int(_cris_ennemis.get(id, -100000)) >= CRI_REPOS_MS:
		_cris_ennemis[id] = maintenant
		_sons.jouer(evenement, ennemi.global_position + Vector3.UP * 1.5)


# L'énumération Etat de ennemi.gd, même pour un script qui en hérite.
func _etats_de(script: Script) -> Dictionary:
	while script != null:
		var etats = script.get_script_constant_map().get("Etat")
		if typeof(etats) == TYPE_DICTIONARY:
			return etats
		script = script.get_base_script()
	return {}


## Le tir d'un squelette a son propre son (réglage "tirs" de sons.json) ; les
## autres coups sont des coups d'arme.
func _sur_coup_ennemi(id: int) -> void:
	var ennemi := instance_from_id(id) as Node3D
	if ennemi == null or not ennemi.is_inside_tree():
		return
	var nom: String = _sons.reglages.get("tirs", {}).get(ennemi.id_pnj, "ennemi_coup")
	var position := ennemi.global_position + Vector3.UP
	var heros := _trouver_joueur()
	# Ceux qui tapent au loin ne font pas taire ceux qui le frappent.
	var pres := heros != null and heros.global_position.distance_to(position) < COUPS_PRES_M
	if not CoupsGroupes.laisse(nom + (" près" if pres else " loin")):
		return
	_sons.jouer(nom, position)
	_jouer_l_effet(nom, position)


# Seuls les pas des ennemis en mouvement les plus proches comptent
# ("pas_ennemis_max") : les autres prendraient la place des coups et des morts.
func _suivre_les_pas_ennemis(delta: float) -> void:
	var joueur := _trouver_joueur()
	if joueur == null:
		return
	var intervalle := float(_sons.reglages.get("intervalle_pas", 0.4))
	var portee := float(_sons.evenements.get("ennemi_pas", {}).get("portee", 0.0))
	var ici := joueur.global_position
	var marcheurs := []  # [distance au carré, ennemi]
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if not _est_un_ennemi(ennemi):
			continue
		var carre: float = ennemi.global_position.distance_squared_to(ici)
		if carre <= portee * portee and ennemi.est_vivant() \
				and Vector2(ennemi.velocity.x, ennemi.velocity.z).length() >= 0.5:
			marcheurs.append([carre, ennemi])
		else:
			_pas_ennemis.erase(ennemi.get_instance_id())
	marcheurs.sort_custom(func(a, b): return a[0] < b[0])
	for marcheur in marcheurs.slice(0, int(_sons.reglages.get("pas_ennemis_max", 4))):
		var ennemi: CharacterBody3D = marcheur[1]
		var id := ennemi.get_instance_id()
		# Un ennemi qui accélère (voleur.gd) a ses pas à lui.
		var le_sien: float = ennemi.intervalle_des_pas() if ennemi.has_method("intervalle_des_pas") else intervalle
		var reste: float = minf(_pas_ennemis.get(id, le_sien * 0.5), le_sien) - delta
		if reste <= 0.0:
			reste = le_sien
			_sons.jouer("ennemi_pas", ennemi.global_position)
		_pas_ennemis[id] = reste


# Le groupe peut contenir de simples repères (ceux des tests, par exemple).
func _est_un_ennemi(noeud: Node) -> bool:
	return noeud is CharacterBody3D and noeud.has_method("est_vivant")


# --- Panneaux ----------------------------------------------------------------

func _sur_panneau(panneau: Control) -> void:
	if _panneaux_changes.is_empty():
		_annoncer_panneaux.call_deferred()
	_panneaux_changes.append(panneau.visible)


# Passer d'un panneau à l'autre ferme et ouvre : on n'annonce que l'ouverture.
func _annoncer_panneaux() -> void:
	_sons.jouer("panneau_ouverture" if true in _panneaux_changes else "panneau_fermeture")
	_panneaux_changes.clear()


# --- Musique et ambiance -----------------------------------------------------

## Choisit la musique et le volume de l'eau. [param duree] : temps écoulé
## depuis le dernier appel.
func surveiller(duree: float) -> void:
	var joueur := _trouver_joueur()
	if joueur == null:
		for boucle in ["musique_exploration", "musique_combat", "ambiance_foret", "ambiance_eau"]:
			_sons.regler_boucle(boucle, 0.0)
		_changer_d_ambiance("", "plus de héros")
		en_combat = false
		return

	if _est_poursuivi(joueur.global_position):
		_calme = 0.0
		en_combat = true
	elif en_combat:
		_calme += duree
		if _calme >= float(_sons.reglages.get("calme_avant_retour", 4.0)):
			en_combat = false

	_sons.regler_boucle("musique_exploration", 0.0 if en_combat else 1.0)
	_sons.regler_boucle("musique_combat", 1.0 if en_combat else 0.0)
	# Dans un autre monde (la cour de Garm), la forêt et l'eau de la carte se taisent :
	# ce monde a son ambiance à lui, s'il en a une.
	var monde := _monde_du_heros(joueur)
	_sons.regler_boucle("ambiance_foret", 0.0 if monde != "" else 1.0)
	_changer_d_ambiance(_son_du_monde(monde), "le héros est dans « %s »" % monde if monde != "" else "retour sur la carte")
	var pres := float(_sons.reglages.get("eau_pres", 4.0))
	var loin := float(_sons.reglages.get("eau_loin", 28.0))
	_sons.regler_boucle("ambiance_eau", 0.0 if monde != "" else
		(loin - distance_eau(joueur.global_position)) / maxf(loin - pres, 0.01))


# Le passage entre les mondes est posé sous la racine de la scène ; on ne le crée pas ici.
func _monde_du_heros(joueur: Node) -> String:
	var racine := joueur
	while racine.get_parent() != null and racine.get_parent() != get_tree().root:
		racine = racine.get_parent()
	var passage := racine.get_node_or_null("PassageMonde")
	return str(passage.nom) if passage != null and "nom" in passage else ""


func _son_du_monde(monde: String) -> String:
	if monde == "":
		return ""
	if _mondes_lus == null:
		_mondes_lus = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/mondes.json"))
	var lu = _mondes_lus
	var son := str(lu.get(monde, {}).get("ambiance_son", "")) if lu is Dictionary else ""
	return son if _sons.evenements.has(son) else ""


func _changer_d_ambiance(son: String, pourquoi: String) -> void:
	if son == _ambiance_du_lieu:
		return
	if _ambiance_du_lieu != "":
		_sons.regler_boucle(_ambiance_du_lieu, 0.0)
	if son != "":
		_sons.regler_boucle(son, 1.0)
	get_node("/root/Debug").noter("sons", "ambiance du lieu : %s, %s" % [son if son != "" else "aucune (forêt de la carte)", pourquoi])
	_ambiance_du_lieu = son


# La distance compte : un ennemi semé continue de poursuivre sans fin.
func _est_poursuivi(position: Vector3) -> bool:
	var portee := float(_sons.reglages.get("distance_combat", 25.0))
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		# Un ennemi qui rentre à son poste ne poursuit plus.
		if _est_un_ennemi(ennemi) and ennemi.est_vivant() and ennemi.etat != ennemi.Etat.REPOS \
				and ennemi.etat != ennemi.Etat.RETOUR \
				and ennemi.global_position.distance_to(position) <= portee:
			return true
	return false


## Distance horizontale à l'eau la plus proche (INF s'il n'y en a pas), lue
## dans le maillage "Eau" du terrain : elle suit donc ses retouches.
func distance_eau(position: Vector3) -> float:
	if not is_instance_valid(_eau):
		return INF
	if _points_eau.is_empty():
		_relever_l_eau()
	var ici := Vector2(position.x, position.z)
	var carre := INF
	for point in _points_eau:
		carre = minf(carre, ici.distance_squared_to(point))
	return sqrt(carre)


func _relever_l_eau() -> void:
	var cellules := {}
	for surface in _eau.mesh.get_surface_count():
		for sommet in _eau.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			var monde: Vector3 = _eau.global_transform * sommet
			cellules[Vector2i((Vector2(monde.x, monde.z) / CELLULE_EAU).floor())] = true
	for cellule in cellules:
		_points_eau.append((Vector2(cellule) + Vector2(0.5, 0.5)) * CELLULE_EAU)
