import pickle, sys, statistics as st
from collections import Counter
r = pickle.load(open(sys.argv[1], 'rb'))
N = len(r)
t1 = [next(x for x in rr['fotos'][30]) for rr in r]
print('top1 eh tardio em', sum(1 for x in t1 if x[4]), 'de', N)
nt = [next(x for x in rr['fotos'][30] if not x[4]) for rr in r]
print('melhor nao-tardio por civ:', Counter(x[2] for x in nt).most_common())
print('melhor nao-tardio por perfil:', Counter(x[3] for x in nt).most_common())
tp = [x[0] / len(f) for f in [rr['fotos'][30] for rr in r] for x in f if x[4]]
tP = [x[5] for f in [rr['fotos'][30] for rr in r] for x in f if x[4]]
oP = [x[5] for f in [rr['fotos'][30] for rr in r] for x in f if not x[4]]
print('tardios: percentil medio', round(100 * st.mean(tp)), '% | provincias', round(st.mean(tP)), 'vs demais', round(st.mean(oP)))
b = [x for rr in r for x in rr['batalhas']]
fa = Counter(x['form'] for x in b); print('formacoes de ataque:', {k: f'{round(100*v/len(b))}%' for k, v in fa.items()}, '| atacante vence', round(100 * sum(x['venceu'] for x in b) / len(b)), '%')
fd = {}
for x in b: fd.setdefault(x['def_form'], [0, 0]); fd[x['def_form']][0] += not x['venceu']; fd[x['def_form']][1] += 1
print('defesa (defensor vence):', {k: f'{round(100*v[0]/v[1])}% de {v[1]//N}/round' for k, v in fd.items()})
