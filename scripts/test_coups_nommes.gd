extends SceneTree
## =============================================================================
## test_coups_nommes.gd — Aucun script ne blesse le héros sans dire qui et avec quoi
## =============================================================================
##   godot --headless --path . -s res://scripts/test_coups_nommes.gd
## Il lit tous les scripts du jeu, ceux d'aujourd'hui comme ceux de demain. Un coup sans
## nom s'écrirait « origine inconnue » au journal : on ne saurait pas ce qui a tué.
##
## Ce test échoue sur ton script ? Dans la même fonction, juste avant de blesser :
##     get_node("/root/Debug").annoncer_attaque(self, "griffe")      # qui, avec quoi
##     combat.recevoir_degats(degats, false, personnage.obtenir_nom())  # pour l'écran de fin
## Une fonction qui ne fait que transmettre le coup d'un autre va dans TRANSMET, avec sa
## raison ; celles qui l'appellent sont alors contrôlées à leur tour (voir COUPS).

## Ce qui blesse le héros. Le reste (recevoir la vie d'un ennemi...) ne regarde pas ce test.
const COUPS := [
	"\\.recevoir_degats\\(", "\\.recevoir_part_de_vie\\(", "\\.tuer\\(",
	"(?i)stats\\w*(\"\\))?\\.blesser\\(",
	"\\b(AutoAttaque|CoupsPlafonnes)\\.frapper\\(", "\\bExplosion\\.(blesser|declencher|blesser_autour)\\(",
	# Par un nom écrit en texte : call_group("…", "tuer").
	"\"(recevoir_degats|recevoir_part_de_vie)\"", "call\\w*\\([^)]*\"tuer\"",
]
## Ceux dont un argument dit l'auteur : { fonction: son rang }.
const NOMS_EN_ARGUMENT := {"recevoir_degats": 2, "recevoir_part_de_vie": 1, "tuer": 1}
## Ce qui donne un nom au coup qui suit. coup_donne : ennemi.gd, écouté par debug_combat.gd.
const NOMME := "\\b(annoncer_attaque|annoncer_coup|Punitions\\.annoncer|_annoncer_l_attaque)\\(|\\bcoup_donne\\.emit\\(|\"annoncer_attaque\""
## « script.gd:fonction » -> pourquoi elle n'annonce rien elle-même.
const TRANSMET := {
	"combat_joueur.gd:tuer": "la porte d'entrée des coups : l'appelant a annoncé",
	"combat_joueur.gd:recevoir_degats": "la porte d'entrée des coups : l'appelant a annoncé",
	"combat_joueur.gd:recevoir_part_de_vie": "la porte d'entrée des coups : l'appelant a annoncé",
	"encaisse.gd:encaisser": "appelée par tuer(), qui a déjà reçu le nom",
	"auto_attaque.gd:frapper": "ses appelants sont contrôlés",
	"coups_plafonnes.gd:frapper": "ses appelants sont contrôlés",
	"explosion.gd:blesser": "ses appelants sont contrôlés",
	"stats_vitales_joueur.gd:blesser": "ses appelants sont contrôlés",
	"punitions.gd:appliquer": "elle appelle sa propre fonction annoncer(), juste avant",
	"punitions.gd:payer_une_part": "elle appelle sa propre fonction annoncer(), juste avant",
	"effet_objet.gd:appliquer": "un objet lancé par le héros : il ne vise que les ennemis",
	"effet_objet.gd:_projeter_autour": "appelée par appliquer() : elle ne vise que les ennemis",
	"projectile.gd:autour": "l'attaque du héros en zone : elle ne vise que les ennemis",
}
## Le combat final n'a pas d'écran de fin qui cite l'auteur : le journal suffit.
const SANS_ARGUMENT := "res://scripts/boss_final/"

var _nb := 0
var _echecs := 0
var _coups: Array[RegEx] = []
var _nomme := RegEx.create_from_string(NOMME)
var _fonction := RegEx.create_from_string("^(?:static )?func (\\w+)")
var _heros := RegEx.create_from_string("(\\w+)\\s*(?::\\s*\\w+)?\\s*:?=\\s*[^#]*/root/Joueur\"\\)\\.personnage\\s*$")
var _vus := 0
var _transmises := {}


func _initialize() -> void:
	for motif: String in COUPS:
		_coups.append(RegEx.create_from_string(motif))
	_tester_le_garde()
	var fautes: Array[String] = []
	var scripts := _scripts("res://scripts")
	for chemin: String in scripts:
		fautes.append_array(_fautes(chemin, FileAccess.get_file_as_string(chemin)))
	print("%d scripts lus, %d coups portés au héros ou transmis" % [scripts.size(), _vus])
	_verifier(scripts.size() > 200 and _vus > 25, "le garde voit bien les scripts et leurs coups")
	_verifier(fautes.is_empty(), "chaque coup dit qui frappe et avec quoi")
	for faute in fautes:
		print("        " + faute)
	for cle: String in TRANSMET:
		_verifier(_transmises.has(cle), "l'exception « %s » sert encore" % cle)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _scripts(dossier: String) -> Array[String]:
	var trouves: Array[String] = []
	for nom in DirAccess.get_files_at(dossier):
		if nom.ends_with(".gd") and not nom.begins_with("test_"):
			trouves.append(dossier + "/" + nom)
	for nom in DirAccess.get_directories_at(dossier):
		trouves.append_array(_scripts(dossier + "/" + nom))
	return trouves


# Les coups sans nom de ce script : « chemin:ligne, fonction : pourquoi ».
func _fautes(chemin: String, source: String) -> Array[String]:
	var fautes: Array[String] = []
	var lignes := source.split("\n")
	var sien := _heros_du_script(lignes)
	var fonction := ""
	var annonce := false
	for i in lignes.size():
		var ligne := _sans_commentaire(lignes[i])
		var debut := _fonction.search(ligne)
		if debut != null:
			fonction = debut.get_string(1)
			annonce = false
		annonce = annonce or _nomme.search(ligne) != null
		var blesse := _coups.any(func(motif: RegEx) -> bool: return motif.search(ligne) != null) \
			or sien.any(func(nom: String) -> bool: return (nom + ".modifier_pv(-") in ligne)
		if not blesse:
			continue
		_vus += 1
		var cle := chemin.get_file() + ":" + fonction
		if TRANSMET.has(cle):
			_transmises[cle] = true
			continue
		var ou := "%s:%d, %s()" % [chemin, i + 1, fonction]
		if not annonce:
			fautes.append(ou + " : rien n'annonce ce coup au journal (Debug.annoncer_attaque)")
		if chemin.begins_with(SANS_ARGUMENT):
			continue
		for appel: String in NOMS_EN_ARGUMENT:
			var ici := ligne.find("." + appel + "(")
			if ici < 0:
				continue
			var arguments := _arguments("\n".join(lignes.slice(i)).substr(ici + appel.length() + 2))
			var rang: int = NOMS_EN_ARGUMENT[appel]
			if arguments.size() <= rang or arguments[rang] == "\"\"":
				fautes.append(ou + " : %s() ne reçoit pas le nom de l'auteur" % appel)
	return fautes


# Les variables où ce script garde la fiche du héros. « personnage » tout court est
# souvent celle d'un ennemi : elle ne compte que prise dans /root/Joueur.
func _heros_du_script(lignes: PackedStringArray) -> Array[String]:
	var noms: Array[String] = ["/root/Joueur\").personnage"]
	for ligne in lignes:
		var vu := _heros.search(_sans_commentaire(ligne))
		if vu != null:
			noms.append(vu.get_string(1))
	return noms


func _sans_commentaire(ligne: String) -> String:
	var dans_un_texte := false
	for i in ligne.length():
		if ligne[i] == "\"" and (i == 0 or ligne[i - 1] != "\\"):
			dans_un_texte = not dans_un_texte
		elif ligne[i] == "#" and not dans_un_texte:
			return ligne.left(i)
	return ligne


# Ce qui suit la parenthèse ouvrante, jusqu'à celle qui la ferme, même lignes plus bas.
func _arguments(suite: String) -> PackedStringArray:
	var trouves := PackedStringArray()
	var profondeur := 0
	var dans_un_texte := false
	var depuis := 0
	for i in suite.length():
		var c := suite[i]
		if c == "\"":
			dans_un_texte = not dans_un_texte
		elif dans_un_texte:
			continue
		elif c in "([{":
			profondeur += 1
		elif c in ")]}" and profondeur > 0:
			profondeur -= 1
		elif c in ",)" and profondeur == 0:
			trouves.append(suite.substr(depuis, i - depuis).strip_edges())
			depuis = i + 1
			if c == ")":
				break
	return trouves


# Le garde sait-il encore voir une faute ? De petits scripts inventés.
func _tester_le_garde() -> void:
	var nommer := "\tDebug.annoncer_attaque(self, \"griffe\")\n"
	for cas: Array in [
		["un coup annoncé, avec son auteur", nommer + "\tcombat.recevoir_degats(5, false, nom)", 0],
		["le même sur plusieurs lignes", nommer + "\tcombat.recevoir_degats(roundi(\n\t\tmaximum * part(2, 3)), true,\n\t\tnom)", 0],
		["rien d'annoncé", "\tcombat.recevoir_degats(5, false, nom)", 1],
		["annoncé dans une autre fonction", nommer + "func autre():\n\tcombat.recevoir_degats(5, false, nom)", 1],
		["annoncé seulement en commentaire", "\t# annoncer_attaque(self)\n\tcombat.recevoir_degats(5, false, nom)", 1],
		["sans auteur", nommer + "\tcombat.recevoir_degats(maxi(5, 6))", 1],
		["auteur vide", nommer + "\tcombat.tuer(true, \"\")", 1],
		["une blessure directe", "\tjoueur.get_node(\"StatsVitales\").blesser(5)", 1],
		["la vie du héros baissée à la main", "\tvar h := get_node(\"/root/Joueur\").personnage\n\th.modifier_pv(-5)", 1],
		["la vie d'un ennemi", "\tpersonnage.modifier_pv(-montant)", 0],
		["par un texte", "\tcombat.call_deferred(\"tuer\", true)", 1],
		["un coup régulier", "\tAutoAttaque.frapper(joueur, rarete)", 1],
	]:
		var fautes := _fautes("res://scripts/invente.gd", "func essai():\n" + cas[1])
		_verifier(fautes.size() == cas[2], "le garde, %s : %d faute(s)" % [cas[0], fautes.size()])
	_vus = 0
