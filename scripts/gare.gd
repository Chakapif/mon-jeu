extends Node3D
## =============================================================================
## gare.gd — La gare au sud du château : la porte, le quai, la voie et le train
## =============================================================================
## Système « gare ». Le train mène d'une carte à l'autre. Destinations, tracé de la voie,
## quai et modèles sont dans gare.json, chaque carte avec ses différences.
##
## Le chauffeur (PNJ "chauffeur") ouvre la fenêtre du départ (fenetre_train.gd), qui
## prévient avant de partir. Puis : le héros est tenu dans le wagon, le train roule,
## entre dans la galerie, sa porte se referme, et voyage.gd change de carte derrière.
## À l'arrivée, voyage.gd appelle accueillir() puis entrer_en_gare() sur la gare de
## l'autre carte.
##
## Deux sortes de voie (voie.gd). La distance y monte toujours au départ, vers la galerie.
## - Impasse : il arrive la locomotive devant, puis repart en reculant. Espace en route :
##   il revient au quai.
## - Boucle : il ne recule jamais. Espace en route : il freine, le héros descend, et il
##   finit son tour à vide.
##
## À bord, le héros est intouchable. La partie s'écrit comme s'il était au quai de
## départ ; à l'arrivée, à son ancienne place tant qu'il n'est pas descendu (méta
## « position_a_ecrire », sauvegarde.gd). Tout cela est porté par le nœud Player : rien
## n'en reste quand la carte change.

const Tunnel := preload("res://scripts/tunnel.gd")
const Train := preload("res://scripts/train.gd")
const Voyage := preload("res://scripts/voyage.gd")
const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Arche := preload("res://scripts/arche_chateau.gd")
const ChateauCassable := preload("res://scripts/chateau_cassable.gd")
const FenetreTrain := preload("res://scripts/fenetre_train.gd")
const Voie := preload("res://scripts/voie.gd")
const VueDeLoin := preload("res://scripts/vue_de_loin.gd")
const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")
const Calques := preload("res://scripts/calques.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const PNJ_AMICAL := preload("res://scenes/pnj_amical.tscn")
const GROUPE := &"gare"
const SYSTEME := "gare"
const A_BORD := &"position_a_ecrire"

## La porte du château d'où l'on sort vers le quai (chateau_cassable.json).
const PORTE := "PorteDroite"
## La galerie, au même endroit partout.
const X_GALERIE := 104.5
const ENTREE := 158.0      # z : sa porte
const FOND := 197.0
const GALERIE := FOND - ENTREE
const DANS_LA_MONTAGNE := 20.0
const MARCHES := 5
const PROFONDEUR_MARCHE := 0.5
const A_COTE := 3.2        # m, du milieu du wagon à celui qui en descend en route

## RETOUR : au quai, en reculant (impasse). FREINAGE : le voyageur a demandé à descendre ;
## A_VIDE : le train finit son tour sans lui (boucle).
enum Etat { A_QUAI, DEPART, RETOUR, FREINAGE, A_VIDE, TUNNEL, ATTENTE, ARRIVEE }

## Ce que le joueur doit lire (main.gd l'affiche).
signal message(texte: String)

var etat := Etat.A_QUAI
var train: Train
var chauffeur: Node3D
var fenetre: FenetreTrain
var reglages: Dictionary
var boucle := false
## Où l'on descend du train, et où il s'arrête (le milieu du train, le long de la voie).
var descente := Vector3.ZERO
var au_quai := 0.0

var _voie: Curve3D
var _longueur := 0.0
var _haut := 0.0  # le dessus du quai
var _milieu := 0.0
var _vitesse := 0.0
var _passager: CharacterBody3D
var _cap := 0.0  # celui du wagon, à l'image d'avant
var _avant := {}
var _battants: Array[Node3D] = []
var _barriere: CollisionShape3D
var _cadres: Node3D  # ce qui éclaire et borde la galerie : caché quand elle est fermée
var _ouverte := false
var _porte: Tween
var _dernier_coup := -INF  # secondes de jeu
var _temps := 0.0
var _pv := 0
var _destination := {}


## Appelé par main.gd, avant ce qui lit les murs du château.
static func poser(carte: Node3D) -> void:
	var gare := new()
	gare.name = "Gare"
	carte.add_child(gare)


func _ready() -> void:
	add_to_group(GROUPE)
	reglages = Catalogue.reglages_gare()
	if not Catalogue.systeme_actif(ChateauCassable.SYSTEME):
		_percer_le_mur()  # sinon, une vraie porte y est déjà
	var trace: Dictionary = reglages["trace"]
	_poser_la_voie(trace)
	_poser_le_quai(trace["quai"])
	_poser_la_galerie()
	train = Train.new(reglages["train"])
	train.name = "Train"
	add_child(train)
	_noter("train posé, %d voitures : %s" % [reglages["train"]["voitures"].size(), train.mecanique()])
	au_quai = float(trace["milieu_au_quai_m"]) if trace.has("milieu_au_quai_m") \
		else train.milieu_pour_le_wagon(float(trace["wagon_au_quai_m"]))
	_milieu = au_quai
	train.placer(_voie, _milieu)
	descente = Vector3(trace["descente"][0], _haut + 0.05, trace["descente"][1])
	chauffeur = PNJ_AMICAL.instantiate()
	chauffeur.name = "Chauffeur"
	chauffeur.id_pnj = "pnj_chauffeur"
	chauffeur.position = Vector3(trace["chauffeur"][0], _haut, trace["chauffeur"][1])
	chauffeur.rotation.y = deg_to_rad(float(trace["chauffeur_cap_deg"]))
	add_child(chauffeur)
	fenetre = FenetreTrain.new()
	add_child(fenetre)
	fenetre.choisie.connect(partir)
	var personnage: Personnage = get_node("/root/Joueur").personnage
	_pv = personnage.obtenir_pv()
	personnage.pv_change.connect(_sur_pv)


func _exit_tree() -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if personnage.pv_change.is_connected(_sur_pv):
		personnage.pv_change.disconnect(_sur_pv)


func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv < _pv:
		_dernier_coup = _temps
	_pv = pv


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("train", message)


# --- Le décor -----------------------------------------------------------------

# L'arche de la porte de droite, au même endroit, mais sans battants : toujours ouverte.
func _percer_le_mur() -> void:
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ChateauCassable.DONNEES))["portes"][PORTE]
	var pan := get_parent().get_node_or_null("Chateau/" + fiche["pan"]) as StaticBody3D
	if pan == null or (pan.get_meta(ChateauCassable.PORTE, {}) as Dictionary).has("arche_m"):
		return  # la Forteresse du Nord a déjà la sienne, ouverte par cour_chateau_nord.gd
	var x: float = fiche["arche_m"]
	var trou := Vector2(fiche["ouverture_m"][0], fiche["ouverture_m"][1])
	var vue: MeshInstance3D = pan.find_children("*", "MeshInstance3D", true, false)[0]
	var entier := vue.mesh
	vue.mesh = Decoupe.retirer(entier, [Arche.volume(x, trou, vue.global_transform.affine_inverse() * pan.global_transform)])
	for s in entier.get_surface_count():
		vue.set_surface_override_material(s, entier.surface_get_material(s))
	pan.add_child(Arche.construire(x, trou))
	# Le mur plein devient trois blocs : à gauche, à droite et au-dessus du passage.
	var plein: CollisionShape3D = pan.get_node("Collision")
	var mur: Vector3 = (plein.shape as BoxShape3D).size
	var gauche := x - trou.x / 2.0
	var droite := x + trou.x / 2.0
	plein.disabled = true
	for bloc: Array in [[-mur.x / 2.0, gauche, 0.0], [droite, mur.x / 2.0, 0.0], [gauche, droite, trou.y]]:
		_collision(pan, Vector3(bloc[1] - bloc[0], mur.y - bloc[2], mur.z),
			Transform3D(Basis.IDENTITY, Vector3((bloc[0] + bloc[1]) / 2.0, (bloc[2] + mur.y) / 2.0, 0.0)))


func _poser_la_voie(trace: Dictionary) -> void:
	boucle = trace["boucle"]
	_voie = Voie.courbe(trace["voie"])
	_longueur = _voie.get_baked_length()
	if not boucle:
		Voie.poser_droit(self, _voie, load(reglages["train"]["rails"]))
		return
	# Les derniers mètres sont ceux du début : posés une seule fois.
	var fin := _longueur - Voie.COMMUN
	Voie.poser_le_talus(self, _voie, GALERIE - 1.0, fin)
	Voie.poser_les_rails(self, _voie, 0.0, fin, float(reglages["train"]["ecartement_m"]))


# Construit les marches au nord et la voie à l'est, puis tourné d'un bloc.
func _poser_le_quai(fiche: Dictionary) -> void:
	var haut := float(fiche["haut_m"])
	var sol := float(fiche.get("sol_m", 0.0))
	_haut = sol + haut
	var place := Rect2(fiche["x"][0], fiche["z"][0], fiche["x"][1] - fiche["x"][0], fiche["z"][1] - fiche["z"][0])
	var tour: float = {"nord": 0.0, "est": -PI / 2.0, "sud": PI}[fiche["marches"]]
	var en_long: bool = fiche["marches"] == "est"
	var large := place.size.y if en_long else place.size.x
	var long := place.size.x if en_long else place.size.y
	var quai := StaticBody3D.new()
	quai.name = "Quai"
	quai.position = Vector3(place.get_center().x, sol, place.get_center().y)
	quai.rotation.y = tour
	add_child(quai)
	var dalle := Vector3(large, haut + 1.0, long)
	var milieu := Vector3(0.0, (haut - 1.0) / 2.0, 0.0)
	if fiche.has("modele"):
		# Un modèle à ces mesures, dessiné pour des marches à l'est : il ne fait que se voir.
		var modele: Node3D = load(fiche["modele"]).instantiate()
		modele.position = quai.position
		modele.rotation.y = tour + PI / 2.0
		add_child(modele)
		VueDeLoin.alleger(modele, fiche)
	else:
		_dessiner_le_quai(quai, dalle, milieu, haut)
	# Du côté de la voie, son bord solide dépasse un peu : sinon on tomberait entre le quai et
	# le train, et un ennemi, qui ne saute pas, n'en sortirait plus.
	var bord := float(fiche.get("bord_m", 0.0))
	_collision(quai, dalle + Vector3.RIGHT * bord, Transform3D(Basis.IDENTITY, milieu + Vector3.RIGHT * bord / 2.0))
	# Une pente pour monter : un CharacterBody3D ne grimpe pas une marche. Sur un terrain
	# inégal, elle descend sous le sol.
	var dessous := 1.0 if sol != 0.0 else 0.0
	for bout: float in ([1.0, -1.0] if fiche.get("deux_bouts", false) else [1.0]):
		var montee := Vector3(0.0, haut, PROFONDEUR_MARCHE * MARCHES * bout)
		var pente := Transform3D(Basis.looking_at(montee), Vector3(0.0, 0.0, -long / 2.0 * bout - montee.z) + montee / 2.0)
		pente.origin += pente.basis.z * dessous / 2.0 - pente.basis.y * 0.25
		_collision(quai, Vector3(large, 0.5, montee.length() + dessous), pente)
	var objets := StaticBody3D.new()
	objets.name = "Objets"
	add_child(objets)
	for objet: Dictionary in reglages["decor"]:
		_meubler(objets, objet)


# Le quai le plus simple : des blocs de pierre.
func _dessiner_le_quai(quai: Node3D, dalle: Vector3, milieu: Vector3, dessus: float) -> void:
	var pierre := Tunnel.matiere(Tunnel.PIERRE)
	Tunnel.boite(quai, dalle, milieu, pierre)
	# Des marches à voir (la pente à monter est dans _poser_le_quai).
	for i in MARCHES:
		var haut := dessus * (i + 1) / (MARCHES + 1.0)
		Tunnel.boite(quai, Vector3(dalle.x, haut + 1.0, PROFONDEUR_MARCHE),
			Vector3(0.0, (haut - 1.0) / 2.0, -dalle.z / 2.0 - PROFONDEUR_MARCHE * (MARCHES - i - 0.5)), pierre)


# Un objet du quai (gare.json, « decor ») : son modèle, ce qui arrête le héros, sa lumière.
# Sans modèle : un simple poteau de bois et sa lanterne.
func _meubler(quai: Node3D, fiche: Dictionary) -> void:
	var ou := Vector3(fiche["place"][0], _haut + float(fiche["place"][1]), fiche["place"][2])
	if not fiche.has("modele"):
		Tunnel.boite(quai, Vector3(0.22, 3.0, 0.22), ou + Vector3.UP * 1.5, Tunnel.bois())
		Tunnel.lanterne(quai, ou + Vector3.UP * 3.2)
		return
	var objet: Node3D = load(fiche["modele"]).instantiate()
	objet.scale = Vector3.ONE * float(fiche.get("echelle", 1.0))
	var support := Node3D.new()
	support.add_child(objet)
	var boite := Train.boite_de(objet)
	VueDeLoin.alleger(objet, fiche)
	quai.add_child(support)
	support.position = ou
	support.rotation.y = deg_to_rad(float(fiche.get("cap_deg", 0.0)))
	for bute: Array in fiche.get("butees", []):
		_collision(quai, Vector3(bute[3], bute[4], bute[5]), support.transform * Transform3D(Basis.IDENTITY, Vector3(bute[0], bute[1], bute[2])))
	if fiche.get("solide", not fiche.has("butees")):
		_collision(quai, boite.size, support.transform * Transform3D(Basis.IDENTITY, boite.get_center()))
	if fiche.has("lumiere"):
		var place: Array = fiche["lumiere"]
		VueDeLoin.eteindre_au_loin(Tunnel.lueur(support, Vector3(place[0], place[1], place[2])), fiche)


func _poser_la_galerie() -> void:
	var galerie := StaticBody3D.new()
	galerie.name = "Galerie"
	galerie.position = Vector3(X_GALERIE, 0.15, (ENTREE + FOND) / 2.0)
	add_child(galerie)
	var longueur := GALERIE
	var troncon := Tunnel.troncon(longueur, DANS_LA_MONTAGNE)
	galerie.add_child(troncon)
	_cadres = troncon.get_node("Cadres")
	_cadres.visible = false
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color.BLACK
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	Tunnel.boite(galerie, Vector3(Tunnel.LARGEUR, Tunnel.HAUTEUR, 0.4),
		Vector3(0.0, Tunnel.HAUTEUR / 2.0, longueur / 2.0 + 0.2), noir)
	var haut := Tunnel.HAUTEUR
	var large := Tunnel.LARGEUR
	var bord := Tunnel.EPAISSEUR
	for cote: float in [-1.0, 1.0]:
		_collision(galerie, Vector3(bord, haut + 3.0, longueur),
			Transform3D(Basis.IDENTITY, Vector3(cote * (large + bord) / 2.0, haut / 2.0 - 1.5, 0.0)))
	_collision(galerie, Vector3(large + bord * 2.0, bord, longueur),
		Transform3D(Basis.IDENTITY, Vector3(0.0, haut + bord / 2.0, 0.0)))
	# Le portail : deux piliers et un linteau de roche, et deux battants de bois.
	var roche := Tunnel.matiere(Tunnel.ROCHE, 4.0)
	var devant := -longueur / 2.0
	for cote: float in [-1.0, 1.0]:
		Tunnel.boite(galerie, Vector3(1.8, haut + 4.2, 1.8),
			Vector3(cote * (large / 2.0 + 0.9), haut / 2.0 - 0.9, devant), roche)
		var gond := Node3D.new()
		gond.position = Vector3(cote * large / 2.0, 0.0, devant + 0.2)
		galerie.add_child(gond)
		Tunnel.boite(gond, Vector3(large / 2.0, haut, 0.22), Vector3(-cote * large / 4.0, haut / 2.0, 0.0), Tunnel.bois())
		for y: float in [1.4, haut - 1.4]:
			Tunnel.boite(gond, Vector3(large / 2.0 - 0.3, 0.3, 0.3), Vector3(-cote * large / 4.0, y, 0.0), Tunnel.matiere(Tunnel.ROCHE, 1.0))
		gond.set_meta("cote", cote)
		_battants.append(gond)
	Tunnel.boite(galerie, Vector3(large + 5.0, 1.8, 2.2), Vector3(0.0, haut + 1.6, devant), roche)
	_barriere = _collision(galerie, Vector3(large, haut, 0.4), Transform3D(Basis.IDENTITY, Vector3(0.0, haut / 2.0, devant)))


static func _collision(corps: Node3D, taille: Vector3, repere: Transform3D) -> CollisionShape3D:
	var boite := BoxShape3D.new()
	boite.size = taille
	var forme := CollisionShape3D.new()
	forme.shape = boite
	forme.transform = repere
	corps.add_child(forme)
	return forme


func _ouvrir_la_galerie(ouvrir: bool) -> void:
	if ouvrir == _ouverte:
		return
	_ouverte = ouvrir
	_barriere.set_deferred("disabled", ouvrir)
	if _porte != null:
		_porte.kill()
	_porte = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for gond in _battants:
		var angle := deg_to_rad(88.0) * float(gond.get_meta("cote")) if ouvrir else 0.0
		_porte.tween_property(gond, "rotation:y", angle, float(reglages["porte_s"]))


# --- Le départ ----------------------------------------------------------------

## Ouverte par le chauffeur (main.gd).
func proposer() -> void:
	fenetre.ouvrir(VersionJoueurs.destinations(reglages["destinations"]), chauffeur.donnees.get("nom", "Le chauffeur"))


## Pourquoi le train ne part pas maintenant, ou "".
func empechement() -> String:
	# Elle n'a qu'un fichier de partie : l'autre carte écrirait par-dessus.
	if PartieDecouverte.en_cours:
		return "Pas de voyage pendant la découverte."
	var vagues := get_parent().get_node_or_null("Vagues")
	if etat != Etat.A_QUAI:
		return "Le train est déjà parti." + (" Il revient dans un instant." if boucle else "")
	if vagues != null and vagues.en_cours():
		return "Pas pendant une vague : finis-la d'abord."
	if _temps - _dernier_coup < float(reglages["apres_un_coup_s"]):
		return "On se bat ici ! Attends un peu."
	return ""


func partir(destination: Dictionary) -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	var raison := empechement()
	if raison == "" and (joueur == null or not joueur.get_node("CombatJoueur").est_vivant()):
		raison = "Le train t'attend."
	if raison != "":
		_noter("départ refusé : %s" % raison)
		message.emit(raison)
		return
	_destination = destination
	_embarquer(joueur, descente)
	train.solide(false)
	etat = Etat.DEPART
	_noter("départ vers : %s" % destination["carte"])
	message.emit("En route ! Espace : " + ("descendre" if boucle else "revenir au quai"))
	Voyage.precharger(destination)


# Le héros est tenu debout dans le wagon ; il regarde où il veut, et tourne avec lui.
func _embarquer(joueur: CharacterBody3D, a_ecrire: Vector3) -> void:
	_passager = joueur
	var combat: Node = joueur.get_node("CombatJoueur")
	combat.interrompre()
	_avant = {"intouchable": combat.intouchable}
	combat.intouchable = true
	joueur.set_meta(A_BORD, a_ecrire)
	joueur.velocity = Vector3.ZERO
	joueur.en_deplacement = false
	joueur.set_physics_process(false)
	joueur.animation_player.play(joueur.ANIM_IDLE)
	joueur.reprendre_animation()
	_cap = train.cap()
	_tenir_le_passager()
	joueur.reset_physics_interpolation()


func _debarquer(ou: Vector3) -> void:
	if not is_instance_valid(_passager):
		return
	_passager.remove_meta(A_BORD)
	_passager.get_node("CombatJoueur").intouchable = _avant["intouchable"]
	_passager.global_position = ou
	_passager.reset_physics_interpolation()
	_passager.set_physics_process(true)
	_passager = null
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _tenir_le_passager() -> void:
	_passager.global_position = train.place_du_voyageur()
	var tourne := angle_difference(_cap, train.cap())
	_cap = train.cap()
	_passager.camera_rig.rotation.y += tourne
	_passager.knight.rotation.y += tourne
	_passager.cap += tourne


## L'autre carte ne s'ouvre pas, ou le joueur ne veut plus partir : le train le ramène à ce
## quai. Une boucle le fait ressortir de la galerie, la locomotive devant.
func revenir(pourquoi: String) -> void:
	if etat not in [Etat.DEPART, Etat.TUNNEL]:
		return
	_noter("retour au quai : %s" % pourquoi)
	if boucle:
		entrer_en_gare()
		return
	if etat == Etat.TUNNEL:
		_vitesse = 0.0
	etat = Etat.RETOUR


# Avant la longue-vue, qui garde Espace pour elle (vol_mj.gd).
func _input(evenement: InputEvent) -> void:
	if etat != Etat.DEPART or not evenement.is_action_pressed("sauter"):
		return
	get_viewport().set_input_as_handled()
	if not boucle:
		revenir("demandé par le joueur")
		return
	var arret := _vitesse * _vitesse / (2.0 * float(reglages["freinage_m_s2"]))
	if _milieu + train.vers_le_bout() + arret > _longueur - GALERIE:
		message.emit("Trop tard, le train entre dans la galerie.")
		return
	etat = Etat.FREINAGE
	_noter("descente en route, demandée par le joueur")


# À droite du wagon : sur le quai s'il y est encore, sinon au bord de la voie, à
# l'extérieur de la boucle.
func _a_cote() -> Vector3:
	var ici := train.place_du_voyageur() + train.a_droite() * A_COTE
	var requete := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 3.0, ici + Vector3.DOWN * 8.0,
		Calques.DECOR, [_passager.get_rid()])
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	return (touche["position"] if touche.has("position") else ici) + Vector3.UP * 0.05


# --- L'arrivée ----------------------------------------------------------------

## Par voyage.gd, carte à peine ouverte et encore cachée : le héros est mis dans le
## wagon, à quai, là où prechauffage.gd prépare ce qu'il verra en arrivant. Il arrive
## toujours la locomotive devant.
func accueillir(joueur: CharacterBody3D) -> void:
	if not boucle:
		train.sens = -1.0
		train.placer(_voie, _milieu)
	train.solide(false)
	etat = Etat.ATTENTE
	_embarquer(joueur, joueur.global_position)


## Tout est prêt : il sort du fond de la galerie, déjà lancé, la locomotive devant.
func entrer_en_gare() -> void:
	_poser_a(train.vers_le_debut() + 1.0 if boucle else _au_fond())
	_vitesse = float(reglages["vitesse_m_s"]) * (1.0 if boucle else -1.0)
	etat = Etat.ARRIVEE
	if is_instance_valid(_passager):
		_tenir_le_passager()
		_passager.reset_physics_interpolation()


# --- Le train roule -----------------------------------------------------------

func _physics_process(delta: float) -> void:
	_temps += delta
	_cadres.visible = etat != Etat.A_QUAI
	if etat == Etat.A_QUAI:
		return
	if etat == Etat.ATTENTE:
		_ouvrir_la_galerie(true)  # il en sortira déjà lancé
		_tenir_le_passager()
		return
	if is_instance_valid(_passager) and not _passager.get_node("CombatJoueur").est_vivant():
		_debarquer(descente)
		if etat in [Etat.DEPART, Etat.FREINAGE]:
			etat = Etat.A_VIDE if boucle else Etat.RETOUR
	match etat:
		Etat.FREINAGE:
			_vitesse = move_toward(_vitesse, 0.0, float(reglages["freinage_m_s2"]) * delta)
			_poser_a(_milieu + _vitesse * delta)
		Etat.ARRIVEE, Etat.RETOUR:
			_avancer(au_quai, delta)
		_:
			_avancer(INF, delta)
	if _milieu > _au_fond():
		_poser_a(_au_fond())  # plus personne ne le voit
	var est_rentre := etat in [Etat.DEPART, Etat.A_VIDE, Etat.TUNNEL] \
		and _milieu - train.vers_le_debut() > _longueur - GALERIE + 1.0
	_ouvrir_la_galerie(_devant_la_porte() and not est_rentre)
	if is_instance_valid(_passager):
		_tenir_le_passager()
	if etat == Etat.FREINAGE and _vitesse == 0.0:
		etat = Etat.A_VIDE
		_debarquer(_a_cote())
	elif etat == Etat.DEPART and est_rentre:
		etat = Etat.TUNNEL
		Voyage.commencer(self, _passager, _destination)
	elif etat == Etat.A_VIDE and _milieu == _au_fond():
		entrer_en_gare()
	elif etat in [Etat.ARRIVEE, Etat.RETOUR] and _milieu == au_quai:
		etat = Etat.A_QUAI
		_vitesse = 0.0
		_degager_la_voie()
		train.solide(true)
		_debarquer(descente)
		_noter("à quai")


# En route, le train traverse tout. À l'arrêt il redevient plein : qui se tenait là
# (le héros, un ennemi) serait pris dedans. On le pose à côté, du côté du quai.
func _degager_la_voie() -> void:
	for coince: Dictionary in train.pris_dedans(Calques.DECOR | Calques.PERSONNAGES):
		var corps: CharacterBody3D = coince["corps"]
		if corps == _passager:
			continue
		var depuis: Vector3 = coince["a_cote"]
		var requete := PhysicsRayQueryParameters3D.create(depuis + Vector3.UP * 3.0, depuis + Vector3.DOWN * 8.0,
			Calques.DECOR, [corps.get_rid()])
		var touche := get_world_3d().direct_space_state.intersect_ray(requete)
		corps.global_position = (touche["position"] if touche.has("position") else depuis) + Vector3.UP * 0.05
		corps.reset_physics_interpolation()
		_noter("%s était sur la voie, posé à côté en %s" % [corps.name, corps.global_position.snappedf(0.1)])


# Le plus loin qu'il aille dans la galerie.
func _au_fond() -> float:
	return _longueur - train.vers_le_bout() - 1.0


# La porte de la galerie s'ouvre devant lui et se referme derrière. Une boucle en sort par
# le début de la voie.
func _devant_la_porte() -> bool:
	if boucle and _milieu < au_quai:
		return _milieu - train.vers_le_debut() < GALERIE + 1.0
	return _milieu + train.vers_le_bout() > _longueur - GALERIE - 30.0


# Il prend de la vitesse, et freine pour s'arrêter juste au but.
func _avancer(but: float, delta: float) -> void:
	var reste := but - _milieu
	var frein := float(reglages["freinage_m_s2"])
	var voulue := signf(reste) * minf(float(reglages["vitesse_m_s"]), sqrt(2.0 * frein * absf(reste)))
	_vitesse = move_toward(_vitesse, voulue, frein * delta)
	var pas := _vitesse * delta
	var arrive_au_but := absf(reste) <= maxf(absf(pas), 0.01) and absf(_vitesse) < 1.0
	_poser_a(but if arrive_au_but else _milieu + pas)


func _poser_a(milieu: float) -> void:
	train.rouler(milieu - _milieu)
	_milieu = milieu
	train.placer(_voie, _milieu)
