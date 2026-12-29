extends "res://scripts/ennemi.gd"
## =============================================================================
## mort_des_sabres.gd — Les guerriers et les lanciers morts du pont des mille sabres
## =============================================================================
## Des ennemis ordinaires (ennemi.gd). Leur fiche est dans monde.json, pas dans pnjs.json :
## ainsi aucune autre carte ne les connaît. Leur corps est celui d'un squelette de la carte
## (« corps_de ») : avec les squelettes réalistes (#678) ils changent d'allure tout seuls. Ses
## armes sculptées sont retirées, pour les sabres et le naginata d'ici.

const Monde := preload("res://scripts/monde/monde.gd")
const NOM_DU_MONDE := "pont_des_sabres"
const GESTE_ARRACHER := "PickUp"
const ARMES_SCULPTEES := ["Arme", "Bouclier", "Epee"]

# Le premier morceau de chaque corps, recopié : corps_reuni.gd reconnaît un corps à lui, et
# le même squelette sur une autre carte garde le sien, avec son arme.
static var _premiers := {}


func _lire_la_fiche() -> Dictionary:
	var fiche: Dictionary = Monde.reglages(NOM_DU_MONDE)["fiches"].get(id_pnj, {})
	if fiche.is_empty():
		return {}
	var lue := Catalogue.completer_pnj(fiche.merged({"id": id_pnj}))
	var corps := Catalogue.obtenir_pnj(fiche["corps_de"])
	for cle: String in ["modele", "orientation"]:
		lue[cle] = corps[cle]
	return lue


func _clips_en_plus() -> Array:
	return super() + [GESTE_ARRACHER]


func _equiper(modele: Node) -> void:
	for os: Skeleton3D in modele.find_children("*", "Skeleton3D", true, false):
		for morceau in os.get_children():
			if String(morceau.name) in ARMES_SCULPTEES:
				morceau.free()
		for morceau in os.get_children():
			if morceau is MeshInstance3D and morceau.skin != null:
				if not _premiers.has(chemin_modele):
					_premiers[chemin_modele] = morceau.mesh.duplicate()
				morceau.mesh = _premiers[chemin_modele]
				break
	# Un casque ou une cape du modèle ont aussi leur attache : la nôtre est celle qui arrive.
	var deja := modele.find_children("*", "BoneAttachment3D", true, false)
	super(modele)
	var taille: float = donnees["equipement"][0].get("taille", 1.0)
	for attache: BoneAttachment3D in modele.find_children("*", "BoneAttachment3D", true, false):
		if attache in deja:
			continue
		(attache.get_child(0) as Node3D).scale = Vector3.ONE * taille
		for maille: MeshInstance3D in attache.find_children("*", "MeshInstance3D", true, false):
			maille.material_override = get_parent().matiere("acier")


## Le sabre arraché du héros : trois fois ce coup-ci.
func degats_encaisses(montant: int, en_zone: bool) -> int:
	return roundi(super(montant, en_zone) * get_parent().facteur_de_la_lame(self))
