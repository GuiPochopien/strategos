"""Gera os valores de referencia dos testes do pacote de regras a partir do simulador.

O simulador (simulador/simround.py) validou as regras v0.3. Este script importa o
simulador sem altera-lo, aplica os parametros de simulador/regras_v03.json e grava
casos de teste em pacotes/regras/testes/referencia/economia.json.

Uso (a partir da raiz do repositorio):
    python3 -I ferramentas/gerar_referencia.py
"""
import json
import math
import os
import random
import sys
import types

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
                construcoes=dict(i.b), tropas=tropas, turnos=i.turnos, bonusTardio=i.boost,
                muralha=i.muralha, desgasteDia=getattr(i, 'desgaste_dia', 0),
                diaAcaoMilitar=None if i.acao_mil_dia < 0 else i.acao_mil_dia,
                exercicios=getattr(i, 'exercicios', None))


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
    horas = rng.choice([5.0, 71.5, 72.0, 300.0])
    return dict(horasDesdeEntrada=horas, medianaProvincias=rng.choice([20, 100, 400, 2000]), diaDoRound=int(horas // 24))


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


def treinar(i, t, n, hora, med):
    # copiado de Mundo.treinar (simround.py), com a mistura de um tipo so
    custo_m = S.CUSTO[t][0] * i.c.get('custo_tropa', 1)
    fer_m = S.CUSTO[t][1]
    lotes = max(1, math.ceil(n / max(1, i.pop * 0.1)))
    i.tropas[t] += n
    i.ouro -= n * custo_m; i.ferro -= n * fer_m
    i.gastar_turnos(lotes, hora, med)


def reforcar_muralha(i, hora, med):
    # copiado do bloco "muralha" de Mundo.sessao (simround.py)
    i.pedra -= 50 * (i.muralha + 1); i.muralha += 1; i.gastar_turnos(1, hora, med)


def exercicio(i, hora, med):
    # copiado do bloco "exercicio" de Mundo.sessao (simround.py)
    d = int(hora // 24)
    i.ouro -= .1 * i.soldados(); i.moral = min(100, i.moral + 3); i.acao_mil_dia = d; i.gastar_turnos(1, hora, med)
    i.exercicios = dict(dia=d, quantidade=1)


def desgaste(i, ate_dia):
    # o proprio Mundo.desgaste_diario do simulador, para um imperio so
    mundo = types.SimpleNamespace(imps=[i])
    for d in range(getattr(i, 'desgaste_dia', 0), ate_dia):
        S.Mundo.desgaste_diario(mundo, d)
    i.desgaste_dia = ate_dia


ref = {'_gerado_por': 'ferramentas/gerar_referencia.py', 'explorar': [], 'eficiencia': [], 'capacidade': [],
       'producao': [], 'governar': [], 'riqueza': [], 'sequencias': [], 'militar': [], 'batalhas': [], 'espionagem': [], 'tregua': []}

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
        ref['riqueza'].append(dict(estado=estado(i), riquezaSimulador=i.riqueza(), pedraMinas=mina,
                                  forcaBruta=i.forca_bruta(), dominioSimulador=i.dominio()))

# Sequencias de acoes a partir do imperio inicial do simulador.
ROTEIRO = [('construir', 'mercado', 5), ('construir', 'fazenda', 3), ('explorar', None, 4), ('governar', None, 10),
           ('construir', 'casa', 2), ('construir', 'mina', 2), ('explorar', None, 3)]
for civ in S.CIVS:
    for terreno in ('planicie', 'montanha'):
        i = novo(civ, terreno)
        ctx = dict(horasDesdeEntrada=10.0, medianaProvincias=20, diaDoRound=0)
        hora = i.entrada + ctx['horasDesdeEntrada']
        caso = dict(estado=estado(i), contexto=ctx, passos=[])
        for acao, tipo, n in ROTEIRO:
            for _ in range(n):
                if acao == 'construir': construir(i, tipo, hora, ctx['medianaProvincias'])
                elif acao == 'explorar': explorar(i, hora, ctx['medianaProvincias'])
                else: i.gastar_turnos(1, hora, ctx['medianaProvincias'])
            caso['passos'].append(dict(acao=acao, tipo=tipo, n=n, esperado=estado(i)))
        ref['sequencias'].append(caso)

# Acoes militares e desgaste, dia a dia, a partir do imperio inicial com recursos de sobra.
ROTEIRO_MILITAR = [  # (dia, acao, tipo, n)
    (0, 'treinar', 'inf', 40), (0, 'treinar', 'cav', 15), (0, 'reforcar_muralha', None, 3), (0, 'exercicio', None, 1),
    (1, 'desgaste', None, None), (1, 'governar', None, 5), (1, 'treinar', 'arq', 60),
    (4, 'desgaste', None, None), (4, 'reforcar_muralha', None, 2), (4, 'exercicio', None, 1),
    (9, 'desgaste', None, None), (9, 'treinar', 'lan', 10),
]
for civ in S.CIVS:
    for terreno in ('planicie', 'colina'):
        i = novo(civ, terreno)
        i.ouro, i.pedra, i.ferro, i.comida, i.turnos = 30000., 3000., 3000., 5000., 108
        i.prest = 150.
        caso = dict(estado=estado(i), medianaProvincias=20, passos=[])
        for dia, acao, t, n in ROTEIRO_MILITAR:
            hora = dia * 24 + 10.0
            if acao == 'desgaste': desgaste(i, dia)
            elif acao == 'treinar': treinar(i, t, n, hora, 20)
            elif acao == 'reforcar_muralha':
                for _ in range(n): reforcar_muralha(i, hora, 20)
            elif acao == 'exercicio': exercicio(i, hora, 20)
            else: i.gastar_turnos(n, hora, 20)
            caso['passos'].append(dict(dia=dia, horas=hora, acao=acao, tipo=TROPA.get(t), n=n, esperado=estado(i)))
        ref['militar'].append(caso)

# Batalhas sem ruido: o sorteio do simulador e trocado por um que devolve sempre 0.
class SemRuido:
    def gauss(self, mu, sigma): return mu
    def random(self): return 0.5


FORMACAO = {'escudos': 'muralha_de_escudos', 'emboscada': 'emboscada', 'testudo': 'testudo',
            'hoplita': 'muralha_hoplita', 'besteiros': 'besteiros', 'cunha': 'cunha', 'flanco': 'flanco',
            'mercenarios': 'mercenarios', 'falange': 'falange', 'retirada': 'retirada_fingida',
            'carros': 'carros_de_guerra', 'nenhuma': None}


def imperio_batalha(civ, P):
    i = novo(civ, rng.choice(S.TERRENOS))
    i.P = i.Pmax = P
    restante = int(P * .8)
    for b in ('mercado', 'fazenda', 'mina', 'casa'):
        i.b[b] = rng.randint(0, restante // 3)
        restante -= i.b[b]
    i.livres = i.P - sum(i.b.values())
    i.pop = rng.uniform(500, i.cap())
    for t in S.TIPOS:
        i.tropas[t] = float(rng.choice([0, rng.randint(1, 400)]))
    if sum(i.tropas.values()) == 0: i.tropas['inf'] = 50.
    i.esp = float(rng.randint(0, 50))
    i.ouro, i.comida = rng.uniform(1000, 50000), rng.uniform(500, 20000)
    i.pedra, i.ferro = rng.uniform(0, 5000), rng.uniform(0, 5000)
    i.moral = rng.uniform(10, 100)
    i.prest = rng.uniform(0, 500)
    i.muralha = rng.randint(0, 15)
    i.elo, i.nbat = rng.uniform(900, 1500), rng.randint(0, 60)
    i.turnos = rng.randint(3, 108)
    i.alianca = None; i.sofridos = {}
    return i


civs = list(S.CIVS)
for n_caso in range(150):
    a = imperio_batalha(rng.choice(civs), rng.randint(30, 400))
    d = imperio_batalha(rng.choice(civs), max(10, int(a.P * rng.uniform(.5, 2.0))))
    if d.terreno == 'planicie': a.tropas['cav'] = 0.  # o simulador nao tem o bonus da cavalaria em planicie
    if sum(a.tropas.values()) == 0: a.tropas['inf'] = 30.
    if n_caso % 10 == 0: d.comida = 0.  # defensor com fome
    form_a = rng.choice(S.FORMS_ATK.get(a.civ, ['cunha', 'flanco']) + ['nenhuma'])
    if a.civ == 'Persia': form_a = 'nenhuma'
    a.ouro, a.comida = rng.uniform(20000, 60000), rng.uniform(2000, 20000)  # o bastante para a formacao e a marcha
    form_d = rng.choice(S.FORMS_DEF.get(d.civ, ['escudos', 'emboscada']) + ['nenhuma'])
    nosso_a = 'imortais' if a.civ == 'Persia' else FORMACAO[form_a]  # no simulador a Persia sempre tem as perdas menores
    d.form_def = form_d
    nosso_d = 'fogo_grego' if d.civ == 'Bizancio' and form_d == 'nenhuma' else FORMACAO[form_d]  # sem cerco, nao muda nada
    info = rng.random() < .6
    hora = 100.0 + rng.uniform(0, 200)
    d.atacado_em = hora - rng.choice([2, 30]) if rng.random() < .4 else -999
    tipo = rng.choice(['invasao', 'saque'])
    caso = dict(atacante=estado(a), defensor=estado(d),
                contexto=dict(horasDesdeEntrada=hora, medianaProvincias=100, diaDoRound=int(hora // 24)),
                pedido=dict(tipo=tipo, formacao=nosso_a,
                            tropas={TROPA[t]: int(a.tropas[t]) for t in S.TIPOS if a.tropas[t] > 0}),
                situacao=dict(formacaoDefesa=nosso_d, atacanteEspionouAlvo=info, defensorEspionouAtacante=False,
                              horasDesdeAtaqueAoDefensor=None if d.atacado_em < 0 else hora - d.atacado_em,
                              horasDesdeInvasaoAoAlvo=None, ataquesSofridosHoje=0, atacanteProtegido=False,
                              atacanteEmTregua=False, defensorProtegido=False, defensorEmTregua=False,
                              elo=dict(atacante=dict(elo=a.elo, batalhas=a.nbat), defensor=dict(elo=d.elo, batalhas=d.nbat))))
    # copiado do laco militar de Mundo.sessao (simround.py): marcha, comida, custo da cunha e batalha
    a.gastar_turnos(a.c.get('turnos_atk', 3), hora, 100)
    a.comida -= .2 * a.soldados()
    if form_a == 'cunha': a.ouro -= S.CFG['cunha_ouro'] * a.soldados()
    mundo = S.Mundo.__new__(S.Mundo)
    mundo.rng, mundo.batalhas = SemRuido(), []
    mundo.batalha(a, d, hora, tipo, form_a, info)
    b = mundo.batalhas[-1]
    caso['esperado'] = dict(atacante=estado(a), defensor=estado(d), razao=b['R'], venceu=b['venceu'],
                            elo=dict(atacante=dict(elo=a.elo, batalhas=a.nbat), defensor=dict(elo=d.elo, batalhas=d.nbat)))
    ref['batalhas'].append(caso)

# Espionagem: o sorteio do simulador devolve numeros escolhidos aqui (os mesmos vao para o teste).
class Sequencia:
    def __init__(self, valores): self.valores = list(valores)
    def random(self): return self.valores.pop(0)
    def uniform(self, a, b): return a + (b - a) * self.random()
    def gauss(self, mu, sigma): return mu


for n_caso in range(80):
    i = imperio_batalha(rng.choice(civs), rng.randint(20, 400))
    alvo = imperio_batalha(rng.choice(civs), rng.randint(20, 400))
    i.esp = float(rng.randint(1, 300))
    alvo.esp = float(rng.choice([0, rng.randint(1, 300)]))
    alvo.form_def = rng.choice(S.FORMS_DEF.get(alvo.civ, ['escudos', 'emboscada']) + ['nenhuma', 'emboscada'])
    hora = 100.0
    sorteio = [rng.random(), rng.random()]
    caso = dict(espiao=estado(i), alvo=estado(alvo), formacaoDefesa=FORMACAO[alvo.form_def], sorteio=sorteio,
                contexto=dict(horasDesdeEntrada=hora, medianaProvincias=100, diaDoRound=int(hora // 24)))
    mundo = S.Mundo.__new__(S.Mundo)
    mundo.rng, mundo.med = Sequencia(sorteio), 100
    # a chance, como em Mundo.espionar
    sa = i.esp / i.P * i.c.get('espiao', 1)
    sd = alvo.esp / alvo.P * alvo.c.get('espiao', 1)
    p = min(.95, max(.05, sa / (sa + 1.2 * sd)))
    rep = mundo.espionar(i, alvo, hora)
    visto = alvo.form_def if not (alvo.form_def == 'emboscada' and p <= .8) else 'nenhuma'
    caso['esperado'] = dict(espiao=estado(i), chance=p, sucesso=rep is not None,
                            forcaDefesa=rep['forca_def'] if rep else None,
                            composicao={TROPA[t]: v for t, v in rep['comp'].items()} if rep else None,
                            formacaoVista=FORMACAO[visto] if rep else None)
    ref['espionagem'].append(caso)

for _ in range(10):
    i = imperio_batalha(rng.choice(civs), rng.randint(20, 900))
    # custo da tregua, como no bloco "tregua" de Mundo.sessao
    ref['tregua'].append(dict(estado=estado(i), ouro=S.CFG['tregua_base'] + S.CFG['tregua_prov'] * i.P,
                              comida=i.soldados()))

destino = os.path.join(RAIZ, 'pacotes', 'regras', 'testes', 'referencia', 'economia.json')
os.makedirs(os.path.dirname(destino), exist_ok=True)
with open(destino, 'w') as fh:
    json.dump(ref, fh, indent=1, ensure_ascii=False)
    fh.write('\n')
print('gravado', os.path.relpath(destino, RAIZ), {k: len(v) for k, v in ref.items() if isinstance(v, list)})
