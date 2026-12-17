import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';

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
/// (para a linha "última ação"), ou null se o jogador fechou sem confirmar.
Future<String?> mostrarPainelAcao(
  BuildContext context, {
  required JogoApi api,
  required TipoAcao tipo,
  List<String> opcoes = const [],
  String? opcaoInicial,
  String Function(String? opcao)? detalhe,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Cores.fundo,
    shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(12))),
    builder: (_) => Padding(
      padding: .only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: PainelAcao(api: api, tipo: tipo, opcoes: opcoes, opcaoInicial: opcaoInicial, detalhe: detalhe),
    ),
  );
}

/// Ação em lote: quantidade (e tipo de construção ou de tropa), custo calculado pelo
/// servidor (prévia) e só então confirmação. Ao confirmar, fecha devolvendo o resumo.
class PainelAcao extends StatefulWidget {
  const PainelAcao({
    super.key,
    required this.api,
    required this.tipo,
    this.opcoes = const [],
    this.opcaoInicial,
    this.detalhe,
  });

  final JogoApi api;
  final TipoAcao tipo;

  /// Tipos de construção ou de tropa, para construir e treinar.
  final List<String> opcoes;
  final String? opcaoInicial;

  /// Linha de ajuda com números do servidor (ex.: custo de uma unidade), para a opção escolhida.
  final String Function(String? opcao)? detalhe;

  @override
  State<PainelAcao> createState() => _PainelAcaoState();
}

class _PainelAcaoState extends State<PainelAcao> {
  late String? _opcao = widget.opcaoInicial ?? widget.opcoes.firstOrNull;
  final _quantidade = TextEditingController(text: '1');

  /// Prévia do pedido atual; some quando o pedido muda.
  (PedidoAcao, ResultadoAcao)? _previa;
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _quantidade.dispose();
    super.dispose();
  }

  PedidoAcao? get _pedido {
    final n = int.tryParse(_quantidade.text);
    if (n == null || n < 1) return null;
    return switch (widget.tipo) {
      .governar => Governar(n),
      .construir => Construir(_opcao!, n),
      .explorar => Explorar(n),
      .treinar => Treinar(_opcao!, n),
      .reforcarMuralha => ReforcarMuralha(n),
      .exercicio => Exercicio(n),
    };
  }

  void _mudou(VoidCallback f) => setState(() {
    f();
    _previa = null;
    _erro = null;
  });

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

  Future<void> _verCusto() => _executar(() async {
    final pedido = _pedido!;
    final r = await widget.api.previa(pedido);
    _previa = (pedido, r);
  });

  Future<void> _confirmar(PedidoAcao pedido) => _executar(() async {
    final r = await widget.api.acao(pedido);
    _previa = null;
    if (!mounted) return;
    switch (r) {
      case AcaoAceita():
        Navigator.of(context).pop(_resumo(pedido, r));
      case AcaoRecusada(:final mensagem):
        _erro = mensagem;
    }
  });

  /// "Construiu 5 mercado: −400 ouro, −50 pedra · 5 turnos."
  static String _resumo(PedidoAcao p, AcaoAceita r) {
    final verbo = switch (p) {
      Governar(:final n) => 'Governou $n turno(s)',
      Construir(:final tipo, :final n) => 'Construiu $n ${rotulo(tipo)}',
      Explorar(:final n) => 'Explorou $n província(s)',
      Treinar(:final tipo, :final n) => 'Treinou $n ${rotulo(tipo)}',
      ReforcarMuralha(:final n) => 'Reforçou a muralha em $n nível(is)',
      Exercicio() => 'Fez exercício militar',
    };
    final custo = listaRecursos(r.custo, (v) => '−${inteiro(v.ceil())}');
    final producao = listaRecursos(r.producao, variacao);
    return '$verbo · ${r.turnosGastos} turnos. Custo: $custo. Produção: $producao.';
  }

  @override
  Widget build(BuildContext context) {
    final pedido = _pedido;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const .fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            Text(widget.tipo.titulo, style: estiloTitulo.copyWith(fontSize: 18)),
            const SizedBox(height: 12),
            if (widget.tipo.temOpcoes) ...[
              Text(widget.tipo == .construir ? 'Construção' : 'Tropa', style: estiloRotulo),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in widget.opcoes)
                    ChoiceChip(
                      label: Text(rotuloRecurso(t)),
                      selected: t == _opcao,
                      onSelected: (_) => _mudou(() => _opcao = t),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (widget.detalhe case final detalhe?) ...[
              Text(detalhe(_opcao), style: const TextStyle(fontSize: 13, color: Cores.textoMedio)),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('quantidade'),
              controller: _quantidade,
              decoration: InputDecoration(labelText: widget.tipo.rotuloQuantidade),
              keyboardType: .number,
              onChanged: (_) => _mudou(() {}),
            ),
            const SizedBox(height: 12),
            if (_previa case (final pedidoPrevia, final resultado))
              _CartaoPrevia(
                resultado: resultado,
                ocupado: _ocupado,
                confirmar: () => _confirmar(pedidoPrevia),
                usarMaximo: (n) => _mudou(() => _quantidade.text = '$n'),
              )
            else
              OutlinedButton(onPressed: pedido == null || _ocupado ? null : _verCusto, child: const Text('Ver custo')),
            if (_erro case final e?)
              Padding(
                padding: const .only(top: 8),
                child: Text(e, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
    );
  }
}

class _CartaoPrevia extends StatelessWidget {
  const _CartaoPrevia({
    required this.resultado,
    required this.ocupado,
    required this.confirmar,
    required this.usarMaximo,
  });

  final ResultadoAcao resultado;
  final bool ocupado;
  final VoidCallback confirmar;
  final void Function(int) usarMaximo;

  @override
  Widget build(BuildContext context) {
    return switch (resultado) {
      AcaoAceita(:final custo, :final producao, :final turnosGastos) => Column(
        crossAxisAlignment: .stretch,
        children: [
          _Caixa(
            linhas: [
              ('Custo', listaRecursos(custo, (v) => inteiro(v.ceil()))),
              ('Turnos', '$turnosGastos'),
              ('Produção nesses turnos', listaRecursos(producao, variacao)),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: ocupado ? null : confirmar, child: const Text('Confirmar')),
        ],
      ),
      AcaoRecusada(:final mensagem, :final maximoPossivel) => Column(
        crossAxisAlignment: .stretch,
        children: [
          Text('Não dá: $mensagem'),
          if (maximoPossivel > 0) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => usarMaximo(maximoPossivel), child: Text('Usar o máximo: $maximoPossivel')),
          ],
        ],
      ),
    };
  }
}

class _Caixa extends StatelessWidget {
  const _Caixa({required this.linhas});

  final List<(String, String)> linhas;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const .all(12),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Column(
        children: [
          for (final (rotulo, valor) in linhas)
            Padding(
              padding: const .symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: .start,
                children: [
                  Expanded(
                    child: Text(rotulo, style: const TextStyle(fontSize: 13, color: Cores.textoMedio)),
                  ),
                  Flexible(
                    child: Text(
                      valor,
                      textAlign: .end,
                      style: const TextStyle(fontWeight: .w600, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "ouro 400, pedra 50" (omite recursos zerados).
String listaRecursos(Map<String, double> valores, String Function(double) formatar) {
  final itens = [
    for (final r in recursos)
      if ((valores[r] ?? 0).abs() >= 0.05) '$r ${formatar(valores[r]!)}',
  ];
  return itens.isEmpty ? 'nada' : itens.join(', ');
}
