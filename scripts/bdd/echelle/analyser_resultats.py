#!/usr/bin/env python3
"""Agrège les résultats bruts (resultats/<approche>_n<N>.jsonl, 6 lignes par
fichier, écrits par executer_etude.sh) en médianes, écrit une synthèse CSV
longue (resultats/synthese.csv) et trace les courbes (courbes/*.png).

Usage : python3 analyser_resultats.py
"""
import csv
import glob
import json
import os
import re
import statistics

BASE = os.path.dirname(os.path.abspath(__file__))
RESULTATS = f"{BASE}/resultats"
COURBES = f"{BASE}/courbes"

EXCLURE = {"approche", "n", "nb_entrees", "lookup_verif", "lookup_batch_verif",
           "filtre_verif", "filtre_reps", "filtre_indexe_verif", "zones_verif", "roundtrip_verif", "roundtrip_reps"}


def charger(chemin):
    lignes = []
    with open(chemin) as f:
        for l in f:
            l = l.strip()
            if l:
                lignes.append(json.loads(l))
    return lignes


def aggreger():
    lignes_csv = []
    resume = {}  # (approche, n) -> {metric: mediane}
    for chemin in sorted(glob.glob(f"{RESULTATS}/*_n*.jsonl")):
        base = os.path.basename(chemin)[:-6]
        m = re.match(r"(.+)_n(\d+)$", base)
        if not m:
            continue
        approche, n = m.group(1), int(m.group(2))
        rows = charger(chemin)
        if len(rows) < 2:
            print(f"ATTENTION : {chemin} a moins de 2 lignes, ignoré")
            continue
        kept = rows[1:]  # 1ère exécution écartée (préchauffage)
        metrics = {}
        for k in rows[0].keys():
            if k in EXCLURE:
                continue
            vals = [r[k] for r in kept if k in r]
            if not vals:
                continue
            metrics[k] = statistics.median(vals)
        resume[(approche, n)] = metrics
        for k, v in metrics.items():
            lignes_csv.append({"approche": approche, "n": n, "metrique": k, "mediane": v,
                                "runs_retenus": len(kept), "runs_total": len(rows)})

    os.makedirs(RESULTATS, exist_ok=True)
    with open(f"{RESULTATS}/synthese.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["approche", "n", "metrique", "mediane", "runs_retenus", "runs_total"])
        w.writeheader()
        for row in sorted(lignes_csv, key=lambda r: (r["metrique"], r["approche"], r["n"])):
            w.writerow(row)
    print(f"Synthèse écrite : {RESULTATS}/synthese.csv ({len(lignes_csv)} lignes)")
    return resume


def tableau(resume):
    approches = sorted({k[0] for k in resume})
    echelles = sorted({k[1] for k in resume})
    metriques = sorted({k for m in resume.values() for k in m})
    for metrique in metriques:
        print(f"\n=== {metrique} (médiane) ===")
        entete = "n".rjust(12) + "".join(a.rjust(16) for a in approches)
        print(entete)
        for n in echelles:
            vals = []
            for a in approches:
                v = resume.get((a, n), {}).get(metrique)
                vals.append("-".rjust(16) if v is None else f"{v:,.2f}".rjust(16))
            print(str(n).rjust(12) + "".join(vals))


def tracer(resume):
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("matplotlib indisponible, courbes non tracées")
        return

    os.makedirs(COURBES, exist_ok=True)
    approches = sorted({k[0] for k in resume})
    metriques_a_tracer = [
        ("chargement_us", "Chargement au démarrage (µs)", True),
        ("memoire_rss_octets", "Mémoire RSS occupée, delta (octets)", True),
        ("lookup_us_par_appel", "Recherche par identifiant (µs/appel)", True),
        ("filtre_us_par_appel", "Filtrage par critère (µs/appel)", True),
        ("roundtrip_us", "Aller-retour sauvegarde (µs, table complète)", True),
        ("disque_octets", "Poids sur disque (octets)", True),
    ]
    couleurs = {"dict": "#2563eb", "binaire": "#059669", "tres": "#d97706", "sqlite": "#dc2626"}
    for metrique, titre, log in metriques_a_tracer:
        fig, ax = plt.subplots(figsize=(7, 5))
        trace_quelque_chose = False
        for a in approches:
            xs, ys = [], []
            for (approche, n), m in sorted(resume.items(), key=lambda kv: kv[0][1]):
                if approche == a and metrique in m:
                    xs.append(n)
                    ys.append(m[metrique])
            if xs:
                ax.plot(xs, ys, marker="o", label=a, color=couleurs.get(a))
                trace_quelque_chose = True
        # variantes SQLite supplémentaires (lookup batch) superposées sur le graphe lookup
        if metrique == "lookup_us_par_appel":
            xs, ys = [], []
            for (approche, n), m in sorted(resume.items(), key=lambda kv: kv[0][1]):
                if approche == "sqlite" and "lookup_batch_us_par_appel" in m:
                    xs.append(n)
                    ys.append(m["lookup_batch_us_par_appel"])
            if xs:
                ax.plot(xs, ys, marker="s", linestyle="--", label="sqlite (lot IN, 50 ids)", color="#991b1b")
        if not trace_quelque_chose:
            plt.close(fig)
            continue
        ax.set_xlabel("Nombre d'entrées (n)")
        ax.set_ylabel(titre)
        ax.set_title(titre)
        if log:
            ax.set_xscale("log")
            ax.set_yscale("log")
        ax.grid(True, which="both", linestyle=":", alpha=0.5)
        ax.legend()
        fig.tight_layout()
        chemin_png = f"{COURBES}/{metrique}.png"
        fig.savefig(chemin_png, dpi=130)
        plt.close(fig)
        print(f"Courbe écrite : {chemin_png}")


def main():
    resume = aggreger()
    tableau(resume)
    tracer(resume)


if __name__ == "__main__":
    main()
