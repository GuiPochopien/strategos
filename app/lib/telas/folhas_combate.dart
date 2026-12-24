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
}) => _abrirFolha(context, _ConfirmarCombate(api: api, pedido: pedido, titulo: titulo, explicacao: explicacao));

class _ConfirmarCombate extends StatefulWidget {
  const _ConfirmarCombate({required this.api, required this.pedido, required this.titulo, required this.explicacao});

  final JogoApi api;
  final PedidoCombate pedido;
  final String titulo;
  final String explicacao;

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
              AsyncSnapshot(data: CombateRecusado(:final mensagem)) => Mensagem(.falta, 'Não dá: $mensagem.'),
              AsyncSnapshot(data: final CombateAceito r) => Column(
                crossAxisAlignment: .stretch,
                children: [
                  CaixaLinhas(linhas: linhasPrevia(r)),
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

  Future<void> _escolher(String? id) async {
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
    return SingleChildScrollView(
      padding: const .fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          const Text('FORMAÇÃO DE DEFESA', style: estiloTituloTela),
          const SizedBox(height: 4),
          const Text(
            'Vale para todos os ataques que você sofrer até mudar de novo. Não custa nada.',
            style: TextStyle(fontSize: 13, color: Cores.textoMedio),
          ),
          const SizedBox(height: 12),
          for (final (id, detalhe) in [
            (null, 'sem efeito'),
            for (final f in widget.formacoes) (f.id, detalheFormacao(f)),
          ]) ...[
            AlvoGuia(
              ativo: (GuiaControlador.of(context)?.guiaFormacao ?? false) && id == widget.formacoes.firstOrNull?.id,
              texto: 'Escolha uma formação: ela protege você de todos os ataques até mudar de novo.',
              child: OpcaoEscolha(
                titulo: nomeFormacao(id),
                detalhe: detalhe,
                selecionada: id == widget.atual,
                aoTocar: _ocupado ? null : () => _escolher(id),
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
