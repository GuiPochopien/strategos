import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'componentes.dart';
import 'painel_acao.dart';
import 'guia.dart';
import 'tutorial_conclusao.dart';

/// O que fazer no passo e onde no app: ("Explore uma província", "Império → Explorar").
(String, String?) instrucaoPasso(RequisitoTutorial r) => switch (r) {
  RequisitoConstruir(:final construcoes) => (
    'Construa ${construcoes.map(comArtigo).join(' e ')}',
    'Império → Construir',
  ),
  RequisitoGovernarLote(:final n) => ('Governe $n turnos de uma vez', 'Império → Governar'),
  RequisitoSimples(tipo: 'explorar') => ('Explore uma província', 'Império → Explorar'),
  RequisitoSimples(tipo: 'treinar') => ('Treine tropas', 'aba Exército'),
  RequisitoSimples(tipo: 'formacao_defesa') => ('Salve uma defesa', 'aba Exército'),
  RequisitoSimples(tipo: 'espionar_treino') => ('Espione um império de treino', 'aba Atacar'),
  RequisitoSimples(tipo: 'composicao') => ('Ataque mandando mais de um tipo de tropa', 'aba Atacar'),
  RequisitoSimples(tipo: 'atacar_treino') => ('Ataque um império de treino', 'aba Atacar'),
  RequisitoSimples(:final tipo) => (rotuloRecurso(tipo), null),
};

/// "uma mina", "um mercado" (para as frases do tutorial).
String comArtigo(String construcao) {
  final nome = rotulo(construcao);
  return const {'mina', 'fazenda', 'casa'}.contains(construcao) ? 'uma $nome' : 'um $nome';
}

/// "+1 mina, +300 comida"; vazia → "sem recompensa".
String textoRecompensa(RecompensaTutorial r) {
  if (r.vazia) return 'sem recompensa';
  String mais(int n, String nome) => '+${inteiro(n)} $nome';
  return [
    for (final MapEntry(:key, :value) in r.construcoes.entries) mais(value, rotuloRecurso(key).toLowerCase()),
    for (final MapEntry(:key, :value) in r.recursos.entries)
      mais(value * fatorExibicao, rotuloRecurso(key).toLowerCase()),
    if (r.turnos > 0) mais(r.turnos, r.energia ? 'de energia' : (r.turnos == 1 ? 'turno' : 'turnos')),
    for (final MapEntry(:key, :value) in r.tropas.entries)
      mais(value * fatorExibicao, rotuloRecurso(key).toLowerCase()),
    if (r.estratagemas > 0) mais(r.estratagemas, r.estratagemas == 1 ? 'estratagema' : 'estratagemas'),
  ].join(', ');
}

/// Cartão do tutorial no topo da aba Império: o passo atual (o que fazer, ou a recompensa a receber) e pular.
/// Some quando todas as recompensas foram recebidas.
class TutorialCartao extends StatelessWidget {
  const TutorialCartao({
    super.key,
    required this.tutorial,
    required this.receber,
    required this.pular,
    this.guiaReceber = false,
    this.guiaOculto = false,
    this.mostrarGuia,
  });

  final Tutorial tutorial;
  final ValueChanged<PassoTutorial> receber;
  final VoidCallback pular;

  /// O guia aponta para o primeiro "Receber".
  final bool guiaReceber;

  /// O jogador ocultou o guia: o cartão oferece mostrar de novo.
  final bool guiaOculto;
  final VoidCallback? mostrarGuia;

  @override
  Widget build(BuildContext context) {
    final t = tutorial;
    final atual = t.atual;
    const suave = TextStyle(fontSize: 12, color: Cores.textoSuave);
    return Container(
      padding: const .fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: Cores.avisoFundo,
        border: Border.all(color: Cores.ouroVelho),
        borderRadius: .circular(8),
      ),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  atual == null ? 'TUTORIAL' : 'TUTORIAL · PASSO ${t.recebidos + 1} DE ${t.passos.length}',
                  style: estiloTitulo,
                ),
              ),
              Text('${t.recebidos} de ${t.passos.length} feitos', style: suave),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: t.passos.isEmpty ? 0 : t.recebidos / t.passos.length,
            color: Cores.ouroVelho,
            backgroundColor: Cores.borda,
            minHeight: 4,
            borderRadius: .circular(2),
          ),
          // um passo de cada vez, na ordem do config: cumprido, oferece a recompensa; senão, diz o que fazer
          if (atual != null && atual.cumprido) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.check_circle, size: 18, color: Cores.verde),
                const SizedBox(width: 6),
                Expanded(child: Text(instrucaoPasso(atual.requisito).$1, style: const TextStyle(fontSize: 13))),
                const SizedBox(width: 8),
                AlvoGuia(
                  ativo: guiaReceber,
                  texto: 'Passo cumprido! Toque para receber a recompensa.',
                  child: FilledButton(
                    onPressed: () => receber(atual),
                    // o tema estica os botões na largura toda; aqui ele fica ao lado do texto
                    style: FilledButton.styleFrom(
                      visualDensity: .compact,
                      padding: const .symmetric(horizontal: 12),
                      minimumSize: const Size(0, 34),
                      textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: .w600, fontSize: 13),
                    ),
                    child: Text(
                      atual.recompensa.vazia ? 'Concluir o passo' : 'Receber ${textoRecompensa(atual.recompensa)}',
                    ),
                  ),
                ),
              ],
            ),
          ] else if (atual != null) ...[
            const SizedBox(height: 10),
            Text(switch (instrucaoPasso(atual.requisito)) {
              (final o, final onde?) => '$o ($onde).',
              (final o, null) => '$o.',
            }, style: const TextStyle(fontSize: 13, color: Cores.textoMedio)),
            const SizedBox(height: 6),
            Text('PRESENTE DO PASSO', style: estiloRotulo.copyWith(letterSpacing: 1)),
            for (final (nome, n) in linhasRecompensa(atual.recompensa))
              LinhaValor(rotulo: nome, valor: '+${inteiro(n)}', cor: Cores.verde),
          ],
          // em telas estreitas, os dois botões quebram a linha em vez de transbordar
          Wrap(
            alignment: .end,
            children: [
              if (guiaOculto && mostrarGuia != null)
                TextButton(onPressed: mostrarGuia, child: const Text('Mostrar o guia')),
              TextButton(onPressed: pular, child: const Text('Pular o tutorial')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Folha com a prévia do servidor (o que vai receber) e o botão de confirmar.
/// Devolve o resultado aceito, ou null se o jogador fechou.
Future<TutorialAceito?> confirmarTutorial(
  BuildContext context, {
  required JogoApi api,
  required PedidoTutorial pedido,
}) => showModalBottomSheet<TutorialAceito>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Cores.fundo,
  shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(12))),
  builder: (_) => SafeArea(
    child: _ConfirmarTutorial(api: api, pedido: pedido),
  ),
);

class _ConfirmarTutorial extends StatefulWidget {
  const _ConfirmarTutorial({required this.api, required this.pedido});

  final JogoApi api;
  final PedidoTutorial pedido;

  @override
  State<_ConfirmarTutorial> createState() => _ConfirmarTutorialState();
}

class _ConfirmarTutorialState extends State<_ConfirmarTutorial> {
  late final Future<ResultadoTutorial> _previa = widget.api.previaTutorial(widget.pedido);
  bool _ocupado = false;
  String? _erro;

  Future<void> _confirmar() async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final r = await widget.api.acaoTutorial(widget.pedido);
      if (!mounted) return;
      switch (r) {
        case TutorialAceito():
          Navigator.of(context).pop(r);
        case TutorialRecusado(:final mensagem):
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
    final pular = widget.pedido is PularTutorial;
    return Padding(
      padding: const .fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        mainAxisSize: .min,
        children: [
          TituloTela(pular ? 'PULAR O TUTORIAL' : 'RECOMPENSA DO PASSO'),
          const SizedBox(height: 8),
          Text(
            pular
                ? 'Você recebe agora tudo o que falta do tutorial e todas as ações ficam liberadas.'
                : 'Passo cumprido. A recompensa entra no seu império agora.',
            style: const TextStyle(fontSize: 14, color: Cores.textoMedio, height: 1.35),
          ),
          const SizedBox(height: 12),
          FutureBuilder(
            future: _previa,
            builder: (context, snap) => switch (snap) {
              AsyncSnapshot(:final Object error) => Mensagem(.falta, '$error'),
              AsyncSnapshot(data: TutorialRecusado(:final motivo, :final mensagem)) => Builder(
                builder: (_) {
                  final (tipo, texto) = textoRecusa(motivo, mensagem);
                  return Mensagem(tipo, texto);
                },
              ),
              AsyncSnapshot(data: final TutorialAceito r) => Column(
                crossAxisAlignment: .stretch,
                children: [
                  CaixaRecompensa(recompensa: r.recompensa, titulo: 'VOCÊ RECEBE'),
                  const SizedBox(height: 12),
                  AlvoGuia(
                    ativo: !pular && (GuiaControlador.of(context)?.emAndamento ?? false),
                    balaoNoTopo: true,
                    texto: 'Toque para receber.',
                    child: FilledButton(
                      onPressed: _ocupado ? null : _confirmar,
                      child: Text(pular ? 'Pular o tutorial' : 'Receber a recompensa'),
                    ),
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
