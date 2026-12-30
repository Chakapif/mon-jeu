extends SceneTree
## =============================================================================
## ecrire_parties_a_la_longue_vue.gd — Des parties enregistrées longue-vue en main
## =============================================================================
## Déjà fait, à ne pas rejouer sur le jeu d'aujourd'hui : joué sur les versions 408477b17 et
## 3a94bfc4f, où la longue-vue prenait la place de l'arme, avec ce fichier ajouté :
##   godot --headless --path . -s res://outils/ecrire_parties_a_la_longue_vue.gd -- <version>
## Les héros inventés de parties_d_essai/, relus, équipés puis enregistrés par les fonctions
## de ce jeu-là. « .etat.json » dit ce qu'il en a relu. Voir test_longue_vue_relecture.gd.

const PartieDeMain := preload("res://scripts/partie_de_main.gd")
const SORTIE := "res://sortie/"
const COPIE := "user://longue_vue_en_main.json"
const VUE := "longue_vue"

var _joueur: Node
var _auto: Node
var _echecs := 0


func _initialize() -> void:
	_ecrire.call_deferred()


func _exiger(ok: bool, quoi: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", quoi)
	_echecs += 0 if ok else 1


func _relire() -> Dictionary:
	_joueur.reinitialiser()
	_auto.coffre.vider()
	_auto.compte = {}
	_auto._vider_la_carte()
	var lu: Dictionary = _auto.charger(_joueur)
	_joueur.talents.remettre_l_arbre()
	return lu


func _copier(depuis: String) -> void:
	var fichier := FileAccess.open(COPIE, FileAccess.WRITE)
	fichier.store_string(FileAccess.get_file_as_string(depuis))
	fichier.close()


func _ecrire() -> void:
	_joueur = root.get_node("Joueur")
	_auto = root.get_node("Sauvegarde")
	Catalogue.choisir_reglages("essai")
	_auto.chemin = COPIE
	DirAccess.make_dir_recursive_absolute(SORTIE)
	for heros: String in ["bretteur", "archer"]:
		for cas: String in ["simple", "sac_plein", "arme_partie"]:
			_un(heros, cas)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _un(heros: String, cas: String) -> void:
	var nom := "vue_%s_%s_%s" % [OS.get_cmdline_user_args()[0], heros, cas]
	_copier(PartieDeMain.fichier(heros))
	var lu := _relire()
	var arme: String = _joueur.personnage.equipement.obtenir("arme")
	if not _joueur.inventaire.possede(VUE):
		_joueur.inventaire.ajouter(VUE)
	_exiger(_joueur.equiper("arme", VUE) and _joueur.personnage.equipement.obtenir("arme") == VUE
		and _joueur.personnage.arme_rangee == arme, "%s : en main, « %s » rangée" % [nom, arme])
	if cas == "arme_partie":
		_joueur.inventaire.retirer(arme, _joueur.inventaire.compter(arme))
	elif cas == "sac_plein":
		var libres: int = _joueur.inventaire.place_pour("dague")
		if libres > 0:
			_joueur.inventaire.ajouter("dague", libres)
		_exiger(_joueur.inventaire.place_pour("dague") == 0, "%s : plus une case libre" % nom)
	_exiger(_auto.sauvegarder(lu["position"], _joueur), "%s : enregistrée" % nom)
	DirAccess.copy_absolute(COPIE, SORTIE + nom + ".json")
	_exiger(_relire()["reussite"], "%s : relue par le même jeu" % nom)
	var a_cote := FileAccess.open(SORTIE + nom + ".etat.json", FileAccess.WRITE)
	a_cote.store_string(JSON.stringify({"etat": PartieDeMain.etat(_joueur, _auto), "barres": PartieDeMain.barres(_joueur)}, "\t"))
	a_cote.close()
