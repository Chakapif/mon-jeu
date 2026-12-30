extends "res://scripts/metier_sur_place.gd"
## =============================================================================
## forgeron.gd — Retremper à l'enclume une pièce qu'on porte
## =============================================================================
## Créé par metiers.gd. Une pièce portée gagne une couleur et prend le niveau du
## héros. Elle garde sa tendance, son enchantement et sa protection contre la vente.
## Jamais jusqu'au légendaire : il reste aux boss.
##
## Le joueur choisit la pièce, la qualité visée et la matière ; le résultat est annoncé.
## Puis trois coups de marteau, et c'est fait : la forge réussit toujours. Les matières
## partent à la fin ; arrêté avant, il n'a rien coûté. La fenêtre est fenetre_forge.gd,
## l'enclume enclume.gd.
## Réglages : data/metiers.json.

const GesteTravail := preload("res://scripts/geste_travail.gd")
const PanneauChauffe := preload("res://scripts/panneau_chauffe.gd")
const Butin := preload("res://scripts/butin.gd")
const PORTE := "porté/"  # exemplaires.gd
const ETINCELLES := 26

var _place := ""      # emplacement de la pièce sur l'enclume
var _piece := ""      # sa clé quand on a commencé
var _recette := {}
## Du sol au dessus de l'enclume (m) ; enclume.gd le mesure sur celle du décor.
var hauteur := 0.9
var _fer: MeshInstance3D  # sur l'enclume, le temps du travail
var _enclume := Vector3.ZERO
var _impact := 0.0    # s avant que le marteau touche ; 0 : il est levé


func _init() -> void:
	name = "Forgeron"
	metier = "forgeron"


# --- Ce qui se forge ------------------------------------------------------------------

## Ce qu'on peut faire de la pièce portée à cet emplacement : une recette par qualité visée
## et par matière. Vide : elle ne se forge pas.
func recettes(emplacement: String) -> Array:
	var cle: String = _donnees.personnage.equipement.obtenir(emplacement)
	if cle == "" or not Butin.a_un_niveau(cle):
		return []
	var rarete: String = Catalogue.obtenir_objet(cle)["rarete"]
	return reglages["recettes"].filter(func(une: Dictionary) -> bool: return une["de"] == rarete)


## La première qui se fait tout de suite, sinon la première ; {} s'il n'y en a pas.
func recette(emplacement: String) -> Dictionary:
	var toutes := recettes(emplacement)
	for une: Dictionary in toutes:
		if refus(emplacement, une) == "":
			return une
	return toutes[0] if not toutes.is_empty() else {}


## La clé qu'aura la pièce [param cle] après [param une] recette.
func apres(cle: String, une: Dictionary) -> String:
	var objet := Butin.objet_possede(cle)
	# Un objet blanc n'a pas de tendance : il prend celle qui sert au héros.
	return Butin.cle(objet["id"], une["vers"], maxi(objet.get("niveau", 1), _niveau_voulu()),
		objet.get("tendance", Butin.tendance_utile(_donnees, cle)), objet.get("enchantement", ""))


func _niveau_voulu() -> int:
	return _donnees.personnage.obtenir_niveau() if Catalogue.systeme_actif(Butin.SYSTEME_NIVEAU) else 1


## Pourquoi [param une] recette ne se fait pas maintenant sur cette pièce ; "" : tout est
## prêt. Sans recette : celle que donne recette().
func refus(emplacement: String, une := {}) -> String:
	if une.is_empty():
		une = recette(emplacement)
	if une.is_empty():
		return "Cette pièce ne se forge pas."
	var cle: String = _donnees.personnage.equipement.obtenir(emplacement)
	if une["de"] == une["vers"] and int(Butin.objet_possede(cle).get("niveau", 1)) >= _niveau_voulu():
		return "Elle est déjà à ton niveau : rien à y gagner."
	if Metiers.rang(self, metier) < int(une["rang"]):
		return "Il faut être %s forgeron." % str(reglages["rangs"][int(une["rang"])]["nom"]).to_lower()
	var manque := PackedStringArray()
	for id: String in une["matieres"]:
		var reste: int = int(une["matieres"][id]) - _donnees.inventaire.compter(id)
		if reste > 0:
			manque.append("%d %s" % [reste, str(Catalogue.obtenir_objet(id)["nom"]).to_lower()])
	return "" if manque.is_empty() else "Il manque : %s." % ", ".join(manque)


## Les emplacements portés qui ont une recette, dans l'ordre du profil.
func pieces() -> Array:
	return Catalogue.lister_emplacements().map(func(e: Dictionary) -> String: return e["id"]).filter(
		func(e: String) -> bool: return not recettes(e).is_empty())


# --- Le geste ---------------------------------------------------------------------------

## [param une] : la recette choisie ; {} : celle que donne recette(). Renvoie false (avec un
## message) si ce n'est pas possible.
func forger(emplacement: String, enclume: Vector3, une := {}) -> bool:
	if au_travail() or not _donnees.personnage.est_vivant():
		return false
	if une.is_empty():
		une = recette(emplacement)
	var raison := refus(emplacement, une)
	if raison != "":
		_messages.message(raison, RATE)
		return false
	_place = emplacement
	_piece = _donnees.personnage.equipement.obtenir(emplacement)
	_recette = une
	_enclume = enclume
	_impact = 0.0
	var travail := GesteTravail.new(reglages["travail"])
	travail.leve.connect(func(numero: int) -> void: _animer(0.0, 0.15 if numero == 0 else 0.25))
	travail.frappe.connect(_sur_frappe)
	_se_mettre_au_travail(travail, PanneauChauffe.new(travail, _piece), enclume, reglages["marteau"])
	_poser_le_fer()
	return true


func _physics_process(delta: float) -> void:
	if not au_travail():
		return
	var pourquoi := _derange()
	if _donnees.personnage.equipement.obtenir(_place) != _piece:
		pourquoi = "la pièce a changé"
	if pourquoi != "":
		interrompre(pourquoi)
		return
	_faire_un_pas(delta)
	if _impact > 0.0:
		_impact -= delta
		if _impact <= 0.0:
			_son("blocage", _enclume)
			_etincelles()
	geste.avancer(delta)
	(_fer.material_override as StandardMaterial3D).emission_energy_multiplier = lerpf(0.5, 3.2, geste.chaleur())
	if geste.fini():
		_finir()


# Le marteau tombe tout de suite ; le bruit et les étincelles, quand il touche.
func _sur_frappe(_numero: int) -> void:
	_animer(1.0, 0.0)
	_impact = float(reglages["delai_impact_s"])


# Une lame à forger, rouge, en travers de l'enclume : elle rougit et refroidit avec le panneau.
func _poser_le_fer() -> void:
	var fiche: Dictionary = reglages["fer"]
	var modele: Node = (load(fiche["modele"]) as PackedScene).instantiate()
	_fer = MeshInstance3D.new()
	_fer.name = "FerRouge"
	_fer.mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	modele.free()
	_fer.material_override = (load(fiche["matiere"]) as Material).duplicate()
	get_parent().add_child(_fer)
	var vers := (_enclume - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
	_fer.global_transform = Transform3D(Basis(Vector3.UP, atan2(vers.x, vers.z) + deg_to_rad(float(fiche["angle_degres"]))),
		_enclume + Vector3.UP * hauteur)


func _ranger() -> void:
	super()
	if _fer != null:
		_fer.queue_free()
		_fer = null


func _etincelles() -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(1.0, 0.62, 0.2)
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var grain := QuadMesh.new()
	grain.size = Vector2(0.025, 0.025)
	grain.material = matiere
	var gerbe := CPUParticles3D.new()
	gerbe.mesh = grain
	gerbe.amount = ETINCELLES
	gerbe.one_shot = true
	gerbe.explosiveness = 1.0
	gerbe.lifetime = 0.55
	gerbe.direction = Vector3.UP
	gerbe.spread = 70.0
	gerbe.initial_velocity_min = 1.5
	gerbe.initial_velocity_max = 4.5
	gerbe.scale_amount_min = 0.5
	gerbe.finished.connect(gerbe.queue_free)
	get_parent().add_child(gerbe)
	gerbe.global_position = _enclume + Vector3.UP * hauteur


func _dire_l_arret(pourquoi: String) -> String:
	return "forge arrêtée : %s, %s" % [_piece, pourquoi]


func _finir() -> void:
	var une := _recette
	var place := _place
	var raison := refus(place, une)  # les matières ont pu quitter le sac pendant le travail
	_ranger()
	var debug := get_node("/root/Debug")
	if raison != "":
		debug.noter("metier", "forge arrêtée : %s, %s" % [_piece, raison])
		_messages.message(raison, RATE)
		return
	for id: String in une["matieres"]:
		_payer(id, int(une["matieres"][id]))
	var neuve := apres(_piece, une)
	_changer(place, neuve)
	debug.noter("metier", "forgé : %s devient %s (%s)%s" % [_piece, neuve, place,
		", " + une["par"] if une.has("par") else ""])
	var rarete := Catalogue.obtenir_rarete(une["vers"])
	_messages.message("Forgé : %s (%s)" % [Butin.nom(neuve), str(rarete["nom"]).to_lower()], Color(rarete["couleur"]))
	_son("butin", _enclume)
	_annoncer_le_rang(Metiers.gagner(self, metier, int(une["points"])))
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _payer(id: String, nombre: int) -> void:
	if nombre > 0:
		_donnees.inventaire.retirer(id, nombre)
		get_node("/root/Debug").noter_objet("forgé avec", id, nombre)


# La même pièce sous une autre clé : elle garde sa protection et son numéro.
func _changer(place: String, neuve: String) -> void:
	_donnees.personnage.equipement.equiper_objet(place, neuve)
	if _donnees.inventaire.est_protege(_piece):
		_donnees.inventaire.proteger(neuve)
	get_node("/root/Exemplaires").transformer(_piece, neuve, PORTE + place, "forgé", Butin.nom(neuve))
