extends Node
## =============================================================================
## retour_sur.gd — Après un essai ou un rechargement, le héros est en sécurité
## =============================================================================
## Système « retour_sur » (réglages : data/retour_sur.json), posé par main.gd.
##   - proteger()       : quelques secondes sans dégât, et les ennemis ne le visent pas.
##                        À l'ouverture d'une carte, le temps ne part qu'une fois
##                        l'image affichée. Annoncée (retour d'un autre monde) : l'écran
##                        compte les secondes, et elle tombe dès qu'il attaque ;
##   - mettre_a_l_abri(): à la place voulue si elle est sûre (du sol sous les pieds, pas
##                        de mur, aucun ennemi tout près), sinon au refuge le plus proche ;
##   - mort_gratuite()  : pendant un essai et juste après, mourir ne fait rien perdre
##                        (sauvegarde.gd).
## Chaque retour laisse une ligne [sécurité] au journal de partie.

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Immortel := preload("res://scripts/immortel.gd")
const AttaqueFixee := preload("res://scripts/attaque_fixee.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Mannequin := preload("res://scripts/mannequin.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const COMMANDES := "res://scripts/commandes_terminal.gd"
const SYSTEME := "retour_sur"
const CHEMIN := "res://scripts/bdd/data/retour_sur.json"
const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
const GROUPE := &"retour_sur"
const SOL_M := 1.5    # le sol doit être à moins de ça sous les pieds
const EAU_M := 0.5    # de l'eau jusqu'aux genoux, pas plus
const HAUT_M := 6.0   # un refuge est au niveau du sol : on n'y cherche pas de toit
# À droite du suivi des quêtes (16 à 280, suivi_quetes.gd) et des cartes du joueur, qui
# tiennent la colonne sous les barres de vie ; sous les potions qui agissent (248, 14 à 75,
# barre_effets.gd).
const PLACE_AVIS := Vector2(292, 82)

var _reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
## Ce que l'écran dit pendant une protection annoncée ; null tant qu'aucune ne l'a été.
var avis: Label

var _repit := 0.0
var _sursis := 0.0
var _annoncee := false


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## Celui de la carte ouverte, ou null si le système est éteint.
static func de(noeud: Node) -> Node:
	return noeud.get_tree().get_first_node_in_group(GROUPE) if noeud.is_inside_tree() else null


func _init() -> void:
	name = "RetourSur"
	add_to_group(GROUPE)


func _ready() -> void:
	# Le joueur et l'écran de la carte neuve doivent être prêts.
	Immortel.reprendre.call_deferred(get_tree())
	AttaqueFixee.reprendre.call_deferred(get_tree())
	# Après les nœuds de la carte : lieu_vivant.gd a une commande du même nom, moins complète.
	if ResourceLoader.exists(COMMANDES):
		load(COMMANDES).ajouter("lieu", "t'emmène où tu veux, en lieu sûr (seule : la liste des lieux)",
			func(mots: PackedStringArray) -> String: return EmmeneMoi.commande(get_tree(), mots))


func _exit_tree() -> void:
	if ResourceLoader.exists(COMMANDES):
		load(COMMANDES).oublier("lieu")
	_personnage().repit = false


func _physics_process(delta: float) -> void:
	if get_tree().get_first_node_in_group("prechauffage") != null:
		return  # l'image n'est pas encore affichée
	_sursis = maxf(_sursis - delta, 0.0)
	if _repit <= 0.0:
		return
	_repit -= delta
	if _repit <= 0.0:
		_finir_le_repit("protection finie")
	elif _annoncee:
		avis.text = str(_reglages["avis"]) % ceili(_repit)


## [param apres_essai] : une mort des prochaines secondes ne fait rien perdre.
## [param annoncee] : l'écran compte les secondes, et elle tombe dès qu'il attaque.
func proteger(raison: String, apres_essai := false, annoncee := false) -> void:
	_repit = float(_reglages["repit_s"])
	_personnage().repit = true
	get_tree().call_group(&"tisseombre", &"couper_sans_mal", raison)
	if apres_essai:
		_sursis = float(_reglages["sursis_s"])
	if annoncee:
		_annoncer()
	_noter("%s : %.0f s sans dégât%s" % [raison, _repit, ", dit à l'écran" if annoncee else ""])


## Fin d'un essai, quel qu'il soit : vie et mana pleines, à [param place] si elle est sûre,
## /immortel remis, protégé. Les affaires sont déjà rendues. Renvoie où il est.
func rendre(corps: CharacterBody3D, place: Vector3, quoi: String, choisi := false) -> String:
	var personnage := _personnage()
	get_node("/root/Debug").annoncer_soin(personnage, quoi)
	personnage.restaurer_tout()
	OutilsJoueur.relever(corps)
	var ou := mettre_a_l_abri(corps, place, choisi)
	Immortel.reprendre(get_tree())
	proteger("%s, vie %d sur %d, %s" % [quoi, personnage.obtenir_pv(), personnage.obtenir_pv_max(),
		"immortel" if personnage.immortel else "pas immortel"], true)
	return ou


## Le joueur choisit un vrai combat (portail du Sorcier, fantôme défié) : tout y compte.
func lever(raison: String) -> void:
	if _repit <= 0.0 and _sursis <= 0.0:
		return
	_sursis = 0.0
	_finir_le_repit("protection levée : %s" % raison)


func _finir_le_repit(dit: String) -> void:
	_repit = 0.0
	_personnage().repit = false
	_annoncee = false
	if avis != null:
		avis.visible = false
	_noter(dit)


func _annoncer() -> void:
	if avis == null:
		var calque := CanvasLayer.new()
		calque.name = "Avis"
		add_child(calque)
		avis = Label.new()
		avis.position = PLACE_AVIS
		avis.mouse_filter = Control.MOUSE_FILTER_IGNORE
		avis.add_theme_color_override("font_outline_color", Color.BLACK)
		avis.add_theme_constant_override("outline_size", 4)
		calque.add_child(avis)
		var heros := get_tree().get_first_node_in_group("joueur")
		if heros != null:
			OutilsJoueur.combat(heros).capacite_lancee.connect(_sur_un_geste)
			OutilsJoueur.combat(heros).coup_porte.connect(_sur_un_geste.bind({"id": "un coup porté"}).unbind(2))
	_annoncee = true
	avis.text = str(_reglages["avis"]) % ceili(_repit)
	avis.visible = true


# Se protéger, esquiver ou se soigner n'est pas attaquer (« sans_attaque », retour_sur.json).
func _sur_un_geste(capacite: Dictionary) -> void:
	if not str(capacite.get("effet", "")) in _reglages["sans_attaque"]:
		sur_une_attaque(str(capacite.get("id", "?")))


## Le héros attaque autrement que par un sort : un objet lancé (lancer_objets.gd), le souffle de sa
## monture (dragon_allie.gd). Une protection annoncée tombe ; les autres ne changent pas.
func sur_une_attaque(quoi: String) -> void:
	if _annoncee and _repit > 0.0:
		_finir_le_repit("protection levée : il attaque (%s)" % quoi)


## Un duel ou un lieu où l'on meurt sans rien perdre met un nœud dans le groupe
## « mort_gratuite », jusqu'à ce que le héros soit de nouveau debout.
func mort_gratuite() -> bool:
	var combat := get_tree().get_first_node_in_group("boss_final")
	return _sursis > 0.0 or get_tree().get_first_node_in_group("mort_gratuite") != null or combat != null and combat.essai.en_essai


## Pose le héros à [param voulu], ou au refuge le plus proche si ce n'est pas sûr.
## [param choisi] : le joueur a demandé cette arrivée-là (un portail). Un ennemi dans les parages ne
## l'en éloigne pas : il est protégé quelques secondes, et au pire décalé de quelques mètres.
## Renvoie où il est : « là où tu étais », « dans la cour des marchands »...
func mettre_a_l_abri(corps: CharacterBody3D, voulu: Vector3, choisi := false) -> String:
	var refus := pourquoi_pas_sur(corps, voulu)
	var point := voulu
	var nom := "là où tu étais"
	var tout_pres: Variant = _tout_pres(corps, voulu) if choisi and refus != "" else null
	if tout_pres != null:
		point = tout_pres
	elif refus != "":
		var refuge := _refuge(corps, voulu)
		point = refuge["point"]
		nom = refuge["nom"]
	OutilsJoueur.poser(corps, Transform3D(Basis(Vector3.UP, corps.cap + PI), point))
	_noter("posé %s %s%s" % [nom, point.snappedf(0.1), "" if refus == "" else ", %s à %s : %s" % ["quand même, son arrivée est choisie ;" if tout_pres != null else "car", voulu.snappedf(0.1), refus]])
	return nom


## "" si le héros peut arriver là.
func pourquoi_pas_sur(corps: CharacterBody3D, point: Vector3) -> String:
	var sol: Variant = _sol(corps, point, 0.5, SOL_M)
	if sol == null:
		return "pas de sol sous les pieds"
	if sol < PlaceDeCombat.NIVEAU_EAU - EAU_M:
		return "dans l'eau"
	if not get_node("/root/Sauvegarde").position_valide(corps, point):
		return "dans le décor"
	var distance := ennemi_le_plus_proche(point)
	return "un ennemi à %.0f m" % distance if distance < _assez_loin(point) else ""


# Dans une maison fermée, aucun ennemi n'entre, sauf si elle se casse. À côté d'un lit, il
# suffit de la distance qui permet d'y dormir (lit_de_maison.gd) : on en repart après une mort.
func _assez_loin(point: Vector3) -> float:
	for maison: Node in get_tree().get_nodes_in_group(&"constructions"):
		# Un décor posé (un puits, une tour) est aussi dans ce groupe, sans être une maison.
		if maison.has_method("porte") and maison.porte(point) and not (maison.has_method("se_force") and maison.se_force(point)):
			return 0.0
	for lit: Node3D in get_tree().get_nodes_in_group(&"lit_de_maison"):
		if lit.global_position.distance_to(point) < 2.5:
			return float(lit.reglages.get("ennemi_m", _reglages["ennemis_m"]))
	return float(_reglages["ennemis_m"])


## Distance de l'ennemi le plus proche, sans les mannequins ni ce qui n'est pas entré en
## scène. Ceux qui attendent hors de la bulle comptent :
## ils apparaissent dès que le héros arrive (bulle_ennemis.gd).
func ennemi_le_plus_proche(point: Vector3) -> float:
	var distance := _ennemi_present(point)
	for postes: Node in get_tree().get_nodes_in_group("postes_ennemis"):
		for poste: Dictionary in postes.obtenir_postes():
			if poste["vivant"]:
				distance = minf(distance, poste["position"].distance_to(point))
	return distance


# Un point praticable à la place choisie ou à quelques mètres, sans ennemi présent à moins de
# « arrivee_choisie_m » ; à défaut, celui des mêmes qui en est le plus loin. Les postes pas
# encore apparus ne comptent pas. null : rien de praticable ici.
func _tout_pres(corps: CharacterBody3D, voulu: Vector3) -> Variant:
	var meilleur: Variant = null
	var loin := -1.0
	for rayon: float in [0.0, 3.0, 6.0]:
		for i in (1 if rayon == 0.0 else 8):
			var ici := voulu + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * rayon
			var sol: Variant = _sol(corps, ici, 2.0, SOL_M)
			if sol == null:
				continue
			ici.y = sol + 0.05
			if not get_node("/root/Sauvegarde").position_valide(corps, ici):
				continue
			var distance := _ennemi_present(ici)
			if distance >= float(_reglages["arrivee_choisie_m"]):
				return ici
			if distance > loin:
				loin = distance
				meilleur = ici
	return meilleur


func _ennemi_present(point: Vector3) -> float:
	var distance := INF
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is Node3D and ennemi.has_method("est_vivant") and ennemi.est_vivant() \
				and not ennemi is Mannequin and not Coulisses.y_est(ennemi) \
				and not (ennemi.has_method("est_neutre") and ennemi.est_neutre()):
			distance = minf(distance, ennemi.global_position.distance_to(point))
	return distance


# Le plus proche qui soit sûr ; si aucun ne l'est, le plus loin des ennemis.
func _refuge(corps: CharacterBody3D, voulu: Vector3) -> Dictionary:
	var refuges := []
	for lieu: Dictionary in MarcheVersLeNord.lieux():
		if _reglages["refuges"].has(lieu["id"]):
			var ici := Vector3(lieu["x"], 0.0, lieu["z"])
			var sol: Variant = _sol(corps, ici, HAUT_M, HAUT_M)
			if sol != null:
				refuges.append({"nom": _reglages["refuges"][lieu["id"]], "point": Vector3(ici.x, sol + 0.05, ici.z)})
	refuges.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["point"].distance_to(voulu) < b["point"].distance_to(voulu))
	for refuge: Dictionary in refuges:
		if pourquoi_pas_sur(corps, refuge["point"]) == "":
			return refuge
	if refuges.is_empty():
		return {"nom": "au départ", "point": corps.get_node("RetourAuSpawn")._point_de_depart()}
	refuges.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return ennemi_le_plus_proche(a["point"]) > ennemi_le_plus_proche(b["point"]))
	_noter("aucun refuge n'est sûr : le plus loin des ennemis")
	return refuges[0]


# Hauteur du sol entre [param haut] au-dessus et [param bas] sous le point, ou null.
func _sol(corps: CharacterBody3D, point: Vector3, haut: float, bas: float) -> Variant:
	var touche := corps.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * haut, point + Vector3.DOWN * bas, corps.collision_mask, [corps.get_rid()]))
	return touche["position"].y if not touche.is_empty() and touche["collider"] is StaticBody3D else null


func _personnage() -> Personnage:
	return get_node("/root/Joueur").personnage


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("sécurité", texte)
