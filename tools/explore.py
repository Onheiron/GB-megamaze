"""Test automatico (PyBoy): esplora il mondo attraversando le aperture e verifica
che ogni apertura corrisponda a un lato aperto della cella superiore, che le
aperture combacino fra schermate vicine e che ogni schermata sia connessa.

uso: python3 tools/explore.py [seed] [attraversamenti]   (dopo `make`)
"""
import io
import os, random, sys
from collections import deque
from pyboy import PyBoy
ROOT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..')
sym={}
for line in open(os.path.join(ROOT,'megamaze.sym')):
    if line.startswith(';') or not line.strip(): continue
    a,n=line.split(); sym[n]=int(a.split(':')[1],16)
pb=PyBoy(os.path.join(ROOT,'megamaze.gb'),window='null',sound_emulated=False, ram_file=io.BytesIO(bytes(8192)))
M=pb.memory
pb.tick(300,False)
pb.button('start'); pb.tick(5,False)
while not M[0xFF40]&0x80: pb.tick(1,False)   # NewGame finito
pb.tick(30,False)
def rd(n,k=0): return M[sym[n]+k]
N,E,S,W=1,2,4,8
def tc(t): return M[sym['TileClassTable']+t]  # 0 pavimento, 1 cancello aperto, 2 muro, 3 cancello, 4 pieno
def buf(x,y): return M[sym['wBGBuf']+y*32+x]
def wall(x,y): return tc(buf(x,y)) not in (0,1,3)   # acqua e lava contano come muro
def walk(x,y): return tc(buf(x,y))<2
errors=[]
edges={}
def check_screen():
    rx,ry,sx,sy=rd('wRegX'),rd('wRegY'),rd('wScrX'),rd('wScrY')
    gx,gy=rx*10+sx,ry*10+sy
    assert rd('wGX')==gx and rd('wGY')==gy
    l1=M[sym['wL1']+sy*10+sx]
    # gaps per side
    gaps={'N':[x for x in range(19) if not wall(x,0)],'S':[x for x in range(19) if not wall(x,16)],
          'W':[y for y in range(17) if not wall(0,y)],'E':[y for y in range(17) if not wall(18,y)]}
    for d,b in zip('NESW',(N,E,S,W)):
        exp=1 if l1&b else 0
        if (len(gaps[d])>0)!=bool(exp): errors.append(('gapcount',gx,gy,d,gaps[d],l1))
    # record edge opening positions keyed by west/north cell
    if gaps['E']: edges.setdefault(('E',gx,gy),set()).add(gaps['E'][0])
    if gaps['W']: edges.setdefault(('E',gx-1,gy),set()).add(gaps['W'][0])
    if gaps['S']: edges.setdefault(('S',gx,gy),set()).add(gaps['S'][0])
    if gaps['N']: edges.setdefault(('S',gx,gy-1),set()).add(gaps['N'][0])
    # connectivity
    fl={(x,y) for x in range(19) for y in range(17) if not wall(x,y)}
    st=next(iter(fl)); seen={st}; q=[st]
    while q:
        x,y=q.pop()
        for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
            p=(x+dx,y+dy)
            if p in fl and p not in seen: seen.add(p); q.append(p)
    if seen!=fl: errors.append(('disconnected',gx,gy))
    # L1 vs L0 border
    l0=M[sym['wL0']+ry*10+rx]
    l1g=[M[sym['wL1']+i] for i in range(100)]
    cnt={'N':sum(1 for x in range(10) if l1g[x]&N),'S':sum(1 for x in range(10) if l1g[90+x]&S),
         'W':sum(1 for y in range(10) if l1g[y*10]&W),'E':sum(1 for y in range(10) if l1g[y*10+9]&E)}
    for d,b in zip('NESW',(N,E,S,W)):
        if cnt[d]!=(1 if l0&b else 0): errors.append(('l1border',rx,ry,d,cnt[d],l0))
    return gaps
def pos(): return rd('wPX')//8, rd('wPY')//8
def scr(): return (rd('wGX'),rd('wGY'))
KEY={(1,0):'right',(-1,0):'left',(0,-1):'up',(0,1):'down'}
def step(d):
    M[sym['wHearts']]=3; M[sym['wInvuln']]=200   # i mostri non interferiscono col test
    # si tiene premuto finche' il passo non parte (al massimo 4 frame), come un
    # giocatore vero: un tocco di un solo frame puo' cadere fra due letture
    p0=(rd('wPX'),rd('wPY'),rd('wGX'),rd('wGY'))
    pb.button_press(KEY[d])
    for _ in range(4):
        pb.tick(1,False)
        if rd('wSteps') or (rd('wPX'),rd('wPY'),rd('wGX'),rd('wGY'))!=p0: break
    pb.button_release(KEY[d])
    for _ in range(20):
        pb.tick(1,False)
        if rd('wSteps')==0: break
def path_to(target):
    start=pos(); prev={start:None}; q=deque([start])
    while q:
        c=q.popleft()
        if c==target: break
        for d in KEY:
            p=(c[0]+d[0],c[1]+d[1])
            if 0<=p[0]<19 and 0<=p[1]<17 and walk(*p) and p not in prev:
                prev[p]=(c,d); q.append(p)
    out=[]; c=target
    while prev[c]: c,d=prev[c]; out.append(d)
    return out[::-1]
random.seed(int(sys.argv[1]) if len(sys.argv)>1 else 1)
visited=set(); crossings=0; maxwait=[0]
gaps=check_screen()
for it in range(int(sys.argv[2]) if len(sys.argv)>2 else 120):
    opts=[]
    for x in gaps['N']: opts.append(((x,0),(0,-1)))
    for x in gaps['S']: opts.append(((x,16),(0,1)))
    for y in gaps['W']: opts.append(((0,y),(-1,0)))
    for y in gaps['E']: opts.append(((18,y),(1,0)))
    opts=[o for o in opts if walk(*o[0])]   # niente cancelli chiusi
    g=scr()
    fresh=[o for o in opts if (g[0]+o[1][0],g[1]+o[1][1]) not in visited]
    tgt,d=random.choice(fresh if fresh and random.random()<0.9 else opts)
    for s in path_to(tgt): step(s)
    if pos()!=tgt: errors.append(('notreached',scr(),tgt,pos())); break
    before=scr(); step(d)
    n=0
    while not (M[0xFF40]&0x80): pb.tick(1,False); n+=1
    pb.tick(2,False); maxwait[0]=max(maxwait[0],n)
    after=scr()
    if after==before: errors.append(('nocross',before,d)); break
    crossings+=1; visited.add(after)
    p=pos()
    if not walk(*p): errors.append(('inwall',after,p))
    gaps=check_screen()
bad=[k for k,v in edges.items() if len(v)>1]
print('crossings',crossings,'screens',len(visited),'regions',len({(x//10,y//10) for x,y in visited}),'edges',len(edges),'mismatch',bad[:5])
print('maxwait frames',maxwait); print('errors',errors[:10])
sys.exit(1 if errors or bad else 0)
