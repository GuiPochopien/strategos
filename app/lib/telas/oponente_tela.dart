import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'ataque_tela.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'folhas_combate.dart';
import 'noticias_tela.dart';
import 'guia.dart';

/// Página do oponente (protótipo "Oponente"): faixa nas cores da civilização dele,
/// dados públicos, o que seus espiões sabem e os botões Espionar, Sabotar e Atacar.
class OponenteTela extends StatefulWidget {
  const OponenteTela({super.key, required this.api, required this.estado, required this.alvo, required this.aoMudar});

  final JogoApi api;
  final EstadoImperio estado;
  final Alvo alvo;
  final VoidCallback aoMudar;

  @override
  State<OponenteTela> createState() => _OponenteTelaState();
}

class _OponenteTelaState extends State<OponenteTela> {
  /// Relatório mostrado: o válido que veio na lista, ou o da espionagem feita agora.
  late (DateTime, RelatorioEspionagem)? _relatorio = switch (widget.alvo.espionagem) {
    final EspionagemValida e => (e.em, e.relatorio),
    null => null,
  };

  /// O relatório mostrado ainda é o que veio na lista (pode ser de alguém da aliança).
  bool get _relatorioDaLista => identical(_relatorio?.$2, widget.alvo.espionagem?.relatorio);

  /// A última tentativa de espionagem que falhou nesta visita (aparece no quadro do espião).
  (DateTime, RelatorioEspionagem)? _falha;

  /// Muda depois de cada ação, para o histórico embaixo ser pedido de novo (decisão 50).
  int _versaoHistorico = 0;

  Future<void> _espionar() async {
    if (!GuiaControlador.permite(context, 'espionar')) return;
    final r = await confirmarCombate(
      context,
      api: widget.api,
      pedido: Espionar(widget.alvo.id),
      titulo: 'Espionar ${widget.alvo.nome}',
      explicacao: 'Seus espiões tentam ver o exército e a formação dele. Se falharem, alguns são pegos.',
      estado: widget.estado,
    );
    if (r == null || !mounted) return;
    widget.aoMudar();
    final rel = r.espionagem;
    setState(() {
      _versaoHistorico++;
      // decisão 50: um sucesso apaga o aviso da última falha
      if (rel != null && rel.sucesso) {
        _relatorio = (DateTime.now(), rel);
        _falha = null;
      }
      if (rel != null && !rel.sucesso) _falha = (DateTime.now(), rel);
    });
    if (rel == null) return;
    await _mostrarResultado(
      sucesso: rel.sucesso,
      titulo: rel.sucesso ? 'Espionagem feita' : 'A espionagem falhou',
      texto: rel.sucesso
          ? 'Feito: seus espiões viram o exército de ${widget.alvo.nome}.'
          : 'Falta sorte: você perdeu ${qtd(rel.espioesPerdidos)} espiões.',
      linhas: linhasEspionagem(rel),
    );
  }

  /// Folha com o resultado de espionar ou sabotar, no centro da atenção (não só uma linha no rodapé).
  Future<void> _mostrarResultado({
    required bool sucesso,
    required String titulo,
    required String texto,
    List<(String, String)> linhas = const [],
  }) => showModalBottomSheet<void>(
    context: context,
    // a folha rola e pode crescer: o relatório do espião não cabia em telas baixas (decisão 50)
    isScrollControlled: true,
    backgroundColor: Cores.fundo,
    shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const .fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            TituloTela(titulo.toUpperCase()),
            const SizedBox(height: 12),
            Mensagem(sucesso ? .feito : .falta, texto),
            if (linhas.isNotEmpty) ...[const SizedBox(height: 8), CaixaLinhas(linhas: linhas)],
            const SizedBox(height: 8),
            const Text('Fica guardado nos seus relatórios e nas notícias.', style: estiloNota),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text('Voltar para ${widget.alvo.nome}')),
          ],
        ),
      ),
    ),
  );

  Future<void> _sabotar() async {
    if (!GuiaControlador.permite(context, 'sabotar')) return;
    final c = widget.estado.combate;
    final r = await confirmarCombate(
      context,
      api: widget.api,
      pedido: Sabotar(widget.alvo.id),
      titulo: 'Sabotar ${widget.alvo.nome}',
      explicacao:
          'Corta ${percentual(c.corteSabotagem)} da produção dele por '
          '${inteiro(c.duracaoSabotagemHoras.round())} horas. Se falhar, alguns espiões são pegos e ele sabe quem tentou.',
      estado: widget.estado,
    );
    if (r == null || !mounted) return;
    widget.aoMudar();
    setState(() => _versaoHistorico++);
    final rel = r.sabotagem;
    if (rel == null) return;
    await _mostrarResultado(
      sucesso: rel.sucesso,
      titulo: rel.sucesso ? 'Sabotagem feita' : 'A sabotagem falhou',
      texto: rel.sucesso
          ? 'Feito: a produção de ${widget.alvo.nome} caiu.'
          : 'Falta sorte: seus sabotadores foram pegos e ${widget.alvo.nome} sabe quem tentou.',
      linhas: linhasSabotagem(rel),
    );
  }

  Future<void> _atacar() async {
    if (!GuiaControlador.permite(context, 'atacar')) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AtaqueTela(
          api: widget.api,
          estado: widget.estado,
          alvo: widget.alvo,
          relatorio: _relatorio,
          aoMudar: widget.aoMudar,
        ),
      ),
    );
    if (mounted) setState(() => _versaoHistorico++);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.alvo;
    final casca = Casca.de(a.civilizacaoId);
    final impedimento = a.impedimento;
    final relatorio = _relatorio;
    final guia = GuiaControlador.of(context);
    final guiaTreino = guia != null && a.treino;
    return Scaffold(
      body: Column(
        crossAxisAlignment: .stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: casca.faixa,
              border: const Border(bottom: BorderSide(color: Cores.ouroVelho, width: 4)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const .fromLTRB(8, 4, 20, 20),
                child: Column(
                  children: [
                    Align(
                      alignment: .centerLeft,
                      child: AlvoGuia(
                        ativo: guia?.aReceber ?? false,
                        texto: 'Passo cumprido! Volte para receber a recompensa.',
                        child: TextButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.chevron_left, color: Cores.textoClaro),
                          label: const Text('Voltar', style: TextStyle(color: Cores.textoClaro)),
                        ),
                      ),
                    ),
                    Brasao(civilizacao: a.civilizacaoId, largura: 56),
                    const SizedBox(height: 8),
                    Text(
                      a.nomeComSigla,
                      textAlign: .center,
                      style: const TextStyle(
                        fontFamily: 'Cinzel',
                        fontWeight: .w700,
                        fontSize: 24,
                        letterSpacing: 0.7,
                        color: Cores.textoClaro,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        civilizacaoExibida(a.civilizacao),
                        if (a.treino) 'império de treino' else ?a.dono,
                        if (a.aliado) 'da sua aliança',
                      ].join(' · '),
                      style: const TextStyle(fontSize: 12, color: Cores.textoClaro),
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
                Grade(
                  colunas: 3,
                  filhos: [
                    Indicador(rotulo: 'Províncias', valor: inteiro(a.provincias)),
                    Indicador(rotulo: 'Prestígio', valor: inteiro(a.prestigio)),
                    Indicador(rotulo: 'Situação', valor: a.etiqueta, texto: true),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const .all(12),
                  decoration: BoxDecoration(
                    color: Cores.cartao,
                    border: Border.all(color: Cores.borda),
                    borderRadius: .circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: .start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text('O que seus espiões sabem', style: TextStyle(fontWeight: .w600, fontSize: 13)),
                          ),
                          if (relatorio != null)
                            Text(
                              haQuanto(relatorio.$1, DateTime.now()),
                              style: const TextStyle(fontSize: 13, color: Cores.textoSuave),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (a.espionagem?.por case final por? when relatorio != null && _relatorioDaLista)
                        Padding(
                          padding: const .only(bottom: 4),
                          child: Text(
                            'Relatório de $por, da sua aliança.',
                            style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                          ),
                        ),
                      if (relatorio == null)
                        const Text(
                          'Nada recente. Sem espionagem, o ataque vai às cegas.',
                          style: TextStyle(fontSize: 13, color: Cores.textoMedio),
                        )
                      else
                        ListaLinhas(linhasEspionagem(relatorio.$2)),
                      if (_falha case (final em, final f)) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Última tentativa falhou ${haQuanto(em, DateTime.now())} '
                          '(a chance era ${percentual(f.chance)}; ${qtd(f.espioesPerdidos)} espiões perdidos).',
                          style: const TextStyle(fontSize: 13, color: Cores.falta),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                HistoricoPublico(key: ValueKey(_versaoHistorico), api: widget.api, imperio: a.id),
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
                child: Column(
                  crossAxisAlignment: .stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: AlvoGuia(
                            ativo: guiaTreino && guia.guiaEspionar,
                            texto: 'Toque em Espionar: seus espiões tentam ver o exército dele.',
                            child: OutlinedButton(
                              onPressed: a.espionavel ? _espionar : null,
                              child: const Text('Espionar'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          // sabotar é um dano, como atacar: não vale contra quem está protegido ou em trégua
                          child: OutlinedButton(
                            onPressed: a.protegido || a.emTregua || !a.espionavel ? null : _sabotar,
                            child: const Text('Sabotar'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: AlvoGuia(
                            ativo: guiaTreino && guia.guiaAtacar && impedimento == null,
                            texto: 'Toque em Atacar para montar o ataque.',
                            child: FilledButton(
                              onPressed: impedimento == null ? _atacar : null,
                              child: const Text('Atacar'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (impedimento != null)
                      Padding(
                        padding: const .only(top: 8),
                        child: Text(
                          a.espionavel
                              ? 'Não dá para atacar: $impedimento.'
                              : 'Não dá para atacar, espionar nem sabotar: $impedimento.',
                          style: const TextStyle(fontSize: 12, color: Cores.textoMedio),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
