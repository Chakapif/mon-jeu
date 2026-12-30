extends "res://outils/ecrire_parties_a_la_longue_vue.gd"
## =============================================================================
## ecrire_parties_a_sa_place.gd — Des parties où la longue-vue a déjà son emplacement
## =============================================================================
## Déjà fait, à ne pas rejouer sur le jeu d'aujourd'hui : joué sur la version 8b631b21e, où V se
## maintenait, avec ce fichier ajouté :
##   godot --headless --path . -s res://outils/ecrire_parties_a_sa_place.gd -- <version>
## Relues par test_longue_vue_partout.gd.

const CAS := {
	"au_sac": [false, false],     # hors de la barre : ce qu'il avait en revenant du siège
	"sac_et_case": [false, true],
	"a_sa_place": [true, true],
}


func _ecrire() -> void:
	_joueur = root.get_node("Joueur")
	_auto = root.get_node("Sauvegarde")
	_auto.chemin = COPIE
	DirAccess.make_dir_recursive_absolute(SORTIE)
	for carte: String in ["essai", "grand_siege"]:
		Catalogue.choisir_reglages(load("res://scripts/cartes.gd").CARTES[carte]["reglages"])
		for cas: String in CAS:
			_une(carte, cas)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Là où il se tient sur chaque carte ; au siège, le départ de nuit.json.
const LIEUX := {"essai": Vector3(12.0, 1.0, -34.0), "grand_siege": Vector3(0.0, 0.2, 24.0)}


func _une(carte: String, cas: String) -> void:
	var nom := "place_%s_%s_%s" % [OS.get_cmdline_user_args()[0], carte, cas]
	_copier(PartieDeMain.fichier("bretteur"))
	_relire()
	if not _joueur.inventaire.possede(VUE):
		_joueur.inventaire.ajouter(VUE)
	if CAS[cas][0]:
		_exiger(_joueur.equiper(VUE, VUE), "%s : à sa place" % nom)
	if CAS[cas][1]:
		_joueur.poser_dans_barre(4, VUE)
	_exiger(_auto.sauvegarder(LIEUX[carte], _joueur), "%s : enregistrée" % nom)
	DirAccess.copy_absolute(COPIE, SORTIE + nom + ".json")
	_exiger(_relire()["reussite"] and _joueur.longue_vue_portee() == (VUE if CAS[cas][0] else ""), "%s : relue par le même jeu" % nom)
