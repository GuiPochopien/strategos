/// Folhas inferiores das ações de combate sem quantidade: espionar, trégua e
/// formação de defesa. A prévia vem do servidor ao abrir; confirmar executa.
library;

import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'painel_acao.dart';
import 'guia.dart';

Future<T?> _abrirFolha<T>(BuildContext context, Widget conteudo) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Cores.fundo,
  shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(12))),
  builder: (_) => SafeArea(child: conteudo),
);

/// Mostra a prévia de [pedido] e, ao confirmar, executa. Devolve o resultado aceito
/// (para a tela mostrar o que aconteceu) ou null se o jogador fechou.
Future<CombateAceito?> confirmarCombate(
  BuildContext context, {
  required JogoApi api,
  required PedidoCombate pedido,
  required String titulo,
  required String explicacao,
  EstadoImperio? estado,
}) => _abrirFolha(
  context,
  _ConfirmarCombate(api: api, pedido: pedido, titulo: titulo, explicacao: explicacao, estado: estado),
);

class _ConfirmarCombate extends StatefulWidget {
  const _ConfirmarCombate({
    required this.api,
    required this.pedido,
    required this.titulo,
    required this.explicacao,
    this.estado,
  });

  final JogoApi api;
  final PedidoCombate pedido;
  final String titulo;
  final String explicacao;

  /// Para a tabela de custo (Tem e Depois); sem ele, só as linhas da prévia.
  final EstadoImperio? estado;

  @override
  State<_ConfirmarCombate> createState() => _ConfirmarCombateState();
}

class _ConfirmarCombateState extends State<_ConfirmarCombate> {
  late final Future<ResultadoCombate> _previa = widget.api.previaCombate(widget.pedido);
  bool _ocupado = false;
  String? _erro;

  Future<void> _confirmar() async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final r = await widget.api.acaoCombate(widget.pedido);
      if (!mounted) return;
      switch (r) {
        case CombateAceito():
          Navigator.of(context).pop(r);
        case CombateRecusado(:final motivo, :final mensagem):
          setState(() => _erro = _textoRecusa(motivo, mensagem).$2);
      }
    } on ErroJogo catch (e) {
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  (TipoMensagem, String) _textoRecusa(String motivo, String mensagem) =>
      textoRecusa(motivo, mensagem, recursos: widget.estado?.recursos ?? const {}, turnos: widget.estado?.turnos ?? 0);

  Widget _custo(CombateAceito r) {
    final e = widget.estado;
    if (e == null) return CaixaLinhas(linhas: linhasPrevia(r));
    return TabelaCusto(
      linhas: linhasDeCusto(
        custo: r.custo,
        producao: r.producao,
        turnosGastos: r.turnosGastos,
        recursos: e.recursos,
        turnos: e.turnos,
      ),
      rodape: [if (r.duracaoTreguaHoras case final h?) LinhaValor(rotulo: 'Duração', valor: '${numeroCurto(h)} h')],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const .fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        mainAxisSize: .min,
        children: [
          Text(widget.titulo.toUpperCase(), style: estiloTituloTela),
          const SizedBox(height: 8),
          Text(widget.explicacao, style: const TextStyle(fontSize: 14, color: Cores.textoMedio, height: 1.35)),
          const SizedBox(height: 12),
          FutureBuilder(
            future: _previa,
            builder: (context, snap) => switch (snap) {
              AsyncSnapshot(:final Object error) => Mensagem(.falta, '$error'),
              AsyncSnapshot(data: CombateRecusado(:final motivo, :final mensagem)) => Builder(
                builder: (_) {
                  final (tipo, texto) = _textoRecusa(motivo, mensagem);
                  return Mensagem(tipo, texto);
                },
              ),
              AsyncSnapshot(data: final CombateAceito r) => Column(
                crossAxisAlignment: .stretch,
                children: [
                  _custo(r),
                  if (avisoEncerra(r) case final aviso?) ...[const SizedBox(height: 8), Mensagem(.atencao, aviso)],
                  const SizedBox(height: 12),
                  AlvoGuia(
                    ativo: GuiaControlador.of(context)?.guiaPedido(widget.pedido) ?? false,
                    balaoNoTopo: true,
                    texto: 'O custo está acima. Toque para confirmar.',
                    // o botão diz a ação: "Espionar Roma", "Pedir trégua"
                    child: FilledButton(onPressed: _ocupado ? null : _confirmar, child: Text(widget.titulo)),
                  ),
                ],
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
          if (_erro case final e?) ...[const SizedBox(height: 8), Mensagem(.falta, e)],
        ],
      ),
    );
  }
}

Color corErro(BuildContext context) => Theme.of(context).colorScheme.error;

/// Aviso da prévia de espionar ou sabotar um jogador: o que o próprio império perde ao agir.
String? avisoEncerra(CombateAceito r) => switch ((r.encerraProtecao, r.encerraTregua)) {
  (true, true) => 'Atenção: isso encerra a sua proteção de iniciante e a sua trégua.',
  (true, false) => 'Atenção: isso encerra a sua proteção de iniciante. Você passa a poder ser atacado.',
  (false, true) => 'Atenção: isso encerra a sua trégua. Você passa a poder ser atacado.',
  _ => null,
};

/// Linhas da prévia de uma ação de combate (só o que o servidor mandou).
List<(String, String)> linhasPrevia(CombateAceito r) => [
  if (r.custo.values.any((v) => v > 0)) ('Custo', listaRecursos(r.custo, (v) => inteiro(v.ceil()))),
  if (r.turnosGastos > 0) ...[
    ('Turnos', '${r.turnosGastos}'),
    ('Produção nesses turnos', listaRecursos(r.producao, variacao)),
  ],
  if (r.duracaoTreguaHoras case final h?) ('Duração', '${numeroCurto(h)} h'),
];

/// Escolha da formação de defesa. Não custa nada: ao tocar, o servidor grava.
/// Devolve true se mudou.
Future<bool?> escolherFormacaoDefesa(
  BuildContext context, {
  required JogoApi api,
  required List<Formacao> formacoes,
  required String? atual,
}) => _abrirFolha(context, _FormacaoDefesa(api: api, formacoes: formacoes, atual: atual));

class _FormacaoDefesa extends StatefulWidget {
  const _FormacaoDefesa({required this.api, required this.formacoes, required this.atual});

  final JogoApi api;
  final List<Formacao> formacoes;
  final String? atual;

  @override
  State<_FormacaoDefesa> createState() => _FormacaoDefesaState();
}

class _FormacaoDefesaState extends State<_FormacaoDefesa> {
  bool _ocupado = false;
  String? _erro;

  /// Formação tocada, ainda não salva: o aviso aparece antes de confirmar.
  late String? _escolhida = widget.atual;

  Future<void> _salvar(String? id) async {
    if (id == widget.atual) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final r = await widget.api.acaoCombate(MudarFormacaoDefesa(id));
      if (!mounted) return;
      switch (r) {
        case CombateAceito():
          Navigator.of(context).pop(true);
        case CombateRecusado(:final mensagem):
          setState(() => _erro = mensagem);
      }
    } on ErroJogo catch (e) {
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final guiado = GuiaControlador.of(context)?.guiaFormacao ?? false;
    final mudou = _escolhida != widget.atual;
    return SingleChildScrollView(
      padding: const .fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          const Text('FORMAÇÃO DE DEFESA', style: estiloTituloTela),
          const SizedBox(height: 4),
          const Text(
            'Todas as tropas em casa defendem. Não custa nada.',
            style: TextStyle(fontSize: 13, color: Cores.textoMedio),
          ),
          const SizedBox(height: 12),
          for (final (id, detalhe) in [
            (null, 'sem efeito'),
            for (final f in widget.formacoes) (f.id, detalheFormacao(f)),
          ]) ...[
            AlvoGuia(
              ativo: guiado && !mudou && id == widget.formacoes.firstOrNull?.id,
              texto: 'Escolha uma formação: ela protege você de todos os ataques até mudar de novo.',
              child: OpcaoEscolha(
                titulo: nomeFormacao(id),
                detalhe: detalhe,
                selecionada: id == _escolhida,
                aoTocar: _ocupado ? null : () => setState(() => _escolhida = id),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (mudou) ...[
            const SizedBox(height: 4),
            Mensagem(
              .atencao,
              _escolhida == null
                  ? 'Atenção: sem formação, suas tropas defendem sem nenhum efeito.'
                  : 'Atenção: todos os ataques que você sofrer usam só ${nomeFormacao(_escolhida)}, até você mudar.',
            ),
            const SizedBox(height: 12),
            AlvoGuia(
              ativo: guiado,
              balaoNoTopo: true,
              texto: 'Leia o aviso e toque para salvar a formação.',
              child: FilledButton(
                onPressed: _ocupado ? null : () => _salvar(_escolhida),
                child: Text(_escolhida == null ? 'Defender sem formação' : 'Defender com ${nomeFormacao(_escolhida)}'),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (_erro case final e?) Mensagem(.falta, e),
        ],
      ),
    );
  }
}
