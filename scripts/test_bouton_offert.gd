extends SceneTree
## =============================================================================
## test_bouton_offert.gd — Le bouton spécial offert par un combat (BoutonSpecial.offrir)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_bouton_offert.gd
## Carte d'essai, en 1280×720 et 1920×1080. Une action offerte : le bouton s'allume au-dessus
## de la barre d'objets, jamais au milieu de l'écran, avec son nom ; pressé, l'action se fait
## et il brille. Pas possible : il reste montré, terne, la raison écrite, et le presser ne
## fait rien d'autre que la redire. Retirée : il s'éteint. Au journal : offert, possible ou
## non et pourquoi, utilisé, refusé, retiré, une ligne par changement. Le système éteint : rien.

const Cartes := preload("res://scripts/cartes.gd")
const BoutonSpecial := preload("res://scripts/bouton_special.gd")
const ID := "essai_jeter_pierre"
const NOM := "Jeter la pierre"
const ICONE := "res://assets/icones/objets/pierre.svg"

var _echecs := 0
var _notes: Array[String] = []
var _faites := 0
var _refus := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _faire() -> String:
	if _refus == "":
		_faites += 1
	return _refus


func _lancer() -> void:
	print("=== Le bouton spécial offert par un combat ===")
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void:
		if "[bouton]" in t and ID in t:
			_notes.append(t))
	Catalogue.choisir_reglages("essai")
	var scene: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(40)
	root.get_node("Joueur").personnage.invulnerable = true
	var heros := get_first_node_in_group("joueur") as Node3D
	_verifier(BoutonSpecial.offrir(heros, ID, NOM, ICONE, _faire), "carte d'essai : l'action est offerte")
	var bouton: Node = heros.get_node(BoutonSpecial.NOM)
	await _images(20)
	_verifier(bouton.allume() and bouton.action() == ID and bouton.texte() == NOM and bouton.possible(),
		"le bouton s'allume avec son nom (« %s », %s)" % [bouton.texte(), bouton.action()])
	_verifier(bouton.get_node("Racine/Bouton/Icone").texture != null, "son icône est dedans")
	_verifier(_note("offert, possible") and _note("montré"), "au journal : offert, puis montré %s" % [_notes])
	for taille in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = taille
		await _images(6)
		_la_place(bouton, taille)
	root.size = Vector2i(1280, 720)
	await _images(6)
	# Pressé : l'action se fait, et il brille.
	bouton.presser("essai")
	_verifier(_faites == 1 and bouton._eclat == 1.0 and _note("utilisé (essai)"), "pressé : l'action se fait une fois, il brille, et c'est au journal")
	# L'action elle-même refuse : sa raison s'écrit sous le bouton.
	_refus = "Plus de pierre"
	bouton.presser("essai")
	_verifier(_faites == 1 and bouton.texte() == "Plus de pierre" and _note("refusé (essai) — Plus de pierre"),
		"l'action refuse : sa raison sous le bouton (« %s ») et au journal" % bouton.texte())
	_refus = ""
	await _images(120)  # le refus s'efface
	# Offerte, mais pas possible maintenant : montrée, terne, avec la raison.
	var lignes := _notes.size()
	for i in 10:
		BoutonSpecial.offrir(heros, ID, NOM, ICONE, _faire, "Trop loin de lui")
		await _images(2)
	_verifier(bouton.allume() and not bouton.possible() and bouton.texte() == NOM + " — Trop loin de lui",
		"pas possible : il reste montré, la raison écrite (« %s »)" % bouton.texte())
	_verifier(_notes.size() == lignes + 1 and _note("plus possible — Trop loin de lui"), "une seule ligne au journal pour dix redites (%d)" % (_notes.size() - lignes))
	_verifier(bouton.get_node("Racine/Bouton/Icone").modulate.r < 0.6, "terne : son icône s'éteint")
	bouton.presser("essai")
	_verifier(_faites == 1 and _note("refusé (essai) — Trop loin de lui"), "pressé quand même : rien ne se fait, la raison est redite")
	await _images(120)
	BoutonSpecial.offrir(heros, ID, NOM, ICONE, _faire)
	await _images(4)
	_verifier(bouton.possible() and bouton.texte() == NOM and _notes[-1].contains("possible") and not _notes[-1].contains("plus possible"),
		"de nouveau possible : il se rallume, dit au journal")
	# Retirée : éteint.
	BoutonSpecial.retirer(heros, ID)
	BoutonSpecial.retirer(heros, ID)
	await _images(4)
	_verifier(bouton.action() != ID and _notes.filter(func(n: String) -> bool: return "retiré" in n).size() == 1,
		"retirée : le bouton ne la montre plus, une ligne au journal")
	# Le système éteint : rien.
	Catalogue.forcer_systeme(BoutonSpecial.SYSTEME_OFFRIR, false)
	lignes = _notes.size()
	_verifier(not BoutonSpecial.offrir(heros, ID, NOM, ICONE, _faire), "le système éteint : offrir ne fait rien")
	await _images(4)
	_verifier(bouton.action() != ID and _notes.size() == lignes, "rien ne se montre, rien au journal")
	Catalogue.forcer_systeme(BoutonSpecial.SYSTEME_OFFRIR, true)
	scene.free()
	await _images(2)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Au-dessus de la barre d'objets, centré sur elle, dans le bas de l'écran : jamais au milieu.
func _la_place(bouton: Node, taille: Vector2i) -> void:
	var ecran := root.get_visible_rect().size
	var rond: Rect2 = (bouton.get_node("Racine/Bouton") as Control).get_global_rect()
	var barre := root.find_child("BarreObjets", true, false) as Control
	var dessus := true
	if barre != null and barre.is_visible_in_tree():
		var objets := barre.get_global_rect()
		dessus = rond.end.y <= objets.position.y + 1.0 and absf(rond.get_center().x - objets.get_center().x) < 2.0
	_verifier(dessus and rond.position.y > ecran.y * 0.55 and rond.end.y < ecran.y and rond.size.x >= 60.0,
		"%s : grand (%d px), au-dessus de la barre d'objets, dans le bas de l'écran %s" % [taille, roundi(rond.size.x), rond])


func _note(texte: String) -> bool:
	return _notes.any(func(n: String) -> bool: return texte in n)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
