extends SceneTree
## =============================================================================
## forces_et_vies.gd — Ce que le héros retire par seconde, et la vie de ceux qu'il affronte
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/forces_et_vies.gd
##   ... -- arc 60 : une arme ou un niveau seulement
## Pour l'arc, l'épée et le bâton, aux niveaux 1, 10, 30 et 60, avec l'équipement de référence
## (rare, et épique pour le Sorcier) : le joueur de test_gardiens.gd (ses quatre sorts, avec le
## temps d'un joueur moyen entre deux) frappe 30 s un mannequin qui ne meurt pas. À côté : la vie
## que le jeu donne à un gardien des îles (10 s, avant et après « vie_part ») et au Griffon.
## Le même outil sur deux versions dit si la force a bougé et la vie non. « cumul » : ce qui est retiré
## toutes les demi-secondes, pour lire la durée d'un combat à toute vie. N'écrit rien, ne juge rien.

const BancCombat := preload("res://scripts/banc_combat.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const DUREE := 30.0
const SORTS := {"arc": ["tir_puissant", "foudre", "boule_de_feu", "tir_rapide"],
	"epee": ["coup_puissant", "foudre", "boule_de_feu", "coup_rapide"],
	"baton": ["coup_puissant", "foudre", "boule_de_feu", "coup_rapide"]}
const LOIN := {"arc": 8.0, "epee": 1.8, "baton": 1.8}

var _banc := BancCombat.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := Array(OS.get_cmdline_user_args())
	var armes: Array = mots.filter(func(m: String) -> bool: return m in SORTS)
	var niveaux: Array = mots.filter(func(m: String) -> bool: return m.is_valid_int()).map(func(m: String) -> int: return int(m))
	root.add_child(_banc)
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	await _banc.ouvrir("essai")
	var parts: Dictionary = {}
	var fichier := "res://scripts/bdd/data/gardiens_realistes.json"
	if FileAccess.file_exists(fichier):
		parts = JSON.parse_string(FileAccess.get_file_as_string(fichier)).get("vie_part", {})
	print("vie_part des gardiens : %s" % [parts])
	print("| Arme | Niveau | Par seconde | Coups de sort | Gardien (vie, 10 s) | × vie_part | Griffon (épique) |")
	print("|---|---|---|---|---|---|---|")
	for arme: String in armes if not armes.is_empty() else SORTS.keys():
		for niveau: int in niveaux if not niveaux.is_empty() else [1, 10, 30, 60]:
			await _mesurer(arme, niveau, parts)
	print("=== fini ===")
	quit()


func _mesurer(arme: String, niveau: int, parts: Dictionary) -> void:
	var p: Personnage = _banc.donnees.personnage
	p.perdre_les_niveaux()
	p.gagner_niveaux(niveau - 1)
	await _banc.vider(arme)
	_equiper("rare", niveau, arme)
	p.restaurer_tout()
	var gardien := VieSelonNiveau.vie_pour(_banc.joueur, 10.0, "rare")
	_equiper("epique", niveau, arme)
	var griffon := ExamenDegats.vie_pour(_banc.joueur, float(ReglagesBossFinal.lire("air")["griffon"]["vie_s"]))
	_equiper("rare", niveau, arme)
	p.restaurer_tout()
	var cible := _banc.poser(Vector3(0.0, 0.0, -LOIN[arme]))
	await _banc.images(10)
	_banc.joueur.global_position = BancCombat.SOL + Vector3.UP * 0.05
	_banc.choisir(cible, true)
	var sorts := 0
	var images := 0
	var pause := 0
	var cumul: Array[int] = []  # ce qui est retiré, toutes les demi-secondes : la durée pour toute vie
	while images < DUREE * 60.0:
		for id: String in SORTS[arme]:
			if _banc.combat.lancer(id):
				sorts += 1
				var fiche := Catalogue.obtenir_capacite(id)
				var geste := float(fiche.get("duree_action", 0.6)) + float(fiche.get("incantation_s", 0.0))
				pause = int(geste / VieSelonNiveau.reglage("part_reelle") * 60.0)
				break
		while pause > 0 and images < DUREE * 60.0:
			await physics_frame
			images += 1
			pause -= 1
			if images % 30 == 0:
				cumul.append(BancCombat.INCREVABLE - cible.personnage.obtenir_pv())
		await physics_frame
		images += 1
		if images % 30 == 0:
			cumul.append(BancCombat.INCREVABLE - cible.personnage.obtenir_pv())
	await _banc.secondes(2.0)  # les derniers coups en route
	var retire: int = BancCombat.INCREVABLE - cible.personnage.obtenir_pv()
	var avec := ", ".join(parts.keys().map(func(id: String) -> String: return "%s %d" % [id.trim_prefix("gardien_"), roundi(gardien * load("res://scripts/gardiens_realistes.gd").part_au_niveau(parts[id], niveau))]))
	print("| %s | %d | %d | %d | %d | %s | %d |" % [arme, niveau, roundi(retire / DUREE), sorts, gardien, avec if avec != "" else "-", griffon])
	print("cumul %s %d : %s" % [arme, niveau, cumul.slice(0, 40)])


func _equiper(rarete: String, niveau: int, arme: String) -> void:
	var pieces := RegleDegats.objets_de_reference(rarete, niveau, arme)
	for place: String in pieces:
		_banc.donnees.personnage.equipement.equiper_objet(place, pieces[place])
