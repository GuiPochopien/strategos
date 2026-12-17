"""Gera os valores de referencia dos testes do pacote de regras a partir do simulador.

O simulador (simulador/simround.py) validou as regras v0.3. Este script importa o
simulador sem altera-lo, aplica os parametros de simulador/regras_v03.json e grava
casos de teste em pacotes/regras/testes/referencia/economia.json.

Uso (a partir da raiz do repositorio):
    python3 -I ferramentas/gerar_referencia.py
"""
import json
import os
import random
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(RAIZ, 'simulador'))
import simround as S  # noqa: E402

S.CFG.update(json.load(open(os.path.join(RAIZ, 'simulador', 'regras_v03.json'))))
for _civ, _mods in S.CFG['civ_mod'].items():
    S.CIVS[_civ].update(_mods)

CIV = {'Cartago': 'cartago', 'Roma': 'roma', 'Egito': 'egito', 'China': 'china_han', 'Bizancio': 'bizancio',
       'Macedonia': 'macedonia', 'Esparta': 'esparta', 'Persia': 'persia', 'Mongois': 'mongois'}
TROPA = {'inf': 'infantaria', 'lan': 'lanceiros', 'arq': 'arqueiros', 'cav': 'cavalaria'}
rng = random.Random(20261217)


def novo(civ, terreno=None):
    i = S.Imp('ref', civ, 'equilibrado', random.Random(0))
    if terreno:
        i.terreno = terreno
    return i


def estado(i):
    """Estado do imperio no formato do pacote de regras."""
    tropas = {TROPA[t]: i.tropas[t] for t in S.TIPOS}
    tropas['espioes'] = i.esp
    return dict(civilizacao=CIV[i.civ], terreno=i.terreno, provincias=i.P, provinciasMax=max(i.Pmax, i.P),
                recursos=dict(ouro=i.ouro, comida=i.comida, pedra=i.pedra, ferro=i.ferro),
                populacao=i.pop, moral=i.moral, prestigio=i.prest,
                construcoes=dict(i.b), tropas=tropas, turnos=i.turnos, bonusTardio=i.boost)


def aleatorio(civ):
    i = novo(civ, rng.choice(S.TERRENOS))
    i.P = rng.randint(20, 900)
    i.Pmax = i.P + rng.choice([0, 0, rng.randint(1, 50)])
    restante = i.P
    for b in ('mercado', 'fazenda', 'mina', 'casa'):
        i.b[b] = rng.randint(0, restante // 3)
        restante -= i.b[b]
    i.livres = restante
    i.pop = rng.uniform(100, i.cap())
    for t in S.TIPOS:
        i.tropas[t] = float(rng.randint(0, int(i.pop * 0.1)))
    i.esp = float(rng.randint(0, i.P // 2))
    i.ouro, i.comida = rng.uniform(0, 50000), rng.uniform(0, 20000)
    i.pedra, i.ferro = rng.uniform(0, 5000), rng.uniform(0, 5000)
    i.moral = rng.uniform(10, 100)
    i.prest = rng.uniform(0, 500)
    return i


def contexto():
    """Horas desde a entrada e mediana de provincias do round."""
    return dict(horasDesdeEntrada=rng.choice([5.0, 71.5, 72.0, 300.0]), medianaProvincias=rng.choice([20, 100, 400, 2000]))


def construir(i, k, hora, med):
    # copiado do laco de economia de Mundo.sessao (simround.py)
    cc = 80 * i.c.get('custo_constr', 1)
    i.b[k] += 1; i.livres -= 1; i.ouro -= cc; i.pedra -= 10
    i.prest += 1
    i.gastar_turnos(1, hora, med)


def explorar(i, hora, med):
    # copiado do laco de economia de Mundo.sessao (simround.py)
    c = S.custo_exp(i.Pe()); i.ouro -= c
    i.P += 1; i.livres += 1; i.prest += 2
    i.gastar_turnos(2, hora, med)


ref = {'_gerado_por': 'ferramentas/gerar_referencia.py', 'explorar': [], 'eficiencia': [], 'capacidade': [],
       'producao': [], 'governar': [], 'riqueza': [], 'sequencias': []}

for P in (1, 20, 21, 50, 100, 300, 700, 1500, 5000):
    ref['explorar'].append(dict(provinciasMax=P, custo=S.custo_exp(P)))
    ref['eficiencia'].append(dict(provincias=P, eficiencia=S.ef(P)))

for civ in S.CIVS:
    for P, casas in ((20, 0), (20, 4), (137, 30), (800, 250)):
        i = novo(civ); i.P = P; i.b['casa'] = casas
        ref['capacidade'].append(dict(civilizacao=CIV[civ], provincias=P, casas=casas, capacidade=i.cap()))

for civ in S.CIVS:
    for _ in range(6):
        i = aleatorio(civ); ctx = contexto(); i.boost = rng.random() < .4
        antes = estado(i)
        hora = i.entrada + ctx['horasDesdeEntrada']
        o, c, p, f = i.prod(hora, ctx['medianaProvincias'])
        ref['producao'].append(dict(estado=antes, contexto=ctx, esperado=dict(ouro=o, comida=c, pedra=p, ferro=f),
                                    bonusTardioDepois=i.boost))

for civ in S.CIVS:
    for _ in range(4):
        i = aleatorio(civ); ctx = contexto(); i.boost = rng.random() < .4
        if rng.random() < .5:  # forca a fome em parte dos casos
            i.comida = rng.uniform(0, 200)
            for t in S.TIPOS: i.tropas[t] *= 3
        n = rng.choice([1, 5, 30])
        i.turnos = n + rng.randint(0, 20)
        antes = estado(i)
        i.gastar_turnos(n, i.entrada + ctx['horasDesdeEntrada'], ctx['medianaProvincias'])
        ref['governar'].append(dict(estado=antes, contexto=ctx, n=n, esperado=estado(i)))

for civ in S.CIVS:
    for _ in range(3):
        i = aleatorio(civ); i.boost = False
        mina = i.prod(9999, 0)[3]  # pedra produzida pelas minas em 1 turno
        ref['riqueza'].append(dict(estado=estado(i), riquezaSimulador=i.riqueza(), pedraMinas=mina))

# Sequencias de acoes a partir do imperio inicial do simulador.
ROTEIRO = [('construir', 'mercado', 5), ('construir', 'fazenda', 3), ('explorar', None, 4), ('governar', None, 10),
           ('construir', 'casa', 2), ('construir', 'mina', 2), ('explorar', None, 3)]
for civ in S.CIVS:
    for terreno in ('planicie', 'montanha'):
        i = novo(civ, terreno)
        ctx = dict(horasDesdeEntrada=10.0, medianaProvincias=20)
        hora = i.entrada + ctx['horasDesdeEntrada']
        caso = dict(estado=estado(i), contexto=ctx, passos=[])
        for acao, tipo, n in ROTEIRO:
            for _ in range(n):
                if acao == 'construir': construir(i, tipo, hora, ctx['medianaProvincias'])
                elif acao == 'explorar': explorar(i, hora, ctx['medianaProvincias'])
                else: i.gastar_turnos(1, hora, ctx['medianaProvincias'])
            caso['passos'].append(dict(acao=acao, tipo=tipo, n=n, esperado=estado(i)))
        ref['sequencias'].append(caso)

destino = os.path.join(RAIZ, 'pacotes', 'regras', 'testes', 'referencia', 'economia.json')
os.makedirs(os.path.dirname(destino), exist_ok=True)
with open(destino, 'w') as fh:
    json.dump(ref, fh, indent=1, ensure_ascii=False)
    fh.write('\n')
print('gravado', os.path.relpath(destino, RAIZ), {k: len(v) for k, v in ref.items() if isinstance(v, list)})
