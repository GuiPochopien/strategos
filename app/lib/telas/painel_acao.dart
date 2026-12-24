import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'componentes.dart';
import 'guia.dart';

enum TipoAcao {
  governar('Governar', 'Quantos turnos'),
  construir('Construir', 'Quantas construções'),
  explorar('Explorar', 'Quantas províncias'),
  treinar('Treinar', 'Quantas unidades'),
  reforcarMuralha('Reforçar muralha', 'Quantos níveis'),
  exercicio('Exercício militar', 'Quantos exercícios');

  const TipoAcao(this.titulo, this.rotuloQuantidade);

  final String titulo;
  final String rotuloQuantidade;

  /// Ações que pedem um tipo (de construção ou de tropa).
  bool get temOpcoes => this == construir || this == treinar;
}

/// Abre a ação em lote numa folha inferior. Devolve o resumo da ação confirmada
/// (para a mensagem "Feito"), ou null se o jogador fechou sem confirmar.
Future<String?> mostrarPainelAcao(
  BuildContext context, {
  required JogoApi api,
  required TipoAcao tipo,
  required Map<String, int> recursos,
  required int turnos,
  List<String> opcoes = const [],
  String? opcaoInicial,
  int quantidadeInicial = 1,
  String Function(String? opcao)? detalhe,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Cores.fundo,
    shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
    showDragHandle: true,
    builder: (_) => Padding(
      padding: .only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: PainelAcao(
        api: api,
        tipo: tipo,
        recursos: recursos,
        turnos: turnos,
        opcoes: opcoes,
        opcaoInicial: opcaoInicial,
        quantidadeInicial: quantidadeInicial,
        detalhe: detalhe,
      ),
    ),
  );
}

/// Ação em lote: o tipo (construção ou tropa) numa grade, a quantidade e o custo, que o servidor
/// calcula sozinho a cada mudança (prévia). Um toque no botão confirma; a folha fecha com o resumo.
class PainelAcao extends StatefulWidget {
  const PainelAcao({
    super.key,
    required this.api,
    required this.tipo,
    this.recursos = const {},
    this.turnos = 0,
    this.opcoes = const [],
    this.opcaoInicial,
    this.quantidadeInicial = 1,
    this.detalhe,
  });

  final JogoApi api;
  final TipoAcao tipo;

  /// O que o império tem agora (para a coluna "Você tem").
  final Map<String, int> recursos;
  final int turnos;

  /// Tipos de construção ou de tropa, para construir e treinar.
  final List<String> opcoes;
  final String? opcaoInicial;
  final int quantidadeInicial;

  /// Linha de ajuda com números do servidor (ex.: custo de uma unidade), para a opção escolhida.
  final String Function(String? opcao)? detalhe;

  @override
  State<PainelAcao> createState() => _PainelAcaoState();
}

class _PainelAcaoState extends State<PainelAcao> {
  /// Espera depois da última mudança antes de pedir a prévia ao servidor.
  static const _espera = Duration(milliseconds: 300);

  /// Quantidade pedida pelo atalho "Máx.": o servidor recusa e diz quantas cabem.
  static const _pedidoMaximo = 100000;

  late String? _opcao = widget.opcaoInicial ?? widget.opcoes.firstOrNull;
  late final _quantidade = TextEditingController(text: '${widget.quantidadeInicial}');

  /// Prévia do pedido atual (null enquanto calcula ou se a quantidade é inválida).
  (PedidoAcao, ResultadoAcao)? _previa;
  bool _calculando = false;
  bool _confirmando = false;
  String? _erro;
  Timer? _timer;

  /// Conta os pedidos de prévia: só vale a resposta do último.
  int _geracao = 0;

  @override
  void initState() {
    super.initState();
    _calcular();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _quantidade.dispose();
    super.dispose();
  }

  int? get _n {
    final n = int.tryParse(_quantidade.text);
    return n == null || n < 1 ? null : n;
  }

  PedidoAcao? _pedidoCom(int? n) {
    if (n == null) return null;
    return switch (widget.tipo) {
      .governar => Governar(n),
      .construir => Construir(_opcao!, n),
      .explorar => Explorar(n),
      .treinar => Treinar(_opcao!, n),
      .reforcarMuralha => ReforcarMuralha(n),
      .exercicio => Exercicio(n),
    };
  }

  /// Algo mudou: a prévia antiga some e uma nova é pedida depois de [_espera].
  void _mudou(VoidCallback f) {
    setState(() {
      f();
      _previa = null;
      _erro = null;
    });
    _timer?.cancel();
    _timer = Timer(_espera, _calcular);
  }

  void _definirQuantidade(int n) => _mudou(() => _quantidade.text = '$n');

  Future<void> _calcular() async {
    final pedido = _pedidoCom(_n);
    if (pedido == null) return;
    final geracao = ++_geracao;
    setState(() => _calculando = true);
    try {
      final r = await widget.api.previa(pedido);
      if (!mounted || geracao != _geracao) return;
      setState(() => _previa = (pedido, r));
    } on ErroJogo catch (e) {
      if (mounted && geracao == _geracao) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted && geracao == _geracao) setState(() => _calculando = false);
    }
  }

  /// "Máx.": pergunta ao servidor quantas cabem e usa esse número.
  Future<void> _usarMaximo() async {
    final pedido = _pedidoCom(_pedidoMaximo)!;
    final geracao = ++_geracao;
    setState(() => _calculando = true);
    try {
      final r = await widget.api.previa(pedido);
      if (!mounted || geracao != _geracao) return;
      switch (r) {
        case AcaoRecusada(:final maximoPossivel) when maximoPossivel > 0:
          _definirQuantidade(maximoPossivel);
        case AcaoRecusada():
          // nem um cabe: a recusa (com o motivo) aparece no lugar do custo
          setState(() => _previa = (pedido, r));
        case AcaoAceita():
          _quantidade.text = '$_pedidoMaximo';
          setState(() => _previa = (pedido, r));
      }
    } on ErroJogo catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted && geracao == _geracao) setState(() => _calculando = false);
    }
  }

  Future<void> _confirmar(PedidoAcao pedido) async {
    setState(() {
      _confirmando = true;
      _erro = null;
    });
    try {
      final r = await widget.api.acao(pedido);
      if (!mounted) return;
      switch (r) {
        case AcaoAceita():
          Navigator.of(context).pop(resumoAcao(pedido, r));
        case AcaoRecusada(:final mensagem):
          setState(() => _erro = mensagem);
      }
    } on ErroJogo catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _confirmando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final guiado = GuiaControlador.of(context)?.guiaAcao(widget.tipo) ?? false;
    final n = _n;
    final atual = _previa;
    final aceita = atual != null && atual.$2 is AcaoAceita ? atual : null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const .fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            Text(widget.tipo.titulo.toUpperCase(), style: estiloTituloTela),
            const SizedBox(height: 14),
            if (widget.tipo.temOpcoes) ...[
              GradeOpcoes(
                opcoes: widget.opcoes,
                selecionada: _opcao,
                aoEscolher: (t) => _mudou(() => _opcao = t),
                colunas: widget.opcoes.length.clamp(1, 5),
              ),
              const SizedBox(height: 8),
            ],
            if (widget.detalhe case final detalhe?) ...[
              Text(detalhe(_opcao), style: estiloNota),
              const SizedBox(height: 14),
            ],
            Text(
              widget.tipo.rotuloQuantidade,
              style: const TextStyle(fontSize: 13, fontWeight: .w600, color: Cores.textoMedio),
            ),
            const SizedBox(height: 6),
            _Quantidade(
              controller: _quantidade,
              aoMudar: () => _mudou(() {}),
              menos: n != null && n > 1 ? () => _definirQuantidade(n - 1) : null,
              mais: () => _definirQuantidade((n ?? 0) + 1),
            ),
            const SizedBox(height: 8),
            Grade(
              colunas: 4,
              filhos: [
                for (final q in const [1, 5, 10])
                  _Atalho(texto: '$q', on: n == q, aoTocar: () => _definirQuantidade(q)),
                _Atalho(texto: 'Máx.', on: false, aoTocar: _usarMaximo),
              ],
            ),
            const SizedBox(height: 16),
            _Custo(
              previa: atual,
              calculando: _calculando,
              temErro: _erro != null,
              recursos: widget.recursos,
              turnos: widget.turnos,
              usarMaximo: _definirQuantidade,
            ),
            if (_erro case final e?) ...[const SizedBox(height: 12), Mensagem(.falta, e)],
            const SizedBox(height: 16),
            AlvoGuia(
              ativo: guiado && aceita != null,
              balaoNoTopo: true,
              texto: 'O custo já está na tabela. Toque no botão para confirmar.',
              child: FilledButton(
                onPressed: aceita == null || _confirmando || _calculando ? null : () => _confirmar(aceita.$1),
                child: Text(textoBotao(_pedidoCom(n) ?? _pedidoCom(1)!)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Campo da quantidade com − e + dos lados.
class _Quantidade extends StatelessWidget {
  const _Quantidade({required this.controller, required this.aoMudar, required this.menos, required this.mais});

  final TextEditingController controller;
  final VoidCallback aoMudar;
  final VoidCallback? menos;
  final VoidCallback mais;

  Widget _botao(String texto, String rotulo, VoidCallback? aoTocar) => SizedBox(
    width: 52,
    height: 52,
    child: Semantics(
      label: rotulo,
      button: true,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: aoTocar,
        style: OutlinedButton.styleFrom(minimumSize: const Size(52, 52), padding: .zero, foregroundColor: Cores.carmim),
        child: Text(texto, style: const TextStyle(fontSize: 22, fontWeight: .w600)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _botao('−', 'Menos um', menos),
      const SizedBox(width: 10),
      Expanded(
        child: TextField(
          key: const Key('quantidade'),
          controller: controller,
          textAlign: .center,
          keyboardType: .number,
          style: const TextStyle(fontSize: 22, fontWeight: .w700, fontFeatures: [FontFeature.tabularFigures()]),
          decoration: const InputDecoration(contentPadding: .symmetric(vertical: 12)),
          onChanged: (_) => aoMudar(),
        ),
      ),
      const SizedBox(width: 10),
      _botao('+', 'Mais um', mais),
    ],
  );
}

/// Atalho de quantidade (1, 5, 10, Máx.), todos do mesmo tamanho.
class _Atalho extends StatelessWidget {
  const _Atalho({required this.texto, required this.on, required this.aoTocar});

  final String texto;
  final bool on;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: aoTocar,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: .zero,
      backgroundColor: on ? Cores.selecionado : Cores.cartao,
      foregroundColor: on ? Cores.carmim : Cores.textoMedio,
      side: BorderSide(color: on ? Cores.carmim : Cores.borda, width: on ? 1.5 : 1),
      shape: RoundedRectangleBorder(borderRadius: .circular(20)),
      textStyle: const TextStyle(fontSize: 14, fontWeight: .w600),
    ),
    child: Text(texto),
  );
}

/// O custo da prévia em tabela (Custa / Você tem / Fica) e o que muda depois; ou a recusa.
class _Custo extends StatelessWidget {
  const _Custo({
    required this.previa,
    required this.calculando,
    this.temErro = false,
    required this.recursos,
    required this.turnos,
    required this.usarMaximo,
  });

  final (PedidoAcao, ResultadoAcao)? previa;
  final bool calculando;

  /// O servidor respondeu com erro (a mensagem aparece embaixo): nada a mostrar aqui.
  final bool temErro;
  final Map<String, int> recursos;
  final int turnos;
  final void Function(int) usarMaximo;

  @override
  Widget build(BuildContext context) {
    final p = previa;
    if (p == null && temErro && !calculando) return const SizedBox.shrink();
    if (p == null) {
      return SizedBox(
        height: 120,
        child: Center(
          child: calculando
              ? const CircularProgressIndicator(color: Cores.carmim)
              : const Text('Escolha a quantidade.', style: estiloNota),
        ),
      );
    }
    return switch (p.$2) {
      AcaoAceita(:final custo, :final producao, :final turnosGastos, :final ouroPorTurnoDepois) => Column(
        crossAxisAlignment: .stretch,
        children: [
          TabelaCusto(
            linhas: linhasDeCusto(
              custo: custo,
              producao: producao,
              turnosGastos: turnosGastos,
              recursos: recursos,
              turnos: turnos,
            ),
            rodape: [
              if (ouroPorTurnoDepois case final o?)
                LinhaValor(rotulo: 'Ouro por turno depois', valor: variacao(o), cor: o < 0 ? Cores.falta : Cores.verde),
            ],
          ),
          if (ouroPorTurnoDepois case final o? when o < 0) ...[
            const SizedBox(height: 10),
            AvisoOuroNegativo(ouroPorTurno: o),
          ],
        ],
      ),
      final AcaoRecusada r => Column(
        crossAxisAlignment: .stretch,
        children: [
          MensagemRecusa(r, recursos: recursos, turnos: turnos),
          if (r.maximoPossivel > 0) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => usarMaximo(r.maximoPossivel),
              child: Text(textoBotao(p.$1.comN(r.maximoPossivel))),
            ),
          ],
        ],
      ),
    };
  }
}

/// Linhas da tabela de custo: cada recurso pago (Depois já conta a produção dos turnos) e os turnos.
List<LinhaCusto> linhasDeCusto({
  required Map<String, double> custo,
  Map<String, double> producao = const {},
  required int turnosGastos,
  required Map<String, int> recursos,
  required int turnos,
}) => [
  for (final r in const ['ouro', 'comida', 'pedra', 'ferro'])
    if ((custo[r] ?? 0) > 0)
      (
        rotulo: rotuloRecurso(r),
        custa: custo[r]!,
        tem: (recursos[r] ?? 0).toDouble(),
        fica: (recursos[r] ?? 0) - custo[r]! + (producao[r] ?? 0),
      ),
  if (turnosGastos > 0 || custo.values.every((v) => v <= 0))
    (
      rotulo: 'Turnos',
      custa: turnosGastos.toDouble(),
      tem: turnos.toDouble(),
      fica: (turnos - turnosGastos).toDouble(),
    ),
];

/// Recusa do servidor no padrão das mensagens: diz o que falta e quanto o império tem.
class MensagemRecusa extends StatelessWidget {
  const MensagemRecusa(this.recusa, {super.key, this.recursos = const {}, this.turnos = 0});

  final AcaoRecusada recusa;
  final Map<String, int> recursos;
  final int turnos;

  @override
  Widget build(BuildContext context) {
    final (tipo, texto) = textoRecusa(recusa.motivo, recusa.mensagem, recursos: recursos, turnos: turnos);
    return Mensagem(tipo, texto);
  }
}

/// Texto da recusa pelo motivo; motivos sem texto próprio usam a mensagem do servidor.
(TipoMensagem, String) textoRecusa(
  String motivo,
  String mensagem, {
  Map<String, int> recursos = const {},
  int turnos = 0,
}) {
  if (motivo.endsWith('_insuficiente') && motivo != 'turnos_insuficientes') {
    final r = motivo.replaceFirst('_insuficiente', '');
    return (.falta, 'Falta $r. Você tem ${inteiro(recursos[r] ?? 0)}.');
  }
  return switch (motivo) {
    'turnos_insuficientes' => (.falta, 'Faltam turnos. Você tem ${inteiro(turnos)}.'),
    'sem_provincia_livre' => (.falta, 'Falta província livre. Explore para ganhar mais.'),
    'limite_exercito' => (.falta, 'Falta população: o exército chegou ao limite.'),
    'muralha_no_maximo' => (.atencao, 'Atenção: a muralha já está no nível máximo.'),
    'limite_diario' => (.atencao, 'Atenção: o exercício de hoje já foi feito. Volte amanhã.'),
    _ => (.atencao, 'Atenção: ${_frase(mensagem)}'),
  };
}

String _frase(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}${s.endsWith('.') ? '' : '.'}';

/// O que cada construção faz, em poucas palavras (os números ficam no config e nas prévias).
String oQueConstrucaoFaz(String? tipo) => switch (tipo) {
  'mina' => 'produz pedra e ferro a cada turno',
  'fazenda' => 'produz comida a cada turno',
  'mercado' => 'produz ouro a cada turno',
  'casa' => 'aumenta a população máxima',
  'quartel' => 'barateia o ouro das tropas',
  _ => 'construção do império',
};

/// Texto do botão de confirmar: verbo e número ("Construir 5 minas", "Governar 1 turno").
String textoBotao(PedidoAcao p) => switch (p) {
  Governar(:final n) => 'Governar $n ${n == 1 ? 'turno' : 'turnos'}',
  Construir(:final tipo, :final n) => 'Construir $n ${nomeTipo(tipo, n)}',
  Explorar(:final n) => 'Explorar $n ${n == 1 ? 'província' : 'províncias'}',
  Treinar(:final tipo, :final n) => 'Treinar $n ${nomeTipo(tipo, n)}',
  TreinarTropas(:final tropas, :final n) => switch (tropas.entries.where((e) => e.value > 0).toList()) {
    [final t] => 'Treinar ${t.value} ${nomeTipo(t.key, t.value)}',
    _ => 'Treinar $n ${n == 1 ? 'tropa' : 'tropas'}',
  },
  ReforcarMuralha(:final n) => 'Reforçar a muralha em $n ${n == 1 ? 'nível' : 'níveis'}',
  Exercicio(:final n) => n == 1 ? 'Fazer 1 exercício' : 'Fazer $n exercícios',
  DefinirImposto(:final n) => 'Mudar imposto para $n%',
};

/// Nome de um tipo de construção ou de tropa com a quantidade ("1 mina", "5 minas", "3 quartéis").
String nomeTipo(String tipo, int n) {
  const plurais = {
    'mina': 'minas',
    'mercado': 'mercados',
    'fazenda': 'fazendas',
    'casa': 'casas',
    'quartel': 'quartéis',
    'cerco': 'unidades de cerco',
  };
  if (n != 1 && plurais[tipo] != null) return plurais[tipo]!;
  if (tipo == 'cerco') return 'unidade de cerco';
  return rotulo(tipo);
}

/// Mensagem "Feito" da ação confirmada: "Feito: 5 minas construídas (5 turnos)."
String resumoAcao(PedidoAcao p, AcaoAceita r) {
  final feito = switch (p) {
    Governar(:final n) => '$n ${n == 1 ? 'turno governado' : 'turnos governados'}',
    Construir(:final tipo, :final n) =>
      '$n ${nomeTipo(tipo, n)} ${n == 1
          ? _feminino(tipo)
                ? 'construída'
                : 'construído'
          : _feminino(tipo)
          ? 'construídas'
          : 'construídos'}',
    Explorar(:final n) => '$n ${n == 1 ? 'província explorada' : 'províncias exploradas'}',
    Treinar(:final tipo, :final n) => 'treino de $n ${nomeTipo(tipo, n)} concluído',
    TreinarTropas(:final tropas) =>
      'treino de ${[for (final MapEntry(:key, :value) in tropas.entries)
        if (value > 0) '$value ${nomeTipo(key, value)}'].join(', ')} concluído',
    ReforcarMuralha(:final n) => 'muralha reforçada em $n ${n == 1 ? 'nível' : 'níveis'}',
    Exercicio() => 'exercício militar feito',
    DefinirImposto(:final n) => 'imposto agora em $n%',
  };
  final turnos = r.turnosGastos == 0 ? '' : ' (${r.turnosGastos} ${r.turnosGastos == 1 ? 'turno' : 'turnos'})';
  return 'Feito: $feito$turnos.';
}

bool _feminino(String tipo) => const {'mina', 'fazenda', 'casa'}.contains(tipo);

/// Aviso de que, depois da ação, o exército custa mais ouro do que o império rende.
class AvisoOuroNegativo extends StatelessWidget {
  const AvisoOuroNegativo({super.key, required this.ouroPorTurno});

  final double ouroPorTurno;

  @override
  Widget build(BuildContext context) => Mensagem(
    .atencao,
    'Atenção: depois disto, o ouro cai ${decimal(-ouroPorTurno)} por turno. Quando acabar, parte das tropas '
    'deserta a cada turno. Construa mercados, suba o imposto ou treine menos.',
  );
}

/// "ouro 400, pedra 50" (omite recursos zerados).
String listaRecursos(Map<String, double> valores, String Function(double) formatar) {
  final itens = [
    for (final r in recursos)
      if ((valores[r] ?? 0).abs() >= 0.05) '$r ${formatar(valores[r]!)}',
  ];
  return itens.isEmpty ? 'nada' : itens.join(', ');
}
