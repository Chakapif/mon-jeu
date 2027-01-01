extends Node
## =============================================================================
## commun.gd — Ce que partagent les scripts des quêtes 10 et 11 de l'histoire
## =============================================================================
## Histoire « Là où rien ne meurt », acte 2 (les dix vagues, la nuit du grand siège).
## Un script d'étape (type « script » dans une fiche) hérite de ceci : histoire.gd le
## pose sur la carte ouverte et appelle commencer(). Son étape finie, il reste (encore_la) :
## les dix vagues se mènent jusqu'au bout, le héros rentre de la gorge. Il s'en va tout seul
## quand sa quête n'est plus en cours (fin, mort, /histoire N).
## Tout ce qu'il fait s'écrit au journal de partie, catégorie « histoire ».
## Réglages : « reglages » dans l'étape de la fiche (scripts/bdd/data/essai/histoire/).

const ApresLaNuit := preload("res://scripts/histoire_acte2b/apres_la_nuit.gd")

var deroulement  # deroulement.gd
var etape: Dictionary
var reglages: Dictionary
var quete := ""   # l'id de la fiche qui l'a lancé
## Vrai : il reste même quand sa quête est finie (il a encore à faire), et s'en va seul.
var garder := false
var _veille := 0.0
var _a_dire: Array = []   # [phrase, dans_s] : dites l'une après l'autre
var _prochaine := 0.0


func commencer(le_deroulement, son_etape: Dictionary) -> void:
	deroulement = le_deroulement
	etape = son_etape
	reglages = etape.get("reglages", {})
	quete = str(deroulement.quete_en_cours().get("id", ""))
	name = "%s_%s" % [quete, etape.get("id", "script")]
	ApresLaNuit.veiller(self)
	noter("script « %s » lancé (%s)" % [etape.get("id", ""), quete])
	_commencer()


## À remplacer : ce que fait l'étape.
func _commencer() -> void:
	pass


func _process(delta: float) -> void:
	_prochaine -= delta
	if _prochaine <= 0.0 and not _a_dire.is_empty():
		var phrase: Dictionary = _a_dire.pop_front()
		dire([phrase])
		_prochaine = float(reglages.get("entre_deux_phrases_s", 5.5))
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = 1.0
	if deroulement == null:
		return
	if not encore_la():
		noter("script « %s » arrêté : sa quête n'est plus en cours" % etape.get("id", ""))
		_arreter()
		queue_free()


## À remplacer : ce qu'il faut défaire en partant.
func _arreter() -> void:
	pass


## Vrai tant qu'il a à faire. histoire.gd voit cette fonction et ne l'efface pas à la fin de son
## étape : c'est lui qui s'en va (_process).
func encore_la() -> bool:
	return garder or deroulement != null and str(deroulement.quete_en_cours().get("id", "")) == quete


## Vrai si l'étape en cours est encore [param id_etape] de sa quête.
func en_cours(id_etape: String) -> bool:
	return deroulement != null and str(deroulement.quete_en_cours().get("id", "")) == quete \
		and str(deroulement.etape_en_cours().get("id", "")) == id_etape


## Le siège en deux temps, s'il est sur la carte, ne part pas vers la gorge tant que [param cle] le
## retient (siege_deux_temps.gd).
func retenir_le_siege(cle: String, raison: String) -> void:
	var siege := _siege_en_deux_temps()
	if siege != null:
		siege.retenir_le_depart(cle, raison)


func liberer_le_siege(cle: String) -> void:
	var siege := _siege_en_deux_temps()
	if siege != null:
		siege.liberer_le_depart(cle)


func _siege_en_deux_temps() -> Node:
	var siege := get_tree().get_first_node_in_group(&"siege_deux_temps") if is_inside_tree() else null
	return siege if siege != null and siege.has_method("retenir_le_depart") else null


func noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)


## Un passage, que les fiches attendent (« [histoire] passage : … »).
func passage(quoi: String) -> void:
	noter("passage : " + quoi)


## Dit des phrases comme une fiche ({"qui", "texte", "voix", "si"}) : à l'écran et au journal.
func dire(phrases: Array) -> void:
	if deroulement != null:
		deroulement._dire(phrases)


## Les mêmes, l'une après l'autre (une phrase à la fois à l'écran).
func dire_peu_a_peu(phrases: Array) -> void:
	_a_dire.append_array(phrases)


func memoire():
	return get_node("/root/Joueur").histoire


func heros() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D


## Un personnage posé là, sans esprit : son modèle (pnjs.json), immobile.
func figurant(id_pnj: String, ou: Vector3, couche := false) -> Node3D:
	var corps := Node3D.new()
	corps.name = "Figurant_" + id_pnj
	var chemin := str(Catalogue.obtenir_pnj(id_pnj).get("modele", ""))
	if chemin != "" and ResourceLoader.exists(chemin):
		var modele: Variant = load(chemin)
		if modele is PackedScene:
			corps.add_child(modele.instantiate())
	if corps.get_child_count() == 0:  # copie légère, ou modèle absent : une silhouette
		var forme := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.3
		capsule.height = 1.8
		forme.mesh = capsule
		forme.position.y = 0.9
		corps.add_child(forme)
	var scene := get_tree().current_scene
	if scene != null:
		corps.add_to_group(&"de_l_histoire")
		scene.add_child(corps)
	corps.global_position = ou
	if couche:
		corps.rotation_degrees.x = -90.0
		corps.global_position += Vector3.UP * 0.25
	noter("figurant posé : %s à (%.0f, %.0f, %.0f)%s" % [id_pnj, ou.x, ou.y, ou.z, ", couché" if couche else ""])
	return corps
