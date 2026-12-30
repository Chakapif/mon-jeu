#!/usr/bin/env python3
"""Essais de l'outil « agents », sans serveur : ce qui ne doit jamais partir, et ce qui revient. Lancer : python3 outils/serveur/test_agents.py"""
import json,os,re,subprocess,sys,tempfile,unittest
ICI=os.path.dirname(os.path.abspath(__file__))
LIAISON='''#!/usr/bin/env python3
import sys,os,json
d=os.path.dirname(os.path.abspath(__file__)); e=sys.stdin.buffer.read(); open(d+'/recu.jsonl','a').write(json.dumps([sys.argv[1:],e.decode(errors='replace')])+'\\n')
if os.path.exists(d+'/coupures') and (n:=int(open(d+'/coupures').read())): open(d+'/coupures','w').write(str(n-1)); sys.exit(255)
p=d+'/reponse-'+sys.argv[1]; sys.stdout.buffer.write(open(p,'rb').read() if os.path.exists(p) else b'{"sujet":"x","tour":1,"base":"0","n":1,"vivant":true}')
'''
class Essais(unittest.TestCase):
    def setUp(s):
        s.t=tempfile.TemporaryDirectory(); s.d=s.t.name; s.r=dict(liaison=[s.d+'/liaison'],depot=s.d+'/depot',etat=s.d+'/places.json',commande=['claude','-p','{permissions}','--session-id','{session}'],reprise=['claude','-p','--resume','{session}','{permissions}'],permissions=['--permission-mode','auto'],mots_interdits=['prenomsecret'])
        open(s.d+'/liaison','w').write(LIAISON); os.chmod(s.d+'/liaison',0o755); s.git('init','-q','-b','main',s.r['depot'],ici=False); s.git('config','user.name','a'); s.git('config','user.email','a@b.invalid'); s.git('commit','-q','--allow-empty','-m','base'); s.git('update-ref','refs/remotes/origin/main','HEAD'); s.regler()
    def tearDown(s): s.t.cleanup()
    def git(s,*a,ici=True,**k): return subprocess.run(['git',*(['-C',s.r['depot']] if ici else []),*a],check=True,capture_output=True,**k).stdout
    def regler(s,**k): s.r.update(k); json.dump(s.r,open(s.d+'/r.json','w'))
    def ecrire(s,n,t): p=s.d+'/'+n; os.makedirs(os.path.dirname(p),exist_ok=True); open(p,'w').write(t); return p
    def agents(s,*a): return subprocess.run([sys.executable,ICI+'/agents',*a],capture_output=True,text=True,env=dict(os.environ,MON_JEU_SERVEUR=s.d+'/r.json'),timeout=60)
    def recu(s): return [json.loads(l) for l in open(s.d+'/recu.jsonl')] if os.path.exists(s.d+'/recu.jsonl') else []
    def refuse(s,*a): r=s.agents(*a); s.assertNotEqual(r.returncode,0,a); s.assertEqual(s.recu(),[],f'quelque chose est parti : {a}'); return r.stderr
    def test_fichiers_prives(s):
        for n in ('DEMANDES.md','QUESTIONS.md','BILAN-DEMANDES.md','SCENARIO.md','CLAUDE.local.md','AGENTS.md','traces/a.md','sauvegardes-locales/a.md','journaux-parties/a.txt','captures/a.md','galerie-sauvegardes/a.md','reponses.json','.ssh/a.txt','cle.pem','.env','partie.log'): s.assertIn('privé',s.refuse('lancer','sujet-a',s.ecrire('x/'+n,'texte')),n)
    def test_lien_vers_un_fichier_prive(s):
        s.ecrire('x/DEMANDES.md','t'); os.symlink(s.d+'/x/DEMANDES.md',s.d+'/ok.md'); s.refuse('lancer','sujet-a',s.d+'/ok.md')
    def test_copie_d_un_fichier_prive(s):
        l='- une demande assez longue pour être reconnue, même recopiée ailleurs sous un autre nom'; s.ecrire('depot/DEMANDES.md',l+'\n'); s.assertIn('recopie',s.refuse('lancer','sujet-a',s.ecrire('ok.md','début\n'+l+'\nfin')))
    def test_cles_et_mots(s):
        for x in ('ghp_'+'a'*30,'sk-ant-'+'b'*30,'-----BEGIN OPENSSH PRIVATE'+' KEY-----','demande de PrenomSecret'): s.refuse('ecrire','sujet-a',x); s.refuse('lancer','sujet-a',s.ecrire('ok.md',x))
    def test_droits(s):
        c=s.ecrire('ok.md','travail'); s.regler(permissions=None); s.assertIn('pas décidé',s.refuse('lancer','sujet-a',c))
        for x in ('--dangerously-skip-permissions','bypassPermissions'): s.regler(permissions=[x]); s.refuse('lancer','sujet-a',c)
    def test_sujet(s):
        for x in ('../a','A b','a/b'): s.refuse('ecrire',x,'texte')
    def test_lancer(s):
        r=s.agents('lancer','sujet-a',s.ecrire('ok.md','travail court')); s.assertEqual(r.returncode,0,r.stderr); (v,e),=s.recu(); q=json.loads(e); s.assertEqual(v,['lancer']); s.assertTrue(q['consigne'].endswith('travail court')); s.assertIn('auto',q['commande']); s.assertTrue(q['claude'])
        s.agents('relancer','sujet-a',s.d+'/ok.md'); s.assertIn(q['commande'][-1],json.loads(s.recu()[1][1])['commande'])   # la même conversation
    def test_coupure(s):
        s.ecrire('coupures','1'); r=s.agents('ecrire','sujet-a','bonjour'); s.assertEqual(r.returncode,0,r.stderr); R=s.recu(); s.assertEqual(len(R),2); s.assertEqual(R[0],R[1])   # le même jeton : une seule consigne là-bas
    def test_nouvelles(s):
        e=dict(sujet='sujet-a',vivant=False,etat='fini',tour=1,fin=None,memoire_mo=0,muet=1,consignes=0,lues=0,essais=[],texte='ligne\n',place=6); s.ecrire('reponse-nouvelles',json.dumps([e])); s.assertIn('ligne',s.agents('nouvelles').stdout); s.agents('nouvelles','--pour','autre'); s.agents('nouvelles')
        s.assertEqual([json.loads(x[1])['places'].get('sujet-a') for x in s.recu()],[None,0,6])
    def paquet(s,fichier):
        base=s.git('rev-parse','HEAD').decode().strip(); s.git('checkout','-q','-b','chantier-sujet-a'); s.ecrire('depot/'+fichier,'x'); s.git('add','-f',fichier); s.git('commit','-q','-m','travail'); t=s.git('rev-parse','HEAD').decode().strip()
        b=s.git('bundle','create','-q','-','refs/heads/chantier-sujet-a','--not',base); s.git('checkout','-q','main'); s.git('branch','-q','-D','chantier-sujet-a')
        open(s.d+'/reponse-rapatrier','wb').write(json.dumps(dict(tete=t,base=base,pas_enregistres=[],vivant=False,octets=len(b))).encode()+b'\n'+b); return t
    def test_rapatrier(s):
        t=s.paquet('docs/a.md'); r=s.agents('rapatrier','sujet-a'); s.assertEqual(r.returncode,0,r.stderr); s.assertEqual(s.git('rev-parse','chantier-sujet-a').decode().strip(),t)
    def test_rapatrier_prive(s):
        s.paquet('traces/a.md'); r=s.agents('rapatrier','sujet-a'); s.assertIn('privé',r.stderr); s.assertEqual(s.git('branch','--list','chantier-sujet-a'),b'')
    def test_rien_de_personnel_dans_l_outil(s):
        for d,_,L in os.walk(ICI):
            for f in L:
                if f.endswith(('.py','.md','.json')) or '.' not in f:
                    t=open(d+'/'+f,errors='replace').read(); s.assertIsNone(re.search(r'/home/(?!jeu\b)[a-z]\w+|\b\d{1,3}(\.\d{1,3}){3}\b',t),d+'/'+f)
if __name__=='__main__': unittest.main(warnings='ignore')
