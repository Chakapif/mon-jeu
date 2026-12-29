extends SceneTree
## =============================================================================
## test_sorts_en_pourcentage.gd — Un sort vaut un % de l'attaque automatique
## =============================================================================
##   godot --headless --path . -s res://scripts/test_sorts_en_pourcentage.gd
## Carte d'essai : l'attaque a les nombres choisis, chaque sort qui blesse a son pourcentage,
## doubler l'attaque les double tous, et l'info-bulle dit ce que le coup fait.
## Carte de jeu et Jeanzantest : rien ne change.

const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const Regle := preload("res://scripts/regle_degats.gd")
const Butin := preload("res://scripts/butin.gd")
const Fournisseur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
## Un coup automatique au niveau 60, arme légendaire, sans talent et sans les six
## caractéristiques (elles comptent la qualité autrement).
const ATTAQUES := {"epee": 309, "baton": 273, "arc": 390, "arbalete": 390}
## Écart permis : les bases des sorts sont des nombres entiers.
const MARGE := 0.015

var _echecs := 0
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	for carte: String in ["", "essai+jeanzantest"]:
		_ailleurs(carte)
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("caracteristiques", false)
	_joueur.reinitialiser()
	for arme: String in ["epee", "baton", "arc", "arbalete"]:
		_les_nombres_choisis(arme)
		_doubler(arme)
	_info_bulle()
	_meme_dans_un_combat_de_boss()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tenir(arme: String, niveau: int, qualite := "commun") -> void:
	var p: Personnage = _joueur.personnage
	p.perdre_les_niveaux()
	p.gagner_niveaux(niveau - 1)
	p.equipement.equiper_objet("arme", Butin.cle(arme, qualite, niveau))


# Ceux que cette arme peut lancer, tels que la barre les range.
func _sorts() -> Array:
	return Regle.attaques().filter(func(c: Dictionary) -> bool:
		return not c.get("automatique", false) and not c.has("remplace") \
			and c.get("demande_arme", "") in ["", "distance" if _joueur.tire() else "contact"]) \
		.map(func(c: Dictionary) -> String: return c["id"])


func _force(id: String) -> int:
	var c: Dictionary = _joueur.capacite(id)
	return _joueur.degats_du_sort(int(c["degats"]), c, _joueur.personnage.bonus_de_degats())


func _ailleurs(carte: String) -> void:
	print("\n-- %s : rien ne change --" % ("Carte de jeu" if carte == "" else "Jeanzantest"))
	Catalogue.choisir_reglages(carte)
	_joueur.reinitialiser()
	_verifier(not ForceDesSorts.actif(), "le système est éteint")
	var arme: String = _joueur.personnage.equipement.obtenir("arme")
	var changes := Catalogue.lister_capacites().filter(func(c: Dictionary) -> bool:
		return _joueur.capacite(c["id"]) != Catalogue.capacite_selon_arme(c["id"], arme))
	_verifier(changes.is_empty(), "%d sorts, tous comme dans les données %s" % [Catalogue.lister_capacites().size(), changes])


func _les_nombres_choisis(arme: String) -> void:
	print("\n-- %s : les nombres choisis --" % arme)
	_tenir(arme, 60, "legendaire")
	var attaque: int = _joueur.attaque_automatique()
	_verifier(absf(attaque - ATTAQUES[arme]) <= ATTAQUES[arme] * MARGE, "un coup de %d, sans talent (voulu : %d)" % [attaque, ATTAQUES[arme]])
	for id: String in _sorts():
		var fiche := Catalogue.capacite_selon_arme(id, _joueur.personnage.equipement.obtenir("arme"))
		var part := ForceDesSorts.pour_cent(fiche["id"], _joueur.colonne_de_l_arme())
		_verifier(part > 0.0 and absf(_force(id) - attaque * part / 100.0) <= maxf(attaque * part / 100.0 * MARGE, 1.0),
			"%s : %d %% de l'attaque, soit %d" % [fiche["nom"], part, _force(id)])


# Un héros de niveau 11 et son arme à niveau frappent deux fois plus fort qu'au niveau 1.
func _doubler(arme: String) -> void:
	_tenir(arme, 1)
	var attaque: int = _joueur.attaque_automatique()
	var avant := {}
	for id: String in _sorts():
		avant[id] = _force(id)
	_tenir(arme, 11)
	_verifier(absi(_joueur.attaque_automatique() - 2 * attaque) <= 1, "%s : l'attaque double (%d, %d)" % [arme, attaque, _joueur.attaque_automatique()])
	var faux := avant.keys().filter(func(id: String) -> bool: return absi(_force(id) - 2 * avant[id]) > 1)
	_verifier(not avant.is_empty() and faux.is_empty(), "%s : ses %d sorts doublent aussi %s" % [arme, avant.size(), faux])
	# L'outil d'essai : l'attaque fixée à une valeur, chaque sort en garde sa part.
	_joueur.attaque_fixee = 1000
	faux = avant.keys().filter(func(id: String) -> bool:
		return _force(id) != roundi(1000.0 * int(_joueur.capacite(id)["degats"]) / _joueur.base_automatique()))
	_verifier(_joueur.attaque_automatique() == 1000 and faux.is_empty(), "%s : attaque fixée à 1000, ses sorts suivent %s" % [arme, faux])
	_joueur.attaque_fixee = 0


func _info_bulle() -> void:
	print("\n-- L'info-bulle --")
	_tenir("arc", 60, "legendaire")
	var donnees := Fournisseur.new(_joueur)
	for id: String in ["coup_puissant", "boule_de_feu", "tir_en_eventail"]:
		var texte: String = donnees._detail_du_sort(id)
		var voulu := "%d %% de ton attaque, soit %d" % [roundi(100.0 * _force(id) / _joueur.attaque_automatique()), _force(id)]
		_verifier(voulu in texte, "%s : « %s »" % [id, texte.replace("\n", " / ")])
	_verifier("× 3" in donnees._detail_du_sort("tir_en_eventail"), "l'éventail dit ses trois flèches")
	var pluie: String = donnees._detail_du_sort("pluie_fleches_elfe")
	var tout := 10 * _force("pluie_fleches_elfe")
	_verifier("soit %d (10 coups à" % tout in pluie, "pluie de flèches : le total, puis la part d'une flèche : « %s »" % pluie.replace("\n", " / "))


# La vie d'un boss et l'attaque ne dépendent pas du réglage des sorts ni du rythme.
func _meme_dans_un_combat_de_boss() -> void:
	print("\n-- Contre un boss --")
	_tenir("arc", 60, "legendaire")
	var attaque: int = _joueur.attaque_automatique()
	var barre: CanvasLayer = load("res://scripts/barre_boss.gd").new()
	root.add_child(barre)
	barre.visible = true
	_verifier(_joueur.attaque_automatique() == attaque, "le même coup : %d" % attaque)
	barre.free()
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/vie_selon_niveau.json"))
	_verifier(reference["barre_de_reference"].all(func(id: String) -> bool: return reference["fiches_de_reference"].has(id)),
		"la vie des boss a ses propres nombres pour chacun de ses sorts")
