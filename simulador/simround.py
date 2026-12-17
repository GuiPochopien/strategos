"""Simulador de round do Strategos - regras v0.1 (livro de regras).
Uso: python3 simround.py [seeds]
"""
import random, math, sys, statistics as st
from collections import defaultdict

TIPOS = ['inf', 'lan', 'arq', 'cav']
ATK = dict(inf=3, lan=2, arq=5, cav=6)
DEF = dict(inf=5, lan=6, arq=3, cav=4)
CUSTO = dict(inf=(30, 5), lan=(40, 10), arq=(45, 5), cav=(90, 15))  # ouro, ferro
UPK_O = dict(inf=.3, lan=.3, arq=.3, cav=.5)
UPK_C = dict(inf=.2, lan=.2, arq=.2, cav=.5)
FORTE = dict(inf=[], lan=['cav'], arq=['inf', 'lan'], cav=['arq'])
FRACO = dict(inf=['arq'], lan=['arq'], arq=['cav'], cav=['lan'])
def M(i, j):
    if j in FORTE[i]: return 1.35
    if j in FRACO[i]: return 0.75
    return 1.0
TERRENOS = ['planicie', 'floresta', 'colina', 'montanha']
T_DEF = dict(planicie=1.0, floresta=1.1, colina=1.15, montanha=1.25)

CIVS = {
 'Cartago':   dict(ouro=1.2, custo_tropa=1.1),
 'Roma':      dict(custo_constr=0.9, def_inf=1.1),
 'Egito':     dict(popcap=1.2, custo_constr=0.85, atk=0.9),
 'China':     dict(mina=1.25, fazenda=1.1, lento=True),
 'Bizancio':  dict(muralha_max=25, defesa=1.15, atk=0.85),
 'Macedonia': dict(atk_inf_lan=1.2, ouro=0.9),
 'Esparta':   dict(moral=15, atk=1.1, defesa=1.1, popcap=0.8),
 'Persia':    dict(espiao=1.4, defesa=0.9),
 'Mongois':   dict(atk_cav=1.2, turnos_atk=2, muralha_ef=0.7),
}
PERFIS = ['economista', 'agressor', 'equilibrado', 'novato']
CFG = dict(mercado=15, livre_ouro=4, imposto=.25, exp_a=1.5, exp_b=1.2, tregua_base=400, tregua_prov=6, cunha=1.2,
           w_P=10, w_riq=5, w_forca=.1, boost=1.5, civ_mod={}, riq_bruta=False, tardio_dia=24, tardio_max=300, exp_pmax=False, emboscada_v2=False, cunha_perdas=1.0, cunha_ouro=0, aliancas=[], compartilhar=True, envio='campeao', envio_frac=0.1, limite_sofridos_dia=0, prest_atk=10, prest_def=8, boost_ate=0.5, tardio_ouro=0)

def ef(P): return 1 / (1 + P / 1500)
def custo_exp(P): return 30 + CFG['exp_a'] * P ** CFG['exp_b']

class Imp:
    def __init__(s, nome, civ, perfil, rng, entrada=0):
        s.nome, s.civ, s.perfil, s.c = nome, civ, perfil, CIVS[civ]
        s.P, s.livres = 20, 18
        s.Pmax = 20
        s.b = dict(mercado=0, fazenda=0, mina=2, casa=0)
        s.ouro, s.comida, s.pedra, s.ferro = 2000., 1800., 200., 200.
        s.pop = 500.
        s.tropas = dict(inf=50., lan=0., arq=0., cav=0.)
        s.esp = 10.
        s.moral = 75 + s.c.get('moral', 0)
        s.muralha = 0
        s.prest = 0.
        s.elo, s.nbat = 1200., 0
        if entrada: s.ouro += CFG['tardio_ouro'] * (entrada // 24)
        s.terreno = rng.choice(TERRENOS)
        s.entrada = entrada
        dia = entrada // 24
        s.turnos = min(CFG['tardio_max'], 36 + CFG['tardio_dia'] * dia) if entrada else 36
        s.ultimo = entrada
        s.protegido_ate = entrada + 72
        s.tregua_ate = -1; s.tregua_ultima = -999
        s.espionou = {}  # alvo -> hora
        s.invadiu = {}   # alvo -> hora
        s.atacado_em = -999
        s.acao_mil_dia = -1
        s.stats = defaultdict(float)
        s.boost = bool(entrada)
        s.form_def = 'escudos'
        if perfil == 'novato':
            h = rng.uniform(8, 22); s.sessoes = [h]
        else:
            h = rng.uniform(6.5, 12); s.sessoes = [h, h + rng.uniform(10, 13)]
    # ---------- economia ----------
    def cap(s):
        return (300 + 10 * s.P + 25 * s.b['casa']) * s.c.get('popcap', 1)
    def soldados(s): return sum(s.tropas.values())
    def Pe(s):
        s.Pmax = max(s.Pmax, s.P)
        return s.Pmax if CFG['exp_pmax'] else s.P
    def prod(s, hora, mediana):
        E = ef(s.P)
        if s.c.get('lento') and hora - s.entrada < 72: E *= 0.9
        if s.boost:
            if s.P >= CFG['boost_ate'] * mediana: s.boost = False
            else: E *= CFG['boost']
        o = (s.b['mercado'] * CFG['mercado'] * s.c.get('ouro', 1) + s.livres * CFG['livre_ouro'] + s.pop * 0.15 * CFG['imposto']) * E
        cm = (s.b['fazenda'] * 15 * s.c.get('fazenda', 1) + s.livres * 3) * E
        mina = s.b['mina'] * 5 * s.c.get('mina', 1) * (1.5 if s.terreno in ('colina', 'montanha') else 1) * E
        up_o = sum(s.tropas[t] * UPK_O[t] for t in TIPOS) + s.esp * .5
        up_c = sum(s.tropas[t] * UPK_C[t] for t in TIPOS) + s.esp * .1 + s.pop * .03
        return o - up_o, cm - up_c, mina + s.livres * E, mina
    def gastar_turnos(s, n, hora, mediana):
        for _ in range(int(n)):
            do, dc, dp, df = s.prod(hora, mediana)
            s.ouro += do; s.comida += dc; s.pedra += dp; s.ferro += df
            s.stats['ouro_prod'] += max(do, 0)
            if s.comida < 0:
                s.comida = 0; s.pop *= 0.98; s.stats['fome'] += 1
                s.moral = max(0, s.moral - 0.2)
            else:
                s.pop = min(s.cap(), s.pop * 1.02 + 2)
        s.turnos -= n
    def riqueza(s):
        do, dc, dp, df = s.prod(9999, 0)
        if CFG['riq_bruta']:
            do += sum(s.tropas[t] * UPK_O[t] for t in TIPOS) + s.esp * .5
            dc += sum(s.tropas[t] * UPK_C[t] for t in TIPOS) + s.esp * .1
        return do + dc * .5 + (dp - df) + df * 2
    def forca_bruta(s):
        return sum(s.tropas[t] * (ATK[t] + DEF[t]) / 2 for t in TIPOS)
    def dominio(s):
        return s.P * CFG['w_P'] + s.riqueza() * CFG['w_riq'] + s.forca_bruta() * CFG['w_forca'] + s.prest

# ---------- combate ----------
def shares(tr):
    tot = sum(tr.values()) or 1
    return {k: v / tot for k, v in tr.items()}

def ruido(rng):
    while True:
        x = rng.gauss(0, .067)
        if abs(x) <= .173: return 1 + x

def forca(atacante, defensor, papel, form, rng, info=True, ruido_on=True, comp_inimigo=None):
    me = atacante if papel == 'atk' else defensor
    ini = defensor if papel == 'atk' else atacante
    sh = comp_inimigo or shares(ini.tropas)
    attr = ATK if papel == 'atk' else DEF
    c = me.c
    tot = 0
    for t in TIPOS:
        q = me.tropas[t]
        if q <= 0: continue
        V = sum(sh[j] * M(t, j) for j in TIPOS)
        m = 1.0
        if papel == 'atk':
            if t in ('inf', 'lan'): m *= c.get('atk_inf_lan', 1)
            if t == 'cav': m *= c.get('atk_cav', 1)
            if form == 'flanco': m *= 1.3 if t == 'cav' else (0.9 if t == 'inf' else 1)
            if form == 'falange' and t in ('inf', 'lan'): m *= 1.3 if sh['cav'] <= .3 else .85
            if form == 'retirada' and t == 'cav': m *= 1.4 if not info_defensor(defensor, atacante) else .9
            if form == 'carros' and t == 'arq' and defensor.terreno == 'planicie': m *= 1.25
        else:
            if t == 'inf': m *= c.get('def_inf', 1)
            if form == 'besteiros' and t == 'arq': m *= 1.2
        tot += q * attr[t] * V * m * (ruido(rng) if ruido_on else 1)
    f = tot
    f *= 0.6 + 0.6 * me.moral / 100
    f *= 1 if me.comida > 0 else 0.7
    if papel == 'atk':
        f *= c.get('atk', 1)
        f *= 1.0 if info else 0.9
        f *= {'cunha': CFG['cunha'], 'mercenarios': 1.15, 'besteiros': 0.9}.get(form, 1)
    else:
        f *= c.get('defesa', 1)
        f *= T_DEF[me.terreno]
        mur = me.muralha * 0.02 * atacante.c.get('muralha_ef', 1)
        f *= 1 + mur
        sa = shares(atacante.tropas)
        if form == 'escudos': f *= 1.2
        elif form == 'emboscada': f *= (1.15 if CFG['emboscada_v2'] else (1.25 if not info else 0.9))
        elif form == 'testudo': f *= 1 + .3 * sa['arq'] - .15 * sa['cav']
        elif form == 'hoplita': f *= 1.35 if (me.tropas['inf'] + me.tropas['lan']) / max(1, me.soldados()) >= .7 else 1
    if ruido_on: f *= 1 + rng.gauss(0, .031)
    return f

def info_defensor(defensor, atacante):
    return False  # defensores raramente espionam quem os ataca: modelado como nunca

FORMS_ATK = {'Cartago': ['cunha', 'flanco', 'mercenarios'], 'Macedonia': ['cunha', 'flanco', 'falange'],
             'Mongois': ['cunha', 'flanco', 'retirada'], 'Egito': ['cunha', 'flanco', 'carros']}
FORMS_DEF = {'Roma': ['escudos', 'emboscada', 'testudo'], 'Esparta': ['escudos', 'emboscada', 'hoplita'],
             'China': ['escudos', 'emboscada', 'besteiros']}

class Mundo:
    def __init__(s, seed, n_por=1, tardios=4):
        s.rng = random.Random(seed)
        s.imps = []
        k = 0
        for civ in CIVS:
            for perfil in PERFIS:
                for _ in range(n_por):
                    s.imps.append(Imp(f'{civ[:3]}-{perfil[:3]}{k}', civ, perfil, s.rng)); k += 1
        for i in range(tardios):
            civ = s.rng.choice(list(CIVS))
            s.imps.append(Imp(f'{civ[:3]}-tardio{i}', civ, 'equilibrado', s.rng, entrada=240))
            s.imps[-1].tardio = True
        for i in s.imps:
            if not hasattr(i, 'tardio'): i.tardio = False
            i.alianca = None; i.sofridos = {}; i.enviado = {}
        orig = [i for i in s.imps if not i.tardio]
        s.rng.shuffle(orig)
        pos = 0
        for a, tam in enumerate(CFG['aliancas']):
            for i in orig[pos:pos + tam]: i.alianca = a
            pos += tam
        s.rel = {}
        s.batalhas = []
        s.meta = {t: .25 for t in TIPOS}

    def mediana(s):
        ps = [i.P for i in s.imps if i.entrada <= s.hora]
        return st.median(ps)

    # ---------- decisões ----------
    def melhor_mix(s, contra, papel):
        chave = (papel,) + tuple(round(contra[t], 2) for t in TIPOS)
        if not hasattr(s, '_cache'): s._cache = {}
        if chave in s._cache: return s._cache[chave]
        best, bv = None, -1
        for a in range(0, 11):
            for b in range(0, 11 - a):
                for c in range(0, 11 - a - b):
                    d = 10 - a - b - c
                    mix = dict(inf=a / 10, lan=b / 10, arq=c / 10, cav=d / 10)
                    attr = ATK if papel == 'atk' else DEF
                    v = sum(mix[i] * attr[i] * sum(contra[j] * M(i, j) for j in TIPOS) / (CUSTO[i][0] + 2 * CUSTO[i][1]) for i in TIPOS)
                    if v > bv: bv, best = v, mix
        s._cache[chave] = best
        return best

    def treinar(s, i, alvo_frac, mix, hora):
        lim = i.pop * 0.4 * alvo_frac
        falta = lim - i.soldados()
        if falta <= 0: return
        custo_m = sum(mix[t] * CUSTO[t][0] for t in TIPOS) * i.c.get('custo_tropa', 1)
        fer_m = sum(mix[t] * CUSTO[t][1] for t in TIPOS)
        reserva = custo_exp(i.P) * (2 if i.perfil == 'economista' else 1)
        n = min(falta, max(0, (i.ouro - reserva)) / custo_m, i.ferro / max(fer_m, 1e-9), i.pop * 0.1 * max(1, i.turnos))
        n = int(n)
        if n <= 0 or i.turnos < 1: return
        lotes = max(1, min(int(i.turnos), math.ceil(n / max(1, i.pop * 0.1))))
        for t in TIPOS: i.tropas[t] += n * mix[t]
        i.ouro -= n * custo_m; i.ferro -= n * fer_m
        i.gastar_turnos(lotes, hora, s.med)
        i.stats['ouro_tropas'] += n * custo_m

    def espionar(s, i, alvo, hora):
        if i.turnos < 1 or i.esp < 1: return None
        sa = i.esp / i.P * i.c.get('espiao', 1)
        sd = alvo.esp / alvo.P * alvo.c.get('espiao', 1)
        p = min(.95, max(.05, sa / (sa + 1.2 * sd)))
        i.gastar_turnos(1, hora, s.med)
        if s.rng.random() < p:
            i.espionou[alvo.nome] = hora
            marg = .30 - .25 * min(1, (p - .5) / .45) if p > .5 else .30
            err = 1 + s.rng.uniform(-marg, marg)
            i.prest += 2
            visto = alvo.form_def
            if CFG['emboscada_v2'] and visto == 'emboscada' and p <= .8: visto = 'nenhuma'
            return dict(forca_def=forca(i, alvo, 'def', visto, s.rng, info=True, ruido_on=False) * err,
                        comp=shares(alvo.tropas), form=alvo.form_def)
        i.esp *= 0.8
        return None

    def escolher_form_atk(s, i, alvo, comp, sem_cunha=False):
        opts = FORMS_ATK.get(i.civ, ['cunha', 'flanco'])
        if sem_cunha: opts = [o for o in opts if o != 'cunha'] + ['nenhuma']
        best, bv = (opts[0] if sem_cunha else 'cunha'), -1
        for f in opts:
            v = forca(i, alvo, 'atk', f, s.rng, info=True, ruido_on=False, comp_inimigo=comp)
            if v > bv: bv, best = v, f
        return best, bv

    def batalha(s, i, alvo, hora, tipo, form, info):
        A = forca(i, alvo, 'atk', form, s.rng, info=info)
        D = forca(i, alvo, 'def', alvo.form_def, s.rng, info=info)
        if form == 'mercenarios': i.ouro -= 10 * i.soldados()
        R = A / max(D, 1e-9)
        la = min(.35, .08 / math.sqrt(R)) * (0.7 if i.civ == 'Persia' else 1) * (CFG['cunha_perdas'] if form == 'cunha' else 1)
        ld = min(.30, .06 * math.sqrt(R))
        for t in TIPOS: i.tropas[t] *= 1 - la; alvo.tropas[t] *= 1 - ld
        venceu = R > 1
        fator = 0.5 if hora - alvo.atacado_em < 6 else 1
        alvo.atacado_em = hora
        ganho = 0
        if venceu:
            if tipo == 'invasao':
                k = int(alvo.P * min(.12, .06 * R) * fator)
                k = min(k, max(0, alvo.P - 10))
                if k > 0:
                    frac = k / alvo.P
                    for b in alvo.b:
                        perd = round(alvo.b[b] * frac); alvo.b[b] -= perd
                    alvo.P -= k; alvo.livres = max(0, alvo.P - sum(alvo.b.values()))
                    i.P += k; i.livres += k
                ganho = k
                i.invadiu[alvo.nome] = hora
            else:
                fr = min(.25, .12 * R) * fator
                go, gc = alvo.ouro * fr, alvo.comida * fr
                alvo.ouro -= go; alvo.comida -= gc; i.ouro += go; i.comida += gc
                ganho = go
            i.moral = min(100, i.moral + 3); alvo.moral = max(0, alvo.moral - 5)
            i.prest += CFG['prest_atk'] * R
        else:
            i.moral = max(0, i.moral - 5); alvo.moral = min(100, alvo.moral + 3)
            alvo.prest += CFG['prest_def']
        # ELO
        K1 = 32 if i.nbat < 30 else 24; K2 = 32 if alvo.nbat < 30 else 24
        E = 1 / (1 + 10 ** ((alvo.elo - i.elo) / 400))
        Sres = 1 if venceu else 0
        i.elo += K1 * (Sres - E); alvo.elo += K2 * ((1 - Sres) - (1 - E))
        i.nbat += 1; alvo.nbat += 1
        d = int(hora // 24)
        i.acao_mil_dia = d; alvo.acao_mil_dia = d
        i.stats['ataques'] += 1; i.stats['vitorias'] += venceu
        alvo.stats['atacado'] += 1; alvo.stats['perdeu_def'] += venceu
        if tipo == 'invasao' and venceu: alvo.stats['prov_perdidas'] += ganho
        alvo.sofridos[d] = alvo.sofridos.get(d, 0) + 1
        s.batalhas.append(dict(alvo=alvo.nome, atk_nome=i.nome, ali_atk=i.alianca, ali_def=alvo.alianca, ganho=ganho, dia=d, atk=i.civ, deff=alvo.civ, perfil_atk=i.perfil, perfil_def=alvo.perfil, R=R, venceu=venceu,
                               form=form, tipo=tipo, info=info, def_form=alvo.form_def))
        i.protegido_ate = min(i.protegido_ate, hora)
        return venceu

    def sessao(s, i, hora):
        # turnos acumulados
        if i.entrada > hora: return
        if i.ultimo < hora:
            i.turnos = min(max(i.turnos, 0) + (hora - i.ultimo) * 3, max(108, i.turnos))
        i.ultimo = hora
        s.med = s.mediana()
        perfil = i.perfil
        rng = s.rng
        # --- militar ---
        cfg = dict(agressor=(2, 1.20, 1.0), equilibrado=(1, 1.40, .7), economista=(0, 9, .45), novato=(1, 1.0, .3))[perfil]
        max_atk, limiar, frac_ex = cfg
        if perfil == 'novato' and rng.random() < .5: max_atk = 0
        turnos_atk = i.c.get('turnos_atk', 3)
        feitos = 0
        if hora >= i.protegido_ate or perfil in ('agressor',) and hora - i.entrada > 48:
            cands = [a for a in s.imps if a is not i and a.entrada <= hora and .5 * i.P <= a.P <= 2 * i.P
                     and hora >= a.protegido_ate and hora >= a.tregua_ate
                     and hora - i.invadiu.get(a.nome, -999) >= 24
                     and (i.alianca is None or a.alianca != i.alianca)
                     and (CFG['limite_sofridos_dia'] == 0 or a.sofridos.get(int(hora // 24), 0) < CFG['limite_sofridos_dia'])]
            rng.shuffle(cands)
            def tem_rel(a):
                r = s.rel.get((i.alianca, a.nome)) if (i.alianca is not None and CFG['compartilhar']) else None
                return r is not None and hora - r[0] < 24
            cands.sort(key=lambda a: (not tem_rel(a), -a.P))
            for alvo in cands[:3]:
                if feitos >= max_atk or i.turnos < turnos_atk + 1: break
                if perfil == 'novato':
                    rep = None
                    est = forca(i, alvo, 'atk', 'cunha', rng, info=False, ruido_on=False) / max(1, forca(i, alvo, 'def', 'escudos', rng, ruido_on=False))
                    if est * rng.uniform(.6, 1.4) < limiar: continue
                    form, info = 'cunha', False
                else:
                    r0 = s.rel.get((i.alianca, alvo.nome)) if (i.alianca is not None and CFG['compartilhar']) else None
                    if r0 is not None and hora - r0[0] < 24:
                        rep = r0[1]; i.stats['rel_compartilhado'] += 1
                    else:
                        rep = s.espionar(i, alvo, hora)
                        if rep is None: continue
                        if i.alianca is not None: s.rel[(i.alianca, alvo.nome)] = (hora, rep)
                    form, fa = s.escolher_form_atk(i, alvo, rep['comp'])
                    est = fa / max(rep['forca_def'], 1e-9)
                    if CFG['cunha_ouro'] > 0 and form == 'cunha':
                        # racional: tenta sem a Cunha primeiro; paga a Cunha so se precisar e puder
                        alt, fa2 = s.escolher_form_atk(i, alvo, rep['comp'], sem_cunha=True)
                        est2 = fa2 / max(rep['forca_def'], 1e-9)
                        custo_c = CFG['cunha_ouro'] * i.soldados()
                        if est2 >= limiar: form, est = alt, est2
                        elif est >= limiar and i.ouro >= custo_c:
                            i.ouro -= custo_c; i.stats['ouro_cunha'] += custo_c
                        else:
                            est = 0
                    if est < limiar:
                        alvo.stats['dissuadiu'] += 1
                        continue
                    info = True
                tipo = 'saque' if (alvo.ouro > 15 * alvo.P * 30 and rng.random() < .5) else 'invasao'
                i.gastar_turnos(turnos_atk, hora, s.med)
                i.comida -= .2 * i.soldados()
                s.batalhas_sessao = s.batalha(i, alvo, hora, tipo, form, info)
                feitos += 1
        # mix de tropas
        if perfil == 'agressor': mix = s.melhor_mix(s.meta, 'atk')
        elif perfil == 'economista': mix = s.melhor_mix(s.meta, 'def')
        elif perfil == 'equilibrado':
            a = s.melhor_mix(s.meta, 'atk'); d = s.melhor_mix(s.meta, 'def')
            mix = {t: (a[t] + d[t]) / 2 for t in TIPOS}
        else: mix = dict(inf=.4, lan=.2, arq=.2, cav=.2)
        s.treinar(i, frac_ex, mix, hora)
        # espiões
        alvo_esp = i.P * (0.4 if perfil != 'novato' else 0.1)
        if i.esp < alvo_esp and i.ouro > 60 * 10 + custo_exp(i.P):
            n = min(alvo_esp - i.esp, (i.ouro - custo_exp(i.P)) / 60)
            i.esp += n; i.ouro -= 60 * n; i.stats['ouro_esp'] += 60 * n
        # muralha
        if perfil in ('economista', 'equilibrado'):
            alvo_m = 12 if perfil == 'economista' else 8
            mx = i.c.get('muralha_max', 20)
            while i.muralha < min(alvo_m, mx) and i.turnos >= 1 and i.pedra >= 50 * (i.muralha + 1):
                i.pedra -= 50 * (i.muralha + 1); i.muralha += 1; i.gastar_turnos(1, hora, s.med)
        # exercício
        d = int(hora // 24)
        if perfil != 'novato' and i.acao_mil_dia < d and i.turnos >= 1:
            i.ouro -= .1 * i.soldados(); i.moral = min(100, i.moral + 3); i.acao_mil_dia = d; i.gastar_turnos(1, hora, s.med)
        # --- economia: ações em lote ---
        guard = 0
        while i.turnos >= 1 and guard < 400:
            guard += 1
            cc = 80 * i.c.get('custo_constr', 1)
            do, dc, dp, df = i.prod(hora, s.med)
            if i.livres > 0 and i.ouro >= cc and i.pedra >= 10:
                if perfil == 'novato':
                    k = 'mercado' if rng.random() < .7 else rng.choice(['fazenda', 'casa', 'mina'])
                    if i.comida < 300 and rng.random() < .5: k = 'fazenda'
                else:
                    if dc < 0 or i.comida < 400: k = 'fazenda'
                    elif i.b['mina'] < max(2, .12 * i.P): k = 'mina'
                    elif i.pop > i.cap() * .9 and i.b['casa'] < .3 * i.P: k = 'casa'
                    else: k = 'mercado'
                i.b[k] += 1; i.livres -= 1; i.ouro -= cc; i.pedra -= 10; i.stats['ouro_constr'] += cc
                i.prest += 1
                i.gastar_turnos(1, hora, s.med)
            elif i.turnos >= 2 and i.ouro >= custo_exp(i.Pe()):
                c = custo_exp(i.Pe()); i.ouro -= c; i.stats['ouro_explorar'] += c
                i.P += 1; i.livres += 1; i.prest += 2
                i.gastar_turnos(2, hora, s.med)
            else:
                i.gastar_turnos(1, hora, s.med)
        # --- envio de recursos dentro da alianca ---
        d = int(hora // 24)
        if i.alianca is not None and CFG['envio'] and not i.tardio and d >= 3:
            membros = [x for x in s.imps if x.alianca == i.alianca and x is not i]
            if CFG['envio'] == 'campeao':
                dest = max(membros, key=lambda x: x.dominio()) if membros else None
                if dest is not None and dest.dominio() < i.dominio(): dest = None
            else:  # 'menores': so para aliados menores que voce
                menores = [x for x in membros if x.dominio() < i.dominio()]
                dest = min(menores, key=lambda x: x.dominio()) if menores else None
            if dest is not None:
                teto = CFG['envio_frac'] * max(0, i.riqueza()) * 72 - i.enviado.get(d, 0)
                livre = i.ouro - custo_exp(i.Pe()) * 1.5
                q = max(0, min(teto, livre))
                if q > 0:
                    i.ouro -= q; dest.ouro += q * .95; i.enviado[d] = i.enviado.get(d, 0) + q
                    i.stats['enviou'] += q; dest.stats['recebeu'] += q * .95
        # --- trégua e formação de defesa ao sair ---
        ultima_sessao_do_dia = (hora % 24) >= 17 or len(i.sessoes) == 1
        quer = (perfil == 'economista') or (perfil == 'equilibrado' and hora - i.atacado_em < 24)
        if quer and ultima_sessao_do_dia and hora - i.tregua_ultima >= 24 and hora >= i.protegido_ate:
            custo = CFG['tregua_base'] + CFG['tregua_prov'] * i.P
            if i.ouro >= custo and i.comida >= i.soldados():
                i.ouro -= custo; i.comida -= i.soldados(); i.stats['ouro_tregua'] += custo
                i.tregua_ate = hora + 8; i.tregua_ultima = hora; i.stats['treguas'] += 1
        # formação de defesa: a melhor contra o meta, supondo atacantes que espionam
        opts = FORMS_DEF.get(i.civ, ['escudos', 'emboscada'])
        if perfil == 'novato': i.form_def = 'escudos'
        else:
            i.form_def = 'escudos'
            if CFG['emboscada_v2']:
                meds = st.median([x.soldados() for x in s.imps if x.entrada <= hora])
                if i.soldados() >= meds: i.form_def = 'emboscada'
            if 'hoplita' in opts and (i.tropas['inf'] + i.tropas['lan']) / max(1, i.soldados()) >= .7: i.form_def = 'hoplita'
            if 'testudo' in opts and s.meta['arq'] > .3: i.form_def = 'testudo'

    def desgaste_diario(s, d):
        for i in s.imps:
            if i.entrada > d * 24: continue
            i.prest *= .97
            if d % 2 == 1: i.muralha = max(0, i.muralha - 1)
            if i.acao_mil_dia < d - 1: i.moral = max(0, i.moral - 1)
            i.stats['ouro_final'] = i.ouro
        tot = defaultdict(float)
        for i in s.imps:
            for t in TIPOS: tot[t] += i.tropas[t]
        T = sum(tot.values()) or 1
        s.meta = {t: tot[t] / T for t in TIPOS}

    def rodar(s, dias=30, snap=(7, 15, 30)):
        eventos = []
        for i in s.imps:
            for d in range(dias):
                for h in i.sessoes:
                    eventos.append((d * 24 + h, id(i), i))
        eventos.sort(key=lambda e: e[0])
        fotos = {}
        dia_atual = 0
        for hora, _, i in eventos:
            d = int(hora // 24)
            while dia_atual < d:
                s.desgaste_diario(dia_atual); dia_atual += 1
                if dia_atual in snap: fotos[dia_atual] = s.foto()
            s.hora = hora
            s.sessao(i, hora)
        s.desgaste_diario(dia_atual)
        fotos[dias] = s.foto()
        return fotos

    def foto(s):
        rk = sorted(s.imps, key=lambda i: -i.dominio())
        return [(r + 1, i.nome, i.civ, i.perfil, i.tardio, i.P, i.ouro, i.elo, i.dominio(), dict(i.stats), i.soldados(), i.moral, i.muralha, i.riqueza(), i.forca_bruta(), i.prest, i.alianca) for r, i in enumerate(rk)]

if __name__ == '__main__':
    seeds = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    import pickle, json
    if len(sys.argv) > 2: CFG.update(json.loads(sys.argv[2]))
    for civ, mods in CFG['civ_mod'].items(): CIVS[civ].update(mods)
    saida = sys.argv[3] if len(sys.argv) > 3 else '/home/claude/simres.pkl'
    res = []
    for sd in range(seeds):
        m = Mundo(sd)
        f = m.rodar()
        res.append(dict(fotos=f, batalhas=m.batalhas))
    pickle.dump(res, open(saida, 'wb'))
    print('ok', seeds)
