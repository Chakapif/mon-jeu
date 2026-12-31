"use strict";
/* La page du plan. Unités : le mètre ; x vers l'est, y vers le nord, 0,0 au centre.
   Chaque geste est gardé dans le navigateur, puis envoyé seul ; il n'en sort qu'une fois enregistré. */
(() => {
const { fonds, matieres, chemins, signes } = window.APPARENCE;
const $ = (s) => document.querySelector(s);
const el = (nom, attributs = {}, ...enfants) => {
  const e = Object.assign(document.createElement(nom), attributs);
  e.append(...enfants.filter((x) => x != null));
  return e;
};
const VILLES = ["Hrafnar", "Haeryong", "Tsurugikawa", "Iarou", "Arzour", "Mornuit"];
const VITESSE = 10;
const COUCHES = [
  ["regions", "Frontières des régions", true], ["relief", "Montagnes", true], ["eau", "Fleuves, lacs et ruisseaux", true],
  ["forets", "Forêts", true], ["paysages", "Paysages", true], ["lieux", "Villes et villages", true], ["petits", "Hameaux et fermes", true],
  ["chemins", "Chemins et routes de mer", true], ["sans-region", "Peuples sans région", true], ["sous-terre", "Sous la montagne", false],
  ["peuples", "Noms des peuples", true], ["conflits", "Conflits", false], ["notes", "Notes", true]];
const GENRES = { village: "un village", hameau: "un hameau", ville: "une ville", port: "un port", sommet: "un sommet", "ile-pirate": "une île pirate",
  elfes: "des elfes", trolls: "des trolls", porte: "une porte de nains", ruine: "une ruine", lieu: "un autre lieu" };
const TAILLES = { village: 125, hameau: 60, ville: 375, "ile-pirate": 200 };

/* --- Petits calculs --- */
const copie = (o) => JSON.parse(JSON.stringify(o));
const arrondi = (v) => Math.round(v * 10) / 10;
const cle = (c) => `${c[0].toFixed(1)},${c[1].toFixed(1)}`;
const ecart = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
const longueur = (l) => l.slice(1).reduce((s, c, i) => s + ecart(l[i], c), 0);
const aireAnneau = (a) => Math.abs(a.slice(1).reduce((s, c, i) => s + a[i][0] * c[1] - c[0] * a[i][1], 0) / 2);
const aire = (anneaux) => aireAnneau(anneaux[0]) - anneaux.slice(1).reduce((s, a) => s + aireAnneau(a), 0);
const nombre = (v, n = 1) => v.toLocaleString("fr-FR", { minimumFractionDigits: n, maximumFractionDigits: n });
const metres = (m) => m < 1000 ? `${Math.round(m)} m` : `${nombre(m / 1000)} km`;
const duree = (m) => { const s = Math.round(m / VITESSE), min = Math.floor(s / 60); return min ? `${min} min${s % 60 ? ` ${String(s % 60).padStart(2, "0")} s` : ""}` : `${s} s`; };
const km2 = (m2) => m2 < 1e5 ? `${nombre(m2 / 1e4)} ha` : `${nombre(m2 / 1e6, 2)} km²`;
const versCarte = (c) => L.latLng(c[1], c[0]);
const depuisCarte = (p) => [arrondi(p.lng), arrondi(p.lat)];
const auHasard = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
const garde = {
  lire(k, defaut) { try { return JSON.parse(localStorage.getItem("plan:" + k)) ?? defaut; } catch { return defaut; } },
  ecrire(k, v) { try { localStorage.setItem("plan:" + k, JSON.stringify(v)); return true; } catch { return false; } },
};

/* --- L'état --- */
let objets = new Map(), touches = new Set(), conflits = [], version = "", vif = null, choisi = null, mode = "regarder", enEdition = null, pret = false;
const calques = new Map(), groupes = {}, visibles = garde.lire("couches", {});
const lire = (id) => vif?.get(id) ?? objets.get(id);
const position = (id) => lire(id)?.geometry.coordinates;
const coucheDe = (p) => p.genre === "ile-pirate" || p.genre === "camp" || p.matiere === "caravane" || p.principale ? "sans-region"
  : p.genre === "hameau" ? "petits" : p.couche;

/* --- La carte --- */
const vue = garde.lire("vue", null);
const carte = L.map("carte", { crs: L.CRS.Simple, minZoom: -4.5, maxZoom: 2, zoomSnap: 0.25, zoomDelta: 0.5, wheelPxPerZoomLevel: 110,
  zoomControl: false, attributionControl: false, doubleClickZoom: false, maxBounds: [[-6500, -6500], [6500, 6500]] });
L.control.zoom({ position: "bottomright", zoomInTitle: "Se rapprocher", zoomOutTitle: "S'éloigner" }).addTo(carte);
[["sol", 300], ["zones", 320], ["ombre", 330], ["cretes", 335], ["eaux", 340], ["frontieres", 350], ["routes", 360], ["dessous", 370], ["emprises", 380], ["mesures", 640]]
  .forEach(([n, z]) => { carte.createPane(n).style.zIndex = z; });
["ombre", "frontieres"].forEach((n) => { carte.getPane(n).style.pointerEvents = "none"; });
COUCHES.forEach(([id]) => { groupes[id] = L.layerGroup(); });
groupes.sol = L.layerGroup().addTo(carte);
const toutVoir = () => carte.fitBounds([[-4096, -4096], [4096, 4096]], { animate: false, paddingTopLeft: [10, 56], paddingBottomRight: [10, 8] });
if (vue) carte.setView(vue.centre, vue.zoom, { animate: false }); else toutVoir();
carte.pm.setLang("fr");
carte.pm.setGlobalOptions({ snappable: false, allowSelfIntersection: true });

const relief = L.imageOverlay("/relief.png", [[-4096, -4096], [4096, 4096]], { pane: "ombre" }).addTo(groupes.relief);
relief.on("error", () => setTimeout(() => relief.setUrl("/relief.png?" + Date.now()), 2000));

const pointille = (p, t) => (p.etat === "decide" && p.etat_place !== "propose" ? null : t);
const epaisseur = (p) => { const w = p.largeurs ?? [8]; return Math.max(p.matiere === "ruisseau" ? 1.2 : 3, w[w.length >> 1] * 2 ** carte.getZoom()); };
const dessinDe = (p) => p.genre === "sommet" ? '<path d="M0-12L12 8H-12Z" fill="#fffaf0" stroke="#2c2a28" stroke-width="2.2"/>'
  : p.genre === "port" ? '<circle r="8" fill="#2f5f7f" stroke="#fff" stroke-width="2.4"/>'
  : p.genre === "hameau" ? '<circle r="4.5" fill="#fffaf0" stroke="#2c2a28" stroke-width="1.6"/>'
  : p.genre === "village" ? '<rect x="-9" y="-9" width="18" height="18" rx="3" fill="#f3d9a4" stroke="#2c2a28" stroke-width="2"/>'
  : p.genre === "ville" ? '<circle r="7" fill="#7a2f22" stroke="#fffaf0" stroke-width="2"/>'
  : p.genre === "ville-cachee" ? '<circle r="13" fill="#7fa9c0" stroke="#1f4a63" stroke-width="2.6" stroke-dasharray="6 4"/>'
  : p.genre === "salle" ? '<circle r="13" fill="#2b2622" stroke="#e8b85a" stroke-width="2.6"/><path d="M-6 6V-3H6V6M0-3V-7" stroke="#e8b85a" stroke-width="2.2" fill="none"/>'
  : signes[p.genre === "ile-pirate" ? "pavillon" : p.genre] ?? '<path d="M0-11L11 0L0 11L-11 0Z" fill="#fffaf0" stroke="#2c2a28" stroke-width="2.4"/>';

function icone(o) {
  const p = o.properties, note = p.couche === "notes";
  const nom = note ? p.note || "Une note" : p.peuple && p.genre === "village" ? p.peuple : p.nom;
  const classes = ["lieu", p.genre, note ? "note" : "", p.id === choisi ? "choisi" : "",
    p.peuple && p.genre !== "ville" && carte.hasLayer(groupes.peuples) ? "peuple nomme" : "", ["phare", "marche", "ouvrage", "recif", "lieu"].includes(p.genre) || p.id === "grande-ile-pirate" ? "nomme" : ""];
  const boite = el("div");
  if (!note) boite.innerHTML = `<svg width="28" height="28" viewBox="-14 -14 28 28" aria-hidden="true">${dessinDe(p)}</svg>`;
  boite.append(el("b", { textContent: nom }));
  return L.divIcon({ className: classes.filter(Boolean).join(" "), html: boite.innerHTML, iconSize: [28, 28] });
}

/** L'emprise au sol d'un lieu, à sa vraie taille. */
function emprise(o) {
  const p = o.properties, [x, y] = o.geometry.coordinates, t = (p.taille ?? 0) / 2;
  const rond = p.genre === "ville-cachee" && Array.from({ length: 24 }, (_, i) => [t * Math.cos(i * Math.PI / 12), t * Math.sin(i * Math.PI / 12)]);
  const coins = p.contour || rond || [[-t, -t], [t, -t], [t, t], [-t, t]];
  return coins.map(([u, v]) => L.latLng(y + v, x + u));
}
const STYLE_EMPRISE = { ville: ["#e2a184", "#7a2f22"], village: ["#f3d9a4", "#2c2a28"], "ile-pirate": ["#dcc592", "#6b4f1d"], "ville-cachee": ["#7fa9c0", "#1f4a63"] };

function creer(o) {
  const p = o.properties, g = o.geometry, couche = coucheDe(p), points = (l) => l.map(versCarte);
  const poses = [];
  const poser = (c, ou = groupes[couche] ?? groupes.lieux) => { c.addTo(ou); poses.push([c, ou]); return c; };
  let principal;
  if (p.couche === "cadre") {
    principal = poser(L.polygon(g.coordinates.map(points), { pane: "frontieres", fill: false, color: fonds.encre, weight: 3, interactive: false }), groupes.sol);
  } else if (p.couche === "regions") {
    principal = poser(L.polygon(g.coordinates.map(points), { pane: "sol", stroke: false, fillColor: fonds.gris, fillOpacity: 1 }), groupes.sol);
  } else if (g.type === "Polygon") {
    const lac = p.matiere === "lac", mont = p.matiere === "montagne", [fond, bord] = lac ? [fonds.eau, "#24566f"] : matieres[p.matiere] ?? matieres.autre;
    principal = poser(L.polygon(g.coordinates.map(points), { pane: lac ? "eaux" : mont ? "cretes" : "zones", fillColor: fond, color: bord, weight: 1.6,
      fillOpacity: mont && !touches.has(p.id) ? 0 : 1, dashArray: pointille(p, "6 5") }));
  } else if (g.type === "LineString") {
    const eau = p.couche === "eau", sous = p.matiere === "galerie", [c, w, t] = chemins[p.matiere] ?? ["#4a3524", 4, "9 6"];
    principal = poser(L.polyline(points(g.coordinates), eau ? { pane: "eaux", color: fonds.eau, weight: epaisseur(p) }
      : p.matiere === "crete" ? { pane: "cretes", color: "#5d5145", weight: 1.5, opacity: 0.55, dashArray: "2 6" }
      : { pane: sous ? "dessous" : "routes", color: sous ? "#e8b85a" : c, weight: sous ? 4 : w * 0.75, dashArray: sous ? "3 7" : pointille(p, t) }));
  } else {
    if ((p.taille ?? 0) >= 100 && p.genre !== "salle") {
      const [f, b] = STYLE_EMPRISE[p.genre] ?? STYLE_EMPRISE.village;
      poser(L.polygon(emprise(o), { pane: "emprises", fillColor: p.id === "ville-arvance" ? "#b9b8b4" : f, color: b, weight: 2, fillOpacity: 1,
        dashArray: p.genre === "ville" ? null : pointille(p, "5 4"), interactive: true }))
        .on("click", (e) => surObjet(p.id, e));
    }
    principal = poser(L.marker(versCarte(g.coordinates), { icon: icone(o), pmIgnore: true, draggable: false, keyboard: false, riseOnHover: true,
      bubblingMouseEvents: true, zIndexOffset: p.genre === "ville" ? 3000 : p.peuple || p.genre === "phare" || p.couche === "notes" ? 2000 : 0 }));
    principal.on("drag", () => suivre(o.id, principal)).on("dragend", () => lacher(o.id, principal));
    if (p.id === "ville-arvance") poser(L.marker(versCarte(g.coordinates), { interactive: false, pmIgnore: true, keyboard: false,
      icon: L.divIcon({ className: "lieu", html: "<b>à définir</b>", iconSize: [1, 14] }) }));
  }
  if (p.couche !== "cadre") principal.on("click", (e) => surObjet(p.id, e));
  calques.set(p.id, { principal, poses });
}

function enlever(id) {
  calques.get(id)?.poses.forEach(([c, ou]) => { c.pm?.disable?.(); ou.removeLayer(c); });
  calques.delete(id);
}

/** Redessine quelques objets, ou tout. Celui qu'on est en train de modifier garde ses poignées. */
function redessiner(ids) {
  const liste = ids ?? [...new Set([...calques.keys(), ...objets.keys()])];
  liste.filter((id) => id !== enEdition).forEach((id) => { enlever(id); if (objets.has(id)) creer(objets.get(id)); });
  if (!ids || ids.some((id) => id.startsWith("region-"))) tracerFrontieres();
  if (mode === "deplacer") rendreMobiles(true);
  tracerConflits();
  tableaux();
  compter();
}

const lignesFrontieres = L.layerGroup().addTo(groupes.regions), lignesCote = L.layerGroup().addTo(groupes.sol);
function tracerFrontieres() {
  const vues = new Map();
  const regions = [...objets.values()].filter((o) => o.properties.couche === "regions").map((o) => lire(o.id));
  regions.forEach((o) => { const a = o.geometry.coordinates[0]; a.slice(1).forEach((c, i) => {
    const k = [cle(a[i]), cle(c)].sort().join(";"); const v = vues.get(k); if (v) v.n++; else vues.set(k, { n: 1 }); }); });
  const cotes = [], bords = [];
  regions.forEach((o) => { const a = o.geometry.coordinates[0]; let avant = null; a.slice(1).forEach((c, i) => {
    const v = vues.get([cle(a[i]), cle(c)].sort().join(";")), ou = v.fait ? null : v.n === 1 ? cotes : bords; v.fait = true;
    if (ou && ou === avant) ou[ou.length - 1].push(versCarte(c)); else if (ou) ou.push([versCarte(a[i]), versCarte(c)]);
    avant = ou; }); });
  lignesFrontieres.clearLayers(); lignesCote.clearLayers();
  L.polyline(bords, { pane: "frontieres", color: "#fff", weight: 5, opacity: 0.5, interactive: false }).addTo(lignesFrontieres);
  L.polyline(bords, { pane: "frontieres", color: "#3a3632", weight: 2.4, dashArray: "11 7", interactive: false }).addTo(lignesFrontieres);
  L.polyline(cotes, { pane: "frontieres", color: "#24566f", weight: 2, dashArray: "8 4", interactive: false }).addTo(lignesCote);
}

function tracerConflits() {
  groupes.conflits.clearLayers();
  conflits.forEach((k) => k.liens.forEach(([de, a, texte]) => {
    const p = position(de), q = position(a);
    if (!p || !q) return;
    const m = [(p[0] + q[0]) / 2 + (q[1] - p[1]) * 0.18, (p[1] + q[1]) / 2 - (q[0] - p[0]) * 0.18], l = [];
    for (let t = 0; t <= 1.001; t += 0.05) l.push(versCarte([0, 1].map((i) => (1 - t) ** 2 * p[i] + 2 * t * (1 - t) * m[i] + t * t * q[i])));
    L.polyline(l, { pane: "routes", color: k.couleur, weight: 4, opacity: 0.9 }).bindTooltip(`${k.nom} : ${texte}`, { sticky: true })
      .on("click", (e) => { L.DomEvent.stop(e); ouvrirConflit(k); }).addTo(groupes.conflits);
    L.circleMarker(l[l.length - 1], { pane: "routes", radius: 6, color: k.couleur, fillColor: k.couleur, fillOpacity: 1, interactive: false }).addTo(groupes.conflits);
  }));
}

/* --- Les nombres : surfaces, distances, avancement --- */
function tableaux() {
  const regions = [...objets.values()].filter((o) => o.properties.couche === "regions").map((o) => [o.properties.nom, aire(lire(o.id).geometry.coordinates)]);
  const moyenne = regions.reduce((s, r) => s + r[1], 0) / (regions.length || 1);
  $("#surfaces").replaceChildren(...regions.map(([n, a]) => el("tr", {}, el("td", { textContent: n }),
    el("td", { textContent: km2(a), className: Math.abs(a / moyenne - 1) > 0.05 ? "loin" : "", title: "En rouge : plus de 5 % d'écart avec la moyenne" }))),
    el("tr", {}, el("td", { textContent: "Toute la terre" }), el("td", { textContent: km2(moyenne * regions.length) })));
  const v = (n) => position("ville-" + n.toLowerCase());
  const paires = [...VILLES.map((n, i) => [n, VILLES[(i + 1) % 6]]), ...VILLES.map((n) => ["Arvance", n])].filter(([a, b]) => v(a) && v(b));
  $("#distances").replaceChildren(...paires.map(([a, b]) => { const d = ecart(v(a), v(b));
    return el("tr", {}, el("td", { textContent: `${a} – ${b}` }), el("td", { textContent: metres(d) }), el("td", { textContent: duree(d) })); }));
}

let attenteCompte;
function compter() {
  clearTimeout(attenteCompte);
  attenteCompte = setTimeout(() => {
    const n = 512, e = n / 8192, toile = compter.toile ??= Object.assign(document.createElement("canvas"), { width: n, height: n });
    const d = toile.getContext("2d", { willReadFrequently: true });
    d.fillStyle = "#00f"; d.fillRect(0, 0, n, n);  // bleu : la mer ; noir : gris ; vert : proposé ; rouge : décidé
    const chemin = (anneaux) => { d.beginPath(); anneaux.forEach((a) => a.forEach((c, i) => d[i ? "lineTo" : "moveTo"]((c[0] + 4096) * e, (4096 - c[1]) * e))); };
    const tous = [...objets.keys()].map(lire);
    tous.filter((o) => o.properties.couche === "regions").forEach((o) => { chemin(o.geometry.coordinates); d.fillStyle = "#000"; d.fill(); });
    tous.forEach((o) => {
      const p = o.properties, g = o.geometry;
      if (["cadre", "regions", "chemins", "notes", "sous-terre", "sans-region"].includes(p.couche)) return;
      d.fillStyle = d.strokeStyle = p.etat === "decide" && p.etat_place !== "propose" ? "#f00" : "#0f0";
      if (g.type === "Polygon" && p.matiere !== "ilot") { chemin(g.coordinates); d.fill("evenodd"); }
      else if (g.type === "LineString" && p.couche === "eau") { chemin([g.coordinates]); d.lineWidth = Math.max(10, p.largeurs?.[1] ?? 10) * e; d.stroke(); }
      else if (g.type === "Point" && p.taille && p.id !== "ville-arvance") { chemin([emprise(o).map((q) => [q.lng, q.lat])]); d.fill(); }
    });
    const pixels = d.getImageData(0, 0, n, n).data, c = { decide: 0, propose: 0, mer: 0, gris: 0 };
    for (let i = 0; i < pixels.length; i += 4) c[pixels[i] > 127 ? "decide" : pixels[i + 1] > 127 ? "propose" : pixels[i + 2] > 127 ? "mer" : "gris"]++;
    for (const k in c) $(`#barre .${k}`).style.width = `${c[k] / n / n * 100}%`;
    const pc = (v) => { const q = v / n / n * 100; return `${q > 0 && q < 10 ? nombre(q) : Math.round(q)} %`; };
    $("#compte").textContent = `Gris : ${pc(c.gris)}. Proposé : ${pc(c.propose)} sur terre, et la mer ${pc(c.mer)}. Place décidée : ${pc(c.decide)}.`;
  }, 250);
}

/* --- Enregistrer : une file d'attente qui survit à tout --- */
const file = garde.lire("file", []);
let enVol = false, depuisQuand = 0, refus = "";
function faire(quoi, changements, dejaDessine = []) {
  changements.forEach(({ id, apres }) => { if (apres) objets.set(id, apres); else objets.delete(id); touches.add(id); });
  vif = null;
  redessiner(changements.map((c) => c.id).filter((id) => !dejaDessine.includes(id)));
  file.push({ envoi: auHasard() + "-" + auHasard(), quoi, changements });
  vider();
}
async function demander(adresse, corps) {
  const stop = new AbortController(), minuterie = setTimeout(() => stop.abort(), adresse === "/api/image" ? 120000 : 8000);
  try {
    const r = await fetch(adresse, { signal: stop.signal, cache: "no-store", ...(corps && { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(corps) }) });
    const donnees = await r.json();
    if (!r.ok) throw Object.assign(new Error(donnees.erreur ?? "erreur"), { definitif: r.status === 400 });
    return donnees;
  } finally { clearTimeout(minuterie); }
}
async function vider() {
  if (!garde.ecrire("file", file)) refus = "Le navigateur ne peut plus rien garder : ne ferme pas la page avant la fin de ce message.";
  if (enVol) return;
  enVol = true;
  while (file.length) {
    depuisQuand ||= Date.now();
    try {
      const r = await demander("/api/geste", file[0]);
      const { annuler } = file.shift();
      garde.ecrire("file", file);
      depuisQuand = 0; refus = "";
      version = r.version; touches = new Set(r.touches);
      if (annuler) { r.changements.forEach(({ id, apres }) => { if (apres) objets.set(id, apres); else objets.delete(id); }); finirEdition(); redessiner(r.changements.map((c) => c.id)); rouvrirFiche(); }
      resume(r);
    } catch (e) {
      if (e.definitif) {  // mal formé : inutile d'insister, on repart de ce qui est enregistré
        garde.ecrire("refus", [...garde.lire("refus", []), file.shift()].slice(-20));
        garde.ecrire("file", file);
        refus = `Ce geste n'a pas été accepté (${e.message}). La carte revient à la dernière version enregistrée.`;
        depuisQuand = 0; version = "";
        setTimeout(() => { refus = ""; }, 9000);
      } else { panne(); await new Promise((f) => setTimeout(f, 1500)); }
    }
    panne();
  }
  enVol = false;
  panne();
}
function panne() {
  const long = file.length && depuisQuand && Date.now() - depuisQuand > 2500;
  $("#panne").hidden = !(long || refus);
  $("#panne").textContent = refus || (long ? `${file.length} changement${file.length > 1 ? "s" : ""} pas encore enregistré${file.length > 1 ? "s" : ""}. Rien n'est perdu : la page réessaie seule.` : "");
}
function resume(r) {
  $("#annuler").disabled = !r.annulable;
  $("#annuler").title = r.annulable ? `Annuler : ${r.annulable}` : "";
  $("#journal").replaceChildren(...(r.journal.length ? r.journal.map((l) => el("li", {}, el("time", { textContent: l.heure.slice(11, 16) }), l.quoi)) : [el("li", { textContent: "Aucune pour l'instant." })]));
}
const occupe = () => vif || enEdition || enVol || file.length || carte.pm.globalDrawModeEnabled() || ["TEXTAREA", "INPUT"].includes(document.activeElement?.tagName);
async function charger() {
  const r = await demander("/api/plan");
  objets = new Map(r.objets.map((o) => [o.id, o]));
  touches = new Set(r.touches); conflits = r.conflits; version = r.version;
  file.forEach((g) => g.changements?.forEach(({ id, apres }) => { if (apres) objets.set(id, apres); else objets.delete(id); }));
  redessiner(); resume(r);
  if (!pret) { pret = true; document.body.dataset.pret = "oui"; }
}
/** Toutes les quatre secondes : le plan a-t-il changé ? la page elle-même a-t-elle une nouvelle version ? */
async function veiller() {
  try {
    if (!pret) await charger();
    else if (!document.hidden) {
      const r = await demander("/api/version");
      if (!occupe() && r.code !== window.CODE) return location.reload();
      if (!occupe() && r.version !== version) { await charger(); rouvrirFiche(); }
    }
    veiller.rates = 0;
    if (refus.startsWith("Le plan ne répond")) refus = "";
  } catch { if ((veiller.rates = (veiller.rates ?? 0) + 1) >= 2) refus = "Le plan ne répond pas. La page réessaie seule, inutile de recharger."; }
  panne();
  setTimeout(veiller, pret ? 4000 : 1000);
}

/* --- Déplacer --- */
/** Quand un lieu bouge, le bout de chaque route qui y mène suit, et le reste s'adoucit sur 700 m. */
function entrainer(ancien, neuf) {
  const nom = ancien.properties.nom, [a, b] = [ancien, neuf].map((o) => o.geometry.coordinates), dx = b[0] - a[0], dy = b[1] - a[1], sortie = [];
  objets.forEach((o) => {
    const p = o.properties;
    if (p.couche !== "chemins" || (p.de !== nom && p.a !== nom)) return;
    const l = o.geometry.coordinates, total = longueur(l), bout = [l[0], l[l.length - 1]].findIndex((c) => ecart(c, a) < 260);
    if (bout < 0) return;
    const n = copie(o); let s = 0;
    n.geometry.coordinates = l.map((c, i) => { if (i) s += ecart(l[i - 1], c); const k = Math.max(0, 1 - (bout ? total - s : s) / Math.min(700, total)); return [arrondi(c[0] + dx * k), arrondi(c[1] + dy * k)]; });
    sortie.push(n);
  });
  return sortie;
}
function suivre(id, marqueur) {
  const o = copie(objets.get(id));
  o.geometry.coordinates = depuisCarte(marqueur.getLatLng());
  const lies = entrainer(objets.get(id), o);
  vif = new Map([[id, o], ...lies.map((l) => [l.id, l])]);
  calques.get(id).poses.forEach(([c]) => { if (c instanceof L.Polygon) c.setLatLngs(emprise(o)); else if (c !== marqueur) c.setLatLng(marqueur.getLatLng()); });
  lies.forEach((l) => calques.get(l.id)?.principal.setLatLngs(l.geometry.coordinates.map(versCarte)));
  cancelAnimationFrame(suivre.image);
  suivre.image = requestAnimationFrame(() => { if (vif) tableaux(); });
}
function lacher(id, marqueur) {
  suivre(id, marqueur);
  const deplace = vif.get(id);
  if (deplace.properties.region && deplace.properties.genre !== "ville") deplace.properties.region = regionDe(deplace.geometry.coordinates);
  const d = ecart(position(id), objets.get(id).geometry.coordinates), nom = objets.get(id).properties.nom || "un lieu";
  faire(`Déplacer ${nom} de ${metres(d)}`, [...vif.values()].map((o) => ({ id: o.id, apres: o })));
  if (choisi === id) rouvrirFiche();
}
function rendreMobiles(oui) {
  calques.forEach(({ principal }) => { if (principal instanceof L.Marker) principal.dragging?.[oui ? "enable" : "disable"](); });
}

/** Une frontière appartient à deux régions : ce qui change dans l'une est reporté dans les autres. */
function reporter(id, ancien, neuf) {
  const A = ancien.slice(0, -1), B = neuf.slice(0, -1), dansA = new Set(A.map(cle)), dansB = new Set(B.map(cle)), sortie = [];
  const bouges = new Map(), n = B.length;
  if (A.length === n) A.forEach((c, i) => { if (cle(c) !== cle(B[i])) bouges.set(cle(c), B[i]); });
  const ajoutes = A.length < n ? B.map((c, i) => [B[(i + n - 1) % n], c, B[(i + 1) % n]]).filter(([, c]) => !dansA.has(cle(c))) : [];
  const enleves = A.length > n ? new Set(A.map(cle).filter((k) => !dansB.has(k))) : new Set();
  objets.forEach((o) => {
    if (o.properties.couche !== "regions" || o.id === id) return;
    let r = o.geometry.coordinates[0].slice(0, -1), change = false;
    r = r.filter((c) => { const garde = !enleves.has(cle(c)); change ||= !garde; return garde; })
      .map((c) => { const b = bouges.get(cle(c)); change ||= !!b; return b ?? c; });
    ajoutes.forEach(([p, c, q]) => { const i = r.findIndex((v, j) => { const w = r[(j + 1) % r.length]; return (cle(v) === cle(q) && cle(w) === cle(p)) || (cle(v) === cle(p) && cle(w) === cle(q)); });
      if (i >= 0) { r.splice(i + 1, 0, c); change = true; } });
    if (change && r.length > 2) { const m = copie(o); m.geometry.coordinates = [[...r, r[0]]]; sortie.push(m); }
  });
  return sortie;
}
function lireCalque(id) {
  const o = copie(objets.get(id)), l = calques.get(id).principal.getLatLngs();
  if (o.geometry.type === "Polygon") o.geometry.coordinates = l.map((a) => { const c = a.map(depuisCarte); return [...c, [...c[0]]]; });
  else o.geometry.coordinates = l.map(depuisCarte);
  return o;
}
let enAttente = null, dernierGeste = 0;  // une forme modifiée, à enregistrer dans un instant
function finirEdition() {
  if (!enEdition) return;
  enAttente?.();  // d'abord enregistrer : aucun geste ne se perd
  const c = calques.get(enEdition)?.principal, id = enEdition;
  enEdition = null;
  c?.pm.disable(); c?.pm.disableLayerDrag(); c?.off("pm:markerdrag pm:markerdragend pm:vertexadded pm:vertexremoved pm:dragend");
  redessiner([id]);
}
function modifierForme(id, enBloc = false) {
  finirEdition();
  const o = objets.get(id), c = calques.get(id).principal, region = o.properties.couche === "regions";
  enEdition = id;
  if (enBloc) c.pm.enableLayerDrag();
  else c.pm.enable({ allowSelfIntersection: true, snappable: false, removeLayerBelowMinVertexCount: false });
  if (region) c.setStyle({ fillColor: "#d8d6d0" });
  const etat = () => { const n = lireCalque(id); return [n, ...(region ? reporter(id, objets.get(id).geometry.coordinates[0], n.geometry.coordinates[0]) : [])]; };
  let attente;
  const ecrire = () => {
    clearTimeout(attente); enAttente = null;
    const tous = etat();
    if (JSON.stringify(tous[0].geometry) === JSON.stringify(objets.get(id).geometry)) return;
    faire(`Redessiner ${o.properties.nom || "une forme"}`, tous.map((t) => ({ id: t.id, apres: t })), [id]);
    if (region) tracerFrontieres();
    if (choisi === id) rouvrirFiche();
  };
  const enregistrer = () => { clearTimeout(attente); dernierGeste = Date.now(); enAttente = ecrire; attente = setTimeout(ecrire, 150); };
  c.on("pm:markerdrag", () => { cancelAnimationFrame(suivre.image); suivre.image = requestAnimationFrame(() => {
    if (enEdition !== id) return;
    vif = new Map(etat().map((t) => [t.id, t])); if (region) tracerFrontieres(); tableaux(); }); });
  c.on("pm:markerdragend pm:vertexadded pm:vertexremoved pm:dragend", () => { cancelAnimationFrame(suivre.image); vif = null; enregistrer(); });
}

/* --- Les outils --- */
const CONSIGNES = {
  regarder: "", deplacer: "Tire un lieu pour le déplacer. Clique une zone, une route ou une région pour bouger ses points. Clic droit sur un point : l'enlever.",
  ajouter: "Clique sur la carte, là où tu le veux.", zone: "Clique pour poser chaque point. Clique sur le premier pour fermer la zone.",
  note: "Clique sur la carte, puis écris.", mesurer: "Clique le départ, puis chaque étape. Échap pour finir." };
const mesure = { points: [], calque: L.layerGroup().addTo(carte) };
function passerEn(m) {
  finirEdition(); vif = null;
  carte.pm.disableDraw();
  mesure.points = []; mesure.calque.clearLayers();
  mode = m;
  document.querySelectorAll("[data-mode]").forEach((b) => { b.classList.toggle("actif", b.dataset.mode === m); b.setAttribute("aria-pressed", b.dataset.mode === m); });
  $("#carte").classList.toggle("deplacer", m === "deplacer");
  $("#carte").classList.toggle("viser", ["ajouter", "note", "mesurer"].includes(m));
  rendreMobiles(m === "deplacer");
  $("#aide").hidden = !CONSIGNES[m];
  $("#consigne").textContent = CONSIGNES[m];
  const choix = m === "ajouter" ? Object.entries(GENRES) : m === "zone" ? [...Object.entries(matieres).filter(([k]) => k !== "ilot").map(([k, v]) => [k, v[2]]), ["lac", "Lac"]] : [];
  $("#choix").hidden = !choix.length;
  $("#choix").replaceChildren(...choix.map(([v, t]) => el("option", { value: v, textContent: t })));
  if (m === "zone") { $("#choix").value = "autre"; carte.pm.enableDraw("Polygon", { tooltips: false, finishOnEnter: true, templineStyle: { color: "#7a2f22" }, hintlineStyle: { color: "#7a2f22", dashArray: "5 5" } }); }
}
const neuf = (proprietes, geometrie) => { const id = "perso-" + auHasard(); return { type: "Feature", id, properties: { id, etat: "propose", ...proprietes }, geometry: geometrie }; };
function regionDe(c) {
  const dans = (a) => a.slice(1).reduce((d, q, i) => { const p = a[i]; return (p[1] > c[1]) !== (q[1] > c[1]) && c[0] < (q[0] - p[0]) * (c[1] - p[1]) / (q[1] - p[1]) + p[0] ? !d : d; }, false);
  return [...objets.values()].find((o) => o.properties.couche === "regions" && dans(o.geometry.coordinates[0]))?.properties.nom ?? "La mer";
}
function viser(point) {
  const c = depuisCarte(point);
  if (mode === "ajouter") {
    const genre = $("#choix").value, couche = ["elfes", "trolls"].includes(genre) ? "sans-region" : genre === "porte" ? "sous-terre" : "lieux";
    const nom = GENRES[genre].replace(/^(un|une|des) /, "").replace(/^./, (l) => l.toUpperCase());
    const o = neuf({ couche, genre, nom, region: regionDe(c), ...(TAILLES[genre] && { taille: TAILLES[genre] }), ...(genre === "porte" && { principale: true }) }, { type: "Point", coordinates: c });
    faire(`Ajouter ${GENRES[genre]}`, [{ id: o.id, apres: o }]);
    passerEn("regarder"); montrerCouche(coucheDe(o.properties)); ouvrirFiche(o.id, ".nom");
  } else if (mode === "note") {
    const o = neuf({ couche: "notes", nom: "Note", note: "" }, { type: "Point", coordinates: c });
    faire("Écrire une note", [{ id: o.id, apres: o }]);
    passerEn("regarder"); montrerCouche("notes"); ouvrirFiche(o.id, "textarea");
  } else if (mode === "mesurer") {
    mesure.points.push(c);
    tracerMesure();
  } else return false;
  return true;
}
function tracerMesure(bout) {
  const l = [...mesure.points, ...(bout ? [bout] : [])];
  mesure.calque.clearLayers();
  if (!l.length) return;
  L.polyline(l.map(versCarte), { pane: "mesures", color: "#a32a12", weight: 3, interactive: false }).addTo(mesure.calque);
  mesure.points.forEach((c) => L.circleMarker(versCarte(c), { pane: "mesures", radius: 5, color: "#a32a12", fillColor: "#fff", fillOpacity: 1, interactive: false }).addTo(mesure.calque));
  if (l.length > 1) L.tooltip({ permanent: true, direction: "right", offset: [12, 0], className: "mesure" }).setLatLng(versCarte(l[l.length - 1]))
    .setContent(`${metres(longueur(l))}, ${duree(longueur(l))} en courant`).addTo(mesure.calque);
}
function surObjet(id, e) {
  if (mode === "zone") return;  // le clic doit arriver jusqu'à la carte, qui pose le point
  L.DomEvent.stop(e);
  if (viser(e.latlng)) return;
  if (mode === "deplacer" && !(calques.get(id).principal instanceof L.Marker) && enEdition !== id) modifierForme(id);
  ouvrirFiche(id);
}
carte.on("click", (e) => { if (enEdition && Date.now() - dernierGeste < 300) return;  // le clic qui suit un point qu'on lâche
  if (!viser(e.latlng) && mode !== "zone") { finirEdition(); fermerFiche(); } });
carte.on("mousemove", (e) => { if (mode === "mesurer" && mesure.points.length) tracerMesure(depuisCarte(e.latlng)); });
carte.on("pm:create", ({ layer }) => {
  const c = layer.getLatLngs()[0].map(depuisCarte), matiere = $("#choix").value;
  layer.remove();
  if (c.length < 3) return;
  const couche = matiere === "lac" ? "eau" : matiere === "montagne" ? "relief" : /^foret|bambous/.test(matiere) ? "forets" : "paysages";
  const o = neuf({ couche, matiere, nom: matiere === "lac" ? "Lac" : matiere === "autre" ? "Nouvelle zone" : matieres[matiere][2], region: regionDe(c[0]) }, { type: "Polygon", coordinates: [[...c, c[0]]] });
  faire("Dessiner une zone", [{ id: o.id, apres: o }]);
  passerEn("regarder"); montrerCouche(couche); ouvrirFiche(o.id, ".nom");
});
document.querySelectorAll("[data-mode]").forEach((b) => b.addEventListener("click", () => passerEn(b.dataset.mode)));
$("#annuler").addEventListener("click", () => { finirEdition(); file.push({ envoi: auHasard() + "-" + auHasard(), quoi: "", annuler: true }); vider(); });
addEventListener("keydown", (e) => {
  const texte = ["TEXTAREA", "INPUT"].includes(e.target.tagName);
  if (e.key === "Escape") { if (!$("#grande-image").hidden) $("#grande-image").hidden = true; else if (texte) e.target.blur(); else if (mode !== "regarder") passerEn("regarder"); else fermerFiche(); }
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z" && !texte && !$("#annuler").disabled) { e.preventDefault(); $("#annuler").click(); }
});
$("#image").addEventListener("click", async () => {
  const b = $("#image"); b.disabled = true; b.textContent = "Je dessine…";
  try {
    while (enVol) await new Promise((f) => setTimeout(f, 100));
    const r = await demander("/api/image", {});
    $("#grande-image img").src = r.adresse; $("#grande-image a").href = r.adresse;
    $("#grande-image").hidden = false;
  } catch { refus = "L'image n'a pas pu être faite. Tu peux réessayer."; panne(); setTimeout(() => { refus = ""; panne(); }, 6000); }
  b.disabled = false; b.textContent = "Faire une image";
});
$("#grande-image button").addEventListener("click", () => { $("#grande-image").hidden = true; });

/* --- Les fiches --- */
const ETATS = { propose: "proposé", place: "décidé, sa place reste à choisir", decide: "décidé, place comprise" };
const etatDe = (p) => p.etat !== "decide" ? "propose" : p.etat_place === "propose" ? "place" : "decide";
function changer(id, quoi, modification) {
  const o = copie(objets.get(id));
  modification(o.properties);
  if (JSON.stringify(o) !== JSON.stringify(objets.get(id))) faire(quoi, [{ id, apres: o }], enEdition === id ? [id] : []);
}
function marquer(id) {
  const avant = choisi;
  choisi = id;
  [avant, id].forEach((i) => { const c = calques.get(i)?.principal; if (c instanceof L.Marker && objets.has(i)) c.setIcon(icone(objets.get(i))); });
}
function fermerFiche() { $("#fiche").contains(document.activeElement) && document.activeElement.blur(); $("#fiche").hidden = true; marquer(null); }
function rouvrirFiche() { if (!choisi) return; if (objets.has(choisi)) { if (!$("#fiche").contains(document.activeElement)) ouvrirFiche(choisi); } else fermerFiche(); }
async function remplir(boite, sources) {
  if (!sources.length) return;
  for (let essai = 0; essai < 20 && boite.isConnected; essai++) {
    try {
      const r = await demander("/api/fiche?" + sources.map((s) => "s=" + encodeURIComponent(s)).join("&"));
      boite.replaceChildren(...r.textes.flatMap((t) => [el("h3", { textContent: t.titre }),
        el("dl", {}, ...t.lignes.flatMap(([k, v]) => [k && el("dt", { textContent: k }), el("dd", { textContent: v })].filter(Boolean))),
        el("p", { className: "petit", textContent: `Carnet : ${t.fichier}` })]),
        ...(r.manque.length ? [el("p", { className: "petit", textContent: "La page du carnet qui en parle n'est pas encore arrivée ici." })] : []));
      return;
    } catch { await new Promise((f) => setTimeout(f, 1500)); }
  }
}
function ouvrirFiche(id, viserChamp) {
  const o = objets.get(id), p = o.properties, g = o.geometry, f = $("#fiche"), note = p.couche === "notes";
  if (f.contains(document.activeElement)) document.activeElement.blur();
  marquer(id);
  const fixe = ["regions", "cadre"].includes(p.couche);
  const nom = el("input", { className: "nom", value: p.nom ?? "", maxLength: 80, readOnly: fixe || p.genre === "ville" && !id.startsWith("perso-"), ariaLabel: "Nom" });
  nom.addEventListener("change", () => changer(id, `Renommer ${p.nom || "un lieu"} en ${nom.value.trim()}`, (q) => { q.nom = nom.value.trim(); }));
  const etat = el("select", { ariaLabel: "État" }, ...Object.entries(ETATS).map(([v, t]) => el("option", { value: v, textContent: t })));
  etat.value = etatDe(p);
  etat.addEventListener("change", () => changer(id, `${p.nom || "Un lieu"} : ${ETATS[etat.value]}`, (q) => { q.etat = etat.value === "propose" ? "propose" : "decide"; delete q.etat_place; if (etat.value === "place") q.etat_place = "propose"; }));
  const texte = el("textarea", { value: p.note ?? "", maxLength: 2000, placeholder: "Ce que tu veux garder en tête ici", ariaLabel: "Note" });
  let attente;
  const garder = () => { clearTimeout(attente); if (objets.has(id)) changer(id, note ? "Écrire une note" : `Note sur ${p.nom || "un lieu"}`, (q) => { if (texte.value.trim() || note) q.note = texte.value; else delete q.note; }); };
  texte.addEventListener("input", () => { clearTimeout(attente); attente = setTimeout(garder, 900); });
  texte.addEventListener("blur", garder);
  const mesures = g.type === "Point" ? `${p.region ?? regionDe(g.coordinates)}. À ${metres(ecart(g.coordinates, [0, 0]))} du centre du monde, ${duree(ecart(g.coordinates, [0, 0]))} en courant.${p.taille && !note ? ` ${p.taille} m de large.` : ""}`
    : g.type === "Polygon" ? `Surface : ${km2(aire(g.coordinates))}.` : `Longueur : ${metres(longueur(g.coordinates))}, ${duree(longueur(g.coordinates))} en courant.${p.de ? ` De ${p.de} à ${p.a}.` : ""}`;
  const carnet = el("div", { className: "carnet" });
  const boutons = el("div", { className: "boutons" });
  if (g.type !== "Point" && !fixe) boutons.append(el("button", { textContent: "Déplacer d'un bloc", onclick: () => { passerEn("deplacer"); modifierForme(id, true); $("#consigne").textContent = "Tire la forme entière. Échap pour finir."; } }));
  if (!fixe) boutons.append(el("button", { textContent: "Supprimer", onclick: () => { finirEdition(); fermerFiche(); faire(`Supprimer ${p.nom || "un lieu"}`, [{ id, apres: null }]); } }));
  f.replaceChildren(...[el("button", { className: "fermer", textContent: "×", ariaLabel: "Fermer", onclick: fermerFiche }), nom,
    note ? null : el("p", { textContent: mesures }), id === "ville-arvance" ? el("p", {}, el("strong", { textContent: "Ce qu'il y a au centre reste à définir. Écris-le dans ta note." })) : null,
    p.habitants ? el("p", {}, el("strong", { textContent: "Qui y vit : " }), p.habitants + ".") : null,
    note ? null : el("p", {}, "État : ", etat), el("h3", { textContent: note ? "Le texte" : "Ta note" }), texte, carnet, boutons].filter(Boolean));
  f.hidden = false; f.scrollTop = 0;
  if (viserChamp) { const c = f.querySelector(viserChamp); c.focus(); c.select?.(); }
  remplir(carnet, p.sources ?? []);
}
function ouvrirConflit(k) {
  marquer(null);
  const carnet = el("div");
  $("#fiche").replaceChildren(el("button", { className: "fermer", textContent: "×", ariaLabel: "Fermer", onclick: fermerFiche }), el("input", { className: "nom", value: k.nom, readOnly: true, ariaLabel: "Nom" }),
    el("p", { textContent: "Un conflit proposé, pas choisi." }), carnet);
  $("#fiche").hidden = false;
  remplir(carnet, [k.source]);
}

/* --- Les couches, l'échelle, le départ --- */
function montrerCouche(id, oui = true) {
  if (!groupes[id]) return;
  carte[oui ? "addLayer" : "removeLayer"](groupes[id]);
  visibles[id] = oui; garde.ecrire("couches", visibles);
  const case_ = $(`#couches [name="${id}"]`);
  if (case_) case_.checked = oui;
  if (id === "peuples") calques.forEach(({ principal }, i) => { if (principal instanceof L.Marker) principal.setIcon(icone(objets.get(i))); });
  if (mode === "deplacer") rendreMobiles(true);
}
COUCHES.forEach(([id, nom, defaut]) => {
  const c = el("input", { type: "checkbox", name: id });
  c.addEventListener("change", () => montrerCouche(id, c.checked));
  $("#couches").append(el("label", {}, c, nom));
  montrerCouche(id, visibles[id] ?? defaut);
});
function auZoom() {
  const z = carte.getZoom(), parPixel = 2 ** -z;
  $("#carte").classList.toggle("pres", z >= -1.75);
  calques.forEach(({ principal }, id) => { const p = objets.get(id)?.properties; if (p?.couche === "eau" && !(principal instanceof L.Polygon)) principal.setStyle({ weight: epaisseur(p) }); });
  const m = [10, 20, 50, 100, 200, 500, 1000, 2000].find((v) => v / parPixel >= 70) ?? 5000;
  $("#regle").style.width = `${m / parPixel}px`;
  $("#echelle b").textContent = `${metres(m)}, ${duree(m)} en courant`;
}
carte.on("zoomend", auZoom);
carte.on("moveend", () => garde.ecrire("vue", { centre: carte.getCenter(), zoom: carte.getZoom() }));
addEventListener("beforeunload", () => { enAttente?.(); if (document.activeElement?.tagName === "TEXTAREA") document.activeElement.blur(); });
auZoom();
passerEn("regarder");
veiller();
if (file.length) vider();
})();
