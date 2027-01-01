#!/usr/bin/env python3
"""pilote_traversee.py <commit> [reel] < sortie du pilote : lignes TRAVERSEE d'une chaîne jouée par le pilote aidé, une par quête finie ou calée."""
import re,sys
c=sys.argv[1]
s=sys.stdin.read()
vite='vitesse réelle' if len(sys.argv)>2 else 'accéléré 4 fois'; debut={}; morts=0; vu=set(); secours=False; tues={}; sans={}
def sec(t): a,b=t.split(':'); return int(a)*60+int(b)
for l in s.splitlines():
    if l.startswith('=== DEUXIÈME'): vite='vitesse réelle'; debut={}
    m=re.match(r'\[(\d+:\d\d)[^\]]*\] pilote : (.*)',l)
    if not m: continue
    t,x=sec(m[1]),m[2]
    if 'mort du héros' in x: morts+=1
    if x.startswith('repère de secours en'): secours=True
    k=re.match(r'tués, quête (\d+) : (.*)',x)
    if k: tues[int(k[1])]=k[2]
    k=re.match(r'COMBAT PAS JOUÉ, quête (\d+) : (.*)',x)
    if k: sans[int(k[1])]=k[2]
    q=re.match(r'quête (\d+), [^:]*: (commencée|finie|BLOQUÉE)(.*)',x)
    if not q: continue
    n=int(q[1])
    if q[2]=='commencée': debut[n]=t; secours=False; continue
    if secours: sans[n]='une étape passée par un repère de secours'
    if (n,q[2],vite) in vu: continue
    vu.add((n,q[2],vite))
    r='réussie' if q[2]=='finie' and n not in sans else 'arrêtée'
    raison='' if r=='réussie' else 'À TRANCHER : '+re.split(r' ; pas finie',q[3].strip(' ;'))[0][:160]
    if n in sans: raison='COMBAT PAS JOUÉ : '+sans[n]
    if n in tues: raison=(raison+' ; ' if raison else '')+'tués : '+tues[n]
    print(f"TRAVERSEE | {c} | arbalete | aidé : soigné en combat, longs trajets sautés, {vite} | {n} | {r} | {t-debut.get(n,t)} | {morts} | {raison}".replace('|  |','| |'))
