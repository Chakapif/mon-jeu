extends Node3D
## =============================================================================
## exposition.gd — Ce qu'on regarde dans l'arène : un sujet à la fois, côte à côte
## =============================================================================
## Enfant d'arene.gd, à son centre, l'entrée vers +Z. Le montreur dit quel sujet montrer
## (fenetre_montreur.gd). Le suivant n'arrive qu'une fois le précédent effacé, avec ses
## images. Les modèles de la galerie se chargent dans un fil à part, le jeu continue.
## Rien n'est gardé ici : la liste et les choix sont ceux de la galerie locale (liaison.gd).
## Un sujet sans modèle n'est pas montré. L'avant/après (comparer.gd) : les deux côte à
## côte, sur la même ligne, le même geste, le héros entre eux ; galerie éteinte, on regarde
## sans choisir.
## Un clic droit sur un modèle ouvre le panneau : gestes, vue, lumière, choix (panneau.gd).
## Dans une vue de près, la souris la guide comme dans le jeu : un clic tenu tourne autour du
## modèle et monte ou descend, la molette approche ; le clic bref ouvre toujours le panneau.
## Réglages : data/galerie.json. Journal : [galerie], une ligne par sujet et par choix.

signal sujet_montre(id: String)   # tout est posé
signal sujets_lus

const Montrer := preload("res://scripts/montrer.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Liaison := preload("res://scripts/galerie/liaison.gd")
const ModeleBrut := preload("res://scripts/galerie/modele_brut.gd")
const Etal := preload("res://scripts/galerie/etal.gd")
const Panneau := preload("res://scripts/galerie/panneau.gd")
const Comparer := preload("res://scripts/galerie/comparer.gd")
const BASE_DU_PAQUET := "res://modeles_a_noter/"  # ses modèles partagent leurs images, rangées là
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const ListeATester := preload("res://scripts/liste_a_tester.gd")
const ETEINTE := "La galerie ne répond pas : les modèles à choisir ne sont pas là. Ceux du jeu, si, et l'avant/après, sans choix."
const GARDE := "Pas enregistré : la galerie ne répond pas. Gardé, il repartira quand elle répondra."
const REPONSES := {"prends": "je prends", "peut-etre": "peut-être", "aucun": "aucun, cherche encore"}
const VIGNETTES := "res://assets/interface/montreur/%s.webp"
const DU_JEU := "jeu"        # la lumière de la carte, sans rien y changer
const DU_HEROS := "heros"    # la vue du jeu
const A_COTE := "cote"       # le modèle, et le héros debout à côté

var reglages: Dictionary
var sujets: Array = []       # ceux du jeu (« vitrines », montrer.json), puis ceux de la galerie
var rang := -1
var etals: Array = []
var examine := -1            # rang de celui qu'on regarde
var tourne := false
var lumiere := DU_JEU
var vue := DU_HEROS          # celle qu'il a choisie : elle reste quand on change de sujet
var manque := ""             # pourquoi les sujets de la galerie ne sont pas là
var liaison: Liaison

var _panneau: Panneau
var _camera: Camera3D        # pour voir de près ; éteinte, c'est celle du héros
var _feux: Array[OmniLight3D] = []
var _tour := 0               # change à chaque sujet : un chargement en retard se jette
var _fils: Array[Thread] = []
var _envoi := false          # un choix est en route
var _soleil := {}            # le soleil de la carte, tel qu'on l'a trouvé
var _orbite := {}            # la vue de près guidée à la souris : centre, distance, angles


func _init(les_reglages: Dictionary) -> void:
	reglages = les_reglages
	name = "Exposition"


func _ready() -> void:
	for i in 2:
		var feu := OmniLight3D.new()
		feu.light_color = Color("#ff9a4a")
		feu.omni_range = 18.0
		feu.shadow_enabled = true
		feu.visible = false
		add_child(feu)
		_feux.append(feu)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	add_child(_camera)
	liaison = Liaison.new()
	add_child(liaison)
	_panneau = Panneau.new(reglages)
	add_child(_panneau)
	_brancher()


func _brancher() -> void:
	_panneau.sujet_demande.connect(func(pas: int) -> void: montrer(rang + pas))
	_panneau.candidat_demande.connect(examiner)
	_panneau.reponse_donnee.connect(repondre)
	_panneau.commentaire_donne.connect(commenter)
	_panneau.vue_demandee.connect(voir)
	_panneau.place_demandee.connect(voir.bind(A_COTE))
	_panneau.tour_demande.connect(func(oui: bool) -> void:
		tourne = oui
		_noter("tourner : %s" % ("oui" if oui else "non")))
	_panneau.quart_demande.connect(func() -> void:
		_noter("un quart de tour")
		for etal: Etal in etals:
			etal.pivot.rotation.y += PI / 2.0)
	_panneau.geste_demande.connect(faire_le_geste)
	_panneau.attaque_demandee.connect(attaquer)
	_panneau.lumiere_demandee.connect(eclairer)
	_panneau.fermeture_demandee.connect(fermer_le_panneau)


## Le héros sort : la vue, la lumière et l'écran redeviennent ceux du jeu. Les modèles
## restent, on les voit de l'entrée, jusqu'à ce qu'il soit loin (arene.gd).
func sortir() -> void:
	fermer_le_panneau()
	eclairer(DU_JEU)


func fermer_le_panneau() -> void:
	voir(DU_HEROS)
	_panneau.fermer()


func occupee() -> bool:
	return not etals.is_empty()


func vider() -> void:
	_vider()
	voir(DU_HEROS)
	rang = -1
	_panneau.fermer()


func _exit_tree() -> void:
	eclairer(DU_JEU)
	_tour += 1
	for fil in _fils:  # un fil se finit toujours, et ce qu'il a fait ne reste pas
		var modele = fil.wait_to_finish()
		if modele != null:
			modele.free()
	_fils.clear()


# --- Les sujets ---------------------------------------------------------------------------

## Relit la galerie. Ceux du jeu sont là même si elle est éteinte. Chez les joueurs, elle n'existe
## pas : seulement ce que l'histoire leur a fait voir (joueurs.json, « montreur »), sans rien demander
## au réseau.
func relire() -> void:
	if VersionJoueurs.actif():
		var devant: String = sujets[rang]["id"] if rang >= 0 else ""
		_ranger([])
		if devant != "":
			_reprendre(devant)
		sujets_lus.emit()
		return
	if not Liaison.attente().is_empty():
		var partis: Array = await liaison.renvoyer()
		for parti: Dictionary in partis:
			_noter("choix gardé, parti : %s" % parti["sujet"])
			if parti.get("vu", {}).get("version") == Comparer.VERSION:
				Comparer.retenir(parti)
		if not Liaison.attente().is_empty():
			_noter("%d choix gardés attendent encore la galerie" % Liaison.attente().size())
	var lus = await liaison.sujets()
	manque = ETEINTE if lus == null else ""
	if lus == null:
		_noter("la galerie ne répond pas")
	var montre: String = sujets[rang]["id"] if rang >= 0 else ""
	_ranger(lus if lus != null else [])
	if montre != "":
		_reprendre(montre)
	sujets_lus.emit()


# Ce que le jeu a déjà, à regarder sans rien choisir : les « vitrines » des réglages, puis
# chaque modèle de montrer.json.
func _du_jeu() -> Array:
	var quetes: GestionnaireQuetes = get_node("/root/Joueur").quetes
	var faits: Array = [] if VersionJoueurs.actif() else reglages["vitrines"].map(func(vitrine: Dictionary) -> Dictionary:
		return _vitrine(vitrine["id"], vitrine["titre"], vitrine.get("theme", ""), vitrine["groupe"], vitrine["montrer"]))
	for fiche: Dictionary in Montrer.donnees()["modeles"]:
		if fiche.get("cache", false):  # pas encore prêt à être montré ; /montrer le pose quand même
			continue
		if not VersionJoueurs.montreur_montre(fiche["id"], quetes):
			continue
		var nom: String = fiche["nom"]
		faits.append(_vitrine("jeu-" + fiche["id"], nom.left(1).to_upper() + nom.substr(1), fiche.get("theme", ""),
			fiche["groupe"], [fiche["id"]]))
	return faits


func _vitrine(id: String, titre: String, theme: String, groupe: String, ids: Array) -> Dictionary:
	var candidats := []
	for i in ids.size():
		candidats.append({"numero": str(i + 1), "nom": Montrer.trouver(ids[i])["nom"], "jeu": ids[i],
			"explication": "" if VersionJoueurs.actif() else "Il est déjà dans le jeu.", "fiche": [], "auteur": "", "licence": "",
			"reponse": null, "commentaire": ""})
	return {"id": id, "titre": titre, "theme": theme, "groupe": groupe, "vitrine": true, "complet": true, "aucun": false,
		"image": VIGNETTES % Montrer.trouver(ids[0]).get("vignette", ids[0]), "question": "Tourne autour, et fais jouer ses gestes." if VersionJoueurs.actif() else "Rien à choisir : tourne autour, et fais jouer les gestes.",
		"candidats": candidats}


# Un sujet mal formé, ou sans aucun modèle, est passé : la page web, elle, le montre toujours.
func _ranger(lus: Array) -> void:
	var bons := lus.filter(func(sujet: Variant) -> bool:
		return sujet is Dictionary and sujet.has_all(["id", "titre", "question", "complet", "aucun", "candidats"]) \
			and _a_un_modele(sujet))
	sujets = _du_jeu() + bons + ([] if VersionJoueurs.actif() else Comparer.sujets())


static func _a_un_modele(sujet: Dictionary) -> bool:
	return sujet["candidats"] is Array and sujet["candidats"].any(func(fiche: Variant) -> bool:
		return fiche is Dictionary and fiche.get("modele") is Dictionary)


func _sujet(id: String) -> Dictionary:
	for sujet: Dictionary in sujets:
		if sujet["id"] == id:
			return sujet
	return {}


func _candidat(sujet: Dictionary, numero: String) -> Dictionary:
	for fiche: Dictionary in sujet.get("candidats", []):
		if fiche["numero"] == numero:
			return fiche
	return {}


## Montre le sujet de ce nom. Faux s'il n'y est pas.
func montrer_sujet(id: String) -> bool:
	var sujet := _sujet(id)
	if sujet.is_empty():
		return false
	montrer(sujets.find(sujet))
	return true


## Montre le sujet n° [param voulu] ; après le dernier, le premier.
func montrer(voulu: int) -> void:
	if sujets.is_empty():
		return
	_vider()
	rang = posmod(voulu, sujets.size())
	var tour := _tour
	var sujet: Dictionary = sujets[rang]
	var debut := Time.get_ticks_msec()
	var avant := _images_mo()
	for fiche: Dictionary in sujet["candidats"]:
		var etal := Etal.new(fiche)
		if sujet.has("comparer"):
			etal.vide = maxf(etal.vide, float(Comparer.donnees().get("ecart_m", 0.0)))
		etal.clique.connect(regarder.bind(etals.size()))
		etals.append(etal)
		add_child(etal)
	_aligner()
	_montrer_au_panneau()
	var manquants: Array[String] = []
	for i in etals.size():
		_panneau.dire("Je pose le n° %s…" % etals[i].candidat["numero"])
		var venu := await _remplir(etals[i], tour)
		if tour != _tour:
			return  # un autre sujet a pris la place : ces étals n'existent plus
		if not venu:
			manquants.append("n° %s, %s" % [etals[i].candidat["numero"], etals[i].candidat["nom"]])
	examiner(0)
	await get_tree().process_frame
	if tour != _tour:
		return
	_panneau.dire("" if manquants.is_empty() else "Pas pu être montré en vrai : %s." % " ; ".join(manquants))
	_noter("sujet %s : %d candidats, %d absents, posé en %.1f s, %.0f Mo d'images sur la carte graphique" % [
		sujet["id"], etals.size(), manquants.size(), (Time.get_ticks_msec() - debut) / 1000.0, _images_mo() - avant])
	sujet_montre.emit(sujet["id"])


# Le modèle. Faux s'il n'est pas venu.
func _remplir(etal: Etal, tour: int) -> bool:
	var fiche := etal.candidat
	if fiche.has("cote"):
		return await _poser_un_cote(etal, tour)
	if fiche.has("jeu"):
		return etal.poser_du_jeu()
	if not fiche.get("modele") is Dictionary:
		return false
	var octets := await liaison.fichier(fiche["modele"]["src"])
	if tour != _tour:
		return false
	var modele := await _charger(octets, int(reglages["image_max_px"]))
	if tour != _tour:
		if modele != null:
			modele.free()
		return false
	if modele == null:
		_noter("modèle absent ou abîmé : %s, n° %s (%d octets)" % [sujets[rang]["id"], fiche["numero"], octets.size()])
		return false
	etal.poser_le_modele(modele, reglages["mouvements"])
	return true


# Un côté d'un avant/après : son GLB d'abord, s'il en a un, puis le reste.
func _poser_un_cote(etal: Etal, tour: int) -> bool:
	var chemin := Comparer.fichier(etal.candidat["cote"])
	var charge: Node3D = null
	if chemin != "":
		charge = await _charger_le_fichier(chemin)
		if tour != _tour:
			if charge != null:
				charge.free()
			return false
		if charge == null:
			_noter("modèle absent ou abîmé : %s, n° %s, %s" % [sujets[rang]["id"], etal.candidat["numero"], chemin])
			return false
	var pose := etal.poser_un_cote(charge)
	var cote: Dictionary = etal.candidat["cote"]
	_noter("avant/après %s, n° %s : %s%s, %s, %.2f m de haut, %.2f m de large" % [sujets[rang]["id"], etal.candidat["numero"],
		chemin if chemin != "" else JSON.stringify(Comparer.fiche_montrer(cote)).left(80), " tenu en main" if cote.get("tenu", false) else "",
		"posé" if pose else "pas posé", etal.taille, etal.largeur])
	return pose


func _charger_le_fichier(chemin: String) -> Node3D:
	return await charger_un_fichier(chemin, int(Comparer.donnees().get("image_max_px", 0)))


## Importé : par Godot, dans un fil à part. Sinon lu tel quel, ses images à [param cote_max] points au plus
## (0 : telles quelles, moins de 0 : sans y toucher). Null s'il manque ou s'il est abîmé.
func charger_un_fichier(chemin: String, cote_max: int) -> Node3D:
	if not ResourceLoader.exists(chemin):
		return await _charger(FileAccess.get_file_as_bytes(chemin) if FileAccess.file_exists(chemin) else PackedByteArray(), cote_max,
			BASE_DU_PAQUET if chemin.begins_with(BASE_DU_PAQUET) else "")
	if ResourceLoader.load_threaded_request(chemin) != OK:
		return null
	while ResourceLoader.load_threaded_get_status(chemin) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var scene := ResourceLoader.load_threaded_get(chemin) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


func _charger(octets: PackedByteArray, cote_max: int, base := "") -> Node3D:
	var fil := Thread.new()
	if fil.start(ModeleBrut.charger.bind(octets, cote_max, base)) != OK:
		return null
	_fils.append(fil)
	while fil.is_alive():
		await get_tree().process_frame
	_fils.erase(fil)
	return fil.wait_to_finish()


# La vue ne bouge pas : le sujet suivant se pose devant elle.
func _vider() -> void:
	_tour += 1
	for etal: Etal in etals:
		etal.free()
	etals.clear()
	examine = -1


# Côte à côte, au milieu. Celui qu'on examine fait un pas en avant, sauf dans un avant/après :
# les deux restent sur la même ligne.
func _aligner() -> void:
	var places := []  # le milieu de chacun
	var total := 0.0
	for i in etals.size():
		if i > 0:
			total += maxf(float(reglages["ecart_m"]), maxf(etals[i - 1].vide, etals[i].vide))
		places.append(total + etals[i].largeur / 2.0)
		total += etals[i].largeur
	# Un rang très large se met au milieu, là où l'arène l'est le plus.
	var fond := float(reglages["rang_z_m"]) if total < float(reglages["arene"]["rayon_m"]) else 0.0
	for i in etals.size():
		etals[i].position = Vector3(places[i] - total / 2.0, 0.0,
			fond + (float(reglages["un_pas_m"]) if i == examine and not _compare() else 0.0))
	for i in 2:
		_feux[i].position = Vector3((total / 2.0 + 1.8) * (i * 2.0 - 1.0), 1.9, fond + 2.2)


# --- Regarder -----------------------------------------------------------------------------

## Un clic droit sur un modèle : le panneau s'ouvre sur lui.
func regarder(lequel: int) -> void:
	examiner(lequel)
	_panneau.ouvrir()


func examiner(lequel: int) -> void:
	if lequel < 0 or lequel >= etals.size():
		return
	examine = lequel
	_aligner()
	_cadrer()
	_montrer_au_panneau()


## « heros » : la vue du jeu ; « entier » : de face, en pied ; « pres » : le visage, ou le
## milieu d'une chose ; « cote » : en pied, le héros debout à côté. Elle vaut pour les sujets
## suivants, jusqu'à ce qu'il en choisisse une autre, marche ou ferme le panneau.
func voir(voulue: String) -> void:
	if voulue != vue:
		_noter("vue : %s" % voulue)
	vue = voulue
	_cadrer()


func _cadrer() -> void:
	if vue == DU_HEROS:
		if _camera != null and _camera.current and _camera_du_heros() != null:
			_camera_du_heros().make_current()
		return
	if examine < 0 or _heros() == null:
		return
	if vue == A_COTE:
		_poser_le_heros_a_cote()
	if vue != "pres" and _compare():
		_cadrer_les_deux()
		return
	var etal: Etal = etals[examine]
	var vise := 0.5
	var recul := 1.75
	if vue == "pres":
		vise = 0.9 if etal.est_un_corps() else 0.4
		recul = 0.55
	var point := etal.position + Vector3.UP * etal.taille * vise
	# Un dragon est plus long que haut : on part de devant son museau.
	var long := etal.largeur / 2.0 if etal.largeur > etal.taille else 0.0
	var ou := point + Vector3(0.0, 0.0, etal.taille * recul + long)
	if vue == A_COTE:  # un peu de côté et de plus loin : les deux tiennent entre les panneaux
		ou += Vector3(etal.largeur / 4.0 + 0.35, 0.0, maxf(etal.taille, 2.0) * 0.7)
	_allumer(ou, ou.z - point.z, etal.position.y)


# De face, tous les deux en entier, et le héros entre eux.
func _cadrer_les_deux() -> void:
	var gauche: float = etals[0].position.x - etals[0].largeur / 2.0
	var droite: float = etals[-1].position.x + etals[-1].largeur / 2.0
	var haut := 0.0
	var epais := 0.0
	for etal: Etal in etals:
		haut = maxf(haut, etal.taille)
		epais = maxf(epais, etal.largeur)
	var ecran := get_viewport().get_visible_rect().size
	var demi_haut := deg_to_rad(_camera.fov) / 2.0
	var demi_large := atan(tan(demi_haut) * ecran.x / maxf(ecran.y, 1.0))
	var recul := 1.15 * maxf((droite - gauche) / 2.0 / tan(demi_large), haut / 2.0 / tan(demi_haut)) + epais / 2.0
	_allumer(Vector3((gauche + droite) / 2.0, haut / 2.0, etals[0].position.z + recul), recul, etals[0].position.y)


# La vue de près, en [param ou], regarde droit devant elle, vers -Z, à [param recul] m de ce
# qu'elle montre : c'est autour de ce point que la souris la fait tourner.
func _allumer(ou: Vector3, recul: float, sol: float) -> void:
	_orbite = {"centre": ou + Vector3.FORWARD * recul, "recul": recul, "depart": recul, "sol": sol,
		"lacet": 0.0, "hauteur": 0.0, "note": false, "molette": false}
	_placer_l_orbite()
	_camera.environment = _camera_du_heros().environment
	_camera.make_current()
	_heros().camera_rig.guide = guider


## La souris, tenue ou en molette, guide la vue de près (camera_rig.gd). Faux quand c'est la
## vue du jeu : le héros tourne comme d'habitude.
func guider(lacet: float, tangage: float, crans: int) -> bool:
	if not _camera.current or _orbite.is_empty():
		return false
	_orbite["lacet"] += lacet
	_orbite["hauteur"] -= tangage  # la souris monte : la caméra descend et regarde plus haut
	if crans != 0:
		_orbite["recul"] = clampf(_orbite["recul"] * pow(float(reglages["orbite_pas"]), crans),
			minf(float(reglages["orbite_proche_m"]), _orbite["depart"]), _orbite["depart"] * float(reglages["orbite_loin"]))
	_placer_l_orbite()
	if not _orbite["note"] and (lacet != 0.0 or tangage != 0.0):
		_orbite["note"] = true
		_noter("vue guidée à la souris : elle tourne autour de lui")
	if crans != 0 and not _orbite["molette"]:
		_orbite["molette"] = true
		_noter("vue %s à la molette, à %.1f m" % ["approchée" if crans < 0 else "éloignée", _orbite["recul"]])
	return true


# Jamais sous le sol, ni à la verticale : elle s'y retournerait.
func _placer_l_orbite() -> void:
	var centre: Vector3 = _orbite["centre"]
	var recul: float = _orbite["recul"]
	var bas := asin(clampf((_orbite["sol"] + 0.2 - centre.y) / recul, -1.0, 1.0))
	_orbite["hauteur"] = clampf(_orbite["hauteur"], maxf(bas, deg_to_rad(-80.0)), deg_to_rad(80.0))
	var hauteur: float = _orbite["hauteur"]
	var lacet: float = _orbite["lacet"]
	_camera.position = centre + Vector3(sin(lacet) * cos(hauteur), sin(hauteur), cos(lacet) * cos(hauteur)) * recul
	_camera.basis = Basis.looking_at(centre - _camera.position)


# Debout à droite de celui qu'on examine, tourné comme lui : on compare. Dans un avant/après,
# entre les deux.
func _poser_le_heros_a_cote() -> void:
	var etal: Etal = etals[examine]
	var ou := etal.position + Vector3(etal.largeur / 2.0 + 0.7, 0.05, 0.0)
	if _compare():
		ou.x = (etals[0].position.x + etals[0].largeur / 2.0 + etals[1].position.x - etals[1].largeur / 2.0) / 2.0
	OutilsJoueur.poser(_heros(), global_transform * Transform3D(Basis(Vector3.UP, PI), ou))


func _compare() -> bool:
	return rang >= 0 and rang < sujets.size() and sujets[rang].has("comparer") and etals.size() == 2


## Un geste pour celui qu'on examine ; dans un avant/après, l'autre fait le même.
func faire_le_geste(geste: String, en_boucle: bool) -> void:
	if examine < 0:
		return
	etals[examine].jouer(geste, en_boucle)
	if not _compare():
		_noter("geste %s, n° %s : %s%s" % [sujets[rang]["id"], etals[examine].candidat["numero"], geste, " en boucle" if en_boucle else ""])
		return
	var autre: Etal = etals[1 - examine]
	var sien := Comparer.meme_geste(geste, autre.gestes(), reglages)
	if sien != "":
		autre.jouer(sien, en_boucle)
	_noter("geste %s, n° %s : %s%s ; l'autre : %s" % [sujets[rang]["id"], etals[examine].candidat["numero"], geste,
		" en boucle" if en_boucle else "", sien if sien != "" else "il ne l'a pas"])


## « jeu » : la lumière de la carte. Les autres ne touchent qu'au soleil de la carte et au
## ciel que voit la caméra du héros ; tout est remis quand il sort.
func eclairer(nom: String) -> void:
	var soleil := _heros().get_parent().get_node_or_null("Sun") as DirectionalLight3D if _heros() != null else null
	if nom == lumiere or soleil == null:
		return
	if lumiere == DU_JEU:
		_soleil = {"light_color": soleil.light_color, "light_energy": soleil.light_energy,
			"global_transform": soleil.global_transform}
	lumiere = nom
	_noter("lumière : %s" % nom)
	var fiche: Dictionary = reglages["lumieres"][nom]
	for feu in _feux:
		feu.light_energy = fiche.get("feux", 0.0)
		feu.visible = feu.light_energy > 0.0
	if nom == DU_JEU:
		for reglage: String in _soleil:
			soleil.set(reglage, _soleil[reglage])
	else:
		soleil.light_color = Color(fiche["soleil"])
		soleil.light_energy = fiche["force"]
		soleil.global_basis = global_basis * Basis.from_euler(
			Vector3(-deg_to_rad(fiche["hauteur_deg"]), deg_to_rad(fiche["cote_deg"]), 0.0))
	var ciel := _ciel(fiche) if nom != DU_JEU else null
	_camera_du_heros().environment = ciel
	_camera.environment = ciel
	_panneau.lumiere_en_place(nom)


# Celui de la carte, avec un autre fond et une autre lumière d'ambiance.
func _ciel(fiche: Dictionary) -> Environment:
	var de_la_carte := get_world_3d().environment
	var air := de_la_carte.duplicate() as Environment if de_la_carte != null else Environment.new()
	var voute := ProceduralSkyMaterial.new()
	voute.sky_top_color = Color(fiche["haut"])
	voute.sky_horizon_color = Color(fiche["horizon"])
	voute.ground_horizon_color = Color(fiche["horizon"])
	voute.ground_bottom_color = Color(fiche["haut"])
	air.background_mode = Environment.BG_SKY
	air.sky = Sky.new()
	air.sky.sky_material = voute
	air.sky.radiance_size = Sky.RADIANCE_SIZE_64
	air.fog_light_color = Color(fiche["horizon"])  # sinon la brume du jour éclaire la nuit
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(fiche["ambiante"])
	air.ambient_light_energy = fiche["ambiante_force"]
	return air


func _process(delta: float) -> void:
	if tourne:
		for etal: Etal in etals:
			etal.pivot.rotate_y(delta * TAU / float(reglages["tour_s"]))
	# Marcher rend la vue du jeu.
	if _camera.current and _heros() != null and Vector2(_heros().velocity.x, _heros().velocity.z).length() > 0.5:
		voir(DU_HEROS)


func _heros() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("joueur") as CharacterBody3D


func _camera_du_heros() -> Camera3D:
	var heros := _heros()
	return heros.camera_rig.spring_arm.get_node("Camera3D") if heros != null else null


# --- Choisir ------------------------------------------------------------------------------

## « prends » ou « peut-etre » pour celui qu'on examine, « aucun » pour tout le sujet.
func repondre(reponse: String) -> void:
	if not _choix_ouvert():
		return
	var id: String = sujets[rang]["id"]
	var numero: String = etals[examine].candidat["numero"]
	await _attendre_l_envoi()
	var sujet := _sujet(id)
	var fiche := _candidat(sujet, numero)
	if fiche.is_empty():
		return
	if (sujet["aucun"] if reponse == "aucun" else fiche["reponse"] == reponse):
		_panneau.dire("C'est déjà ta réponse.")
		return
	if await _envoyer({"sujet": id, "candidat": null if reponse == "aucun" else numero, "reponse": reponse}):
		_panneau.dire("Enregistré : %s." % REPONSES[reponse])
		_noter("choix %s : %s, %s" % [id, "tout le sujet" if reponse == "aucun" else "n° %s, %s" % [numero, fiche["nom"]],
			REPONSES[reponse]])


func commenter(texte: String) -> void:
	if not _choix_ouvert():
		return
	var id: String = sujets[rang]["id"]
	var numero: String = etals[examine].candidat["numero"]
	await _attendre_l_envoi()
	if await _envoyer({"sujet": id, "candidat": numero, "reponse": "commentaire", "texte": texte}):
		_panneau.dire("Commentaire enregistré.")
		_noter("commentaire %s : n° %s, %d caractères" % [id, numero, texte.length()])


# Galerie éteinte, on regarde sans choisir.
func _choix_ouvert() -> bool:
	return examine >= 0 and not sujets[rang].has("vitrine") and manque == ""


# Un clic à la fois : deux clics de suite sur « Je prends » n'écrivent qu'une ligne.
func _attendre_l_envoi() -> void:
	while _envoi:
		await get_tree().process_frame


# La galerie répond par sa liste à jour : ce qu'on montre est ce qu'elle a écrit.
func _envoyer(reponse: Dictionary) -> bool:
	var compare: bool = _sujet(reponse["sujet"]).has("comparer")
	if compare:
		reponse["vu"] = Comparer.vu(_sujet(reponse["sujet"]))
	_envoi = true
	var recu := await liaison.repondre(reponse)
	_envoi = false
	if recu.has("erreur"):
		_panneau.dire(GARDE if recu.has("garde") else "Pas enregistré : %s." % recu["erreur"])
		_noter("choix %s, %s : %s" % ["gardé" if recu.has("garde") else "refusé", reponse["sujet"], recu["erreur"]])
		return false
	if compare:
		Comparer.retenir(reponse)
	var montre: String = sujets[rang]["id"] if rang >= 0 else ""
	_ranger(recu["sujets"])
	_reprendre(montre)
	return true


# Après une nouvelle liste : le sujet montré reprend ses fiches, ou s'en va s'il n'y est plus
# (retiré de la galerie, galerie éteinte, ou l'arène a été vidée entre-temps).
func _reprendre(montre: String) -> void:
	var sujet := _sujet(montre)
	if sujet.is_empty():
		vider()
		return
	rang = sujets.find(sujet)
	for etal: Etal in etals:
		if not etal.candidat.has("jeu"):
			var credits := [etal.candidat["auteur"], etal.candidat["licence"]]
			etal.candidat = _candidat(sujet, etal.candidat["numero"])
			if etal.candidat.has("cote"):  # trouvés en le posant
				etal.candidat["auteur"] = credits[0]
				etal.candidat["licence"] = credits[1]
	_montrer_au_panneau()


func _montrer_au_panneau() -> void:
	_panneau.montrer(sujets[rang], examine, etals, manque == "")
	_panneau.montrer_les_attaques(attaques())


# --- Ses attaques -------------------------------------------------------------------------

## Les attaques de celui qu'on examine, prises aux boutons « À tester » qui les jouent en
## boucle (« attaques » de montrer.json) : [{"texte", "commande"}]. Rien s'il n'en a pas.
func attaques() -> Array:
	if VersionJoueurs.actif():  # des commandes d'essai
		return []
	if rang < 0 or examine < 0 or examine >= etals.size() or not sujets[rang].has("vitrine"):
		return []
	var debut: String = Montrer.trouver(str(etals[examine].candidat.get("jeu", ""))).get("attaques", "")
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(ListeATester.livree)) if debut != "" else null
	if not lu is Dictionary:
		return []
	var faites := []
	var vues := {}
	for liste: Dictionary in lu.get("listes", {}).values():
		for ligne: Dictionary in liste.get("lignes", []):
			var commande := str(ligne.get("commande", ""))
			if commande.begins_with(debut) and not vues.has(commande):
				vues[commande] = true
				var texte := str(ligne.get("texte", commande))
				texte = texte.get_slice(":", 1).strip_edges() if ":" in texte else texte
				faites.append({"texte": texte.left(1).to_upper() + texte.substr(1), "commande": commande})
	return faites


## Un clic sur l'une : le même bouton que dans « À tester », par le même registre
## (commandes_terminal.gd). Le héros revient ici quand l'essai finit (/phase 0).
func attaquer(commande: String) -> String:
	_noter("attaque en boucle : %s" % commande)
	fermer_le_panneau()
	var dit := Commandes.executer(commande)
	_noter("attaque en boucle : %s" % dit)
	var heros := _heros()
	if heros != null and heros.has_node("Ciblage"):
		heros.get_node("Ciblage").message(dit)
	return dit


# --- Le journal ---------------------------------------------------------------------------

func _images_mo() -> float:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("galerie", texte)
