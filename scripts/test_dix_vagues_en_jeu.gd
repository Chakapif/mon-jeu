extends SceneTree
## =============================================================================
## test_dix_vagues_en_jeu.gd — Quête 10 : les dix vagues viennent vraiment, jusqu'à la dernière
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dix_vagues_en_jeu.gd
## Sur la vraie carte d'essai, les pauses entre deux vagues raccourcies. Chaque vague est abattue
## dès qu'elle est là ; après la quatrième, la carte est rouverte, comme un jeu fermé puis relancé :
## les vagues reprennent où elles en étaient. Aucune étape ne passe par un repère de secours. À la
## dixième, l'histoire dit si Thibault revient. Code 1 si échec.
## Essai ciblé, pas un pilote : il ne prouve pas que la quête se joue comme un joueur. La quête 10
## est préparée d'un coup (preparer), l'étape « mur » passée, les ennemis abattus par le code, les
## pauses raccourcies : jouées pour de vrai, dix vagues dureraient une demi-heure. Il s'arrête à
## l'étape « noms ».

const Cartes := preload("res://scripts/cartes.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const QUETE := "10_les_dix_vagues"

var _echecs := 0
var _abattus := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _tenues() -> int:
	return _lignes.filter(func(l: String) -> bool: return l.contains("passage : vague ") and l.contains(" tenue")).size()


func _ouvrir_la_carte() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _secondes(3.0)
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	heros.get_node("CombatJoueur").intouchable = true
	heros.global_position = Vector3(81.0, 0.5, 9.0)  # dans la cour, au repère de l'étape


# Abat ceux de la vague, et eux seuls, jusqu'à [param voulues] vagues tenues.
func _tenir(voulues: int) -> void:
	for i in 900:
		if _tenues() >= voulues:
			return
		var vagues := get_first_node_in_group("vagues")
		if vagues != null and vagues.en_cours():
			for e: Variant in vagues.ennemis_vivants():
				if is_instance_valid(e) and e.est_vivant():
					e.subir_degats(10000000)
					_abattus += int(not e.est_vivant())
		await _secondes(0.5)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var reglages: Dictionary = Recit.quete(QUETE)["etapes"][1]["reglages"]
	reglages["pause_s"] = 1.0
	reglages["premiere_pause_s"] = 1.0
	root.get_node("Joueur").personnage.immortel = true
	await _ouvrir_la_carte()
	var d = root.get_node("Histoire").deroulement
	d.preparer(10)
	d.finir_etape("mur")
	_verifier(str(d.etape_en_cours().get("id", "")) == "armee", "l'étape de l'armée")
	await _tenir(4)
	_verifier(_tenues() == 4, "quatre vagues tenues (%d), étape « %s »" % [_tenues(), d.etape_en_cours().get("id", "")])
	print("   la carte est rouverte")
	await _ouvrir_la_carte()
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("les dix vagues reprennent : 4 déjà tenues")), "rouverte, les vagues reprennent après la quatrième")
	await _tenir(10)
	_verifier(_tenues() == 10, "dix vagues tenues (%d), %d ennemis abattus" % [_tenues(), _abattus])
	await _secondes(2.0)
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("passage : Thibault ")), "l'histoire dit si Thibault revient")
	_verifier(str(d.etape_en_cours().get("id", "")) == "noms", "puis Roland attend près du mur des noms (« %s »)" % d.etape_en_cours().get("id", ""))
	_verifier(not _lignes.any(func(l: String) -> bool: return l.contains("de secours")), "aucun repère de secours")
	for l: String in _lignes:
		if l.contains("[histoire]") and (l.contains("vague ") or l.contains("Thibault") or l.contains("étape ") or l.contains("mercenaires")):
			print("   journal : ", l.left(170))
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
