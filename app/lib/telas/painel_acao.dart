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
/// (para a linha "última ação"), ou null se o jogador fechou sem confirmar.
Future<String?> mostrarPainelAcao(
  BuildContext context, {
  required JogoApi api,
  required TipoAcao tipo,
  List<String> opcoes = const [],
  String? opcaoInicial,
  int quantidadeInicial = 1,
  String Function(String? opcao)? detalhe,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Cores.fundo,
    shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(12))),
    builder: (_) => Padding(
      padding: .only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: PainelAcao(
        api: api,
        tipo: tipo,
        opcoes: opcoes,
        opcaoInicial: opcaoInicial,
        quantidadeInicial: quantidadeInicial,
        detalhe: detalhe,
      ),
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
    this.quantidadeInicial = 1,
    this.detalhe,
  });

  final JogoApi api;
  final TipoAcao tipo;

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
  late String? _opcao = widget.opcaoInicial ?? widget.opcoes.firstOrNull;
  late final _quantidade = TextEditingController(text: '${widget.quantidadeInicial}');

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

  /// O que o passo do tutorial pede, em uma linha, no topo da folha.
  String _dicaGuia() => switch (GuiaControlador.of(context)?.requisito) {
    RequisitoConstruir(:final construcoes) when construcoes.length > 1 =>
      'Tutorial: construa ${construcoes.map(rotulo).join(' e ')}, um de cada vez.',
    RequisitoConstruir(:final construcoes) => 'Tutorial: construa ${construcoes.map(rotulo).join(' e ')}.',
    RequisitoGovernarLote(:final n) => 'Tutorial: governe $n turnos de uma vez.',
    RequisitoSimples(tipo: 'explorar') => 'Tutorial: explore uma província.',
    RequisitoSimples(tipo: 'treinar') => 'Tutorial: treine algumas tropas.',
    _ => 'Tutorial',
  };

  /// "Construiu 5 mercado: −400 ouro, −50 pedra · 5 turnos."
  static String _resumo(PedidoAcao p, AcaoAceita r) {
    final verbo = switch (p) {
      Governar(:final n) => 'Governou $n turno(s)',
      Construir(:final tipo, :final n) => 'Construiu $n ${rotulo(tipo)}',
      Explorar(:final n) => 'Explorou $n província(s)',
      Treinar(:final tipo, :final n) => 'Treinou $n ${rotulo(tipo)}',
      ReforcarMuralha(:final n) => 'Reforçou a muralha em $n nível(is)',
      Exercicio() => 'Fez exercício militar',
      DefinirImposto(:final n) => 'Imposto agora em $n%',
    };
    final custo = listaRecursos(r.custo, (v) => '−${inteiro(v.ceil())}');
    final producao = listaRecursos(r.producao, variacao);
    return '$verbo · ${r.turnosGastos} turnos. Custo: $custo. Produção: $producao.';
  }

  @override
  Widget build(BuildContext context) {
    final pedido = _pedido;
    final guiado = GuiaControlador.of(context)?.guiaAcao(widget.tipo) ?? false;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const .fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            Text(widget.tipo.titulo, style: estiloTitulo.copyWith(fontSize: 18)),
            if (guiado) ...[
              const SizedBox(height: 4),
              Text(_dicaGuia(), style: const TextStyle(fontSize: 13, color: Cores.carmim)),
            ],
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
                guiado: guiado,
                ocupado: _ocupado,
                confirmar: () => _confirmar(pedidoPrevia),
                usarMaximo: (n) => _mudou(() => _quantidade.text = '$n'),
              )
            else
              AlvoGuia(
                ativo: guiado && pedido != null,
                texto: 'Toque em Ver custo: o servidor mostra quanto vai gastar antes de você confirmar.',
                child: OutlinedButton(
                  onPressed: pedido == null || _ocupado ? null : _verCusto,
                  child: const Text('Ver custo'),
                ),
              ),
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
    this.guiado = false,
    required this.ocupado,
    required this.confirmar,
    required this.usarMaximo,
  });

  final ResultadoAcao resultado;
  final bool guiado;
  final bool ocupado;
  final VoidCallback confirmar;
  final void Function(int) usarMaximo;

  @override
  Widget build(BuildContext context) {
    return switch (resultado) {
      AcaoAceita(:final custo, :final producao, :final turnosGastos, :final ouroPorTurnoDepois) => Column(
        crossAxisAlignment: .stretch,
        children: [
          if (ouroPorTurnoDepois case final o? when o < 0) ...[
            AvisoOuroNegativo(ouroPorTurno: o),
            const SizedBox(height: 12),
          ],
          CaixaLinhas(
            linhas: [
              ('Custo', listaRecursos(custo, (v) => inteiro(v.ceil()))),
              ('Turnos', '$turnosGastos'),
              ('Produção nesses turnos', listaRecursos(producao, variacao)),
            ],
          ),
          const SizedBox(height: 12),
          AlvoGuia(
            ativo: guiado,
            texto: 'Tudo certo? Toque em Confirmar.',
            child: FilledButton(onPressed: ocupado ? null : confirmar, child: const Text('Confirmar')),
          ),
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

/// Aviso de que, depois da ação, o exército custa mais ouro do que o império rende.
class AvisoOuroNegativo extends StatelessWidget {
  const AvisoOuroNegativo({super.key, required this.ouroPorTurno});

  final double ouroPorTurno;

  @override
  Widget build(BuildContext context) => Aviso(
    titulo: 'O ouro não vai fechar a conta',
    texto:
        'Depois disto, o ouro cai ${decimal(-ouroPorTurno)} por turno. Quando acabar, parte das tropas deserta '
        'a cada turno. Construa mercados, suba o imposto ou treine menos.',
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
