import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'componentes.dart';
import 'explicacoes.dart' show textoPrazo;
import 'guia.dart';

enum TipoAcao {
  governar('Governar', 'Quantos turnos'),
  construir('Construir', 'Quantas construções'),
  demolir('Demolir', 'Quantas construções'),
  explorar('Explorar', 'Quantas províncias'),
  treinar('Treinar', 'Quantas unidades'),
  dispensar('Dispensar', 'Quantas unidades'),
  reforcarMuralha('Reforçar muralha', 'Quantos níveis'),
  exercicio('Exercício militar', 'Quantos exercícios');

  const TipoAcao(this.titulo, this.rotuloQuantidade);

  final String titulo;
  final String rotuloQuantidade;

  /// Ações que pedem um tipo (de construção ou de tropa).
  bool get temOpcoes => this == construir || this == treinar || this == demolir || this == dispensar;

  /// Quantidade em tropas: aparece ×100 (números maiores), de 100 em 100.
  bool get deTropas => this == treinar || this == dispensar;
}

/// Abre a ação em lote numa folha inferior. Devolve o resumo da ação confirmada
/// (para a mensagem "Feito"), ou null se o jogador fechou sem confirmar.
Future<String?> mostrarPainelAcao(
  BuildContext context, {
  required JogoApi api,
  required TipoAcao tipo,
  required Map<String, int> recursos,
  required int turnos,
  Map<String, double>? saldoAgora,
  int? msPorTurno,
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
        saldoAgora: saldoAgora,
        msPorTurno: msPorTurno,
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
    this.saldoAgora,
    this.msPorTurno,
    this.opcoes = const [],
    this.opcaoInicial,
    this.quantidadeInicial = 1,
    this.detalhe,
  });

  final JogoApi api;
  final TipoAcao tipo;

  /// Economia pelo relógio: o saldo por turno de agora, para comparar com o de depois da ação.
  final Map<String, double>? saldoAgora;

  /// Duração de um turno da economia (para dizer em quanto tempo um recurso acaba).
  final int? msPorTurno;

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

  /// Tropas aparecem ×[fatorExibicao] (números maiores): o campo mostra 100 em 100 e o pedido vai dividido.
  late final int _escala = widget.tipo.deTropas ? fatorExibicao : 1;

  late final _quantidade = TextEditingController(text: '${widget.quantidadeInicial * _escala}');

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
    final digitado = int.tryParse(_quantidade.text.replaceAll('.', ''));
    final n = digitado == null ? null : digitado ~/ _escala;
    return n == null || n < 1 ? null : n;
  }

  PedidoAcao? _pedidoCom(int? n) {
    if (n == null) return null;
    final opcao = _opcao;
    // folha com opções e nenhuma escolhida (lista vazia): não há pedido a montar
    if (widget.tipo.temOpcoes && opcao == null) return null;
    return switch (widget.tipo) {
      .governar => Governar(n),
      .construir => Construir(opcao!, n),
      .demolir => Demolir(opcao!, n),
      .dispensar => Dispensar(opcao!, n),
      .explorar => Explorar(n),
      .treinar => Treinar(opcao!, n),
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

  void _definirQuantidade(int n) => _mudou(() => _quantidade.text = '${n * _escala}');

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
          _quantidade.text = '${_pedidoMaximo * _escala}';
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
            TituloTela(widget.tipo.titulo.toUpperCase()),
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
                  _Atalho(texto: inteiro(q * _escala), on: n == q, aoTocar: () => _definirQuantidade(q)),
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
              saldoAgora: widget.saldoAgora,
              msPorTurno: widget.msPorTurno,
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
    this.saldoAgora,
    this.msPorTurno,
    required this.usarMaximo,
  });

  final Map<String, double>? saldoAgora;
  final int? msPorTurno;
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
      AcaoAceita(
        :final custo,
        :final producao,
        :final turnosGastos,
        :final ouroPorTurnoDepois,
        :final saldoPorTurnoDepois,
      ) =>
        Column(
          crossAxisAlignment: .stretch,
          children: [
            quadroDaAcao(
              custo: custo,
              producao: producao,
              turnosGastos: turnosGastos,
              // explorar: o que se ganha são províncias livres (a produção quase não muda)
              ganha: [if (p.$1 case Explorar(:final n)) '$n ${n == 1 ? 'província livre' : 'províncias livres'}'],
            ),
            // economia pelo relógio: o saldo por turno agora e depois da ação, nos recursos que mudam
            if ((saldoAgora, saldoPorTurnoDepois) case (final agora?, final depois?)) ...[
              const SizedBox(height: 10),
              SaldoAntesDepois(
                agora: agora,
                depois: depois,
                // o que sobra depois de pagar, para dizer em quanto tempo acaba
                ficam: {for (final MapEntry(:key, :value) in recursos.entries) key: value - (custo[key] ?? 0)},
                msPorTurno: msPorTurno,
              ),
            ],
            // o ouro por turno só aparece quando ficaria negativo (o império começa a perder tropas); no modo novo o
            // aviso do saldo já diz isso, e a folha mostra no máximo um aviso (decisão do dono)
            if (ouroPorTurnoDepois case final o? when o < 0 && saldoAgora == null) ...[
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

/// A produção por hora de cada recurso agora e depois da ação ("Ouro  +36 → +27"), só dos que mudam, e no máximo
/// um aviso, só com o fato: o primeiro recurso que passa a cair e quando ele acaba.
class SaldoAntesDepois extends StatelessWidget {
  const SaldoAntesDepois({super.key, required this.agora, required this.depois, this.ficam, this.msPorTurno});

  /// Saldo por turno de economia (o servidor manda assim; a tela mostra por hora com [msPorTurno]).
  final Map<String, double> agora;
  final Map<String, double> depois;

  /// Quanto de cada recurso fica depois de pagar a ação (com [msPorTurno], diz quando um saldo negativo o esgota).
  final Map<String, double>? ficam;
  final int? msPorTurno;

  @override
  Widget build(BuildContext context) {
    final ms = msPorTurno;
    final f = ms == null || ms <= 0 ? 1.0 : 3600000 / ms;
    final mudam = [
      for (final r in recursos)
        if (((depois[r] ?? 0) * f).floor() != ((agora[r] ?? 0) * f).floor()) r,
    ];
    if (mudam.isEmpty) return const SizedBox.shrink();
    final caindo = mudam.where((r) => (depois[r] ?? 0) < 0 && (agora[r] ?? 0) >= 0).firstOrNull;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        TituloSecao(ms == null ? 'Por turno' : 'Produção por hora'),
        for (final r in mudam)
          LinhaValor(
            rotulo: rotuloRecurso(r),
            valor: '${variacaoQtd((agora[r] ?? 0) * f)} → ${variacaoQtd((depois[r] ?? 0) * f)}',
            cor: (depois[r] ?? 0) < (agora[r] ?? 0) ? Cores.falta : Cores.verde,
          ),
        if ((caindo, ficam, ms) case (final r?, final fica?, final ms?)) ...[
          const SizedBox(height: 4),
          Mensagem(
            .atencao,
            'Atenção: depois disto, ${rotulo(r)} passa a cair e acaba '
            '${textoPrazo(Duration(milliseconds: ((fica[r] ?? 0).clamp(0, double.infinity) / -depois[r]!).floor() * ms))}.',
          ),
        ],
      ],
    );
  }
}

/// Recusa do servidor no padrão das mensagens: diz o que falta e quanto o império tem.
class MensagemRecusa extends StatelessWidget {
  const MensagemRecusa(this.recusa, {super.key, this.recursos = const {}, this.turnos = 0});

  final AcaoRecusada recusa;
  final Map<String, int> recursos;
  final int turnos;

  @override
  Widget build(BuildContext context) {
    final (tipo, texto) = textoRecusa(
      recusa.motivo,
      recusa.mensagem,
      recursos: recursos,
      turnos: turnos,
      custoTurnos: recusa.custoTurnos,
      custoRecursos: recusa.custoRecursos,
    );
    return Mensagem(tipo, texto);
  }
}

/// Texto da recusa pelo motivo; motivos sem texto próprio usam a mensagem do servidor.
(TipoMensagem, String) textoRecusa(
  String motivo,
  String mensagem, {
  Map<String, int> recursos = const {},
  int turnos = 0,
  int? custoTurnos,
  Map<String, double> custoRecursos = const {},
}) {
  if (motivo.endsWith('_insuficiente') && motivo != 'turnos_insuficientes') {
    final r = motivo.replaceFirst('_insuficiente', '');
    final custo = custoRecursos[r];
    return (
      .falta,
      custo == null
          ? 'Falta $r. Você tem ${qtd(recursos[r] ?? 0)}.'
          : 'Falta $r. Custa ${qtd(custo)}, você tem ${qtd(recursos[r] ?? 0)}.',
    );
  }
  return switch (motivo) {
    'turnos_insuficientes' when custoTurnos != null => (
      .falta,
      'Faltam turnos. Custa ${inteiro(custoTurnos)}, você tem ${inteiro(turnos)}.',
    ),
    'turnos_insuficientes' => (.falta, 'Faltam turnos. Você tem ${inteiro(turnos)}.'),
    'sem_provincia_livre' => (.falta, 'Falta província livre. Explore para ganhar mais.'),
    'limite_exercito' => (.falta, 'Falta população: o exército chegou ao limite.'),
    'limite_espioes' => (.falta, 'Falta população: os espiões chegaram ao limite (uma parte da população).'),
    'muralha_no_maximo' => (.atencao, 'Atenção: a muralha já está no nível máximo.'),
    'limite_diario' => (.atencao, 'Atenção: o exercício de hoje já foi feito. Volte amanhã.'),
    // pedido mal formado ("campo n deve ser…"): quase sempre app e servidor em versões diferentes
    'pedido_invalido' when mensagem.startsWith('campo ') => (.atencao, mensagemPedidoInvalido),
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
  Demolir(:final tipo, :final n) => 'Demolir $n ${nomeTipo(tipo, n)}',
  Dispensar(:final tipo, :final n) => 'Dispensar ${qtd(n)} ${nomeTipo(tipo, n)}',
  Explorar(:final n) => 'Explorar $n ${n == 1 ? 'província' : 'províncias'}',
  Treinar(:final tipo, :final n) => 'Treinar ${qtd(n)} ${nomeTipo(tipo, n)}',
  TreinarTropas(:final tropas, :final n) => switch (tropas.entries.where((e) => e.value > 0).toList()) {
    [final t] => 'Treinar ${qtd(t.value)} ${nomeTipo(t.key, t.value)}',
    _ => 'Treinar ${qtd(n)} tropas',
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
    Demolir(:final tipo, :final n) =>
      '$n ${nomeTipo(tipo, n)} ${n == 1
          ? _feminino(tipo)
                ? 'demolida'
                : 'demolido'
          : _feminino(tipo)
          ? 'demolidas'
          : 'demolidos'}',
    Dispensar(:final tipo, :final n) => '${qtd(n)} ${nomeTipo(tipo, n)} dispensados',
    Explorar(:final n) => '$n ${n == 1 ? 'província explorada' : 'províncias exploradas'}',
    Treinar(:final tipo, :final n) => 'treino de ${qtd(n)} ${nomeTipo(tipo, n)} concluído',
    TreinarTropas(:final tropas) =>
      'treino de ${[for (final MapEntry(:key, :value) in tropas.entries)
        if (value > 0) '${qtd(value)} ${nomeTipo(key, value)}'].join(', ')} concluído',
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
    'Atenção: depois disto, o ouro cai ${qtd(-ouroPorTurno)} por turno. Quando acabar, parte das tropas '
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
