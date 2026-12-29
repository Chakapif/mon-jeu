extends "res://scripts/metier_adresse.gd"
## =============================================================================
## forgeron.gd — Retremper à l'enclume une pièce qu'on porte
## =============================================================================
## Créé par metiers.gd. Une pièce portée gagne une couleur et prend le niveau du
## héros. Elle garde sa tendance, sa protection contre la vente et tout ce que sa clé
## porte en plus (un enchantement). Jamais jusqu'au légendaire : il reste aux boss.
##
## Trois coups de marteau (geste_chauffe.gd). Les matières partent à la fin, selon le
## résultat ; la pièce n'est jamais perdue. S'arrêter après le premier coup, c'est
## rater. La fenêtre est fenetre_forge.gd, l'enclume enclume.gd.
## Réglages : data/metiers.json.

const GesteChauffe := preload("res://scripts/geste_chauffe.gd")
const PanneauChauffe := preload("res://scripts/panneau_chauffe.gd")
const Butin := preload("res://scripts/butin.gd")
const PORTE := "porté/"  # exemplaires.gd
const HAUTEUR_ENCLUME := 1.05  # m
const ETINCELLES := {"parfaite": 34, "bonne": 20, "froide": 5, "brulee": 12}

var _place := ""      # emplacement de la pièce sur l'enclume
var _piece := ""      # sa clé quand on a commencé
var _recette := {}
var _enclume := Vector3.ZERO
var _impact := 0.0    # s avant que le marteau touche ; 0 : il est levé


func _init() -> void:
	name = "Forgeron"
	metier = "forgeron"


# --- Ce qui se forge ------------------------------------------------------------------

## La recette de la pièce portée à cet emplacement, {} s'il n'y en a pas.
func recette(emplacement: String) -> Dictionary:
	var cle: String = _donnees.personnage.equipement.obtenir(emplacement)
	if cle == "" or not Butin.a_un_niveau(cle):
		return {}
	var rarete: String = Catalogue.obtenir_objet(cle)["rarete"]
	for une: Dictionary in reglages["recettes"]:
		if une["de"] == rarete:
			return une
	return {}


## La clé qu'aura la pièce [param cle] après [param une] recette.
func apres(cle: String, une: Dictionary) -> String:
	var morceaux := cle.split(Butin.SEPARATEUR)
	var niveau := maxi(int(Butin.objet_possede(cle).get("niveau", 1)), _niveau_voulu())
	while morceaux.size() < 3:
		morceaux.append("")
	morceaux[1] = une["vers"]
	morceaux[2] = str(niveau)
	if morceaux.size() > 3 and morceaux[3] != "":
		return Butin.SEPARATEUR.join(morceaux)
	# Un objet blanc n'a pas de tendance : il prend celle qui sert au héros.
	var tendance := Butin.tendance_utile(_donnees, cle)
	if morceaux.size() > 4:
		morceaux[3] = tendance
		return Butin.SEPARATEUR.join(morceaux)
	return Butin.cle(morceaux[0], une["vers"], niveau, tendance)


func _niveau_voulu() -> int:
	return _donnees.personnage.obtenir_niveau() if Catalogue.systeme_actif(Butin.SYSTEME_NIVEAU) else 1


## Pourquoi cette pièce ne se forge pas maintenant ; "" : tout est prêt.
func refus(emplacement: String) -> String:
	var une := recette(emplacement)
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
		func(e: String) -> bool: return not recette(e).is_empty())


# --- Le geste ---------------------------------------------------------------------------

## Renvoie false (avec un message) si ce n'est pas possible.
func forger(emplacement: String, enclume: Vector3) -> bool:
	if au_travail() or not _donnees.personnage.est_vivant():
		return false
	var raison := refus(emplacement)
	if raison != "":
		_messages.message(raison, RATE)
		return false
	_place = emplacement
	_piece = _donnees.personnage.equipement.obtenir(emplacement)
	_recette = recette(emplacement)
	_enclume = enclume
	_impact = 0.0
	var chauffe := GesteChauffe.new(reglages["chauffe"])
	chauffe.frappe.connect(_sur_frappe)
	chauffe.abandonne.connect(interrompre)
	_se_mettre_au_travail(chauffe, PanneauChauffe.new(chauffe, _piece), enclume, reglages["marteau"])
	_animer(0.0)  # le marteau levé
	return true


func _clic_droit(enfonce: bool) -> void:
	if enfonce:
		geste.tenir()
	else:
		geste.lacher()


func _physics_process(delta: float) -> void:
	if not au_travail():
		return
	var pourquoi := _derange()
	if _donnees.personnage.equipement.obtenir(_place) != _piece:
		pourquoi = "la pièce a changé"
	if pourquoi != "":
		get_node("/root/Debug").noter("metier", "forge arrêtée : %s, %s" % [_piece, pourquoi])
		interrompre()
		return
	_faire_un_pas(delta)
	if _impact > 0.0:
		_impact -= delta
		if _impact <= 0.0:
			_toucher(geste.notes[-1])
	var frappait: bool = geste.en_pause()
	geste.avancer(delta)
	if geste != null and frappait and not geste.en_pause() and not geste.fini():
		_animer(0.0, 0.25)
	if geste != null and geste.fini():
		_finir(geste.reussis() >= int(reglages["bons_coups_requis"]))


# Le marteau tombe tout de suite ; le bruit et les étincelles, quand il touche.
func _sur_frappe(_note: String) -> void:
	_animer(1.0, 0.0)
	_impact = float(reglages["delai_impact_s"])


func _toucher(note: String) -> void:
	_son("coupe_bois" if note == "froide" else "blocage", _enclume)
	_etincelles(ETINCELLES[note])


func _etincelles(nombre: int) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(1.0, 0.62, 0.2)
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var grain := QuadMesh.new()
	grain.size = Vector2(0.025, 0.025)
	grain.material = matiere
	var gerbe := CPUParticles3D.new()
	gerbe.mesh = grain
	gerbe.amount = nombre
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
	gerbe.global_position = _enclume + Vector3.UP * HAUTEUR_ENCLUME


## Le fer refroidit. Avant le premier coup, rien n'est perdu ; après, c'est raté.
func interrompre() -> void:
	if not au_travail():
		return
	if geste.notes.is_empty():
		_ranger()
	else:
		_finir(false)


func _finir(reussie: bool) -> void:
	var une := _recette
	var notes := ", ".join(geste.notes)
	var parfaite: bool = reussie and geste.tout_parfait()
	var place := _place
	_ranger()
	var debug := get_node("/root/Debug")
	# Une matière rare (une seule moelle) n'est jamais perdue sur un raté.
	for id: String in une["matieres"]:
		var prix := int(une["matieres"][id])
		if parfaite:
			prix = ceili(prix * (1.0 - float(reglages["part_rendue_si_parfait"])))
		elif not reussie:
			prix = floori(prix * float(reglages["part_perdue_si_rate"]))
		_payer(id, mini(prix, _donnees.inventaire.compter(id)))
	if not reussie:
		debug.noter("metier", "forge ratée : %s (%s), coups %s" % [_piece, place, notes])
		_messages.message("Raté : la moitié des matières est perdue", RATE)
		return
	var neuve := apres(_piece, une)
	_changer(place, neuve)
	debug.noter("metier", "forgé : %s devient %s (%s), coups %s%s" % [_piece, neuve, place, notes,
		", moitié des matières rendue" if parfaite else ""])
	var rarete := Catalogue.obtenir_rarete(une["vers"])
	_messages.message("Forgé : %s (%s)" % [Butin.nom(neuve), str(rarete["nom"]).to_lower()], Color(rarete["couleur"]))
	if parfaite:
		_messages.message("Sans une faute : la moitié des matières rendue", DORE)
	_son("butin", _enclume)
	_annoncer_le_rang(Metiers.gagner(self, metier, int(une["points"])))
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _payer(id: String, nombre: int) -> void:
	if nombre > 0:
		_donnees.inventaire.retirer(id, nombre)
		get_node("/root/Debug").noter_objet("forgé avec", id, nombre)


# La même pièce sous une autre clé : elle garde sa protection, et son numéro là où
# exemplaires.gd sait le suivre.
func _changer(place: String, neuve: String) -> void:
	_donnees.personnage.equipement.equiper_objet(place, neuve)
	if _donnees.inventaire.est_protege(_piece):
		_donnees.inventaire.proteger(neuve)
	var registre := get_node("/root/Exemplaires")
	if registre.has_method("transformer"):
		registre.transformer(_piece, neuve, PORTE + place, "forgé", Butin.nom(neuve))
	else:
		get_node("/root/Debug").noter_objet("forgé", neuve, 1, "à la place de " + _piece)
