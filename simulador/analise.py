import pickle, statistics as st
from collections import defaultdict
import sys
res = pickle.load(open(sys.argv[1] if len(sys.argv)>1 else '/home/claude/simres.pkl', 'rb'))
N = len(res)
def m(x): return round(st.mean(x), 1) if x else 0

print(f'== {N} rounds simulados ==')
f30 = [r['fotos'][30] for r in res]
# por perfil
por = defaultdict(lambda: defaultdict(list))
for f in f30:
    n = len(f)
    for rank, nome, civ, perfil, tardio, P, ouro, elo, dom, stt, sold, moral, mur, *_ in f:
        k = 'tardio' if tardio else perfil
        por[k]['rank'].append(rank); por[k]['P'].append(P); por[k]['ouro'].append(ouro)
        por[k]['elo'].append(elo); por[k]['ataques'].append(stt.get('ataques', 0)); por[k]['vit'].append(stt.get('vitorias', 0))
        por[k]['atacado'].append(stt.get('atacado', 0)); por[k]['perdeu'].append(stt.get('perdeu_def', 0))
        por[k]['prov_perd'].append(stt.get('prov_perdidas', 0)); por[k]['treguas'].append(stt.get('treguas', 0))
        por[k]['fome'].append(stt.get('fome', 0)); por[k]['top5'].append(rank <= 5); por[k]['sold'].append(sold)
        por[k]['ouro_prod'].append(stt.get('ouro_prod', 0)); por[k]['moral'].append(moral); por[k]['diss'].append(stt.get('dissuadiu', 0))
print('\nPOR PERFIL (dia 30): rank medio | prov | ouro estocado | ELO | ataques (vitorias) | atacado (perdeu) | prov perdidas | treguas | turnos de fome | % top5 | soldados | moral')
for k in ['economista', 'agressor', 'equilibrado', 'novato', 'tardio']:
    d = por[k]
    print(f"{k:12} {m(d['rank']):6} {m(d['P']):7} {m(d['ouro']):10} {m(d['elo']):7} {m(d['ataques']):5} ({m(d['vit'])}) {m(d['atacado']):5} ({m(d['perdeu'])}) {m(d['prov_perd']):6} {m(d['treguas']):5} {m(d['fome']):6} {round(100*st.mean(d['top5'])):4}% {m(d['sold']):7} {m(d['moral']):5}")

civ = defaultdict(lambda: defaultdict(list))
for f in f30:
    for rank, nome, c, perfil, tardio, P, ouro, elo, dom, stt, sold, moral, mur, *_ in f:
        if tardio: continue
        civ[c]['rank'].append(rank); civ[c]['elo'].append(elo); civ[c]['P'].append(P)
bat = [b for r in res for b in r['batalhas']]
ca = defaultdict(lambda: [0, 0]); cd = defaultdict(lambda: [0, 0])
for b in bat:
    ca[b['atk']][0] += b['venceu']; ca[b['atk']][1] += 1
    cd[b['deff']][0] += not b['venceu']; cd[b['deff']][1] += 1
print('\nPOR CIVILIZACAO: rank medio | prov | ELO | vitoria atacando | vitoria defendendo')
for c in sorted(civ, key=lambda c: m(civ[c]['rank'])):
    a = ca[c]; dd = cd[c]
    print(f"{c:10} {m(civ[c]['rank']):6} {m(civ[c]['P']):7} {m(civ[c]['elo']):7} {round(100*a[0]/max(1,a[1]))}% de {a[1]}   {round(100*dd[0]/max(1,dd[1]))}% de {dd[1]}")

print('\nBATALHAS:', len(bat) // N, 'por round;', round(100 * sum(b['venceu'] for b in bat) / max(1, len(bat))), '% vencidas pelo atacante')
pd = defaultdict(int)
for b in bat: pd[b['dia']] += 1
print('batalhas por dia (media):', [round(pd[d] / N, 1) for d in range(30)])
fa = defaultdict(lambda: [0, 0])
for b in bat: fa[b['form']][0] += b['venceu']; fa[b['form']][1] += 1
print('formacao de ataque: ', {k: f'{round(100*v[0]/v[1])}% de {v[1]//N}' for k, v in fa.items()})
fd = defaultdict(lambda: [0, 0])
for b in bat: fd[b['def_form']][0] += not b['venceu']; fd[b['def_form']][1] += 1
print('formacao de defesa: ', {k: f'{round(100*v[0]/v[1])}% de {v[1]//N}' for k, v in fd.items()})
inf = defaultdict(lambda: [0, 0])
for b in bat: inf[b['info']][0] += b['venceu']; inf[b['info']][1] += 1
print('atacou espionando / sem espionar:', {k: f'{round(100*v[0]/v[1])}% de {v[1]//N}' for k, v in inf.items()})
pp = defaultdict(lambda: [0, 0])
for b in bat: pp[(b['perfil_atk'], b['perfil_def'])][1] += 1; pp[(b['perfil_atk'], b['perfil_def'])][0] += b['venceu']
print('atacante x defensor (vitorias/ataques por round):')
for k in sorted(pp): print('  ', k, f'{pp[k][0]/N:.1f}/{pp[k][1]/N:.1f}')

print('\nTOP 5 (dia 30) por round:')
for f in f30[:5]:
    print('  ', [(x[2], x[3] if not x[4] else 'tardio', x[5]) for x in f[:5]])
print('\nEvolucao do top1 (dominio) dias 7/15/30:')
for r in res[:5]:
    print('  ', [(d, r['fotos'][d][0][2], r['fotos'][d][0][3], r['fotos'][d][0][5]) for d in (7, 15, 30)])
# estabilidade do top 1
mud = 0
for r in res:
    if r['fotos'][15][0][1] != r['fotos'][30][0][1]: mud += 1
print('top1 mudou entre dia 15 e 30 em', mud, 'de', N)
# tardios: percentil
tp = [x[0] / len(f) for f in f30 for x in f if x[4]]
print('tardios: posicao media no ranking (percentil):', round(100 * st.mean(tp)), '%')
# ouro
print('\nOURO estocado no dia 7 / 15 / 30 (mediana por perfil):')
for k in ['economista', 'agressor', 'equilibrado', 'novato']:
    print('  ', k, [round(st.median([x[6] for r in res for x in r['fotos'][d] if x[3] == k and not x[4]])) for d in (7, 15, 30)])
gastos = defaultdict(float)
for f in f30:
    for x in f:
        for kk in ('ouro_prod', 'ouro_constr', 'ouro_explorar', 'ouro_tropas', 'ouro_esp', 'ouro_tregua'):
            gastos[kk] += x[9].get(kk, 0)
tot = gastos['ouro_prod']
print('destino do ouro produzido:', {k: f'{round(100*v/tot)}%' for k, v in gastos.items() if k != 'ouro_prod'})

# composicao do ranking
comp = defaultdict(list)
for f in f30:
    for x in f:
        if x[0] <= 5:
            from simround import CFG
            comp['P'].append(x[5]); comp['riq'].append(x[13]); comp['forca'].append(x[14]); comp['prest'].append(x[15])
print('top5: media prov', m(comp['P']), 'riqueza/turno', m(comp['riq']), 'forca', m(comp['forca']), 'prestigio', m(comp['prest']))

print('ataques desistidos apos espionar (o alvo era forte demais), por perfil do alvo:', {k: m(por[k]['diss']) for k in ['economista','agressor','equilibrado','novato','tardio']})
