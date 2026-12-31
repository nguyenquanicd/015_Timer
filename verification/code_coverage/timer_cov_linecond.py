"""Used by timer_cov_prove.py.
Condition under which a line-coverage point is executed, taken from the RTL text.
cond(module, line, kind) -> expression, 'FULL' (the items of the case cover every value) or None."""
import re, itertools
from pathlib import Path
ROOT = Path(__file__).resolve().parents[3]
F = {f.stem: f for d in ("000_Common/rtl_lib", "002_SyncFIFO/rtl", "015_Timer/rtl") for f in (ROOT / d).rglob("*.sv")}
T={}
# (module, text of the line) : condition for the points whose condition is not on the line itself
MAN={('m_vlsit_timer_timing_stage','else if (i_write_low)',None):'i_write_low & ~w_pair_complete',
     ('m_vlsit_timer_timing_stage','else if (i_write_high)',None):'i_write_high & ~w_pair_complete',
     ('m_vlsit_sfifo_wr','if (i_rst_n_sw)',8):'(reg_fsm_srst_current_state == ENUM_ST_HOLD) & ~i_rst_n_sw',
     ('m_vlsit_sfifo_wr','if (i_rst_n_sw)',6):'(reg_fsm_srst_current_state != ENUM_ST_RUN) & ~i_rst_n_sw',
     ('m_vlsit_timer_dma','~w_stream_address_valid: begin',None):'i_stream_req & ~w_cap_clr_busy & ~w_cmp_clr_busy & ~w_stream_address_valid',
     ('m_vlsit_timer_dma','default: begin',None):'i_stream_req & w_stream_address_valid & ~w_cap_stream_access & ~w_cmp_stream_access'}
def paren(s,i):
    n=0
    for j in range(i,len(s)):
        n+=(s[j]=='(')-(s[j]==')')
        if n==0: return s[i+1:j]
ind=lambda s:len(s)-len(s.lstrip())
def cond(m,line,kind):
    if m not in F: return None
    t=T.setdefault(m,open(F[m],encoding='utf-8').read().split('\n')); l=t[line-1]; x=l.strip()
    for (mm,tx,i),e in MAN.items():
        if mm==m and tx==x and (i is None or i==ind(l)) and not (kind=='if' and tx.startswith('if (')): return e
    if kind in('if','else','elsif') and 'if (' in l:
        c=paren(l,l.index('if (')+3); return None if c is None else ('!(%s)'%c if kind=='else' else c)
    if kind=='case':
        j=line-1
        while j>=0 and not (re.search(r'\bcase[zx]? *\(',t[j]) and ind(t[j])<ind(l)): j-=1
        if j<0: return None
        k=t[j].index('('); s=paren(' '.join(y.strip() for y in t[j:j+6]),' '.join(y.strip() for y in t[j:j+6]).index('('))
        if not x.startswith('default'):
            lab=x[:x.index(':')] if x[0]!='(' else '('+paren(x,0)+')'
            return '(%s) == (%s)'%(s,lab)
        labs=[]
        for y in t[j+1:line-1]:
            if ind(y)==ind(l) and ':' in y and not y.strip().startswith('//'): labs+=[z.strip() for z in y.strip()[:y.strip().index(':')].split(',')]
        if all(re.match(r"\d+'b[01?]+$",z) for z in labs) and labs:
            b=[z.split("'b")[1] for z in labs]; n=len(b[0])
            if all(any(all(p in('?',q) for p,q in zip(z,v)) for z in b) for v in itertools.product('01',repeat=n)): return 'FULL'
            return None
        if s=="1'b1": return None
        return '!('+' || '.join('((%s) == (%s))'%(s,z) for z in labs)+')'
    return None
