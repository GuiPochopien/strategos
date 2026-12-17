import pickle, sys, statistics as st
from collections import Counter, defaultdict
r = pickle.load(open(sys.argv[1], 'rb')); N = len(r)
def m(x): return round(st.mean(x), 1) if x else 0
rk = defaultdict(list); pl = defaultdict(list); rec = defaultdict(list)
top10 = Counter(); gap = []; t1 = Counter(); maxali_share = []
for rr in r:
    f = rr['fotos'][30]
    tam = Counter(x[16] for x in f if x[16] is not None)
    for x in f:
        k = 'solo' if x[16] is None else f'alianca de {tam[x[16]]}'
        if x[4]: k = 'tardio (solo)'
        rk[k].append(x[0]); pl[k].append(x[9].get('prov_perdidas', 0)); rec[k].append(x[9].get('recebeu', 0))
    c = Counter(('solo' if x[16] is None else x[16]) for x in f[:10])
    maxali_share.append(max([v for k, v in c.items() if k != 'solo'] or [0]))
    t1['solo' if f[0][16] is None else f'alianca de {tam[f[0][16]]}'] += 1
    gap.append(f[0][8] / f[1][8])
print(f'== {N} rounds ==')
print('rank medio | prov perdidas | ouro recebido de aliados:')
for k in sorted(rk): print(f'  {k:18} {m(rk[k]):6} {m(pl[k]):7} {m(rec[k]):10}')
print('quem vence o round:', dict(t1))
print('vagas do top 10 da alianca mais presente (media):', m(maxali_share))
print('1o colocado / 2o colocado (dominio):', round(st.mean(gap), 2), '| max', round(max(gap), 2))
b = [x for rr in r for x in rr['batalhas']]
por_alvo_dia = Counter((i, x['alvo'], x['dia']) for i, rr in enumerate(r) for x in rr['batalhas'])
v = list(por_alvo_dia.values())
print('ataques sofridos pelo mesmo alvo no mesmo dia: media', round(st.mean(v), 2), '| maximo', max(v), '| dias com 4+ ataques no mesmo alvo por round:', round(sum(1 for x in v if x >= 4) / N, 1))
print('batalhas por round:', len(b) // N, '| atacante vence', round(100 * sum(x['venceu'] for x in b) / len(b)), '%')
