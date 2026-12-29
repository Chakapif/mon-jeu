extends Node3D
## =============================================================================
## compagnie.gd — Les mercenaires d'un siège : recrutés, placés, tous morts à la fin
## =============================================================================
## Créée par siege.gd ; réglages dans data/mercenaires.json. Un recruteur attend dans la
## cour. Un clic droit dit le prix et ce qui les attend, un second paie le groupe entier,
## pour un seul siège ; "en_plus" se paie ensuite à part. Ils défendent la porte annoncée,
## ou suivent le héros (clic droit sur le bouclier).
##
## Aucun ne survit : le siège gagné, le chef éclate et ceux qui restent se jettent entre
## lui et le héros ; perdu, ils tombent avec le coffre. Leurs armes restent
## plantées dans la cour jusqu'au prochain groupe, ou jusqu'au rechargement de la carte.

const Mercenaire := preload("res://scripts/mercenaire.gd")
const Mission := preload("res://scripts/mission.gd")
const SceauDeRunes := preload("res://scripts/sceau_de_runes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Butin := preload("res://scripts/butin.gd")
const SCENE := preload("res://scenes/mercenaire.tscn")
const SCENE_PNJ := preload("res://scenes/pnj.tscn")
const DONNEES := "res://scripts/bdd/data/mercenaires.json"
const CONFIRMER_S := 8.0
const SAUT_S := 0.45        # le temps de se jeter devant le héros

var siege: Node3D
var reglages: Dictionary
var membres: Array[Mercenaire] = []

var _confirmer := 0.0
var _suivent := false
var _porte: Node3D
var _souvenirs: Node3D      # les armes plantées
var _finit := false
var _bilan := {}            # ce qu'ils ont fait depuis leur recrutement, pour le journal


func _init(le_siege: Node3D) -> void:
	siege = le_siege
	name = "Compagnie"


func _ready() -> void:
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	_souvenirs = Node3D.new()
	add_child(_souvenirs)
	_poser_le_recruteur()


func _process(delta: float) -> void:
	_confirmer = maxf(_confirmer - delta, 0.0)


func debout() -> Array[Mercenaire]:
	return membres.filter(func(m: Mercenaire) -> bool: return is_instance_valid(m) and m.est_vivant())


# --- Recruter ---------------------------------------------------------------------------

func _poser_le_recruteur() -> void:
	var lui: Dictionary = reglages["recruteur"]
	var homme := Node3D.new()
	homme.name = "Recruteur"
	var modele: Node3D = (load(lui["modele"]) as PackedScene).instantiate()
	homme.add_child(modele)
	var lecteur := AnimationPlayer.new()
	homme.add_child(lecteur)
	add_child(homme)
	lecteur.root_node = lecteur.get_path_to(modele)
	AnimationsKayKit.charger(lecteur, modele, "pnj", ["Idle"], ["Idle"])
	lecteur.play("pnj/Idle")
	var ou: Array = lui["position"]
	homme.global_position = Vector3(ou[0], ou[1], ou[2])
	homme.rotation_degrees.y = lui["cap_degres"]
	ZoneACliquer.poser(homme, Vector3(1.2, 2.2, 1.2), 3.5, _texte_du_recruteur, _cliquer_le_recruteur)


func _texte_du_recruteur() -> String:
	if _finit or siege.etat == siege.Etat.VAGUE:
		return ""
	if not debout().is_empty():
		var plus := en_plus()
		return "" if plus.is_empty() else "recruter %s (%s)" % [plus["nom"].to_lower(), Butin.texte_monnaie(int(plus["prix"]))]
	var prix := Butin.texte_monnaie(int(reglages["prix"]))
	return "payer %s" % prix if _confirmer > 0.0 else "recruter cinq mercenaires (%s)" % prix


func _cliquer_le_recruteur() -> bool:
	if _texte_du_recruteur() == "":
		return false
	if not debout().is_empty():
		return recruter_en_plus()
	if _confirmer <= 0.0:
		_confirmer = CONFIRMER_S
		_dire("« Ils sont cinq, pour ce siège seulement. Ils savent qu'ils ne rentreront pas. »")
		return true
	_confirmer = 0.0
	return recruter()


func recruter() -> bool:
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	if not sac.payer(int(reglages["prix"])):
		_dire("Il te faut %s." % Butin.texte_monnaie(int(reglages["prix"])))
		return false
	_vider()
	_bilan = {"degats": 0, "battus": 0, "soins": 0, "soins_heros": 0, "sceaux": 0}
	defendre(_porte if _porte != null else siege.chateau.portes.values()[0])
	for fiche: Dictionary in reglages["membres"]:
		_faire_venir(fiche)
	ZoneACliquer.poser(membres[0], Vector3(1.2, 2.2, 1.2), 3.5, _texte_du_bouclier, _cliquer_le_bouclier)
	get_node("/root/Debug").noter("château", "siège : cinq mercenaires recrutés pour %s" % Butin.texte_monnaie(int(reglages["prix"])))
	get_node("/root/Sauvegarde").demander_sauvegarde()
	return true


func _faire_venir(fiche: Dictionary) -> void:
	var homme: Mercenaire = SCENE.instantiate()
	homme.fiche = fiche
	homme.compagnie = self
	add_child(homme)
	homme.preparer(maxi(siege.numero, 1))
	homme.tombe.connect(_noter_un_mort.bind(homme))
	membres.append(homme)
	homme.global_position = Navigation.pour(self).au_plus_pres(place_de(homme)) + Vector3.UP * 0.05


## Qui peut encore rejoindre le groupe, payé à part. Vide : personne.
func en_plus() -> Dictionary:
	for fiche: Dictionary in reglages["en_plus"]:
		if not membres.any(func(m: Mercenaire) -> bool: return is_instance_valid(m) and m.fiche["nom"] == fiche["nom"]):
			return fiche
	return {}


func recruter_en_plus() -> bool:
	var fiche := en_plus()
	if fiche.is_empty() or debout().is_empty():
		return false
	var prix := Butin.texte_monnaie(int(fiche["prix"]))
	if not get_node("/root/Joueur").inventaire.payer(int(fiche["prix"])):
		_dire("Il te faut %s." % prix)
		return false
	_faire_venir(fiche)
	_dire("« %s »" % fiche["parole"])
	get_node("/root/Debug").noter("château", "siège : %s recrutée pour %s" % [fiche["nom"].to_lower(), prix])
	get_node("/root/Sauvegarde").demander_sauvegarde()
	return true


func _texte_du_bouclier() -> String:
	if _finit or membres.is_empty() or not membres[0].est_vivant():
		return ""
	return "« Tenez la porte »" if _suivent else "« Suivez-moi »"


func _cliquer_le_bouclier() -> bool:
	if _texte_du_bouclier() == "":
		return false
	_suivent = not _suivent
	get_node("/root/Debug").noter("château", "siège : les mercenaires %s" % ("suivent le héros" if _suivent else "tiennent la porte"))
	return true


# --- Leur place, leurs proies ---------------------------------------------------------------

## La porte où ils vont se mettre.
func defendre(porte: Node3D) -> void:
	_porte = porte


func nouvelle_vague(numero: int) -> void:
	for homme: Mercenaire in debout():
		var part: float = float(homme.cible.pv) / homme.cible.pv_max
		homme.preparer(numero)
		homme.cible.pv = roundi(homme.cible.pv_max * minf(part + 0.5, 1.0))  # la pause les remet à moitié


func place_de(homme: Mercenaire) -> Vector3:
	var place: Array = homme.fiche["place"]
	if _suivent:
		var heros := get_tree().get_first_node_in_group("joueur") as Node3D
		return heros.global_position + Vector3(place[0], 0.0, place[1]).limit_length(float(reglages["suit_m"]))
	return _porte.to_global(Vector3(place[0], 0.0, -float(reglages["recul_de_la_porte_m"]) - float(place[1])))


## L'ennemi le plus proche de lui, pas trop loin de sa place. null : personne.
func proie(homme: Mercenaire) -> Node3D:
	var place := place_de(homme)
	var choisi: Node3D = null
	var au_mieux := INF
	for ennemi: Node3D in siege.ennemis_vivants():
		if ennemi.global_position.distance_to(place) > float(reglages["voit_m"]) + float(homme.fiche["portee_m"]):
			continue
		var distance := homme.global_position.distance_to(ennemi.global_position)
		if distance < au_mieux:
			au_mieux = distance
			choisi = ennemi
	return choisi


## L'ennemi à sa portée qui en a le plus d'autres autour de lui : là où poser un sceau.
func au_milieu_des_autres(elle: Mercenaire) -> Node3D:
	var choisi := proie(elle)
	if choisi == null or choisi.global_position.distance_to(elle.global_position) > float(elle.fiche["portee_m"]):
		return choisi
	var rayon := float(elle.fiche["sceau"]["rayon_m"])
	var au_mieux := autour(choisi, rayon).size()
	for ennemi: Node3D in siege.ennemis_vivants():
		var combien := autour(ennemi, rayon).size()
		if combien > au_mieux and ennemi.global_position.distance_to(elle.global_position) <= float(elle.fiche["portee_m"]):
			au_mieux = combien
			choisi = ennemi
	return choisi


## Le sceau se ferme : ceux qui sont dedans sont blessés et tenus sur place. Ceux que rien
## n'ébranle (chef, éléphant) sont seulement blessés.
func sceller(ou: Vector3, fiche: Dictionary) -> void:
	var pris := 0
	_bilan["sceaux"] += 1
	for ennemi: Node3D in siege.ennemis_vivants():
		var vers := ennemi.global_position - ou
		if Vector2(vers.x, vers.z).length() > float(fiche["sceau"]["rayon_m"]) or absf(vers.y) > 3.0:
			continue
		pris += 1
		blesser(ennemi, float(fiche["part_de_vie"]))
		if ennemi.est_vivant():
			ennemi.etourdir(float(fiche["sceau"]["tient_s"]))
	get_node("/root/Debug").noter("château", "siège : un sceau se ferme sur %d ennemi(s)" % pris)


func autour(proie_: Node3D, rayon: float) -> Array:
	return siege.ennemis_vivants().filter(func(e: Node3D) -> bool:
		return e != proie_ and e.global_position.distance_to(proie_.global_position) <= rayon)


## Les ennemis en route qui passent près de lui s'arrêtent pour le frapper.
func attirer(homme: Mercenaire) -> void:
	for ennemi: Node3D in siege.ennemis_vivants():
		if ennemi.marche is Mission and ennemi.marche.cible == siege.cible() \
				and ennemi.global_position.distance_to(homme.global_position) <= float(homme.fiche["attire_m"]):
			ennemi.marche.suivante = func(_lui: Node) -> Node3D: return siege.cible()
			ennemi.marche.viser(homme.cible)


func blesser(ennemi: Node3D, part: float) -> void:
	if not ennemi.est_vivant():
		return
	if ennemi.donnees.get("elephant", {}) != {} or ennemi.has_meta("geant"):
		part *= float(reglages["part_geant"])
	var avant: int = ennemi.personnage.obtenir_pv()
	Mission.blesser(ennemi, maxi(roundi(ennemi.pv_max * part), 1))
	_bilan["degats"] += avant - ennemi.personnage.obtenir_pv()
	_bilan["battus"] += 0 if ennemi.est_vivant() else 1


## Le plus blessé du groupe, ou le héros. null : tout le monde va bien.
func a_soigner(soigneur: Mercenaire) -> Node3D:
	var choisi: Node3D = null
	var au_pire: float = soigneur.fiche["soigne_sous"]
	for homme: Mercenaire in debout():
		var part: float = float(homme.cible.pv) / homme.cible.pv_max
		if part < au_pire:
			au_pire = part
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
		return
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if personnage.est_vivant():
		var avant := personnage.obtenir_pv()
		personnage.modifier_pv(roundi(personnage.obtenir_pv_max() * part_heros))
		_bilan["soins_heros"] += personnage.obtenir_pv() - avant


# --- La fin --------------------------------------------------------------------------------

func _noter_un_mort(homme: Mercenaire) -> void:
	get_node("/root/Debug").noter("château", "siège : %s est %s" % [homme.fiche["nom"].to_lower(), "tombée" if homme.fiche.get("femme", false) else "tombé"])
	if debout().is_empty():
		_noter_le_bilan()
	_planter(homme)
	homme.get_tree().create_timer(6.0, false).timeout.connect(homme.hide)


func bilan() -> Dictionary:
	return _bilan


func _noter_le_bilan() -> void:
	get_node("/root/Debug").noter("château", "siège : les mercenaires sont tous morts à la vague %d : %d ennemis battus, %d dégâts, %d vie rendue entre eux, %d au héros, %d sceau(x)" % [
		siege.numero, _bilan["battus"], _bilan["degats"], _bilan["soins"], _bilan["soins_heros"], _bilan["sceaux"]])


## Le chef vient de mourir : ceux qui restent se jettent entre lui et le héros, et tombent.
func mourir_avec_le_chef(chef: Node3D) -> void:
	var ou := chef.global_position
	var restent := debout()
	if restent.is_empty():
		return
	_finit = true
	get_node("/root/Debug").noter("château", "siège : les mercenaires se jettent entre le chef et le héros (%d debout)" % restent.size())
	var heros := (get_tree().get_first_node_in_group("joueur") as Node3D).global_position
	var vers := heros - ou
	vers.y = 0.0
	var cote := vers.normalized().cross(Vector3.UP)
	for i in restent.size():
		var homme := restent[i]
		homme.set_physics_process(false)
		var devant := heros - vers.limit_length(2.0) + cote * (i - (restent.size() - 1) / 2.0) * 1.1
		devant = Navigation.pour(self).au_plus_pres(devant)
		homme.modele_racine.look_at(homme.global_position + (devant - homme.global_position + Vector3(0.001, 0, 0)), Vector3.UP, true)
		var saut := homme.create_tween()
		saut.tween_property(homme, "global_position", devant, SAUT_S).set_ease(Tween.EASE_OUT)
		saut.tween_callback(homme.mourir)
	await get_tree().create_timer(SAUT_S + 0.1, false).timeout
	_finit = false


func mourir_avec_le_coffre() -> void:
	for homme: Mercenaire in debout():
		homme.mourir()


# Son arme plantée en terre, sa coiffe dessus. Une magicienne laisse des runes au sol.
func _planter(homme: Mercenaire) -> void:
	if homme.fiche["arme"] == "":
		SceauDeRunes.poser(_souvenirs, homme.global_position, 0.8, 1.5, Color(homme.fiche["souvenir"]))
		return
	var arme: Node3D = (load(homme.fiche["arme"]) as PackedScene).instantiate()
	_souvenirs.add_child(arme)
	arme.global_position = homme.global_position + Vector3(0.6, 0.9, 0.0)
	arme.rotation = Vector3(PI + randf_range(-0.15, 0.15), randf() * TAU, 0.0)  # pointe en bas
	if homme.fiche["coiffe"] == "":
		return
	var coiffe := homme.modele_racine.find_child(homme.fiche["coiffe"], true, false) as MeshInstance3D
	if coiffe == null:
		return
	var copie := MeshInstance3D.new()
	copie.mesh = coiffe.mesh
	_souvenirs.add_child(copie)
	copie.global_position = arme.global_position + Vector3.UP * (0.45 - coiffe.get_aabb().position.y)


func _vider() -> void:
	for homme: Mercenaire in membres:
		if is_instance_valid(homme):
			homme.perdre_le_sceau()
			homme.queue_free()
	membres.clear()
	for souvenir: Node in _souvenirs.get_children():
		souvenir.queue_free()
	_suivent = false


## Arrêté par /siege stop : ils s'en vont.
func renvoyer() -> void:
	_vider()


func _dire(texte: String) -> void:
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, Color.WHITE)
