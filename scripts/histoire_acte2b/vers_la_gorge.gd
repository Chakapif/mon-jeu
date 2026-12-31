extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## vers_la_gorge.gd — Quête 11, avant la nuit : la porte de guerre, le défilé, le gué
## =============================================================================
## Étape « repli » de 10b_les_sept_feux.json, puis « defile » et « gue » de
## 11_la_nuit_du_grand_siege.json. Le « mode » de leurs réglages dit ce qui se passe là-bas :
##   « passer »  y arriver suffit ;
##   « abattre » y aller, et abattre ceux qui y sont déjà (histoire/ceux_du_lieu.gd) ;
##   « gue »     trois réfugiés autour d'un feu : le héros s'approche, il leur laisse les portions
##               qu'il a (« portions ») ; rien dans le sac, ils restent sans rien, on continue ;
## Les figurants attendent que le pays soit posé (monde/pays_voisin.gd) pour trouver le sol, et
## s'en vont avec la carte. Avec le siège en deux temps, son feu du repli attend : on part de là-bas.

const FeuDeCamp := preload("res://scripts/feu_de_camp.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const CeuxDuLieu := preload("res://scripts/histoire/ceux_du_lieu.gd")
const GROUPE_PAYS := &"pays_voisins"
const RETENUE := "quete_11"

var _poses := false
var _ceux: CeuxDuLieu


func _commencer() -> void:
	retenir_le_siege(RETENUE, "tant que le héros est sur la route de la gorge")


func _physics_process(delta: float) -> void:
	if not encore_la():
		return
	var lui := heros()
	if lui == null:
		return
	if str(reglages.get("mode", "passer")) == "abattre":
		_abattre(delta, lui)
		return
	var lieu: Array = etape["lieu"]
	var la := Vector3(lieu[0], 0.0, lieu[2])
	var loin := Vector2(lui.global_position.x - la.x, lui.global_position.z - la.z).length()
	if not _poses and loin < float(reglages.get("poser_a_m", 90.0)) and _pays_pose():
		_poses = true
		_poser(la)
	if loin > float(reglages.get("pres_m", 8.0)):
		return
	if str(reglages.get("mode", "passer")) == "gue":
		_partager()
	passage(str(reglages["passage"]))
	deroulement.finir_etape(str(etape["id"]))


# Ses postes n'existent qu'une fois le pays posé.
func _abattre(delta: float, lui: Node3D) -> void:
	if not _pays_pose():
		return
	if _ceux == null:
		_ceux = CeuxDuLieu.new(memoire(), "%s/%s" % [quete, etape["id"]], etape["lieu"], reglages, noter)
	if _ceux.fini(delta, get_tree(), lui):
		passage(str(reglages["passage"]))
		deroulement.finir_etape(str(etape["id"]))


## Le repère (ecran_histoire.gd) : eux, une fois le héros venu.
func but_de_l_histoire() -> Variant:
	return _ceux.ou_ils_sont(get_tree()) if _ceux != null else null


## Un script par étape : la sienne faite, il s'en va ; ses figurants restent sur la carte.
func encore_la() -> bool:
	return en_cours(str(etape.get("id", "")))


func _arreter() -> void:
	if not deroulement.etape_en_cours().get("reglages", {}).has("mode"):
		liberer_le_siege(RETENUE)  # la route est faite : on peut partir (partir.gd)


# Vrai sans pays voisin (un essai), ou quand on peut y marcher.
func _pays_pose() -> bool:
	var pays := get_tree().get_first_node_in_group(GROUPE_PAYS)
	return pays == null or pays.est_la()


func _au_sol(point: Vector3) -> Vector3:
	var pays := get_tree().get_first_node_in_group(GROUPE_PAYS)
	if pays != null and pays.chez_lui(point):  # son relief : tout juste posé, il ne répond pas encore aux rayons
		return Vector3(point.x, EmmeneMoi.hauteur_au_pays(get_tree(), point), point.z)
	var scene := get_tree().current_scene
	var y: Variant = PlaceDeCombat.terrain(scene, Vector3(point.x, 120.0, point.z)) if scene is Node3D else null
	return Vector3(point.x, 0.0 if y == null else float(y), point.z)


func _poser(la: Vector3) -> void:
	for f: Dictionary in reglages.get("figurants", []):
		var ou := _au_sol(la + Vector3(f["a"][0], 0.0, f["a"][1]))
		var corps := figurant(str(f["pnj"]), ou, f.get("couche", false))
		corps.rotation_degrees.y = float(f.get("cap", 0.0))
		_animer(corps, str(Catalogue.obtenir_pnj(str(f["pnj"])).get("animations", {}).get("repos", "")))
	if reglages.has("feu"):
		var foyer := FeuDeCamp.new()
		foyer.name = "FeuDuGue"
		foyer.position = _au_sol(la + Vector3(reglages["feu"][0], 0.0, reglages["feu"][1]))
		get_tree().current_scene.add_child(foyer)


func _animer(corps: Node3D, geste: String) -> void:
	for lecteur: AnimationPlayer in corps.find_children("*", "AnimationPlayer", true, false):
		if lecteur.has_animation(geste):
			lecteur.get_animation(geste).loop_mode = Animation.LOOP_LINEAR
			lecteur.play(geste)


# Une portion de chaque sorte qu'il a. Aucune : ils n'ont rien, et c'est noté.
func _partager() -> void:
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	var laissees: Array[String] = []
	for id: String in reglages.get("portions", []):
		if sac.compter(id) > 0:
			sac.retirer(id, 1)
			laissees.append(id)
	noter("au gué : portions laissées : %s" % (", ".join(laissees) if not laissees.is_empty() else "aucune, le sac n'en a pas"))
	memoire().noter("paye:portions" if not laissees.is_empty() else "perdu:portions", maxi(laissees.size(), 1))
	dire(reglages["partage"] if not laissees.is_empty() else reglages["rien"])
