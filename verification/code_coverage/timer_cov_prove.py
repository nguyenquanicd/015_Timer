"""timer_cov_prove.py --work <folder> --config W,ASYNC,CAP,OUT,ASIL [--seconds 30] [--jobs 3]
Proves which coverage holes of one configuration no stimulus can reach. Needs yosys with the slang plugin and
yosys-abc (OSS CAD Suite). Reads <name>.pkl, writes <name>.proof ({point: reason}) and <name>.pdr (all answers).

Step 1, values: every flop starts at its reset value, every input takes 0 and 1, and the set of values of each
  bit of the flat netlist grows until nothing changes. A bit with one value can not toggle; a row whose
  condition stays 0 can not be reached. The sets are never too small, so the result is a proof.
Step 2, model check of the rest: one property for each signal or row ("no bit leaves its reset value", "the
  condition is never true"), with IC3/PDR and with SAT on free flops. A signal that fails is checked bit by bit;
  what is reached is checked again with legal APB transfers; what stays undecided is checked in its parent
  instance alone with free inputs. Undecided and reached points are NOT excluded.
Controls: 30 toggle points that the simulation did reach take part in step 2. "CONTROL proved" would show an
  unsound proof and ends the run with an error. The self check of step 1 compares with all points that were hit."""
import argparse, collections, itertools, json, os, pickle, random, re, shutil, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from timer_cov_linecond import cond
ap=argparse.ArgumentParser()
ap.add_argument('--work',required=True,help='folder with <name>.pkl of timer_cov_sim.py; <name>.proof is written there')
ap.add_argument('--config',required=True,help='W,ASYNC,CAP,OUT,ASIL')
ap.add_argument('--seconds',type=int,default=30,help='time for each property of the long model check')
ap.add_argument('--jobs',type=int,default=3)
arg=ap.parse_args()
W,A,C,O,S=[int(x) for x in arg.config.split(',')]; name='w%d_a%d_c%d_o%d_s%d'%(W,A,C,O,S)
for t_ in('yosys','yosys-abc'):
    if not shutil.which(t_): sys.exit(t_+' not found; it is part of the OSS CAD Suite')
WORK=arg.work.replace('\\','/'); R=Path(__file__).resolve().parents[3].as_posix(); D=WORK+'/tmp_'+name; os.makedirs(D,exist_ok=True)
u=pickle.load(open(WORK+'/'+name+'.pkl','rb')); holes=[k for k in u if u[k]==0]
files=[]
for l in open(R+'/015_Timer/rtl/filelist.f'):
    l=l.strip()
    if l and l[0]!='#': files.append(os.path.normpath(R+'/015_Timer/rtl/'+l).replace('\\','/'))
cells=[R+'/000_Common/rtl_cells/'+f for f in os.listdir(R+'/000_Common/rtl_cells') if f.startswith('VLSIT_CELL_') and 'SRAM' not in f and f.endswith('.sv')]
num=r"(?:\d*'s?[hdb][0-9a-fA-F]+|\d+)"
def val(s):
    m=re.match(r"\d*'s?([hdb])([0-9a-fA-F]+)$",s); return int(m[2],{'h':16,'d':10,'b':2}[m[1]]) if m else int(s)
def fix(e):
    while 1:
        def f(m):
            a,b=val(m[1]),val(m[3]); v={'*':a*b,'+':a+b,'-':a-b,'/':a//b if b else 0,'%':a%b if b else 0}[m[2]]
            if m[4]: v&=(1<<(int(m[4])+1))-1
            return str(v)
        n=re.sub(r"\((%s) ([*+/%%-]) (%s)\)(?:\[(\d+):0\])?"%(num,num),f,e)
        n=re.sub(r"\((%s)\)\[(\d+):0\]"%num,lambda m:str(val(m[1])&((1<<(int(m[2])+1))-1)),n)
        # a select of a part select: one select with the summed offset
        def g(m):
            b=val(m[1]) if m[1] is not None else int(m[4]); 
            if m[6] is not None: return '[%d:%d]'%(b+int(m[6]),b+int(m[7]))
            return '[%d]'%(b+int(m[5]))
        n=re.sub(r"(?<!cov_f_)\b((?!cov_f_)[A-Za-z]\w*)\[(%s) ?\+:"%num,r"cov_f_\1[\2+:",n)
        n=re.sub(r"\[(?:(%s) ?\+: ?(\d+)|(\d+):(\d+))\]\[(?:(\d+)|(\d+):(\d+))\]"%num,g,n)
        if n==e: return e
        e=n
full=set()
# expressions that are evaluated in one branch only: condition of the branch
PATH={('m_vlsit_sfifo_wr',195):'reg_fsm_srst_current_state == ENUM_ST_REL'}
cov=collections.defaultdict(list); ids={}
for k in holes:
    if k[0]=='expr':
        e=k[4]; e=e[:e.rindex(' => ')]
        if 'sim_' in e: continue
        e=fix(e)
        if k[1:3] in PATH: e='(%s) && (%s)'%(PATH[k[1:3]],e)
        cov[k[1]].append((k,e))
    elif k[0]=='line':
        e=cond(k[1],k[2],k[4])
        if e=='FULL': full.add(k)
        elif e: cov[k[1]].append((k,e))
bad=set()
def prep():
    out=[]; ids.clear(); where={}
    for f in files+cells:
        m=os.path.basename(f)[:-3]; t=open(f,encoding='utf-8',errors='replace').read()
        if m in cov:
            i=t.rindex('endmodule'); add=''; base=t[:i].count('\n')+1
            for n,(k,e) in enumerate(cov[m]):
                if (m,n) in bad: continue
                ids[(m,'cov_%d'%n)]=k; add+='\n  wire cov_%d; assign cov_%d = %s;'%(n,n,e); base+=1; where[(m,base)]=n
            al=sorted(set(re.findall(r'cov_f_(\w+)',add)))
            add=''.join('\n  wire [$bits(%s)-1:0] cov_f_%s; assign cov_f_%s = %s;'%(x,x,x,x) for x in al)+add
            t=t[:i].rstrip('\n')+'\n'+add.lstrip('\n')+'\n'+t[i:]
            # line numbers of the inserted text
            ln=t[:t.index('  wire cov_')].count('\n')+1 if '  wire cov_' in t else 0
            for j,l in enumerate(t.split('\n')):
                q=re.match(r'  wire cov_(\d+);',l)
                if q: where[(m,j+1)]=int(q[1])
        p=D+'/'+m+'.sv'; open(p,'w',encoding='utf-8',newline='\n').write(t); out.append(p)
    return out,where
ys='''plugin -i slang
read_slang --keep-hierarchy --error-limit=0 -D VLSIT_SYNTHESIS --allow-dup-initial-drivers --top m_vlsit_timer -G PARA_COUNTER_WIDTH=%d -G PARA_ASYNC=%d -G PARA_CAPTURE_COUNT=%d -G PARA_OUTPUT_COUNT=%d -G PARA_ASIL_TARGET=%d %s
hierarchy -check -top m_vlsit_timer
proc -noopt
flatten
memory_collect
memory_map
techmap
simplemap
dffunmap
write_json %s/net.json
'''
t0=time.time()
for it in range(12):
    fs,where=prep(); open(D+'/a.ys','w').write((ys%(W,A,C,O,S,' '.join(fs),D)).replace(' --allow-dup-initial-drivers',''))
    r=subprocess.run(['yosys','-q',D+'/a.ys'],capture_output=True,text=True); txt=r.stdout+r.stderr
    if r.returncode==0: break
    new=set()
    for m,l in re.findall(r'(\w+)\.sv:(\d+): ERROR',txt):
        if (m,int(l)) in where: new.add((m,where[(m,int(l))]))
    if not new-bad: print(txt[-1500:]); sys.exit(1)
    bad|=new; txt=''
print(name,'yosys %.0f s, runs %d, expressions %d, not placed %d'%(time.time()-t0,it+1,len(ids),len(bad)))
for m,n in sorted(bad)[:12]: print('  not placed:',m,cov[m][n][0][2],cov[m][n][1][:150])
net=json.load(open(D+'/net.json'))['modules']['m_vlsit_timer']; cel=net['cells']; nn=net['netnames']
v={'0':1,'1':2,'x':3,'z':3}; fan=collections.defaultdict(list); gates=[]; ffs=[]; other=collections.Counter(); inst={'':'m_vlsit_timer'}
for p in net['ports'].values():
    if p['direction']=='input':
        for b in p['bits']: v[b]=3
for cn,c in cel.items():
    t=c['type']; k=c['connections']
    if t=='$scopeinfo':
        inst[cn]=c['attributes'].get('module','').lstrip('\\').split('$')[0]; continue
    g=None
    if t in('$_AND_','$_OR_','$_XOR_','$_XNOR_','$_NAND_','$_NOR_','$_ANDNOT_','$_ORNOT_'): g=(t,[k['A'][0],k['B'][0]],k['Y'][0])
    elif t in('$_NOT_','$_BUF_'): g=(t,[k['A'][0]],k['Y'][0])
    elif t=='$_MUX_': g=(t,[k['A'][0],k['B'][0],k['S'][0]],k['Y'][0])
    elif t.startswith('$_DFF_') : 
        s=t[6:-1]; g=('BUF',[k['D'][0]],k['Q'][0]); ffs.append((k['D'][0],k['Q'][0],k['C'][0],k['R'][0] if 'R' in k else None,s)); 
        if len(s)==3: v[k['Q'][0]]=v.get(k['Q'][0],0)|(1<<int(s[2]))
        elif len(s)==2: other[t]+=1
    elif t.startswith('$_ALDFF_') :
        rv=k['AD'][0]; rv={1:'0',2:'1'}.get(rv if isinstance(rv,int) and 0 else {'0':1,'1':2,'x':1}.get(rv,0),'?')
        ffs.append((k['D'][0],k['Q'][0],k['C'][0],k['L'][0],'P'+t[9]+rv)); g=('OR2',[k['D'][0],k['AD'][0]],k['Q'][0])
    elif t.startswith('$_DLATCH'): g=('BUF',[k['D'][0]],k['Q'][0]); other[t]+=1
    elif t in('$check','$print','$assert','$assume'): continue
    elif t=='$scopeinfo': continue
    else:
        other[t]+=1
        for q,bs in k.items():
            if c.get('port_directions',{}).get(q)=='output':
                for b in bs: v[b]=3
        continue
    i=len(gates); gates.append(g)
    for b in g[1]: fan[b].append(i)
for n,x in nn.items():
    if 'init' in x['attributes']:
        for b,i in zip(x['bits'],reversed(x['attributes']['init'].rjust(len(x['bits']),'x'))):
            if i in '01' and isinstance(b,int): v[b]=v.get(b,0)|(1<<int(i))
drv={g[2] for g in gates}|set(v); und=0
for x in nn.values():
    for b in x['bits']:
        if b not in drv: v[b]=3; drv.add(b); und+=1      # no driver known: nothing is claimed
print('  bits without a driver: %d'%und)
F={'$_AND_':lambda a,b:a&b,'$_OR_':lambda a,b:a|b,'$_XOR_':lambda a,b:a^b,'$_XNOR_':lambda a,b:1-(a^b),'$_NAND_':lambda a,b:1-(a&b),'$_NOR_':lambda a,b:1-(a|b),'$_ANDNOT_':lambda a,b:a&(1-b),'$_ORNOT_':lambda a,b:a|(1-b),
   '$_NOT_':lambda a:1-a,'$_BUF_':lambda a:a,'BUF':lambda a:a,'$_MUX_':lambda a,b,s:b if s else a}
T={}
for k,f in F.items():
    n=f.__code__.co_argcount; t={}
    for sets in itertools.product(range(4),repeat=n):
        if k=='$_MUX_':
            a,b,s=sets; t[sets]=(a if s&1 else 0)|(b if s&2 else 0)
        else:
            r=0
            for x in itertools.product((0,1),repeat=n):
                if all(sets[i]>>x[i]&1 for i in range(n)): r|=1<<f(*x)
            # one input decides: 0 AND undefined is 0
            if n==2:
                a,b=sets
                for y,z in((a,b),(b,a)):
                    if z==0 and y in(1,2):
                        q={f(y>>1,0),f(y>>1,1)} if y is a else {f(0,y>>1),f(1,y>>1)}
                        if len(q)==1: r|=1<<q.pop()
            t[sets]=r
    T[k]=t
T['OR2']={(a,b):a|b for a in range(4) for b in range(4)}
q=collections.deque(range(len(gates))); inq=bytearray(b'\1'*len(gates))
while q:
    i=q.popleft(); inq[i]=0; t,a,y=gates[i]; n=v.get(y,0)|T[t][tuple(v.get(b,0) for b in a)]
    if n!=v.get(y,0):
        v[y]=n
        for j in fan[y]:
            if not inq[j]: inq[j]=1; q.append(j)
print('  gates %d, other cells %s, fixed bits %d of %d, %.0f s'%(len(gates),dict(other),sum(1 for b in v.values() if b in(0,1,2)),len(v),time.time()-t0))
mi=collections.defaultdict(list)
for i,m in inst.items(): mi[m].append(i)
dims=collections.defaultdict(list)
def split(o):
    o=o.rsplit(':',1)[0] if re.search(r':[01]->[01]$',o) else o
    m=re.match(r'(.*?)((?:\[\d+\])*)$',o); return m[1],[int(x) for x in re.findall(r'\d+',m[2])]
for k in u:
    if k[0]=='toggle':
        s,ix=split(k[4]); d=dims[(k[1],s)]
        for i,x in enumerate(ix):
            if i>=len(d): d.append(0)
            d[i]=max(d[i],x)
def look(path,s,ix,d):
    p=(path+'.' if path else '')+s
    x=nn.get(p)
    if x is None and ix:
        x=nn.get(p+'[%d]'%ix[0]) or nn.get('$memory\\\\%s[%d]'%(p,ix[0]))
        if x is None: return None
        ix=ix[1:]; d=d[1:]
    if x is None: return None
    n=0
    for a,b in zip(ix,d): n=n*(b+1)+a
    n-=x.get('offset',0) if len(ix)<=1 else 0
    return x['bits'][n] if 0<=n<len(x['bits']) else 'absent'
res={}; miss=collections.Counter()
for k in holes:
    if k[0]!='toggle': continue
    s,ix=split(k[4]); L=[look(p,s,ix,dims[(k[1],s)]) for p in mi.get(k[1],[])]
    L=[b for b in L if b!='absent']
    if not L or None in L: miss[(k[1],s)]+=1; continue
    if all(v.get(b,0)!=3 for b in L): res[k]='fixed '+'/'.join(sorted({'none' if v.get(b,0)==0 else str(v[b]-1) for b in L}))
# a constant 1 rises once at time 0 in the simulator: both directions of a constant bit are removed
for k in u:
    if u[k] and k[0]=='toggle' and not u[k[:4]+(k[4][:-4]+k[4][-1]+'->'+k[4][-4],)]:
        s,ix=split(k[4]); L=[look(p,s,ix,dims[(k[1],s)]) for p in mi.get(k[1],[])]; L=[b for b in L if b!='absent']
        if L and None not in L and all(v.get(b,0)!=3 for b in L): res[k]='fixed, counted at time 0 only'
for k in full: res[k]='every value of the selection has its own branch'
for (m,c),k in ids.items():
    L=[nn.get((p+'.' if p else '')+c) for p in mi.get(m,[])]
    if L and None not in L and all(v.get(x['bits'][0],0)&2==0 for x in L): res[k]='never true'
    elif not mi.get(m): miss[(m,'(module not present)')]+=1
# self check: a point that was hit must never be 'fixed'
bad2=[k for k in u if u[k] and k[0]=='toggle' for s,ix in [split(k[4])] for L in [[b for b in (look(p,s,ix,dims[(k[1],s)]) for p in mi.get(k[1],[])) if b!='absent']] if L and None not in L and not any(v.get(b,0)&(2 if k[4].endswith('>1') else 1) for b in L)]
print('  SELF CHECK: %d hit points called fixed'%len(bad2),bad2[:5])
drv2={y:(t,a) for t,a,y in gates if t not in('BUF','OR2')}; x0={'0':0,'1':1,'x':0,'z':0}
for b in v:
    if v[b] in(1,2): x0[b]=v[b]-1
for d,q,c,r,s_ in ffs: x0[q]=int(s_[2]) if len(s_)==3 and s_[2] in '01' else 0
def ev(b):
    st=[b]
    while st:
        y=st[-1]
        if y in x0: st.pop(); continue
        if y not in drv2: x0[y]=0; st.pop(); continue
        t,a=drv2[y]; w=[z for z in a if z not in x0]
        if w: st+=w; continue
        x0[y]=F[t](*[x0[z] for z in a]); st.pop()
    return x0[b]
print('   ',collections.Counter(k[1]+' '+split(k[4])[0] for k in bad2).most_common(8))
todo=[]
for k in holes:
    if k in res: continue
    if k[0]=='toggle':
        s,ix=split(k[4]); L=[look(p,s,ix,dims[(k[1],s)]) for p in mi.get(k[1],[])]; L=[b for b in L if b!='absent']
        if L and None not in L: todo.append((k,(k[1],s,ix[0] if len(ix)>1 else -1),[(b,ev(b)) for b in L if v.get(b,0)==3]))
for (m,c),k in ids.items():
    L=[nn.get((p+'.' if p else '')+c) for p in mi.get(m,[])]
    if k not in res and L and None not in L: todo.append((k,(m,c,k[4]),[(x['bits'][0],0) for x in L if v.get(x['bits'][0],0)&2]))
rnd=random.Random(5); hit=[k for k in u if u[k] and k[0]=='toggle' and k not in res and 'sim_' not in k[4]]
for i,k in enumerate(rnd.sample(hit,min(30,len(hit)))):
    s,ix=split(k[4]); L=[look(p,s,ix,dims[(k[1],s)]) for p in mi.get(k[1],[])]; L=[b for b in L if b!='absent']
    if L and None not in L: todo.append((('ctrl',)+k,('ctrl',i,k[1],k[4]),[(b,ev(b)) for b in L]))
# instance that owns each flop, and the parent instance of each instance: for the local proof
qs={q for d,q,c,r,s_ in ffs}; own={}
for n,x in nn.items():
    p=n
    while p and p not in inst: p=p.rpartition('.')[0]
    for b in x['bits']:
        if b in qs and len(p)>=len(own.get(b,'')): own[b]=p
def parent(i):
    i=i.rpartition('.')[0]
    while i and i not in inst: i=i.rpartition('.')[0]
    return i
keep={m:{b for b,o in own.items() if any(o==q or o.startswith(q+'.') for q in {parent(i) for i in L} if q)} for m,L in mi.items()}
up={m:sorted({inst[parent(i)] for i in L if i}) for m,L in mi.items()}
inp=[b for q in net['ports'].values() if q['direction']=='input' for b in q['bits']]; ports={n:q['bits'] for n,q in net['ports'].items()}
cnt=collections.Counter((k[0],k in res) for k in holes); print('  holes proven/open:',{a:(cnt[(a,True)],cnt[(a,False)]) for a in('line','expr','toggle')})
for (m,s),n in miss.most_common(25): print('  no net:',m,s,n)
os.remove(D+'/net.json')
# ---- step 2: model check
TL=arg.seconds; J=arg.jobs; t=t0
G=collections.OrderedDict()
for k,g,bs in todo: G.setdefault(g,(set(),[])); G[g][0].update(bs); G[g][1].append(k)
split1=lambda k:k[4].rsplit(':',1)[0]
# Legal APB (second question for what was reached): SETUP lasts one clock, ACCESS follows it and lasts until
# PREADY, and the address, the direction, the data and the strobes do not change from SETUP to the end.
APB=[b for n in('i_paddr_apb','i_pwrite_apb','i_pwdata_apb','i_pstrb_apb') for b in ports[n] if v.get(b)==3]
def build(P,legal=False,kept=None):
    clk={}
    for d,q,c,r,s in ffs: clk.setdefault(c,len(clk))
    drv={g[2] for g in gates}
    free=set(b for b in inp if v.get(b)==3 and b not in clk)
    for t_,a,y in gates:
        for x in a:
            if x not in drv and v.get(x,3)==3 and x not in clk: free.add(x)
    for g,q,ks in P:
        for x,_ in q:
            if x not in drv and v.get(x,3)==3: free.add(x)      # a fixed bit is c0 or c1, never an input
    if kept is not None: free|={q for d,q,c,r,s in ffs if q not in kept and nm(q)[0]!='c'}      # any value in any clock
    L=['.model t','.inputs '+' '.join(nm(b) for b in sorted(free,key=str))+(' '+' '.join('ck%d'%i for i in clk.values()) if A else ''),'.outputs '+' '.join('p%d'%i for i in range(len(P))),'.names c0','.names c1','1']
    tab={'$_AND_':'11 1','$_OR_':'1- 1\n-1 1','$_XOR_':'10 1\n01 1','$_XNOR_':'11 1\n00 1','$_NAND_':'0- 1\n-0 1','$_NOR_':'00 1','$_ANDNOT_':'10 1','$_ORNOT_':'1- 1\n-0 1','$_NOT_':'0 1','$_BUF_':'1 1','$_MUX_':'1-0 1\n-11 1'}
    if legal:
        en=ports['i_penable_apb'][0]; se=ports['i_psel_apb'][0]; ck='ck%d'%clk[ports['i_clk_apb'][0]] if A else None
        def lat(d,q):
            if ck: L.append('.names %s %s %s %se\n11- 1\n0-1 1'%(ck,d,q,q)); d=q+'e'
            L.append('.latch %s %s 0'%(d,q))
        L[1]=' '.join('f_'+x if x in {nm(b) for b in APB+[en,se]} else x for x in L[1].split(' '))
        L.append('.names f_%s h_acc %s\n1- 1\n-1 1'%(nm(se),nm(se)))
        L.append('.names h_acc %s\n1 1'%nm(en))
        # the next clock is ACCESS after SETUP and after an ACCESS without PREADY
        L.append('.names %s %s %s d_acc\n10- 1\n110 1'%(nm(se),nm(en),nm(ports['o_pready_apb'][0]))); lat('d_acc','h_acc')
        for b in APB: L.append('.names f_%s h_%s %s %s\n1-0 1\n-11 1'%(nm(b),nm(b),nm(en),nm(b))); lat(nm(b),'h_'+nm(b))
    for t_,a,y in gates:
        if t_ in('BUF','OR2') or nm(y)[0]=='c': continue
        L.append('.names %s %s\n%s'%(' '.join(nm(x) for x in a),nm(y),tab[t_]))
    for d,q,c,r,s in ffs:
        if nm(q)[0]=='c' or (kept is not None and q not in kept): continue
        x=nm(d); y=nm(q)
        if r is not None:
            L.append('.names %s %s %sr\n%s'%(nm(r),x,y,{('N','0'):'11 1',('N','1'):'0- 1\n-1 1',('P','0'):'01 1',('P','1'):'1- 1\n-1 1'}[(s[1],s[2])])); x=y+'r'
        if A: L.append('.names ck%d %s %s %se\n11- 1\n0-1 1'%(clk[c],x,y,y)); x=y+'e'
        L.append('.latch %s %s %s'%(x,y,s[2] if len(s)==3 else '0'))
    for i,(g,q,ks) in enumerate(P):
        n=len(q); L.append('.names %s p%d\n%s'%(' '.join(nm(b) for b,_ in q),i,'\n'.join('-'*j+str(1-x)+'-'*(n-j-1)+' 1' for j,(b,x) in enumerate(q))) if q else '.names p%d'%i)
    open(D+'/p.blif','w').write('\n'.join(L)+'\n.end\n')
    if os.path.exists(D+'/p.aig'): os.remove(D+'/p.aig')     # never answer from the network of the step before
    r=subprocess.run(['yosys-abc','-c','read_blif %s/p.blif; strash; zero; print_stats; scleanup; dc2; write_aiger %s/p.aig'%(D,D)],capture_output=True,text=True)
    if not os.path.exists(D+'/p.aig'): sys.exit('ERROR: yosys-abc wrote no network: '+(r.stdout+r.stderr)[-300:])
    global LIT
    LIT=outputs(D+'/p.aig'); assert len(LIT)==len(P)
    print(name,'properties',len(P),[x for x in r.stdout.splitlines() if 'i/o' in x],'%.0f s'%(time.time()-t))

def nm(b):
    if v.get(b,3)==1: return 'c0'
    if v.get(b,3)==2: return 'c1'
    if v.get(b,3)==0: return 'c0'
    return 'n%s'%b
def outputs(path):
    """the literal of each output of an AIGER file: 0 and 1 are the constants"""
    with open(path,'rb') as f:
        h=f.readline().split(); [f.readline() for _ in range(int(h[3]))]; return [int(f.readline()) for _ in range(int(h[4]))]
def run(j,P,TL,M):
    ids=[]; out={}
    for i in range(j,len(P),M):
        if LIT[i]<2: out[i]=('proved','reached in frame 0')[LIT[i]]     # the rewriting made the output constant
        else: ids.append(i)
    if not ids: return out
    c='; '.join(('echo @%d; read_aiger %s/p.aig; cone -O %d; scleanup; write_aiger %s/k%d.aig; pdr -T %d'%(i,D,i,D,i,TL) if TL else 'echo @%d; echo COMB; read_aiger %s/p.aig; comb; cone -O %d; dc2; sat -C 20000'%(i,D,i)) for i in ids)
    f=D+'/c%d.abc'%j; open(f,'w').write(c.replace('; ','\n')+'\n'); x=subprocess.run(['yosys-abc','-f',f],capture_output=True,text=True); open(D+'/c%d.log'%j,'w').write(x.stdout+x.stderr)
    cur=None; comb=0
    for l in x.stdout.splitlines():
        m=re.match(r'@(\d+)',l)
        if m: cur=int(m[1]); comb=0
        elif l.startswith('COMB'): comb=1
        elif comb and 'UNSATISFIABLE' in l and cur not in out: out[cur]='proved'
        elif 'Property proved' in l or 'Networks are equivalent' in l: out[cur]='proved'
        elif 'asserted in frame' in l or 'was asserted' in l: out[cur]='reached in frame '+re.search(r'frame\s+(\d+)',l)[1]
    for i in ids if TL else ():
        k=D+'/k%d.aig'%i
        if not os.path.exists(k): continue
        l=outputs(k)[0]; os.remove(k)
        if l<2 and i not in out: out[i]=('proved','reached in frame 0')[l]     # pdr prints UNDECIDED for a constant
    return out

def solve(P,TL,legal=False):
    """a short model check, then free flops, then a long model check of what is left"""
    R={}; left=list(range(len(P)))
    for tl in (TL//4,0,TL):
        Q=[P[i] for i in left]
        if not Q: break
        build(Q,legal); M=min(len(Q),J*4); r={}
        with ThreadPoolExecutor(J) as ex:
            for o in ex.map(lambda j:run(j,Q,tl,M),range(M)): r.update(o)
        for n,i in enumerate(left):
            if n in r: R[i]=r[n]
        left=[i for i in left if i not in R]; print('   step %d s: left %d, %.0f s'%(tl,len(left),time.time()-t),flush=True)
    return [R.get(i,'undecided') for i in range(len(P))]
def local(P,S):
    """the parent instance alone, with any value on its inputs: holds for the whole design, and is small"""
    kp=keep; S=list(S)
    for m in sorted({P[i][0][0] for i,s in enumerate(S) if s=='undecided' and P[i][0][0] in kp}):
        a=m
        for level in range(3):
            ix=[i for i,s in enumerate(S) if s=='undecided' and P[i][0][0]==m]; Q=[P[i] for i in ix]
            if not ix or not kp.get(a): break
            build(Q,False,kp[a]); r=run(0,Q,TL*2,1)
            for n,i in enumerate(ix):
                if r.get(n)=='proved': S[i]='proved'
            print('   local %s in the parent of %s (%d flops): %s, %.0f s'%(m,a,len(kp[a]),dict(collections.Counter(r.get(n,'undecided') for n in range(len(ix)))),time.time()-t),flush=True)
            if len(up[a])!=1: break
            a=up[a][0]
    return S
P=[(g,tuple(sorted(bs,key=str)),ks) for g,(bs,ks) in G.items()]
S1=local(P,solve(P,TL))
P2=[]
for (g,q,ks),st in zip(P,S1):
    if st!='proved' and len(ks)>1:
        by=collections.OrderedDict()
        for k,g2,bs in todo:
            if g2==g: by.setdefault(tuple(sorted(set(bs),key=str)),[]).append(k)
        if len(by)>1: P2+=[(g+(split1(x[0]),),b,x) for b,x in by.items()]
S2=local(P2,solve(P2,TL)) if P2 else []
P+=P2; S=S1+S2
# groups with a hole that were reached: the same question with legal APB transfers only
P3=[(g+('legal APB',),b,ks) for (g,b,ks),st in zip(P,S) if st.startswith('reached') and g[0]!='ctrl' and (len(ks)<=2 or g[-1:]==(split1(ks[0]),))]
if P3: P+=P3; S+=solve(P3,TL,True)
R=dict(enumerate(S))
# Signals that the fault tests of a safety build force, and the wires that carry them. The simulation reaches such a
# point only with the fault, so 'proved' is the right answer for it.
FORCED=re.compile(r'^(gen_\w+(\[\d+\])?\.)*(([iow]|reg)_(stage|batch)(_word)?|[iw]_reg_wr_addr|i_evt_addr|w_(cap_tag|cap_dat|csr_prdata)|i_copy|w_diff|reg_grp_diff)\b'); false_=[]
c=collections.Counter()
f=open(WORK+'/'+name+'.pdr','w')
for i,(g,q,ks) in enumerate(P):
    s=R.get(i,'undecided'); c[s.split(' in')[0]]+=1; f.write('%s | %d points | %s\n'%(s,len(ks),' '.join(map(str,g))))
    if g[0]=='ctrl':
        c['CONTROL '+s.split(' in')[0]]+=1
        if s=='proved' and not (name[-1]!='0' and FORCED.match(g[-1])): false_.append(' '.join(map(str,g)))
        continue
    if s=='proved':
        for k in ks: res[k]=('model check: never leaves the reset value' if k[0]=='toggle' else 'model check: never true')+(' with legal APB transfers' if g[-1]=='legal APB' else '')
f.close(); pickle.dump(res,open(WORK+'/'+name+'.proof','wb'))
print('  groups',dict(c),'%.0f s'%(time.time()-t)); shutil.rmtree(D)
if false_: sys.exit('ERROR: a point that the simulation reached was called unreachable: '+'; '.join(false_))
