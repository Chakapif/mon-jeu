extends RefCounted
## Les morceaux à réunir de chaque squelette du jeu, habillé et armé comme en jeu.
## Pour reunir_les_corps.gd et test_corps_d_avance.gd.

const Apparition := preload("res://scripts/apparition.gd")
const CorpsReuni := preload("res://scripts/corps_reuni.gd")


## Un tableau de morceaux par corps. Les ennemis restent dans [param arbre] : les morceaux leur appartiennent.
static func groupes(arbre: SceneTree) -> Array:
	var tous := []
	for reglages: String in ["", "essai", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(reglages)
		var lieu := Node3D.new()
		arbre.root.add_child(lieu)
		for fiche: Dictionary in Catalogue.lister_pnjs():
			if fiche.get("famille", "") != "squelette" or fiche.get("attitude", "") != "hostile":
				continue
			var ennemi := Apparition.creer(fiche["id"])
			lieu.add_child(ennemi)
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
			for os: Skeleton3D in ennemi.modele_racine.find_children("*", "Skeleton3D", true, false):
				tous.append_array(CorpsReuni.morceaux_reunis(os))
		await arbre.process_frame
	return tous
