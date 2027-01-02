extends Node3D
## =============================================================================
## compagnie.gd — Les mercenaires du siège : recrutés avec son or, entre deux vagues
## =============================================================================
## Repris de #877 (sans la gardienne du grimoire ni son sceau). Créée par
## siege_deux_temps.gd ; réglages : « mercenaires » de data/siege_deux_temps.json. Un
## recruteur attend dans la cour. Un clic droit dit le prix, un second paie le groupe entier,
## jusqu'à la fin du siège. On ne recrute qu'entre deux vagues ; tous tombés, on peut en payer
## d'autres. Ils tiennent la grande porte, ou suivent le héros (clic droit sur le bouclier).
##
## Ils comptent pour la suite : leur vie reste d'une vague à l'autre et dans la partie, et ceux
## qui sont debout au départ défendent la gorge (arrivee_gorge.gd).
##
## Un ennemi de la vague qui passe près de l'un d'eux s'arrête pour le frapper : sa route de
## vague (marche_de_vague.gd) est mise de côté le temps d'une mission (mission.gd), puis rendue.

signal recrutes
signal un_de_moins(nom: String)

const Mercenaire := preload("res://scripts/siege_deux_temps/mercenaire.gd")
const Mission := preload("res://scripts/mission.gd")
const Marche := preload("res://scripts/marche_de_vague.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Butin := preload("res://scripts/butin.gd")
const SCENE := preload("res://scenes/siege_deux_temps/mercenaire.tscn")
const CONFIRMER_S := 8.0
const ROUTE := "route_de_vague"  # métadonnée : la marche mise de côté

var siege: Node             # siege_deux_temps.gd
var reglages: Dictionary
var membres: Array[Mercenaire] = []

var _confirmer := 0.0
var _suivent := false
var _bilan := {}            # ce qu'ils ont fait depuis leur recrutement, pour le journal
var _detournes: Array = []  # les ennemis dont la route est mise de côté
var _recruteur: Node3D


func _init(le_siege: Node, ses_reglages: Dictionary) -> void:
	siege = le_siege
	reglages = ses_reglages
	name = "Compagnie"


func _ready() -> void:
	_poser_le_recruteur()


func _process(delta: float) -> void:
	_confirmer = maxf(_confirmer - delta, 0.0)


func _physics_process(_delta: float) -> void:
	_rendre_les_routes()


func debout() -> Array[Mercenaire]:
	return membres.filter(func(m: Mercenaire) -> bool: return is_instance_valid(m) and m.est_vivant())


## Pour la partie : la part de vie de chacun, dans l'ordre des « membres », 0 s'il est tombé.
## [] : aucun groupe recruté.
func etat() -> Array:
	return membres.map(func(m: Mercenaire) -> float: return snappedf(m.part_de_vie(), 0.001) if is_instance_valid(m) else 0.0)


## Le groupe relu dans la partie : ceux qui étaient debout reviennent à leur place.
func remettre(parts: Array, vague: int) -> void:
	if parts.size() != reglages["membres"].size() or not parts.any(func(p: Variant) -> bool: return float(p) > 0.0):
		return
	_bilan = _bilan_neuf()
	for i in parts.size():
		var homme := _faire_venir(reglages["membres"][i], vague, maxf(float(parts[i]), 0.0))
		if float(parts[i]) <= 0.0:
			homme.cible.pv = 0
			homme.hide()
			homme.set_physics_process(false)
	_noter("le groupe revient : %d debout sur %d" % [debout().size(), membres.size()])


# --- Recruter ---------------------------------------------------------------------------

func _poser_le_recruteur() -> void:
	var lui: Dictionary = reglages["recruteur"]
	var homme := Node3D.new()
	homme.name = "Recruteur"
	var modele: Node3D = (load(lui["modele"]) as PackedScene).instantiate()
	homme.add_child(modele)
	add_child(homme)
	_recruteur = homme
	_mettre_a_la_taille(modele, float(lui.get("taille_m", 1.8)))
	teindre(modele, lui.get("teinte", ""))
	var lecteur: AnimationPlayer = modele.find_child("AnimationPlayer", true, false)
	if lecteur != null and lecteur.has_animation(lui["repos"]):
		lecteur.get_animation(lui["repos"]).loop_mode = Animation.LOOP_LINEAR
		lecteur.play(lui["repos"])
	var ou: Array = lui["position"]
	homme.global_position = Vector3(ou[0], ou[1], ou[2])
	homme.rotation_degrees.y = lui["cap_degres"]
	ZoneACliquer.poser(homme, Vector3(1.2, 2.2, 1.2), 3.5, texte_du_recruteur, cliquer_le_recruteur)


## Avant le siège, personne ne recrute : le recruteur n'est pas là.
func montrer_le_recruteur(oui: bool) -> void:
	if is_instance_valid(_recruteur):
		_recruteur.visible = oui
		_recruteur.process_mode = Node.PROCESS_MODE_INHERIT if oui else Node.PROCESS_MODE_DISABLED


## Sa tenue prend la couleur [param teinte] ("#rrggbb" ; "" : celle du modèle). Les matières
## sont copiées : les autres corps du même modèle gardent la leur.
static func teindre(modele: Node, teinte: String) -> void:
	if teinte == "":
		return
	for vue: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for i in vue.mesh.get_surface_count():
			var matiere := vue.mesh.surface_get_material(i) as BaseMaterial3D
			if matiere == null:
				continue
			var tenue := matiere.duplicate() as BaseMaterial3D
			tenue.albedo_color = Color(teinte)
			vue.set_surface_override_material(i, tenue)


## [param modele] mesure [param taille] mètres, pieds au sol.
static func _mettre_a_la_taille(modele: Node3D, taille: float) -> void:
	var boite := AABB()
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var ici: AABB = modele.global_transform.affine_inverse() * maille.global_transform * maille.get_aabb()
		boite = ici if boite.size == Vector3.ZERO else boite.merge(ici)
	if boite.size.y > 0.01:
		var facteur := taille / boite.size.y
		modele.scale = Vector3.ONE * facteur
		modele.position.y = -boite.position.y * facteur


func texte_du_recruteur() -> String:
	if not debout().is_empty() or not siege.entre_deux_vagues():
		return ""
	var prix := Butin.texte_monnaie(int(reglages["prix"]))
	return "payer %s" % prix if _confirmer > 0.0 else "recruter cinq mercenaires (%s)" % prix


func cliquer_le_recruteur() -> bool:
	if texte_du_recruteur() == "":
		return false
	if _confirmer <= 0.0:
		_confirmer = CONFIRMER_S
		_dire("« Ils sont cinq. Ils restent jusqu'à la fin du siège, ou jusqu'à leur mort. »")
		_noter("le recruteur dit son prix : %s" % Butin.texte_monnaie(int(reglages["prix"])))
		return true
	_confirmer = 0.0
	return recruter()


## Paie et fait venir le groupe. Faux : pas assez d'or, ou pas maintenant.
func recruter() -> bool:
	if not debout().is_empty() or not siege.entre_deux_vagues():
		return false
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	if not sac.payer(int(reglages["prix"])):
		_dire("Il te faut %s." % Butin.texte_monnaie(int(reglages["prix"])))
		_noter("pas assez d'or pour les mercenaires : %s demandés, %s dans la bourse" % [
			Butin.texte_monnaie(int(reglages["prix"])), Butin.texte_monnaie(sac.pieces)])
		return false
	_venir("cinq mercenaires recrutés pour %s" % Butin.texte_monnaie(int(reglages["prix"])))
	return true


## Pour essayer (/siege mercenaires) : un groupe neuf tout de suite, sans payer, même pendant
## une vague ; celui d'avant s'en va.
func offrir() -> void:
	_venir("cinq mercenaires recrutés sans payer, pour essayer (/siege mercenaires)")


func _venir(pourquoi: String) -> void:
	_vider()
	_bilan = _bilan_neuf()
	for fiche: Dictionary in reglages["membres"]:
		_faire_venir(fiche, siege.vague() + 1)
	_noter(pourquoi)
	recrutes.emit()
	siege.enregistrer()


func _faire_venir(fiche: Dictionary, vague: int, part := 1.0) -> Mercenaire:
	var homme: Mercenaire = SCENE.instantiate()
	homme.fiche = fiche
	homme.compagnie = self
	add_child(homme)
	homme.preparer(vague, part)
	homme.tombe.connect(_noter_un_mort.bind(homme))
	membres.append(homme)
	homme.global_position = Navigation.pour(self).au_plus_pres(place_de(homme)) + Vector3.UP * 0.05
	if membres.size() == 1:
		ZoneACliquer.poser(homme, Vector3(1.2, 2.2, 1.2), 3.5, _texte_du_bouclier, _cliquer_le_bouclier)
	return homme


func _texte_du_bouclier() -> String:
	if membres.is_empty() or not membres[0].est_vivant():
		return ""
	return "« Tenez la porte »" if _suivent else "« Suivez-moi »"


func _cliquer_le_bouclier() -> bool:
	if _texte_du_bouclier() == "":
		return false
	_suivent = not _suivent
	_noter("les mercenaires %s" % ("suivent le héros" if _suivent else "tiennent la porte"))
	return true


## Une vague commence : leur vie suit celle des ennemis, la pause leur en a rendu une part.
func nouvelle_vague(vague: int) -> void:
	for homme: Mercenaire in debout():
		homme.preparer(vague, minf(homme.part_de_vie() + float(reglages["entre_deux_vagues"]), 1.0))
	if not debout().is_empty():
		_noter("vague %d : %d mercenaires debout" % [vague, debout().size()])


# --- Leur place, leurs proies ---------------------------------------------------------------

func _porte() -> Node3D:
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	return chateau.portes.get(reglages["porte"]) if chateau != null else null


func place_de(homme: Mercenaire) -> Vector3:
	var place: Array = homme.fiche["place"]
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if _suivent and heros != null:
		return heros.global_position + Vector3(place[0], 0.0, place[1]).limit_length(float(reglages["suit_m"]))
	var porte := _porte()
	if porte == null:
		var ou: Array = reglages["recruteur"]["position"]
		return Vector3(ou[0] + place[0], ou[1], ou[2] + place[1])
	return porte.to_global(Vector3(place[0], 0.0, -float(reglages["recul_de_la_porte_m"]) - float(place[1])))


func _ennemis() -> Array:
	return siege.ennemis_vivants()


## L'ennemi le plus proche de lui, pas trop loin de sa place. null : personne.
func proie(homme: Mercenaire) -> Node3D:
	var place := place_de(homme)
	var choisi: Node3D = null
	var au_mieux := INF
	for ennemi: Node3D in _ennemis():
		if ennemi.global_position.distance_to(place) > float(reglages["voit_m"]) + float(homme.fiche["portee_m"]):
			continue
		var distance := homme.global_position.distance_to(ennemi.global_position)
		if distance < au_mieux:
			au_mieux = distance
			choisi = ennemi
	return choisi


func autour(proie_: Node3D, rayon: float) -> Array:
	return _ennemis().filter(func(e: Node3D) -> bool:
		return e != proie_ and e.global_position.distance_to(proie_.global_position) <= rayon)


## Les ennemis de la vague qui passent près de lui s'arrêtent pour le frapper.
func attirer(homme: Mercenaire) -> void:
	for ennemi: CharacterBody3D in _ennemis():
		if ennemi.marche is Marche and not ennemi.marche.repart \
				and ennemi.global_position.distance_to(homme.global_position) <= float(homme.fiche["attire_m"]):
			var route: RefCounted = ennemi.marche
			var mission := Mission.donner(ennemi, homme.cible)
			mission.suivante = func(_e: Node) -> Node3D: return _un_autre_debout(ennemi)
			ennemi.set_meta(ROUTE, route)
			_detournes.append(ennemi)
			_noter("%s s'arrête pour frapper %s" % [get_node("/root/Debug").id_de(ennemi), homme.fiche["nom"].to_lower()])


# Le mercenaire qu'il frappait est tombé : le plus proche des autres, sinon personne.
func _un_autre_debout(ennemi: Node3D) -> Node3D:
	var choisi: Node3D = null
	for homme: Mercenaire in debout():
		if homme.global_position.distance_to(ennemi.global_position) <= float(homme.fiche["attire_m"]) + 2.0 \
				and (choisi == null or homme.global_position.distance_to(ennemi.global_position) < choisi.global_position.distance_to(ennemi.global_position)):
			choisi = homme
	return choisi.cible if choisi != null else null


# Plus personne à frapper près de lui, ou la troupe repart : sa route de vague lui est rendue.
func _rendre_les_routes() -> void:
	for ennemi: Variant in _detournes.duplicate():
		if not is_instance_valid(ennemi) or not ennemi.est_vivant():
			_detournes.erase(ennemi)
			continue
		var mission: RefCounted = ennemi.marche
		if mission is Mission and Mission.tient(mission.cible):
			continue
		_rendre(ennemi)


func _rendre(ennemi: CharacterBody3D) -> void:
	_detournes.erase(ennemi)
	var route: RefCounted = ennemi.get_meta(ROUTE, null)
	ennemi.remove_meta(ROUTE)
	if ennemi.marche is Mission:
		ennemi.distance_abandon = ennemi.marche._abandon_avant
	ennemi.marche = route
	_noter("%s reprend sa route" % get_node("/root/Debug").id_de(ennemi))


## La vague s'en va : ceux qui frappaient un mercenaire repartent avec elle.
func rendre_toutes_les_routes() -> void:
	for ennemi: Variant in _detournes.duplicate():
		if is_instance_valid(ennemi):
			_rendre(ennemi)
	_detournes.clear()


func blesser(ennemi: Node3D, part: float, qui: String) -> void:
	if not is_instance_valid(ennemi) or not ennemi.est_vivant():
		return
	if ennemi.donnees.get("elephant", {}) != {} or ennemi.has_meta("geant"):
		part *= float(reglages["part_geant"])
	var avant: int = ennemi.personnage.obtenir_pv()
	Mission.blesser(ennemi, maxi(roundi(ennemi.pv_max * part), 1), qui.to_lower(), "un mercenaire")
	_bilan["degats"] += avant - ennemi.personnage.obtenir_pv()
	_bilan["battus"] += 0 if ennemi.est_vivant() else 1


## Le plus blessé du groupe, ou le héros. null : tout le monde va bien.
func a_soigner(soigneur: Mercenaire) -> Node3D:
	var choisi: Node3D = null
	var au_pire: float = soigneur.fiche["soigne_sous"]
	for homme: Mercenaire in debout():
		if homme.part_de_vie() < au_pire:
			au_pire = homme.part_de_vie()
			choisi = homme
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if personnage.est_vivant() and float(personnage.obtenir_pv()) / personnage.obtenir_pv_max() < au_pire:
		choisi = get_tree().get_first_node_in_group("joueur")
	return choisi


func soigner(qui: Node3D, part: float, part_heros: float) -> void:
	if qui is Mercenaire:
		var avant: int = qui.cible.pv
		qui.cible.soigner(roundi(qui.cible.pv_max * part))
		_bilan["soins"] += qui.cible.pv - avant
		_noter("l'ancienne des bois soigne %s : %d de vie" % [qui.fiche["nom"].to_lower(), qui.cible.pv - avant])
		return
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if personnage.est_vivant():
		var avant := personnage.obtenir_pv()
		personnage.modifier_pv(roundi(personnage.obtenir_pv_max() * part_heros))
		_bilan["soins_heros"] += personnage.obtenir_pv() - avant
		_noter("l'ancienne des bois soigne le héros : %d de vie" % (personnage.obtenir_pv() - avant))


# --- La fin --------------------------------------------------------------------------------

func _noter_un_mort(homme: Mercenaire) -> void:
	_noter("%s est %s, vague %d" % [homme.fiche["nom"].to_lower(), "tombée" if homme.fiche.get("femme", false) else "tombé", siege.vague()])
	un_de_moins.emit(homme.fiche["nom"])
	if debout().is_empty():
		_noter("les mercenaires sont tous tombés : %d ennemis battus, %d dégâts, %d vie rendue entre eux, %d au héros" % [
			_bilan["battus"], _bilan["degats"], _bilan["soins"], _bilan["soins_heros"]])
	siege.enregistrer()
	homme.get_tree().create_timer(6.0, false).timeout.connect(homme.hide)


func bilan() -> Dictionary:
	return _bilan.duplicate()


func _bilan_neuf() -> Dictionary:
	return {"degats": 0, "battus": 0, "soins": 0, "soins_heros": 0}


func _vider() -> void:
	rendre_toutes_les_routes()
	for homme: Mercenaire in membres:
		if is_instance_valid(homme):
			homme.queue_free()
	membres.clear()
	_suivent = false


func _dire(texte: String) -> void:
	_noter("à l'écran : %s" % texte)
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, Color.WHITE)


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("siège", "mercenaires : " + quoi)
