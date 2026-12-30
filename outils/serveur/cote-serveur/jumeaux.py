"""Fichiers jumeaux : deux fichiers au contenu identique partagent leurs morceaux de disque. Aucun fichier n'est effacé ni changé :
c'est le noyau (FIDEDUPERANGE) qui compare octet par octet avant de partager, et chaque fichier reste indépendant ensuite."""
import os,sys,struct,fcntl,hashlib,time,collections
essai='--essai' in sys.argv; MIN=65536; t0=time.time(); ino=set(); T=collections.defaultdict(list)
for R in (sys.argv[1:] if sys.argv[1:2]!=['--essai'] and len(sys.argv)>1 else ('banque','agents','chantiers','espaces','taches','lots','imports','photos')):
    for r,ds,fs in os.walk(R):
        if r==R and R=='taches': ds[:]=[d for d in ds if os.path.exists(f'{R}/{d}/code')]   # rien dans une tâche qui tourne
        for f in fs:
            p=os.path.join(r,f)
            try: z=os.lstat(p)
            except OSError: continue
            if not os.path.isfile(p) or os.path.islink(p) or z.st_size<MIN or z.st_ino in ino: continue
            ino.add(z.st_ino); T[z.st_size].append(p)
def physique(p):
    b=bytearray(32+56); f=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
    try:
        struct.pack_into('=QQIIII',b,0,0,2**64-1,0,0,1,0); fcntl.ioctl(f,0xC020660B,b); return struct.unpack_from('=QQQ',b,32)[1] if struct.unpack_from('=I',b,20)[0] else None
    finally: os.close(f)
def partager(a,b,n):
    s=os.open(a,os.O_RDONLY|os.O_NOFOLLOW); d=os.open(b,os.O_RDWR|os.O_NOFOLLOW); o=0; g=0
    try:
        while o<n:
            l=min(16<<20,n-o); x=bytearray(struct.pack('=QQHHI',o,l,1,0,0)+struct.pack('=qQQiI',d,o,0,0,0)); fcntl.ioctl(s,0xC0189436,x); _,_,fait,st,_=struct.unpack_from('=qQQiI',x,24)
            if st!=0 or not fait: break   # contenu différent ou refus : on laisse
            o+=fait; g+=fait
    finally: os.close(s); os.close(d)
    return g
gain=collections.Counter(); paires=collections.Counter(); rates=0
for n,L in sorted(T.items(),reverse=True):
    if len(L)<2: continue
    P=[]; vus=set()
    for p in L:
        try: q=physique(p)
        except OSError: continue
        if q is None or q in vus: continue   # déjà partagé
        vus.add(q); P.append(p)
    if len(P)<2: continue
    H=collections.defaultdict(list)
    for p in P:
        try: H[hashlib.file_digest(open(p,'rb'),'blake2b').digest()].append(p)
        except OSError: pass
    for G in H.values():
        for b in G[1:]:
            k=' = '.join(sorted({'/'.join(x.split('/')[:2]) if x.split('/')[0] in ('agents','chantiers','lots') else x.split('/')[0] for x in (G[0],b)}))
            try: g=n if essai else partager(G[0],b,n)
            except OSError as e: rates+=1; continue
            gain[k]+=g; paires[k]+=1
print(('à gagner' if essai else 'partagés'),f'{sum(gain.values())/1e9:.1f} Go, {sum(paires.values())} fichiers, {rates} refus, {time.time()-t0:.0f} s')
for k,v in gain.most_common(14): print(f'  {v/1e9:6.2f} Go {paires[k]:5d}  {k}')
