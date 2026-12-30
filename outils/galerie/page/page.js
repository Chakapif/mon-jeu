"use strict";
// Tous les textes passent par textContent : rien n'est jamais lu comme du HTML.
const $ = (id) => document.getElementById(id);
const CHOIX = [["prends", "Je prends"], ["peut-etre", "Peut-être"], ["non", "Trop cartoon / non"]];
const vues = new Map(); // image affichée pour chaque candidat : la même en petit et en grand
let sujets = [], courant = null, dessine = "", dernier = "", plein = -1, minuterie = 0, arrivee = true;
let file = Promise.resolve();

const sujetCourant = () => sujets.find((s) => s.id === courant);
const premierEnAttente = () => sujets.find((s) => !s.complet);

function creer(nom, classe, texte) {
  const e = document.createElement(nom);
  if (classe) e.className = classe;
  if (texte !== undefined) e.textContent = texte;
  return e;
}

// --- Commentaires : chaque frappe est gardée dans le navigateur, puis envoyée ; effacée d'ici une fois enregistrée.
const PREFIXE = "galerie:brouillon:";
const secours = new Map(); // si le navigateur refuse sa mémoire
const attentes = new Map();
const notes = new Map();
const refuses = new Set(); // refusés par la galerie (sujet disparu) : gardés ici, sans insister

function garder(cle, valeur) {
  secours.set(cle, valeur);
  try { localStorage.setItem(PREFIXE + cle, JSON.stringify(valeur)); } catch { /* reste dans « secours » */ }
}
function brouillon(cle) {
  try {
    const v = JSON.parse(localStorage.getItem(PREFIXE + cle));
    if (v && typeof v.texte === "string") return v;
  } catch { /* illisible */ }
  return secours.get(cle);
}
function oublier(cle) {
  secours.delete(cle);
  try { localStorage.removeItem(PREFIXE + cle); } catch { /* rien à effacer */ }
}
function clesGardees() {
  const cles = new Set(secours.keys());
  try {
    for (const k of Object.keys(localStorage)) if (k.startsWith(PREFIXE)) cles.add(k.slice(PREFIXE.length));
  } catch { /* « secours » suffit */ }
  return cles;
}

const cleTexte = (sujet, numero) => sujet + "/" + (numero ?? "");
const texteDe = (s, c) => brouillon(cleTexte(s.id, c?.numero))?.texte ?? (c ? c.commentaire : s.remarque);

function noter(cle, texte) {
  notes.set(cle, texte);
  for (const e of document.querySelectorAll(".etat-texte")) if (e.dataset.cle === cle) e.textContent = texte;
}

async function envoyer(cle) {
  clearTimeout(attentes.get(cle));
  attentes.delete(cle);
  const b = brouillon(cle);
  if (!b) return;
  const coupe = cle.indexOf("/");
  const corps = { sujet: cle.slice(0, coupe), candidat: cle.slice(coupe + 1) || null, reponse: "commentaire", texte: b.texte, image: b.image };
  noter(cle, "Enregistrement…");
  try {
    await demander("/api/reponse", corps);
  } catch (e) {
    if (e.refus) refuses.add(cle);
    noter(cle, "Pas encore enregistré. Ton texte est gardé ici" + (e.refus ? "." : ", je réessaie."));
    return;
  }
  if (brouillon(cle)?.texte !== b.texte) return; // il a continué à écrire : l'envoi suivant s'en charge
  oublier(cle);
  noter(cle, b.texte.trim() ? "✓ Enregistré" : "✓ Commentaire vidé");
}

// Une zone de texte ; « qui » rend le candidat visé, ou rien pour tout le sujet.
function zone(champ, etat, qui) {
  champ.maxLength = 4000;
  champ.addEventListener("focus", annulerSuite);
  champ.addEventListener("input", () => {
    annulerSuite();
    const c = qui(), cle = cleTexte(courant, c?.numero);
    garder(cle, { texte: champ.value, image: c ? c.images[rang(c)].fichier : null });
    refuses.delete(cle);
    noter(cle, "…");
    for (const autre of document.querySelectorAll("textarea")) {
      if (autre !== champ && autre.dataset.cle === cle) autre.value = champ.value;
    }
    clearTimeout(attentes.get(cle));
    attentes.set(cle, setTimeout(() => envoyer(cle), 1000));
  });
  champ.addEventListener("blur", () => envoyer(champ.dataset.cle));
}

function remplir(champ, etat, s, c) {
  const cle = cleTexte(s.id, c?.numero);
  champ.dataset.cle = etat.dataset.cle = cle;
  champ.value = texteDe(s, c);
  etat.textContent = notes.get(cle) ?? "";
}

// Une demande à la fois, dans l'ordre des clics.
function demander(chemin, corps) {
  const tour = file.then(async () => {
    const options = corps && { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(corps) };
    let reponse;
    try {
      reponse = await fetch(chemin, options || { cache: "no-store" });
    } catch {
      throw new Error("La galerie est arrêtée : ta réponse n'est pas enregistrée. Relance-la avec « galerie demarrer ».");
    }
    if (!reponse.ok) {
      const detail = await reponse.json().catch(() => ({}));
      throw Object.assign(new Error("Pas enregistré : " + (detail.erreur || "erreur " + reponse.status)), { refus: true });
    }
    const texte = await reponse.text();
    $("panne").hidden = true;
    if (texte !== dernier) {
      dernier = texte;
      sujets = JSON.parse(texte);
      afficher();
    }
  });
  file = tour.catch((e) => {
    $("panne").textContent = e.message;
    $("panne").hidden = false;
  });
  return tour;
}

async function repondre(reponse, numero) {
  const s = sujetCourant();
  if (!s) return;
  const etaitComplet = s.complet;
  annulerSuite();
  try {
    await demander("/api/reponse", { sujet: s.id, candidat: numero ?? null, reponse, remarque: texteDe(s) });
  } catch { return; }
  if (courant !== s.id) return;
  const complet = sujetCourant()?.complet;
  if (plein >= 0) {
    const suivant = complet ? -1 : prochainSansReponse();
    if (suivant >= 0) montrerPlein(suivant); else fermerPlein();
  }
  if (complet && !etaitComplet && document.activeElement?.tagName !== "TEXTAREA") {
    $("suite").hidden = false;
    minuterie = setTimeout(() => { annulerSuite(); choisirSujet(premierEnAttente()?.id ?? null); }, 1500);
  }
}

function annulerSuite() {
  clearTimeout(minuterie);
  minuterie = 0;
  $("suite").hidden = true;
}

function prochainSansReponse() {
  const c = sujetCourant().candidats;
  for (let i = 1; i <= c.length; i++) {
    const n = (plein + i) % c.length;
    if (!c[n].reponse) return n;
  }
  return -1;
}

// Les flèches changent l'image montrée, jamais la réponse.
const cle = (c) => courant + "/" + c.numero;
const rang = (c) => Math.min(vues.get(cle(c)) ?? 0, c.images.length - 1);

function tourner(i, pas) {
  const c = sujetCourant().candidats[i];
  vues.set(cle(c), (rang(c) + pas + c.images.length) % c.images.length);
  montrerImage($("candidats").children[i].querySelector(".cadre"), c);
  if (plein === i) montrerImage($("plein-cadre"), c);
  preparer(c);
}

function montrerImage(cadre, c) {
  const n = c.images.length, r = rang(c), image = cadre.querySelector("img");
  if (image.getAttribute("src") !== c.images[r].src) image.src = c.images[r].src;
  image.alt = c.nom + (c.images[r].vue ? ", " + c.images[r].vue : "");
  for (const e of cadre.querySelectorAll(".fleche, .compteur")) e.hidden = n < 2;
  cadre.querySelector(".compteur").textContent = `${r + 1} / ${n}` + (c.images[r].vue ? " · " + c.images[r].vue : "");
}

// Seules les images voisines sont préparées, et seulement quand la souris arrive sur l'image.
function preparer(c) {
  const n = c.images.length;
  for (const pas of n < 2 ? [] : [1, n - 1]) new Image().src = c.images[(rang(c) + pas) % n].src;
}

function fleches(cadre, numero) {
  for (const [pas, signe, nom] of [[-1, "‹", "Image précédente"], [1, "›", "Image suivante"]]) {
    const b = creer("button", "fleche " + (pas < 0 ? "gauche" : "droite"), signe);
    b.type = "button";
    b.setAttribute("aria-label", nom);
    b.addEventListener("click", () => tourner(numero(), pas));
    cadre.append(b);
  }
  const compteur = creer("span", "compteur");
  compteur.setAttribute("aria-live", "polite");
  cadre.append(compteur);
}

function choisirSujet(id) {
  annulerSuite();
  fermerPlein();
  courant = id;
  $("repondus").open = false;
  afficher();
  scrollTo(0, 0);
}

function boutons(boite, action) {
  for (const [choix, libelle] of CHOIX) {
    const b = creer("button", "", libelle);
    b.type = "button";
    b.dataset.choix = choix;
    b.addEventListener("click", () => action(choix));
    boite.append(b);
  }
}

function presser(boite, reponse) {
  for (const b of boite.children) b.setAttribute("aria-pressed", String(b.dataset.choix === reponse));
}

function boutonSujet(x, texte) {
  const b = creer("button", "", texte);
  b.type = "button";
  if (x.id === courant) b.setAttribute("aria-current", "true");
  b.addEventListener("click", () => choisirSujet(x.id));
  return b;
}

function afficher() {
  const enAttente = sujets.filter((s) => !s.complet), attente = enAttente.length;
  $("compte").textContent = attente === 0 ? "Aucun sujet en attente. Les prochains s'afficheront ici tout seuls."
    : attente === 1 ? "1 sujet attend ta réponse" : attente + " sujets attendent ta réponse";
  document.title = attente ? `(${attente}) Galerie` : "Galerie";

  // Sujet retiré, rien d'affiché, ou page rouverte sur un sujet répondu : passer au premier qui attend.
  if (!sujetCourant() || (arrivee && sujetCourant().complet)) courant = premierEnAttente()?.id ?? null;
  arrivee = false;
  const s = sujetCourant();

  $("liste").replaceChildren(...enAttente.map((x) =>
    boutonSujet(x, `${x.titre} (${x.candidats.filter((c) => !c.reponse).length})`)));
  // Les sujets répondus restent à portée, dans une liste fermée, par ordre alphabétique.
  const repondus = sujets.filter((x) => x.complet).sort((a, b) => a.titre.localeCompare(b.titre, "fr"));
  $("repondus").hidden = repondus.length === 0;
  $("repondus-nombre").textContent = `déjà répondus (${repondus.length})`;
  $("repondus-liste").replaceChildren(...repondus.map((x) => boutonSujet(x, x.titre)));

  $("sujet").hidden = !s;
  if (!s) { dessine = ""; return; }

  // On ne reconstruit que si le contenu change : ni clignotement, ni remarque perdue.
  const forme = JSON.stringify([s.id, s.titre, s.question, s.multiple, s.candidats.map((c) => ({ ...c, reponse: 0, commentaire: 0 }))]);
  if (forme !== dessine) {
    const memeSujet = dessine && JSON.parse(dessine)[0] === s.id;
    dessine = forme;
    if (memeSujet) fermerPlein();
    const actif = document.activeElement, cle = actif?.dataset?.cle;
    const place = cle !== undefined && [actif.selectionStart, actif.selectionEnd];
    construire(s);
    remplir($("remarque"), $("note"), s);
    // Un sujet mis à jour pendant qu'il écrit : le curseur revient où il était.
    const meme = place && [...document.querySelectorAll("main textarea")].find((t) => t.dataset.cle === cle);
    if (meme) { meme.focus({ preventScroll: true }); meme.setSelectionRange(...place); }
  }
  [...$("candidats").children].forEach((carte, i) => {
    carte.dataset.reponse = s.candidats[i].reponse || "";
    presser(carte.querySelector(".choix"), s.candidats[i].reponse);
  });
  $("tout").hidden = s.multiple || s.candidats.length < 2;
  $("tout").setAttribute("aria-pressed", String(s.candidats.every((c) => c.reponse === "prends")));
  $("aucun").setAttribute("aria-pressed", String(s.aucun));
  if (plein >= 0) presser($("plein-choix"), s.candidats[plein].reponse);

  // Images du sujet suivant chargées d'avance.
  const suivant = sujets.find((x) => !x.complet && x.id !== s.id);
  if (suivant) for (const c of suivant.candidats) new Image().src = c.src;
}

function construire(s) {
  $("titre").textContent = s.titre;
  $("question").textContent = s.question;
  $("consigne").textContent = (s.multiple ? "Tu peux en prendre plusieurs."
    : s.candidats.length > 1 ? "Un seul à prendre, ou « Je prends tout » en bas." : "Un seul à prendre.")
    + " Clique sur une image pour l'agrandir."
    + (s.candidats.some((c) => c.images.length > 1) ? " Les flèches ‹ › montrent d'autres images du même." : "");
  $("candidats").replaceChildren(...s.candidats.map((c, i) => {
    const carte = creer("article", "carte");
    const cadre = creer("div", "cadre");
    const vue = creer("button", "vue");
    vue.type = "button";
    vue.setAttribute("aria-label", "Agrandir " + c.nom);
    const image = creer("img");
    vue.append(image);
    vue.addEventListener("click", () => montrerPlein(i));
    cadre.append(vue);
    cadre.addEventListener("pointerenter", () => preparer(c));
    fleches(cadre, () => i);
    montrerImage(cadre, c);
    const texte = creer("div", "texte");
    const fiche = creer("dl", "fiche");
    for (const [quoi, detail] of c.fiche) fiche.append(creer("dt", "", quoi), creer("dd", "", detail));
    fiche.hidden = c.fiche.length === 0;
    const manque = creer("p", "manque", (c.images.length === 1 ? "Une seule vue pour l'instant"
      : "Deux vues pour l'instant") + " : tu peux attendre les autres avant de trancher.");
    manque.hidden = c.images.length > 2;
    texte.append(creer("h2", "", `${c.numero}. ${c.nom}`), manque, creer("p", "", c.explication), fiche,
      creer("p", "source", `${c.auteur}, ${c.licence}`));
    const avis = creer("div", "avis"), champ = creer("textarea"), etat = creer("span", "etat-texte");
    champ.rows = 2;
    champ.placeholder = "Ton commentaire sur celui-ci (facultatif)";
    champ.setAttribute("aria-label", "Commentaire sur " + c.nom);
    etat.setAttribute("role", "status");
    zone(champ, etat, () => c);
    remplir(champ, etat, s, c);
    avis.append(champ, etat);
    const choix = creer("div", "choix");
    boutons(choix, (r) => repondre(r, c.numero));
    carte.append(cadre, texte, choix, avis);
    return carte;
  }));
}

function montrerPlein(i) {
  const c = sujetCourant()?.candidats;
  if (!c) return;
  const ouverture = plein < 0;
  plein = (i + c.length) % c.length;
  montrerImage($("plein-cadre"), c[plein]);
  preparer(c[plein]);
  $("avant").hidden = $("apres").hidden = c.length < 2;
  $("plein-nom").textContent = `${c[plein].numero}. ${c[plein].nom} (${plein + 1} sur ${c.length})`;
  presser($("plein-choix"), c[plein].reponse);
  if (document.activeElement === $("plein-texte")) $("plein-texte").blur();
  remplir($("plein-texte"), $("plein-etat"), sujetCourant(), c[plein]);
  if (ouverture) {
    annulerSuite();
    $("plein").hidden = false;
    $("fermer").focus();
    $("plein").requestFullscreen?.().catch(() => {}); // sinon, l'image remplit la fenêtre
  }
}

function fermerPlein() {
  if (plein < 0) return;
  $("plein-texte").blur();
  const i = plein;
  plein = -1;
  $("plein").hidden = true;
  if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
  $("candidats").children[i]?.querySelector(".vue").focus({ preventScroll: true });
}

fleches($("plein-cadre"), () => plein);
boutons($("plein-choix"), (r) => repondre(r, sujetCourant().candidats[plein].numero));
$("plein-image").addEventListener("click", fermerPlein);
$("fermer").addEventListener("click", fermerPlein);
$("avant").addEventListener("click", () => montrerPlein(plein - 1));
$("apres").addEventListener("click", () => montrerPlein(plein + 1));
$("rester").addEventListener("click", annulerSuite);
document.addEventListener("click", (e) => { if (!$("repondus").contains(e.target)) $("repondus").open = false; });
$("tout").addEventListener("click", () => repondre("tout"));
$("aucun").addEventListener("click", () => repondre("aucun"));
zone($("remarque"), $("note"), () => null);
zone($("plein-texte"), $("plein-etat"), () => sujetCourant().candidats[plein]);
document.addEventListener("fullscreenchange", () => { if (!document.fullscreenElement) fermerPlein(); });
document.addEventListener("keydown", (e) => {
  if (plein < 0 || e.ctrlKey || e.altKey || e.metaKey) return;
  // Dans une zone de texte, les flèches déplacent le curseur ; Échap en sort sans fermer l'image.
  if (e.target.tagName === "TEXTAREA") {
    if (e.key === "Escape") e.target.blur();
    return;
  }
  if (e.key === "ArrowLeft") tourner(plein, -1);
  else if (e.key === "ArrowRight") tourner(plein, 1);
  else if (e.key === "ArrowUp") montrerPlein(plein - 1);
  else if (e.key === "ArrowDown") montrerPlein(plein + 1);
  else if (e.key === "Escape") fermerPlein();
  else return;
  e.preventDefault();
});

// Au retour sur la page : même sujet, même hauteur, et les textes pas encore partis s'envoient.
let retour = null;
try {
  retour = JSON.parse(sessionStorage.getItem("galerie:place"));
  courant = retour?.sujet ?? null;
} catch { /* premier sujet en attente */ }
addEventListener("pagehide", () => {
  try { sessionStorage.setItem("galerie:place", JSON.stringify({ sujet: courant, haut: scrollY })); } catch { /* tant pis */ }
});
document.addEventListener("visibilitychange", () => {
  if (document.hidden) for (const cle of clesGardees()) envoyer(cle);
});

async function relever() {
  try { await demander("/api/sujets"); } catch { return; }
  if (retour) {
    if (retour.sujet === courant) scrollTo(0, retour.haut);
    retour = null;
  }
  for (const cle of clesGardees()) if (!attentes.has(cle) && !refuses.has(cle)) envoyer(cle);
}
relever();
setInterval(relever, 2000);
