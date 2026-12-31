extends SceneTree
## =============================================================================
## test_vague_stop_quete.gd — /vague stop met le combat de la quête 2 en pause
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vague_stop_quete.gd
## Sans aucune option. Sur la vraie carte d'essai, quête 2 : la vague vient, et la quête ne
## se met jamais en pause d'elle-même. /vague stop : elle s'en va, la réponse dit comment
## reprendre, une ligne au journal ; 10 s après, aucun ennemi n'est revenu. Le panneau des
## essais montre « Reprendre ce combat » et « Passer cette quête » : reprendre, la vague
## repart ; passer, la quête 3 commence. Code 1 si échec ; à la première erreur de script,
## il s'arrête aussitôt (code 1), sans attendre la fin de l'essai.

const Cartes := preload("res://scripts/cartes.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")

## Les erreurs de script, même celles d'un autre fichier : la première arrête l'essai.
class Oreille extends Logger:
	var erreurs: Array[String] = []

	func _log_error(fonction: String, fichier: String, ligne: int, _code: String, raison: String,
			_notifier: bool, sorte: int, _piles: Array[ScriptBacktrace]) -> void:
		if sorte == ERROR_TYPE_SCRIPT:
			erreurs.append("%s:%d %s : %s" % [fichier, ligne, fonction, raison])


var _oreille := Oreille.new()
var _echecs := 0
var _lignes: Array[String] = []
var _heros: CharacterBody3D
var _acte: Node


func _initialize() -> void:
	OS.add_logger(_oreille)
	_lancer.call_deferred()


func _process(_delta: float) -> bool:
	if _oreille.erreurs.is_empty():
		return false
	print("[ECHEC] erreur de script, l'essai s'arrête : ", _oreille.erreurs[0])
	print("=== %d échec(s) ===" % (_echecs + 1))
	quit(1)
	return true


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	var histoire: Node = root.get_node("Histoire")
	_acte = Acte.ici(carte)
	_heros = get_first_node_in_group("joueur")
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	var d = histoire.deroulement
	d.tout_jouer = true
	var vagues := get_first_node_in_group("vagues")
	var horloge := Horloge.de(_acte)
	var panneau: Node = carte.find_child("PanneauEssais", true, false)
	var chateau := get_first_node_in_group("chateau_cassable")

	print("\n-- La vague de la quête 2 vient ; la quête ne s'arrête pas seule --")
	d.preparer(2)
	_jusqu_aux_portes(d)
	_aller(Vector3(0, 0, 0))
	await _secondes(1.0)
	Horloge.imposee = 1
	_aller(Vector3(68, 0, -2))
	await _secondes(2.0)
	var grande: Node = chateau.portes.values().filter(func(p: Node) -> bool: return p.reglages["nom"] == "la grande porte")[0]
	for une: Node in chateau.portes.values():
		une.remettre({"coups": 0, "ouverte": une == grande})
	grande.basculer()  # « [porte] refermée » : l'étape « portes » est faite
	var t := await _attendre(func() -> bool: return not vagues.ennemis_vivants().is_empty(), 90.0)
	_verifier(t >= 0.0, "la vague est là en %.0f s (%d ennemis)" % [t, vagues.ennemis_vivants().size()])
	await _secondes(3.0)
	_verifier(not histoire.combat_en_pause and histoire.combat_en_cours(), "en plein combat, la quête n'est pas en pause d'elle-même")
	_verifier(panneau != null and panneau._combat.visible and panneau._arret.text == "Arrêter ce combat",
		"le panneau montre « Arrêter ce combat » et « Passer cette quête »")

	print("\n-- /vague stop, puis 10 s --")
	var deja := _lignes.size()
	var reponse: String = vagues.commande(PackedStringArray(["stop"]))
	print("        réponse : ", reponse)
	_verifier("/histoire_reprendre" in reponse and "Reprendre ce combat" in reponse, "la réponse dit comment reprendre")
	_verifier(_vu("[histoire] combat de la quête 2 arrêté (/vague stop)", deja), "une ligne au journal")
	_verifier(histoire.combat_en_pause, "la quête est en pause")
	var plus := 0
	for i in 20:
		await _secondes(0.5)
		plus = maxi(plus, vagues.restants())
	_verifier(plus == 0 and not vagues.en_cours() and horloge.en_cours() != "vagues",
		"10 s après, aucun ennemi n'est revenu (au plus %d, vagues %s, horloge « %s »)" % [plus, vagues.en_cours(), horloge.en_cours()])
	for ligne: String in _lignes.slice(deja):
		if ligne.begins_with("[vagues]") or ligne.begins_with("[histoire]"):
			print("          ", ligne)
	await _secondes(1.0)
	_verifier(panneau != null and panneau._combat.visible and panneau._arret.text == "Reprendre ce combat",
		"le panneau montre « Reprendre ce combat »")

	print("\n-- Reprendre ce combat (bouton) --")
	deja = _lignes.size()
	if panneau != null:
		panneau.arreter_ou_reprendre()
	_verifier(not histoire.combat_en_pause and _vu("[histoire] combat de la quête 2 repris (bouton « Reprendre ce combat »)", deja), "repris, au journal")
	t = await _attendre(func() -> bool: return vagues.en_cours() and vagues.restants() > 0, 60.0)
	_verifier(t >= 0.0, "la vague repart en %.0f s" % t)

	print("\n-- Passer cette quête (bouton) --")
	deja = _lignes.size()
	if panneau != null:
		panneau.passer_la_quete()
	await _secondes(1.0)
	var en_cours: Dictionary = d.quete_en_cours()
	print("        en cours : ", en_cours.get("titre", "aucune"))
	_verifier(int(en_cours.get("numero", 0)) == 3, "la quête 3 commence")
	_verifier(_vu("[histoire] quête 2 passée (bouton « Passer cette quête »)", deja), "passée, au journal")
	_verifier(not histoire.combat_en_pause, "plus de pause")
	Horloge.imposee = 0
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _vu(debut: String, depuis: int) -> bool:
	return _lignes.slice(depuis).any(func(l: String) -> bool: return l.begins_with(debut))


# Le temps qu'il a fallu, -1 si jamais en [param max_s].
func _attendre(condition: Callable, max_s: float) -> float:
	var t := 0.0
	while t < max_s:
		if condition.call():
			return t
		await _secondes(0.5)
		t += 0.5
	return -1.0


func _aller(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(_acte, Vector3(ou.x, 60.0, ou.z))
	_heros.global_position = Vector3(ou.x, (y if y != null else ou.y) + 0.3, ou.z)
	_heros.velocity = Vector3.ZERO


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


# Le tremplin, la grande porte, Gaspard, le point de talent : joués pour de bon par
# test_histoire_quete2 ; ici, ils sont faits, et les portes attendent.
func _jusqu_aux_portes(d) -> void:
	for etape: String in ["souffle", "route", "bombes", "point"]:
		d.finir_etape(etape)
