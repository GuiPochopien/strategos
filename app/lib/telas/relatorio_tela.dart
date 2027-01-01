import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'guia.dart';

/// Relatório de uma batalha (protótipo "Relatório"), do ponto de vista do jogador:
/// resultado, o que ganhou ou perdeu, forças, perdas e formações.
class _Resumo extends StatelessWidget {
  const _Resumo(this.resumo);

  final ({String aconteceu, String porque, String fazer}) resumo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const .all(14),
    decoration: BoxDecoration(
      color: Cores.cartao,
      border: Border.all(color: Cores.borda),
      borderRadius: .circular(8),
    ),
    child: Column(
      crossAxisAlignment: .start,
      children: [
        Text(resumo.aconteceu, style: const TextStyle(fontSize: 16, fontWeight: .w700, height: 1.3)),
        const SizedBox(height: 6),
        Text(resumo.porque, style: const TextStyle(fontSize: 14, color: Cores.textoMedio, height: 1.35)),
        const SizedBox(height: 6),
        Text(
          resumo.fazer,
          style: const TextStyle(fontSize: 14, color: Cores.carmim, fontWeight: .w600, height: 1.35),
        ),
      ],
    ),
  );
}

class RelatorioTela extends StatelessWidget {
  const RelatorioTela({
    super.key,
    required this.relatorio,
    required this.ataque,
    required this.oponente,
    required this.em,
    this.voltaEm,
  });

  final RelatorioBatalha relatorio;

  /// true se o jogador atacou; false se defendeu.
  final bool ataque;
  final String oponente;
  final DateTime em;

  /// Logo depois de atacar: quando as tropas voltam (com o saque).
  final DateTime? voltaEm;

  @override
  Widget build(BuildContext context) {
    final r = relatorio;
    final venceu = ataque == r.atacanteVenceu;
    final corResultado = venceu ? Cores.verde : Cores.carmim;
    double meu(ParDeVariacoes p) => ataque ? p.atacante : p.defensor;
    final g = r.ganhos;
    // Os ganhos do atacante são as perdas do defensor.
    final sinal = ataque ? 1 : -1;
    final tipo = nomeTipoAtaque(r.tipo);
    return Scaffold(
      body: Column(
        crossAxisAlignment: .stretch,
        children: [
          Container(
            decoration: const BoxDecoration(
              color: Cores.cartao,
              border: Border(bottom: BorderSide(color: Cores.borda)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const .fromLTRB(20, 18, 20, 16),
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      '${ataque ? '$tipo a $oponente' : '$tipo de $oponente contra você'} · ${haQuanto(em, DateTime.now())}',
                      style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      crossAxisAlignment: .end,
                      spacing: 10,
                      children: [
                        Text(
                          venceu ? 'Vitória' : 'Derrota',
                          style: TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, fontSize: 28, color: corResultado),
                        ),
                        Padding(
                          padding: const .only(bottom: 5),
                          child: Text(
                            'força do ataque ${decimal(r.razao, casas: 2)} × a da defesa',
                            style: const TextStyle(fontSize: 14, color: Cores.textoMedio),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const .fromLTRB(20, 16, 20, 16),
              children: [
                // as três linhas primeiro: o que aconteceu, por quê e o que fazer (Pacote B)
                _Resumo(resumoBatalha(r, ataque: ataque)),
                const SizedBox(height: 16),
                if (voltaEm case final v?) ...[
                  Mensagem(
                    .atencao,
                    'Atenção: as tropas chegam ${dataHora(v)} (em ${faltaPara(v, DateTime.now())})'
                    '${r.tipo == 'saque' && r.atacanteVenceu ? ', trazendo o saque' : ''}. '
                    'Até lá, não defendem o império.',
                  ),
                  const SizedBox(height: 16),
                ],
                Grade(
                  colunas: 3,
                  filhos: [
                    if (r.tipo == 'invasao')
                      _Variacao(rotulo: 'Províncias', valor: (sinal * g.provincias).toDouble())
                    else
                      _Variacao(rotulo: 'Ouro', valor: (sinal * g.ouro * fatorExibicao).truncateToDouble()),
                    _Variacao(rotulo: 'Estratego', valor: meu(r.elo)),
                    _Variacao(rotulo: 'Prestígio', valor: meu(r.prestigio)),
                  ],
                ),
                const SizedBox(height: 16),
                const TituloSecao('Forças'),
                _TabelaForcas(relatorio: r, ataque: ataque, oponente: oponente),
                const SizedBox(height: 16),
                const TituloSecao('Como foi'),
                CaixaLinhas(
                  linhas: [
                    ('Formação do ataque', nomeFormacao(r.formacaoAtaque)),
                    ('Formação da defesa', nomeFormacao(r.formacaoDefesa)),
                    ('Força do ataque', inteiro(r.forcaAtaque.round())),
                    ('Força da defesa', inteiro(r.forcaDefesa.round())),
                    if (r.prisioneiros.values.fold(0, (a, b) => a + b) case final p when p > 0)
                      ('Prisioneiros (do atacante)', qtd(p)),
                    if (r.ouroPremioDefesa > 0) ('Ouro deixado para a defesa', qtd(r.ouroPremioDefesa)),
                    if (r.atacanteVenceu) ...[
                      if (r.tipo == 'saque') ...[
                        ('Ouro levado', qtd(g.ouro)),
                        ('Comida levada', qtd(g.comida)),
                        ('Pedra levada', qtd(g.pedra)),
                        ('Ferro levado', qtd(g.ferro)),
                      ] else ...[
                        ('Províncias tomadas', inteiro(g.provincias)),
                        ('Construções que mudaram de dono', _lista(g.construcoesRecebidas)),
                        ('Construções destruídas', _lista(g.construcoesDestruidas)),
                        if ((g.provinciasArrasadas ?? 0) > 0)
                          ('Províncias vazias arrasadas', inteiro(g.provinciasArrasadas!)),
                        if (g.provinciasPreservadas case final p?) ('Ficaram com o defensor', inteiro(p)),
                      ],
                      if (g.fator < 1) ('Ganhos reduzidos (alvo atacado há pouco)', '×${decimal(g.fator, casas: 2)}'),
                    ],
                    if (r.muralha case final m? when m.antes > 0) ...[
                      if (m.derrubadaCerco > 0)
                        (
                          'Muralha derrubada pelo cerco',
                          '−${m.derrubadaCerco} ${m.derrubadaCerco == 1 ? 'nível' : 'níveis'}',
                        ),
                      if (m.perdidaDerrota > 0)
                        (
                          'Muralha danificada na derrota',
                          '−${m.perdidaDerrota} ${m.perdidaDerrota == 1 ? 'nível' : 'níveis'}',
                        ),
                      ('Muralha ${ataque ? 'do inimigo' : 'sua'}', 'nível ${m.antes} → ${m.depois}'),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const .only(left: 10),
                  decoration: const BoxDecoration(
                    border: Border(left: BorderSide(color: Cores.ouroVelho, width: 3)),
                  ),
                  child: Text(
                    _citacao(ataque: ataque, venceu: venceu),
                    style: const TextStyle(fontSize: 13, color: Cores.textoMedio, fontStyle: .italic),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Moral ${variacao(meu(r.moral), casas: 0)}.',
                  style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                ),
              ],
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              color: Cores.cartao,
              border: Border(top: BorderSide(color: Cores.borda)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const .fromLTRB(20, 12, 20, 12),
                child: AlvoGuia(
                  ativo: GuiaControlador.of(context)?.aReceber ?? false,
                  texto: 'Passo cumprido! Volte para receber a recompensa.',
                  child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Voltar')),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _lista(Map<String, int> m) {
    final itens = [
      for (final MapEntry(:key, :value) in m.entries)
        if (value > 0) '${qtd(value)} ${rotulo(key)}',
    ];
    return itens.isEmpty ? 'nenhuma' : itens.join(', ');
  }

  /// Frases de A Arte da Guerra (texto fixo, sem números de regra).
  static String _citacao({required bool ataque, required bool venceu}) => switch ((ataque, venceu)) {
    (true, true) => 'Conhece o inimigo e a ti mesmo, e não temerás o resultado de cem batalhas.',
    (true, false) => 'Quem não conhece o inimigo nem a si mesmo será derrotado em todas as batalhas.',
    (false, true) => 'A invencibilidade está na defesa; a possibilidade de vitória, no ataque.',
    (false, false) => 'Tornar-se invencível depende de nós; tornar o inimigo vulnerável depende dele.',
  };
}

/// Cartão com a variação em verde (ganho) ou carmim (perda).
class _Variacao extends StatelessWidget {
  const _Variacao({required this.rotulo, required this.valor});

  final String rotulo;
  final double valor;

  @override
  Widget build(BuildContext context) {
    final cor = valor > 0
        ? Cores.verde
        : valor < 0
        ? Cores.carmim
        : Cores.texto;
    return Container(
      padding: const .symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Column(
        children: [
          Text(rotulo, style: estiloRotulo),
          Text(variacao(valor, casas: 0), style: estiloNumero.copyWith(fontSize: 18, color: cor)),
        ],
      ),
    );
  }
}

/// Enviados e perdidos de cada lado. O defensor luta com tudo o que tem em casa
/// (o relatório não diz quantos eram).
class _TabelaForcas extends StatelessWidget {
  const _TabelaForcas({required this.relatorio, required this.ataque, required this.oponente});

  final RelatorioBatalha relatorio;
  final bool ataque;
  final String oponente;

  static int _soma(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);

  @override
  Widget build(BuildContext context) {
    final r = relatorio;
    final enviados = _soma(r.enviadas);
    final perdasAtk = _soma(r.perdasAtacante);
    final perdasDef = _soma(r.perdasDefensor);
    String pct(int perdas, int total) => total == 0 ? '' : ' (${inteiro((perdas / total * 100).floor())}%)';
    String porTipo(Map<String, int> m) => [
      for (final t in ordemTropas)
        if ((m[t] ?? 0) > 0) '${qtd(m[t]!)} ${rotulo(t)}',
    ].join(', ');

    TableRow linha(List<String> celulas, {bool cabecalho = false}) => TableRow(
      decoration: cabecalho
          ? null
          : const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFFE8E0D2))),
            ),
      children: [
        for (final (i, texto) in celulas.indexed)
          Padding(
            padding: const .symmetric(horizontal: 10, vertical: 8),
            child: Text(
              texto,
              textAlign: i == 0 ? .start : .end,
              style: cabecalho
                  ? estiloRotulo.copyWith(fontWeight: .w600)
                  : TextStyle(
                      fontSize: 13,
                      fontWeight: i == 0 ? .w600 : .w400,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: .stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Cores.cartao,
            border: Border.all(color: Cores.borda),
            borderRadius: .circular(8),
          ),
          child: Table(
            columnWidths: const {0: FlexColumnWidth(1.4), 1: FlexColumnWidth(), 2: FlexColumnWidth(1.2)},
            children: [
              linha(['', 'Enviados', 'Perdidos'], cabecalho: true),
              linha([ataque ? 'Você' : oponente, qtd(enviados), '${qtd(perdasAtk)}${pct(perdasAtk, enviados)}']),
              linha([ataque ? oponente : 'Você', 'todos', qtd(perdasDef)]),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          [
            if (perdasAtk > 0) 'Ataque perdeu ${porTipo(r.perdasAtacante)}.',
            if (perdasDef > 0) 'Defesa perdeu ${porTipo(r.perdasDefensor)}.',
          ].join(' '),
          style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
        ),
      ],
    );
  }
}

/// Lista de relatórios: batalhas (abrem o relatório), espionagens feitas e as
/// tentativas de espionagem contra você que falharam.
class RelatoriosTela extends StatefulWidget {
  const RelatoriosTela({super.key, required this.api});

  final JogoApi api;

  @override
  State<RelatoriosTela> createState() => _RelatoriosTelaState();
}

class _RelatoriosTelaState extends State<RelatoriosTela> {
  late final Future<Relatorios> _relatorios = widget.api.relatorios();

  @override
  Widget build(BuildContext context) {
    final agora = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Relatórios')),
      body: FutureBuilder<Relatorios>(
        future: _relatorios,
        builder: (context, snap) {
          if (snap.hasError) {
            return Padding(padding: const .all(20), child: Text('${snap.error}'));
          }
          final r = snap.data;
          if (r == null) return const Center(child: CircularProgressIndicator());
          return ListView(
            padding: const .fromLTRB(20, 16, 20, 24),
            children: [
              const TituloSecao('Batalhas'),
              if (r.batalhas.isEmpty) const _Vazio('Nenhuma batalha ainda.'),
              for (final b in r.batalhas) ...[
                _ItemRelatorio(
                  titulo:
                      '${b.venceu ? 'Vitória' : 'Derrota'} · '
                      '${b.ataque ? '${nomeTipoAtaque(b.tipo)} a ${b.oponente}' : '${nomeTipoAtaque(b.tipo)} de ${b.oponente}'}',
                  detalhe: '${b.ataque ? 'você atacou' : 'você defendeu'} · ${haQuanto(b.em, agora)}',
                  cor: b.venceu ? Cores.verde : Cores.carmim,
                  aoTocar: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          RelatorioTela(relatorio: b.relatorio, ataque: b.ataque, oponente: b.oponente, em: b.em),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              const TituloSecao('Espionagens'),
              if (r.espionagens.isEmpty) const _Vazio('Você ainda não espionou ninguém.'),
              for (final e in r.espionagens) ...[
                _ItemRelatorio(
                  titulo: '${e.relatorio.sucesso ? 'Sucesso' : 'Falha'} · ${e.alvo} · ${haQuanto(e.em, agora)}',
                  detalhe: '',
                  linhas: linhasEspionagem(e.relatorio),
                  cor: e.relatorio.sucesso ? Cores.verde : Cores.carmim,
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              const TituloSecao('Sabotagens'),
              if (r.sabotagens.isEmpty) const _Vazio('Você ainda não sabotou ninguém.'),
              for (final s in r.sabotagens) ...[
                _ItemRelatorio(
                  titulo: '${s.relatorio.sucesso ? 'Sucesso' : 'Falha'} · ${s.alvo} · ${haQuanto(s.em, agora)}',
                  detalhe: '',
                  linhas: linhasSabotagem(s.relatorio),
                  cor: s.relatorio.sucesso ? Cores.verde : Cores.carmim,
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              const TituloSecao('Sabotagens contra você'),
              if (r.sabotagensSofridas.isEmpty) const _Vazio('Nenhuma.'),
              for (final s in r.sabotagensSofridas) ...[
                _ItemRelatorio(
                  titulo: s.sucesso ? 'Produção sabotada' : 'Sabotadores de ${s.sabotador ?? '?'}',
                  detalhe: s.sucesso
                      ? '${s.sabotadaAte == null ? '' : 'até ${dataHora(s.sabotadaAte!)}, '}quem foi não se sabe · '
                            '${haQuanto(s.em, agora)}'
                      : 'foram pegos e falharam · ${haQuanto(s.em, agora)}',
                  cor: s.sucesso ? Cores.carmim : Cores.ouroVelho,
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              const TituloSecao('Espiões pegos no seu território'),
              if (r.espionagensSofridas.isEmpty) const _Vazio('Nenhum.'),
              for (final e in r.espionagensSofridas) ...[
                _ItemRelatorio(
                  titulo: 'Espiões de ${e.espiao}',
                  detalhe: 'tentaram e falharam · ${haQuanto(e.em, agora)}',
                  cor: Cores.ouroVelho,
                ),
                const SizedBox(height: 8),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Vazio extends StatelessWidget {
  const _Vazio(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .only(bottom: 8),
    child: Text(texto, style: const TextStyle(fontSize: 13, color: Cores.textoSuave)),
  );
}

/// Linha com faixa colorida à esquerda, como o "Histórico público" do protótipo.
class _ItemRelatorio extends StatelessWidget {
  const _ItemRelatorio({
    required this.titulo,
    required this.detalhe,
    required this.cor,
    this.aoTocar,
    this.linhas = const [],
  });

  final String titulo;
  final String detalhe;

  /// Linhas "rótulo … valor" embaixo do título (relatório do espião, sabotagem).
  final List<(String, String)> linhas;
  final Color cor;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Cores.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: .circular(8),
        side: const BorderSide(color: Cores.borda),
      ),
      clipBehavior: .antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: cor, width: 3)),
          ),
          padding: const .symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text(titulo, style: const TextStyle(fontWeight: .w600, fontSize: 13)),
                    if (detalhe.isNotEmpty)
                      Text(detalhe, style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
                    if (linhas.isNotEmpty) ListaLinhas(linhas),
                  ],
                ),
              ),
              if (aoTocar != null) const Icon(Icons.chevron_right, color: Cores.textoSuave),
            ],
          ),
        ),
      ),
    );
  }
}
