import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';

/// Ações em lote: escolhe a ação e a quantidade, vê o custo calculado pelo servidor
/// (prévia) e só então confirma.
class PainelAcao extends StatefulWidget {
  const PainelAcao({super.key, required this.api, required this.tiposConstrucao, required this.aoExecutar});

  final JogoApi api;
  final List<String> tiposConstrucao;

  /// Chamado depois de uma ação aceita, para recarregar o estado.
  final VoidCallback aoExecutar;

  @override
  State<PainelAcao> createState() => _PainelAcaoState();
}

enum _Tipo { governar, construir, explorar }

class _PainelAcaoState extends State<PainelAcao> {
  _Tipo _tipo = .construir;
  late String _construcao = widget.tiposConstrucao.first;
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
    return switch (_tipo) {
      .governar => Governar(n),
      .construir => Construir(_construcao, n),
      .explorar => Explorar(n),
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
      case AcaoAceita(:final turnosGastos):
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Feito: $turnosGastos turnos gastos.')));
        widget.aoExecutar();
      case AcaoRecusada(:final mensagem):
        _erro = mensagem;
    }
  });

  void _usarMaximo(int n) => _mudou(() => _quantidade.text = '$n');

  @override
  Widget build(BuildContext context) {
    final pedido = _pedido;
    return Card(
      child: Padding(
        padding: const .all(12),
        child: Column(
          crossAxisAlignment: .stretch,
          children: [
            Text('Ações', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<_Tipo>(
              segments: const [
                ButtonSegment(value: .governar, label: Text('Governar')),
                ButtonSegment(value: .construir, label: Text('Construir')),
                ButtonSegment(value: .explorar, label: Text('Explorar')),
              ],
              selected: {_tipo},
              onSelectionChanged: (s) => _mudou(() => _tipo = s.single),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (_tipo == .construir)
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _construcao,
                      decoration: const InputDecoration(labelText: 'Construção'),
                      items: [
                        for (final t in widget.tiposConstrucao) DropdownMenuItem(value: t, child: Text(rotulo(t))),
                      ],
                      onChanged: (v) => _mudou(() => _construcao = v!),
                    ),
                  ),
                if (_tipo == .construir) const SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: TextField(
                    key: const Key('quantidade'),
                    controller: _quantidade,
                    decoration: const InputDecoration(labelText: 'Quantidade'),
                    keyboardType: .number,
                    onChanged: (_) => _mudou(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: pedido == null || _ocupado ? null : _verCusto, child: const Text('Ver custo')),
            if (_previa case (final pedidoPrevia, final resultado))
              _CartaoPrevia(
                resultado: resultado,
                ocupado: _ocupado,
                confirmar: () => _confirmar(pedidoPrevia),
                usarMaximo: _usarMaximo,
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
    return Padding(
      padding: const .only(top: 12),
      child: switch (resultado) {
        AcaoAceita(:final custo, :final producao, :final turnosGastos) => Column(
          crossAxisAlignment: .stretch,
          children: [
            Text('Custo: ${_lista(custo, (v) => inteiro(v.ceil()))} · $turnosGastos turnos'),
            Text('Produção nesses turnos: ${_lista(producao, variacao)}'),
            const SizedBox(height: 8),
            FilledButton(onPressed: ocupado ? null : confirmar, child: const Text('Confirmar')),
          ],
        ),
        AcaoRecusada(:final mensagem, :final maximoPossivel) => Column(
          crossAxisAlignment: .stretch,
          children: [
            Text('Não dá: $mensagem'),
            if (maximoPossivel > 0)
              TextButton(onPressed: () => usarMaximo(maximoPossivel), child: Text('Usar o máximo: $maximoPossivel')),
          ],
        ),
      },
    );
  }

  /// "ouro 400, pedra 50" (omite recursos zerados).
  static String _lista(Map<String, double> valores, String Function(double) formatar) {
    final itens = [
      for (final r in recursos)
        if ((valores[r] ?? 0).abs() >= 0.05) '$r ${formatar(valores[r]!)}',
    ];
    return itens.isEmpty ? 'nada' : itens.join(', ');
  }
}
