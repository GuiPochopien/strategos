import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'componentes.dart';
import 'guia.dart';
import 'painel_acao.dart';

/// Abre a folha "Treinar tropas": uma linha por tipo, com − e +, e um custo só para tudo.
/// Devolve o resumo da ação confirmada, ou null se o jogador fechou.
Future<String?> mostrarFolhaTreino(
  BuildContext context, {
  required JogoApi api,
  required EstadoImperio estado,
  Map<String, int> inicial = const {},
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Cores.fundo,
  shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
  showDragHandle: true,
  builder: (_) => Padding(
    padding: .only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FolhaTreino(api: api, estado: estado, inicial: inicial),
  ),
);

/// Treino de vários tipos de uma vez (ex.: 50 lanceiros e 100 cavalaria). O custo e os turnos vêm do
/// servidor, pedidos sozinhos a cada mudança; os turnos contam o total de unidades em lotes.
class FolhaTreino extends StatefulWidget {
  const FolhaTreino({super.key, required this.api, required this.estado, this.inicial = const {}});

  final JogoApi api;
  final EstadoImperio estado;
  final Map<String, int> inicial;

  @override
  State<FolhaTreino> createState() => _FolhaTreinoState();
}

class _FolhaTreinoState extends State<FolhaTreino> {
  static const _espera = Duration(milliseconds: 300);

  late final Map<String, TextEditingController> _campos = {
    for (final t in widget.estado.militar.tiposTropa)
      t: TextEditingController(text: campoDeUnidades(widget.inicial[t] ?? 0)),
  };
  (TreinarTropas, ResultadoAcao)? _previa;
  bool _calculando = false;
  bool _confirmando = false;
  String? _erro;

  /// O último arredondamento ("98 virou 100…"), até a próxima mudança.
  String? _aviso;
  Timer? _timer;
  int _geracao = 0;

  @override
  void initState() {
    super.initState();
    if (_total > 0) _calcular();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _campos.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, int> get _tropas => {
    for (final MapEntry(:key, :value) in _campos.entries) key: unidadesDoCampo(value.text),
  };

  int get _total => _tropas.values.fold(0, (s, q) => s + q);

  /// Algum campo com um número fora do passo de 100 (98, 101): nada é pedido até corrigir.
  bool get _foraDoPasso => _campos.values.any((c) => foraDoPasso(c.text));

  void _mudou() {
    setState(() {
      _previa = null;
      _erro = null;
      _aviso = null;
    });
    _timer?.cancel();
    if (_total > 0 && !_foraDoPasso) _timer = Timer(_espera, _calcular);
  }

  void _somar(String tipo, int delta) {
    final atual = unidadesDoCampo(_campos[tipo]!.text);
    _campos[tipo]!.text = campoDeUnidades((atual + delta).clamp(0, 1 << 30));
    _mudou();
  }

  Future<void> _calcular() async {
    final pedido = TreinarTropas(_tropas);
    final geracao = ++_geracao;
    setState(() => _calculando = true);
    try {
      final r = await widget.api.previa(pedido);
      if (mounted && geracao == _geracao) setState(() => _previa = (pedido, r));
    } on ErroJogo catch (e) {
      if (mounted && geracao == _geracao) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted && geracao == _geracao) setState(() => _calculando = false);
    }
  }

  Future<void> _confirmar(TreinarTropas pedido) async {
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
        case AcaoRecusada():
          setState(() => _previa = (pedido, r));
      }
    } on ErroJogo catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _confirmando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.estado;
    final m = e.militar;
    final guiado = GuiaControlador.of(context)?.guiaAcao(.treinar) ?? false;
    final atual = _previa;
    final aceita = atual != null && atual.$2 is AcaoAceita ? atual : null;
    final total = _total;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const .fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            const TituloTela('TREINAR TROPAS'),
            const SizedBox(height: 4),
            LinhaValor(rotulo: 'Exército', valor: '${qtd(m.soldados)} / ${qtd(m.limiteExercito)} soldados'),
            LinhaValor(
              rotulo: 'Treino',
              valor: '${qtd(m.treinoPorLote)} por ${m.turnosPorLote == 1 ? 'turno' : '${m.turnosPorLote} turnos'}',
            ),
            const SizedBox(height: 10),
            for (final tipo in m.tiposTropa) ...[
              LinhaQuantidade(
                chave: Key('treinar_$tipo'),
                tipo: tipo,
                tituloLinhas: 'Custo de 100',
                linhas: itensRecursos(m.custoTreino[tipo] ?? const {}),
                campo: _campos[tipo]!,
                aoMudar: _mudou,
                somar: (d) => _somar(tipo, d),
                aoArredondar: (aviso) {
                  _mudou();
                  setState(() => _aviso = aviso);
                },
              ),
              const SizedBox(height: 6),
            ],
            const SizedBox(height: 10),
            if (_aviso case final a?) ...[Mensagem(.atencao, a), const SizedBox(height: 8)],
            if (_foraDoPasso)
              const Text(avisoPasso, style: estiloNota)
            else if (total == 0)
              const Text('Escolha quantas unidades de cada tropa.', style: estiloNota)
            else
              switch (atual?.$2) {
                null when _erro == null => const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator(color: Cores.carmim)),
                ),
                null => const SizedBox.shrink(),
                AcaoAceita(:final custo, :final producao, :final turnosGastos, :final ouroPorTurnoDepois) => Column(
                  crossAxisAlignment: .stretch,
                  children: [
                    quadroDaAcao(custo: custo, producao: producao, turnosGastos: turnosGastos),
                    if (ouroPorTurnoDepois case final o? when o < 0) ...[
                      const SizedBox(height: 10),
                      AvisoOuroNegativo(ouroPorTurno: o),
                    ],
                  ],
                ),
                final AcaoRecusada r => MensagemRecusa(r, recursos: e.recursos, turnos: e.turnos),
              },
            if (_erro case final m?) ...[const SizedBox(height: 12), Mensagem(.falta, m)],
            const SizedBox(height: 16),
            AlvoGuia(
              ativo: guiado && aceita != null,
              balaoNoTopo: true,
              texto: 'O custo está acima. Toque no botão para confirmar.',
              child: FilledButton(
                onPressed: aceita == null || _foraDoPasso || _confirmando || _calculando
                    ? null
                    : () => _confirmar(aceita.$1),
                child: Text(total == 0 ? 'Treinar tropas' : textoBotao(TreinarTropas(_tropas))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uma tropa com a quantidade escolhida (− campo +): nome, um título opcional ("Custo") e linhas curtas,
/// uma por item ("30 ouro", "5 ferro"). Usada no treino e nas predefinições.
class LinhaQuantidade extends StatelessWidget {
  const LinhaQuantidade({
    super.key,
    this.chave,
    required this.tipo,
    this.tituloLinhas,
    this.linhas = const [],
    required this.campo,
    required this.aoMudar,
    required this.somar,
    this.aoArredondar,
    this.maximo,
  });

  /// Decisão 49: ao terminar de digitar (ok do teclado ou toque fora), o campo vai para a centena mais próxima, sem
  /// passar de [maximo] unidades; recebe o aviso ("98 virou 100…").
  final ValueChanged<String>? aoArredondar;
  final int? maximo;

  /// Chave do campo de texto (para os testes).
  final Key? chave;
  final String tipo;
  final String? tituloLinhas;
  final List<String> linhas;
  final TextEditingController campo;
  final VoidCallback aoMudar;
  final void Function(int delta) somar;

  Widget _botao(String texto, String rotulo, VoidCallback aoTocar) => SizedBox(
    width: 40,
    height: 40,
    child: Semantics(
      label: rotulo,
      button: true,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: aoTocar,
        style: OutlinedButton.styleFrom(minimumSize: const Size(40, 40), padding: .zero, foregroundColor: Cores.carmim),
        child: Text(texto, style: const TextStyle(fontSize: 20, fontWeight: .w600)),
      ),
    ),
  );

  void _arredondar() {
    if (arredondado(campo.text, maximo: maximo) case (:final texto, :final aviso)) {
      campo.text = texto;
      aoArredondar?.call(aviso);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const .fromLTRB(10, 8, 8, 8),
    decoration: BoxDecoration(
      color: Cores.cartao,
      border: Border.all(color: Cores.borda),
      borderRadius: .circular(8),
    ),
    child: Row(
      children: [
        Icon(iconeDoTipo(tipo), size: 20, color: Cores.textoMedio),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Text(rotuloRecurso(tipo), style: const TextStyle(fontWeight: .w600, fontSize: 14)),
              if (tituloLinhas case final t?)
                Text(
                  t,
                  style: const TextStyle(fontSize: 12, fontWeight: .w600, color: Cores.textoMedio),
                ),
              for (final l in linhas) Text(l, style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
            ],
          ),
        ),
        _botao('−', 'Menos 100 ${rotulo(tipo)}', () => somar(-1)),
        SizedBox(
          width: 60,
          child: CampoArredondado(
            aoSair: _arredondar,
            child: TextField(
              key: chave,
              controller: campo,
              textAlign: .center,
              keyboardType: .number,
              style: const TextStyle(fontSize: 16, fontWeight: .w700, fontFeatures: [FontFeature.tabularFigures()]),
              decoration: const InputDecoration(isDense: true, contentPadding: .symmetric(vertical: 10)),
              onTap: () => campo.selection = TextSelection(baseOffset: 0, extentOffset: campo.text.length),
              onChanged: (_) => aoMudar(),
              onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            ),
          ),
        ),
        _botao('+', 'Mais 100 ${rotulo(tipo)}', () => somar(1)),
      ],
    ),
  );
}

/// Chama [aoSair] quando o campo dentro dele perde o foco (ok do teclado ou toque fora): é a hora de arredondar.
class CampoArredondado extends StatelessWidget {
  const CampoArredondado({super.key, required this.aoSair, required this.child});

  final VoidCallback aoSair;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (temFoco) {
      if (!temFoco) aoSair();
    },
    child: child,
  );
}
