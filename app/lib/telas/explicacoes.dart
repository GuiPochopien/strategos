import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';

/// Quadros da aba Império que abrem uma explicação ao toque.
enum Quadro { ouro, comida, pedra, ferro, populacao, moral, prestigio, riqueza, turnos }

/// O que um quadro é, como se ganha e como se perde: textos curtos (os detalhes ficam para o manual).
/// Os números que aparecem vêm do servidor (config do round); nenhum número de regra fica no app.
typedef Explicacao = ({String titulo, String valor, String oQueE, List<String> ganha, List<String> perde});

Explicacao explicacao(Quadro q, EstadoImperio e) => switch (q) {
  Quadro.ouro => (
    titulo: 'Ouro',
    valor: qtd(e.recursos['ouro'] ?? 0),
    oQueE: 'A moeda do império.',
    ganha: ['Mercados', 'Províncias livres', 'Imposto da população', 'Saques'],
    perde: ['Construir, explorar e treinar', 'Manutenção das tropas (todo turno)', 'Ser saqueado'],
  ),
  Quadro.comida => (
    titulo: 'Comida',
    valor: qtd(e.recursos['comida'] ?? 0),
    oQueE: 'Alimenta a população e o exército.',
    ganha: ['Fazendas', 'Províncias livres', 'Saques'],
    perde: ['A população come (todo turno)', 'As tropas comem (todo turno)', 'A marcha de cada ataque', 'Ser saqueado'],
  ),
  Quadro.pedra => (
    titulo: 'Pedra',
    valor: qtd(e.recursos['pedra'] ?? 0),
    oQueE: 'Material das construções.',
    ganha: ['Minas (rendem mais no dia de colina)', 'Províncias livres', 'Saques'],
    perde: [
      'Construir (cada construção sai mais cara)',
      'Reforçar a muralha',
      'Manutenção da muralha (todo turno)',
      'Tropas de cerco',
      'Ser saqueado',
    ],
  ),
  Quadro.ferro => (
    titulo: 'Ferro',
    valor: qtd(e.recursos['ferro'] ?? 0),
    oQueE: 'Usado para treinar tropas e construir quartéis.',
    ganha: ['Minas', 'Saques'],
    perde: ['Treinar tropas', 'Ser saqueado'],
  ),
  Quadro.populacao => (
    titulo: 'População',
    valor: qtd(e.populacao),
    oQueE: 'Seus habitantes: pagam imposto e formam o exército.',
    ganha: [
      if (e.economia case final ec?)
        'Cresce sozinha a cada ${minutos(ec.msPorTurno / 60000)}, se houver comida e lugar nas casas'
      else
        'Cresce a cada turno gasto, se houver comida',
      'Casas e províncias aumentam o máximo',
      'Imposto baixo acelera o crescimento',
    ],
    perde: ['Fome', 'Imposto alto freia o crescimento'],
  ),
  Quadro.moral => (
    titulo: 'Moral',
    valor: inteiro(e.moral),
    oQueE: 'O ânimo do império: com moral alta, as tropas lutam melhor.',
    ganha: ['Exercício militar', 'Vitórias', 'Imposto baixo'],
    perde: ['Derrotas', 'Dias sem nenhuma ação militar', 'Fome', 'Imposto alto'],
  ),
  Quadro.prestigio => (
    titulo: 'Prestígio',
    valor: inteiro(e.prestigio),
    oQueE: 'A fama do império: conta no ranking e compra estratagemas.',
    ganha: ['Explorar províncias e construir', 'Vencer batalhas e defender-se', 'Espionar com sucesso'],
    perde: ['Um pouco a cada virada de dia', 'Comprar estratagemas', 'Demolir (tira o que a construção deu)'],
  ),
  Quadro.riqueza => (
    titulo: 'PIB',
    valor: qtd(e.porHora(e.riquezaPorTurno)),
    oQueE: e.relogio
        ? 'Tudo o que o império produz ${e.porProducao}, já sem a manutenção, em valor de ouro '
              '(comida vale metade, ferro vale o dobro). Não é dinheiro guardado. Conta no Domínio.'
        : 'Tudo o que o império produz ${e.porProducao}, somado com um peso para cada recurso. '
              'Não é dinheiro guardado. Conta no ranking de Domínio.',
    ganha: ['Mais construções e províncias', 'Mais gente trabalhando'],
    perde: ['Perder províncias e construções', 'Manutenção das tropas, obras e muralha'],
  ),
  Quadro.turnos when e.energia != null => (
    titulo: 'Turnos',
    valor: '${e.turnos}/${e.energia!.maximo}',
    oQueE: 'Toda ação gasta turnos. Eles voltam sozinhos com o tempo.',
    ganha: ['${numeroCurto(e.energia!.porHora)} por hora, até ${e.energia!.maximo}.'],
    perde: [
      for (final MapEntry(:key, :value) in e.energia!.acoes.entries)
        if (value > 0) '${_nomeAcaoEnergia(key)}: ${numeroCurto(value)}${_porUnidade(key, e.energia!)}',
    ],
  ),
  Quadro.turnos => (
    titulo: 'Turnos',
    valor: '${e.turnos}/${e.turnosMaximo}',
    oQueE: 'A energia do império: toda ação gasta turnos, e cada turno gasto faz o império produzir.',
    ganha: [
      '1 turno a cada ${inteiro((60 / e.turnosPorHora).round())} minutos, mesmo com o app fechado',
      'Até ${e.turnosMaximo} guardados (${inteiro((e.turnosMaximo / e.turnosPorHora).round())} horas)',
    ],
    perde: ['Cada ação gasta turnos', 'Com o contador cheio, os turnos novos se perdem'],
  ),
};

String _nomeAcaoEnergia(String acao) => switch (acao) {
  'atacar' => 'Atacar',
  'sabotar' => 'Sabotar',
  'espionar' => 'Espionar',
  'parecer_fraco' => 'Contraespionagem',
  'construir' => 'Construir',
  'explorar' => 'Explorar',
  'demolir' => 'Demolir',
  'treinar' => 'Treinar',
  'reforcar_muralha' => 'Reforçar muralha',
  'exercicio' => 'Exercício militar',
  _ => rotuloRecurso(acao),
};

/// Por quanto vale o custo de cada ação ("por construção"); as ações de combate valem por vez.
String _porUnidade(String acao, Energia en) => switch (acao) {
  'construir' || 'demolir' => ' por construção',
  'explorar' => ' por província',
  'reforcar_muralha' => ' por nível',
  'treinar' when en.treinoPorTurno != null && en.treinoCrescimento != null =>
    ' a cada ${qtd(en.treinoPorTurno!)} soldados, +1 a cada ${qtd(en.treinoCrescimento!)} no exército',
  'treinar' when en.treinoPorTurno != null => ' a cada ${qtd(en.treinoPorTurno!)} soldados',
  _ => '',
};

/// Abre a folha do quadro (o imposto tem quadro próprio, ao lado do terreno).
Future<void> mostrarExplicacao(
  BuildContext context,
  Quadro q,
  EstadoImperio e, {
  JogoApi? api,
  VoidCallback? aoMudarImposto,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Cores.fundo,
  shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
  builder: (contexto) {
    final x = explicacao(q, e);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const .fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            Row(
              children: [
                Expanded(child: TituloTela(x.titulo.toUpperCase())),
                Text(x.valor, style: estiloNumero.copyWith(fontSize: 22)),
              ],
            ),
            const SizedBox(height: 8),
            Text(x.oQueE, style: const TextStyle(fontSize: 14, height: 1.4)),
            // economia pelo relógio: a conta de um turno do recurso, linha por linha, e o armazém
            if (e.economia case final ec? when recursos.contains(q.name)) ...[
              const SizedBox(height: 12),
              ContaRecurso(recurso: q.name, estado: e, economia: ec),
            ],
            const SizedBox(height: 12),
            _Lista(titulo: 'Ganha com', itens: x.ganha, bonus: true),
            const SizedBox(height: 8),
            _Lista(titulo: 'Perde com', itens: x.perde, bonus: false),
          ],
        ),
      ),
    );
  },
);

/// A conta de um turno de um recurso (de onde vem e para onde vai), o saldo, o armazém e o aviso com prazo.
class ContaRecurso extends StatelessWidget {
  const ContaRecurso({super.key, required this.recurso, required this.estado, required this.economia});

  final String recurso;
  final EstadoImperio estado;
  final Economia economia;

  @override
  Widget build(BuildContext context) {
    final linhas = [...?estado.producaoDetalhada.linhas[recurso]]..sort((a, b) => b.valor.compareTo(a.valor));
    // por hora (decisão do dono): o servidor manda por turno de economia
    final f = economia.turnosPorHora;
    final saldo = (economia.saldoPorTurno[recurso] ?? 0) * f;
    final teto = economia.teto[recurso] ?? 0;
    final aviso = economia.avisos.where((a) => a.recurso == recurso && (a.acaba || a.msAte <= 0)).firstOrNull;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        const TituloSecao('Por hora'),
        for (final l in linhas)
          if ((l.valor * f).abs() >= 0.5)
            LinhaValor(rotulo: rotuloFonte(l.fonte), valor: variacaoQtd(l.valor * f), cor: _cor(l.valor)),
        const Divider(height: 12),
        LinhaValor(rotulo: 'Saldo por hora', valor: variacaoQtd(saldo), cor: _cor(saldo)),
        LinhaValor(rotulo: 'Armazém (máx.)', valor: qtd(teto), negrito: false),
        if (aviso != null) ...[const SizedBox(height: 8), Mensagem(.atencao, textoAvisoRecurso(aviso))],
      ],
    );
  }
}

Color? _cor(double v) => v > 0
    ? Cores.verde
    : v < 0
    ? Cores.falta
    : null;

/// "Sua comida acaba em 7 horas" / "Armazém de ouro cheio em 3 horas".
String textoAvisoRecurso(AvisoRecurso a) {
  final quando = textoPrazo(a.falta);
  if (!a.acaba) return 'Atenção: o armazém de ${a.recurso} está cheio. ${_oRecurso(a.recurso)} parou de entrar.';
  return 'Atenção: ${_seu(a.recurso)} acaba $quando.';
}

String _oRecurso(String recurso) => switch (recurso) {
  'ouro' || 'ferro' => 'O $recurso',
  _ => 'A $recurso',
};

String _seu(String recurso) => switch (recurso) {
  'ouro' || 'ferro' => 'seu $recurso',
  _ => 'sua $recurso',
};

/// "em 7 horas", "em 40 minutos", "agora".
String textoPrazo(Duration d) {
  if (d.inMinutes < 1) return 'agora';
  if (d.inHours >= 48) return 'em ${d.inDays} dias';
  if (d.inHours >= 1) return 'em ${d.inHours} ${d.inHours == 1 ? 'hora' : 'horas'}';
  return 'em ${d.inMinutes} minutos';
}

/// De onde vem (ou para onde vai) uma linha da conta: "Mercados", "Manutenção das fazendas", "Tropas"…
String rotuloFonte(String fonte) {
  const obras = {'mercado': 'Mercados', 'fazenda': 'Fazendas', 'mina': 'Minas', 'casa': 'Casas', 'quartel': 'Quartéis'};
  const obrasDe = {
    'mercado': 'dos mercados',
    'fazenda': 'das fazendas',
    'mina': 'das minas',
    'casa': 'das casas',
    'quartel': 'dos quartéis',
  };
  if (fonte.startsWith('manutencao_')) {
    final t = fonte.substring('manutencao_'.length);
    return 'Manutenção ${obrasDe[t] ?? rotulo(t)}';
  }
  return obras[fonte] ??
      switch (fonte) {
        'provincias_livres' => 'Províncias livres',
        'imposto' => 'Imposto',
        'tropas' => 'Tropas (manutenção)',
        'populacao' => 'População (comida)',
        'muralha' => 'Muralha (manutenção)',
        _ => rotuloRecurso(fonte),
      };
}

class _Lista extends StatelessWidget {
  const _Lista({required this.titulo, required this.itens, required this.bonus});

  final String titulo;
  final List<String> itens;
  final bool bonus;

  @override
  Widget build(BuildContext context) {
    final cor = bonus ? Cores.verde : Cores.carmim;
    return Container(
      padding: const .fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(10),
      ),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Row(
            children: [
              Icon(bonus ? Icons.arrow_drop_up : Icons.arrow_drop_down, color: cor, size: 22),
              Text(
                titulo,
                style: TextStyle(fontWeight: .w600, fontSize: 13, color: cor),
              ),
            ],
          ),
          for (final i in itens)
            Padding(
              padding: const .only(left: 8, top: 4),
              child: Text('•  $i', style: const TextStyle(fontSize: 13.5, height: 1.35)),
            ),
        ],
      ),
    );
  }
}

/// Folha do imposto: escolhe a taxa, vê o efeito (o ouro por hora, agora e depois, vem da prévia do servidor) e
/// confirma. Devolve true se a taxa mudou.
Future<bool> mostrarImposto(
  BuildContext context, {
  required JogoApi api,
  required Imposto imposto,
  EstadoImperio? estado,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
      builder: (_) => FolhaImposto(api: api, imposto: imposto, estado: estado),
    ) ??
    false;

class FolhaImposto extends StatefulWidget {
  const FolhaImposto({super.key, required this.api, required this.imposto, this.estado});

  final JogoApi api;
  final Imposto imposto;

  /// O império agora: o ouro que ele produz e quantos turnos de economia há por hora.
  final EstadoImperio? estado;

  @override
  State<FolhaImposto> createState() => _FolhaImpostoState();
}

class _FolhaImpostoState extends State<FolhaImposto> {
  late int _pontos = _emPontos(widget.imposto.taxa);
  ResultadoAcao? _previa;
  bool _ocupado = false;
  String? _erro;

  static int _emPontos(double taxa) => (taxa * 100).round();

  List<int> get _opcoes {
    final i = widget.imposto;
    final passo = _emPontos(i.passo);
    return [for (var p = _emPontos(i.minima); p <= _emPontos(i.maxima); p += passo) p];
  }

  @override
  void initState() {
    super.initState();
    _verEfeito();
  }

  Future<void> _executar(Future<void> Function() f) async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await f();
    } on ErroJogo catch (e) {
      _erro = e.mensagem;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _verEfeito() => _executar(() async {
    final pontos = _pontos;
    final r = await widget.api.previa(DefinirImposto(pontos));
    if (pontos == _pontos) _previa = r;
  });

  Future<void> _confirmar() => _executar(() async {
    final r = await widget.api.acao(DefinirImposto(_pontos));
    if (!mounted) return;
    switch (r) {
      case AcaoAceita():
        Navigator.of(context).pop(true);
      case AcaoRecusada(:final mensagem):
        _erro = mensagem;
    }
  });

  @override
  Widget build(BuildContext context) {
    final i = widget.imposto;
    final taxa = _pontos / 100;
    // moral por turno é fração (−0,4): em 10 turnos fica inteira e mais fácil de ler
    final moral10 = (i.moralPorTurno(taxa) * 10).truncate();
    final crescimento = i.fatorCrescimento(taxa) - 1;
    final fuga = i.fugaPorTurno(taxa);
    // pela economia do relógio, tudo por hora: o servidor manda por turno de economia
    final e = widget.estado;
    final porHora = e != null && e.relogio;
    double hora(double v) => porHora ? e.porHora(v) : v;
    final ouroDepois = switch (_previa) {
      AcaoAceita(:final saldoPorTurnoDepois?) when saldoPorTurnoDepois['ouro'] != null => saldoPorTurnoDepois['ouro'],
      AcaoAceita(:final ouroPorTurnoDepois?) => ouroPorTurnoDepois,
      _ => null,
    };
    final ouroAgora = e?.economia?.saldoPorTurno['ouro'] ?? e?.producaoPorTurno['ouro'];
    final textoOuro = ouroDepois == null
        ? '…'
        : ouroAgora == null || _pontos == _emPontos(i.taxa)
        ? variacaoQtd(hora(ouroDepois))
        : '${variacaoQtd(hora(ouroAgora))} → ${variacaoQtd(hora(ouroDepois))}';
    final moral = porHora ? hora(i.moralPorTurno(taxa)) : null;
    return SafeArea(
      child: Padding(
        padding: const .fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            const TituloTela('IMPOSTOS'),
            const SizedBox(height: 4),
            Text(
              'Mais imposto, mais ouro. Acima de ${percentual(i.padrao)}, a moral cai e o povo foge. '
              'Abaixo, a moral sobe e a população cresce mais.',
              style: const TextStyle(fontSize: 13, color: Cores.textoMedio),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in _opcoes)
                  ChoiceChip(
                    label: Text('$p%'),
                    selected: p == _pontos,
                    onSelected: _ocupado
                        ? null
                        : (_) {
                            setState(() {
                              _pontos = p;
                              _previa = null;
                            });
                            _verEfeito();
                          },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            CaixaLinhas(
              linhas: [
                (porHora ? 'Ouro por hora' : 'Ouro por turno', textoOuro),
                if (moral case final m?)
                  ('Moral por hora', m.abs() < 0.05 ? 'sem mudança' : variacao(m, casas: 1))
                else
                  ('Moral a cada 10 turnos', moral10 == 0 ? 'sem mudança' : variacao(moral10.toDouble(), casas: 0)),
                (
                  'População',
                  fuga > 0
                      ? 'foge ${percentual(hora(fuga))} ${porHora ? 'por hora' : 'por turno'}'
                      : crescimento.abs() < 1e-9
                      ? 'normal'
                      : 'cresce ${percentual(crescimento.abs())} ${crescimento > 0 ? 'mais' : 'menos'}',
                ),
              ],
            ),
            if (_erro case final e?) ...[const SizedBox(height: 8), Mensagem(.falta, e)],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _ocupado || _pontos == _emPontos(i.taxa) ? null : _confirmar,
              child: Text('Mudar imposto para $_pontos%'),
            ),
          ],
        ),
      ),
    );
  }
}
