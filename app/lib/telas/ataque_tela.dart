import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'folhas_combate.dart';
import 'painel_acao.dart';
import 'relatorio_tela.dart';
import 'guia.dart';
import 'treino_folha.dart' show CampoArredondado;

/// Tipos de ataque do protótipo. O cerco ainda não existe nas regras (decisão 14).
const _tiposAtaque = [
  ('invasao', 'toma províncias do alvo; parte das construções delas é destruída e o resto passa a você.'),
  ('saque', 'leva parte do ouro, da comida, da pedra e do ferro do alvo.'),
];

/// Montagem do ataque (protótipo "Atacar"): tipo, quantas tropas de cada tipo enviar e
/// formação. O custo vem da prévia do servidor; a força do alvo não aparece antes da batalha.
class AtaqueTela extends StatefulWidget {
  const AtaqueTela({
    super.key,
    required this.api,
    required this.estado,
    required this.alvo,
    required this.relatorio,
    required this.aoMudar,
  });

  final JogoApi api;
  final EstadoImperio estado;
  final Alvo alvo;

  /// Última espionagem válida do alvo, se houver.
  final (DateTime, RelatorioEspionagem)? relatorio;
  final VoidCallback aoMudar;

  @override
  State<AtaqueTela> createState() => _AtaqueTelaState();
}

class _AtaqueTelaState extends State<AtaqueTela> {
  String _tipo = _tiposAtaque.first.$1;
  String? _formacao;

  /// Tipos de soldado que o jogador tem (os espiões não lutam).
  late final List<String> _tropasDisponiveis = [
    for (final t in widget.estado.militar.tiposTropa)
      if (t != 'espioes' && (widget.estado.tropas[t] ?? 0) > 0) t,
  ];

  /// Começa mandando todas as tropas; o jogador tira o que quiser deixar em casa.
  late final Map<String, TextEditingController> _quantidades = {
    for (final t in _tropasDisponiveis) t: TextEditingController(text: campoDeUnidades(widget.estado.tropas[t] ?? 0)),
  };

  /// Ataques salvos (atualizados aqui quando o jogador salva um).
  late List<Predefinicao?> _predefinicoes = widget.estado.ataquesSalvos;

  (Atacar, ResultadoCombate)? _previa;
  bool _ocupado = false;
  String? _erro;

  /// O último arredondamento do passo de 100 ("98 virou 100…"), até a próxima mudança.
  String? _aviso;

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _quantidades.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, int> get _tropas => {
    for (final MapEntry(:key, :value) in _quantidades.entries) key: unidadesDoCampo(value.text),
  };

  int get _totalEnviado => _tropas.values.fold(0, (a, b) => a + b);

  /// Algum campo fora do passo de 100 (98, 101): o custo só é pedido depois de corrigir.
  bool get _foraDoPasso => _quantidades.values.any((c) => foraDoPasso(c.text));

  Atacar get _pedido => Atacar(
    alvo: widget.alvo.id,
    tipo: _tipo,
    tropas: _tropas,
    formacao: widget.estado.formacoesGerais ? _formacao : null,
  );

  /// Decisão 50: o custo é pedido sozinho ao servidor, um pouco depois da última mudança (sem "Ver custo").
  Timer? _timer;
  int _geracao = 0;

  @override
  void initState() {
    super.initState();
    _agendarCusto();
  }

  void _agendarCusto() {
    _timer?.cancel();
    if (_totalEnviado > 0 && !_foraDoPasso) _timer = Timer(const Duration(milliseconds: 300), _verCusto);
  }

  void _mudou(VoidCallback f) {
    _mudar(f);
    _agendarCusto();
  }

  void _mudar(VoidCallback f) => setState(() {
    f();
    // a formação escolhida deixa de valer se as tropas mudarem e não tiverem mais a parte mínima pedida
    final formacao = widget.estado.combate.formacoesAtaque.where((x) => x.id == _formacao).firstOrNull;
    if (formacao != null && !formacao.atende(_tropas)) _formacao = null;
    _previa = null;
    _erro = null;
    _aviso = null;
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

  /// Preenche a montagem com um ataque salvo: as tropas (até o que o império tem em casa) e a formação.
  void _aplicar(Predefinicao p) => _mudou(() {
    for (final t in _tropasDisponiveis) {
      _quantidades[t]!.text = campoDeUnidades((p.tropas[t] ?? 0).clamp(0, widget.estado.tropas[t] ?? 0));
    }
    final formacoes = widget.estado.combate.formacoesAtaque.map((f) => f.id);
    _formacao = formacoes.contains(p.formacao) ? p.formacao : null; // _mudou confere os requisitos
  });

  /// Salva a montagem atual numa posição escolhida pelo jogador, com um nome.
  Future<void> _salvar() async {
    final escolha = await escolherPredefinicao(context, predefinicoes: _predefinicoes);
    if (escolha == null || !mounted) return;
    final (posicao, nome) = escolha;
    final p = Predefinicao(nome: nome, tropas: _tropas, formacao: _formacao);
    await _executar(() async {
      final r = await widget.api.acaoCombate(SalvarPredefinicao(defesa: false, posicao: posicao, predefinicao: p));
      if (!mounted) return;
      switch (r) {
        case CombateAceito():
          _predefinicoes = [for (final (i, x) in _predefinicoes.indexed) i == posicao ? p : x];
          widget.aoMudar();
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('Feito: ataque "$nome" salvo.')));
        case CombateRecusado(:final motivo, :final mensagem):
          _erro = textoRecusa(motivo, mensagem).$2;
      }
    });
  }

  Future<void> _verCusto() async {
    final pedido = _pedido;
    final geracao = ++_geracao;
    try {
      final r = await widget.api.previaCombate(pedido);
      if (mounted && geracao == _geracao) setState(() => _previa = (pedido, r));
    } on ErroJogo catch (e) {
      if (mounted && geracao == _geracao) setState(() => _erro = e.mensagem);
    }
  }

  /// Decisão 50: em trégua dá para atacar, mas a trégua acaba; pergunta antes.
  Future<void> _atacar(CombateAceito previa, Atacar pedido) async {
    if (previa.encerraTregua) {
      final sim = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Encerrar a trégua?'),
          content: const Text('Atacar encerra a sua trégua agora: você volta a poder ser atacado.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Voltar')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Atacar mesmo assim')),
          ],
        ),
      );
      if (sim != true || !mounted) return;
    }
    await _confirmar(pedido);
  }

  Future<void> _confirmar(Atacar pedido) => _executar(() async {
    final r = await widget.api.acaoCombate(pedido);
    if (!mounted) return;
    switch (r) {
      case CombateAceito(batalha: final relatorio?, :final voltaEm):
        widget.aoMudar();
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => RelatorioTela(
              relatorio: relatorio,
              ataque: true,
              oponente: widget.alvo.nome,
              em: DateTime.now(),
              voltaEm: voltaEm,
            ),
          ),
        );
      case CombateAceito():
        widget.aoMudar();
        Navigator.of(context).pop();
      case CombateRecusado(:final motivo, :final mensagem):
        _previa = null;
        _erro = textoRecusa(motivo, mensagem, recursos: widget.estado.recursos, turnos: widget.estado.turnos).$2;
    }
  });

  @override
  Widget build(BuildContext context) {
    final guia = GuiaControlador.of(context);
    final guiado = guia != null && guia.guiaAtacar && widget.alvo.treino;
    final tiposEnviados = _tropas.values.where((n) => n > 0).length;
    // "montar composição" pede mais de um tipo de tropa no mesmo ataque
    final faltaComposicao = guiado && guia.guiaComposicao && tiposEnviados < 2;
    final a = widget.alvo;
    final c = widget.estado.combate;
    final relatorio = widget.relatorio;
    // a formação da civilização para atacar vem pronta: todas as tropas em casa com ela
    final civAtaque = widget.estado.formacaoCivilizacao.ataque;
    return Scaffold(
      appBar: AppBar(title: Text('Atacar ${a.nome}')),
      body: ListView(
        // monta a tela inteira, também o que está fora dela: o guia do tutorial precisa achar o botão do passo
        scrollCacheExtent: telaInteira,
        padding: const .fromLTRB(20, 16, 20, 24),
        children: [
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
                      child: Text('Relatório do espião', style: TextStyle(fontWeight: .w600, fontSize: 13)),
                    ),
                    Text(
                      relatorio == null ? 'nenhum válido' : '${haQuanto(relatorio.$1, DateTime.now())} · válido',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: .w600,
                        color: relatorio == null ? Cores.textoSuave : Cores.verde,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (relatorio == null)
                  Text(
                    '${civilizacaoExibida(a.civilizacao)} · ${inteiro(a.provincias)} províncias. '
                    'Espione antes para saber o que enfrenta.',
                    style: const TextStyle(fontSize: 13, color: Cores.textoMedio),
                  )
                else
                  ListaLinhas(linhasEspionagem(relatorio.$2)),
              ],
            ),
          ),
          if (_predefinicoes.any((p) => p != null) || civAtaque != null) ...[
            const SizedBox(height: 16),
            const TituloSecao('Ataques montados'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (civAtaque != null)
                  ActionChip(
                    avatar: const Icon(Icons.bookmark, size: 18, color: Cores.carmim),
                    label: Text(nomeFormacao(civAtaque)),
                    onPressed: () => _aplicar(
                      Predefinicao(
                        nome: nomeFormacao(civAtaque),
                        // decisão 34: a montagem da civilização; antes, todas as tropas com a formação dela
                        tropas: widget.estado.formacoesGerais
                            ? widget.estado.tropas
                            : widget.estado.tropasCivilizacao.ataque,
                        formacao: civAtaque,
                      ),
                    ),
                  ),
                for (final p in _predefinicoes)
                  if (p != null)
                    ActionChip(
                      avatar: const Icon(Icons.bookmark, size: 18, color: Cores.carmim),
                      label: Text('${p.nome} · ${qtd(p.soldados)}'),
                      onPressed: () => _aplicar(p),
                    ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          const TituloSecao('Tipo de ataque'),
          Grade(
            colunas: 3,
            filhos: [
              for (final (id, _) in _tiposAtaque)
                _BotaoTipo(nome: nomeTipoAtaque(id), escolhido: id == _tipo, aoTocar: () => _mudou(() => _tipo = id)),
              const _BotaoTipo(nome: 'Cerco', escolhido: false, detalhe: 'em breve'),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Se vencer: ${_tiposAtaque.firstWhere((t) => t.$1 == _tipo).$2}',
            style: const TextStyle(fontSize: 13, color: Cores.textoMedio),
          ),
          const SizedBox(height: 16),
          if (faltaComposicao) ...[
            Mensagem(
              .atencao,
              _tropasDisponiveis.length < 2
                  ? 'Atenção: este passo pede dois tipos de tropa no mesmo ataque. Treine outro tipo na aba Exército.'
                  : 'Atenção: mande pelo menos dois tipos de tropa juntos.',
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              const Expanded(child: TituloSecao('Tropas')),
              TextButton(
                onPressed: () => _mudou(() {
                  for (final t in _tropasDisponiveis) {
                    _quantidades[t]!.text = campoDeUnidades(widget.estado.tropas[t] ?? 0);
                  }
                }),
                child: const Text('Mandar todas'),
              ),
            ],
          ),
          if (_tropasDisponiveis.isEmpty)
            const Text('Você não tem soldados. Treine tropas na aba Exército.')
          else
            for (final t in _tropasDisponiveis) ...[
              _LinhaQuantidade(
                tipo: t,
                disponivel: widget.estado.tropas[t] ?? 0,
                controlador: _quantidades[t]!,
                aoMudar: () => _mudou(() {}),
                aoArredondar: (aviso) {
                  _mudou(() {});
                  setState(() => _aviso = aviso);
                },
              ),
              const SizedBox(height: 8),
            ],
          Text(
            'O resto fica em casa e defende o império.',
            style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
          ),
          if (_aviso case final a?) ...[const SizedBox(height: 8), Mensagem(.atencao, a)],
          if (_foraDoPasso) ...[const SizedBox(height: 8), const Text(avisoPasso, style: estiloNota)],
          const SizedBox(height: 16),
          if (widget.estado.formacoesGerais) ...[
            const TituloSecao('Formação'),
            for (final (id, f) in [(null, null), for (final f in c.formacoesAtaque) (f.id, f)]) ...[
              OpcaoEscolha(
                titulo: nomeFormacao(id),
                detalhe: switch (f) {
                  null => 'sem efeito',
                  final f => [
                    descreverEfeitos(f.efeitos),
                    if (textoRequisitos(f) case final r when r.isNotEmpty) r,
                    if (f.civilizacao != null) 'exclusiva',
                  ].join(' · '),
                },
                direita: f != null && f.custoOuroPorSoldado > 0
                    ? '${qtd(f.custoOuroPorSoldado)} ouro por 100 soldados'
                    : null,
                bloqueada: f != null && !f.atende(_tropas),
                selecionada: id == _formacao,
                aoTocar: () => _mudou(() => _formacao = id),
              ),
              const SizedBox(height: 8),
            ],
          ] else if (c.formacoesAtaque.where((f) => f.id == widget.estado.formacaoCivilizacao.ataque).firstOrNull
              case final f?) ...[
            // decisão 34: sem escolha de formação; a da civilização vale sozinha quando as tropas enviadas atendem
            Mensagem(
              f.atende(_tropas) ? .feito : .atencao,
              f.atende(_tropas)
                  ? 'Feito: com estas tropas, vale a ${nomeFormacao(f.id)} da sua civilização.'
                  : 'Atenção: a ${nomeFormacao(f.id)} da sua civilização só vale com '
                        '${textoRequisitos(f).replaceFirst('pede ', '')}.',
            ),
            const SizedBox(height: 12),
          ],
          OutlinedButton.icon(
            onPressed: _totalEnviado > 0 && !_ocupado && _predefinicoes.isNotEmpty ? _salvar : null,
            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
            label: const Text('Salvar este ataque'),
          ),
          const SizedBox(height: 16),
          if (_previa case (final pedido, final resultado))
            switch (resultado) {
              CombateAceito() => Column(
                crossAxisAlignment: .stretch,
                children: [
                  if (resultado.forcaAtaqueEstimada case final forca?) ...[
                    _Comparacao(forcaAtaque: forca, relatorio: widget.relatorio?.$2),
                    const SizedBox(height: 8),
                  ],
                  quadroDaAcao(
                    custo: resultado.custo,
                    producao: resultado.producao,
                    turnosGastos: resultado.turnosGastos,
                  ),
                  if (resultado.minutosRetorno case final m? when m > 0) ...[
                    const SizedBox(height: 8),
                    Mensagem(
                      .atencao,
                      'Atenção: as tropas voltam em ${minutos(m)}, com o que conquistarem. '
                      'Até lá, não defendem o império.',
                    ),
                  ],
                  if (resultado.encerraTregua) ...[
                    const SizedBox(height: 8),
                    const Aviso(
                      titulo: 'Fim da trégua',
                      texto: 'Atacar agora encerra a sua trégua: você volta a poder ser atacado.',
                    ),
                  ],
                  if (resultado.encerraProtecao) ...[
                    const SizedBox(height: 8),
                    const Aviso(
                      titulo: 'Fim da proteção',
                      texto: 'Atacar agora encerra a sua proteção de iniciante: você também passa a poder ser atacado.',
                    ),
                  ],
                  const SizedBox(height: 12),
                  AlvoGuia(
                    ativo: guiado && !faltaComposicao,
                    balaoNoTopo: true,
                    texto: 'Tudo pronto: toque para atacar.',
                    child: FilledButton(
                      onPressed: _ocupado ? null : () => _atacar(resultado, pedido),
                      child: Text('Atacar com ${qtd(pedido.tropas.values.fold(0, (a, b) => a + b))}'),
                    ),
                  ),
                ],
              ),
              CombateRecusado(:final motivo, :final mensagem) => Builder(
                builder: (_) {
                  final (tipo, texto) = textoRecusa(
                    motivo,
                    mensagem,
                    recursos: widget.estado.recursos,
                    turnos: widget.estado.turnos,
                  );
                  return Mensagem(tipo, texto);
                },
              ),
            }
          else if (_totalEnviado == 0)
            const Text('Escolha as tropas que vão no ataque.', style: estiloNota)
          else
            // o custo está a caminho: o botão já aparece, esperando a resposta do servidor
            FilledButton(onPressed: null, child: Text('Atacar com ${qtd(_totalEnviado)}')),
          if (_erro case final e?) Padding(padding: const .only(top: 8), child: Mensagem(.falta, e)),
        ],
      ),
    );
  }
}

/// Força estimada do próprio ataque (do servidor) ao lado da defesa estimada pelo espião,
/// como a "Chance estimada" do protótipo: uma faixa, porque o relatório tem margem de erro.
class _Comparacao extends StatelessWidget {
  const _Comparacao({required this.forcaAtaque, required this.relatorio});

  final double forcaAtaque;

  /// Relatório válido do espião; sem ele não há com o que comparar.
  final RelatorioEspionagem? relatorio;

  @override
  Widget build(BuildContext context) {
    final defesa = relatorio?.forcaDefesaEstimada;
    final margem = relatorio?.margemErro ?? 0;
    // A defesa real fica entre defesa/(1+m) e defesa/(1−m); a razão ataque/defesa, entre estes dois.
    final faixa = defesa == null || defesa <= 0
        ? null
        : (forcaAtaque * (1 - margem) / defesa, forcaAtaque * (1 + margem) / defesa);
    final (texto, cor) = switch (faixa) {
      null => ('sem relatório do espião', Cores.textoSuave),
      (final a, _) when a > 1 => ('vantagem sua', Cores.verde),
      (_, final b) when b < 1 => ('vantagem dele', Cores.carmim),
      _ => ('incerto', Cores.ouroVelho),
    };
    return Container(
      padding: const .all(12),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Row(
            crossAxisAlignment: .baseline,
            textBaseline: .alphabetic,
            children: [
              const Expanded(
                child: Text('Força do seu ataque', style: TextStyle(fontWeight: .w600)),
              ),
              Text(inteiro(forcaAtaque.round()), style: estiloNumero.copyWith(fontSize: 22, color: Cores.carmim)),
            ],
          ),
          if (faixa case (final a, final b)) ...[
            const SizedBox(height: 6),
            CaixaLinhas(
              linhas: [
                ('Defesa estimada pelo espião', '${inteiro(defesa!.round())} (±${percentual(margem)})'),
                ('Ataque ÷ defesa', '${decimal(a, casas: 2)} a ${decimal(b, casas: 2)}'),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'O ataque vence acima de 1: $texto.',
              style: TextStyle(fontSize: 13, fontWeight: .w600, color: cor),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            faixa == null
                ? 'Espione o alvo para comparar com a defesa dele. Sem espionagem recente, o ataque vai às cegas.'
                : 'Estimativa: o espião mediu a defesa contra o seu exército daquela hora, e a sorte de cada '
                      'tipo de tropa só é sorteada na batalha.',
            style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
          ),
        ],
      ),
    );
  }
}

class _BotaoTipo extends StatelessWidget {
  const _BotaoTipo({required this.nome, required this.escolhido, this.aoTocar, this.detalhe});

  final String nome;
  final bool escolhido;
  final VoidCallback? aoTocar;
  final String? detalhe;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: aoTocar == null ? 0.55 : 1,
      child: Material(
        color: escolhido ? Cores.carmim : Cores.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: .circular(8),
          side: BorderSide(color: escolhido ? Cores.carmim : Cores.borda),
        ),
        child: InkWell(
          onTap: aoTocar,
          borderRadius: .circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Column(
              mainAxisAlignment: .center,
              children: [
                Text(
                  nome,
                  style: TextStyle(fontWeight: .w600, fontSize: 13, color: escolhido ? Colors.white : Cores.texto),
                ),
                if (detalhe case final d?) Text(d, style: const TextStyle(fontSize: 11, color: Cores.textoSuave)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Uma linha de tropa: nome, quantos há e quantos mandar.
class _LinhaQuantidade extends StatelessWidget {
  const _LinhaQuantidade({
    required this.tipo,
    required this.disponivel,
    required this.controlador,
    required this.aoMudar,
    required this.aoArredondar,
  });

  final String tipo;
  final int disponivel;

  /// Decisão 49: ao terminar de digitar, a centena mais próxima (sem passar do que há em casa) e o aviso.
  final ValueChanged<String> aoArredondar;
  final TextEditingController controlador;
  final VoidCallback aoMudar;

  void _definir(int n) {
    controlador.text = campoDeUnidades(n.clamp(0, disponivel));
    aoMudar();
  }

  @override
  Widget build(BuildContext context) {
    final atual = unidadesDoCampo(controlador.text);
    return Container(
      padding: const .only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: atual > disponivel ? corErro(context) : Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(rotuloRecurso(tipo), style: const TextStyle(fontWeight: .w600)),
                Text('de ${qtd(disponivel)}', style: estiloRotulo),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Menos 100',
            onPressed: atual > 0 ? () => _definir(atual - 1) : null,
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 64,
            child: CampoArredondado(
              aoSair: () {
                if (arredondado(controlador.text, maximo: disponivel) case (:final texto, :final aviso)) {
                  controlador.text = texto;
                  aoArredondar(aviso);
                }
              },
              child: TextField(
                onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                key: Key('tropa_$tipo'),
                controller: controlador,
                textAlign: .center,
                keyboardType: .number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: estiloNumero,
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
                onChanged: (_) => aoMudar(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Mais 100',
            onPressed: atual < disponivel ? () => _definir(atual + 1) : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}

/// Pergunta em que posição salvar o ataque e com que nome. Devolve (posição, nome) ou null.
Future<(int, String)?> escolherPredefinicao(BuildContext context, {required List<Predefinicao?> predefinicoes}) =>
    showModalBottomSheet<(int, String)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(12))),
      builder: (context) => Padding(
        padding: .only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(child: _EscolherPredefinicao(predefinicoes: predefinicoes)),
      ),
    );

class _EscolherPredefinicao extends StatefulWidget {
  const _EscolherPredefinicao({required this.predefinicoes});

  final List<Predefinicao?> predefinicoes;

  @override
  State<_EscolherPredefinicao> createState() => _EscolherPredefinicaoState();
}

class _EscolherPredefinicaoState extends State<_EscolherPredefinicao> {
  /// Primeira posição vazia (ou a primeira, se todas estiverem ocupadas).
  late int _posicao = switch (widget.predefinicoes.indexWhere((p) => p == null)) {
    -1 => 0,
    final i => i,
  };
  late final _nome = TextEditingController(text: 'Ataque ${_posicao + 1}');

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nome = _nome.text.trim();
    final ocupada = widget.predefinicoes[_posicao];
    return SingleChildScrollView(
      padding: const .fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          const TituloTela('SALVAR ATAQUE'),
          const SizedBox(height: 4),
          const Text('Tropas e formação, para usar de novo com um toque.', style: estiloNota),
          const SizedBox(height: 12),
          for (final (i, p) in widget.predefinicoes.indexed) ...[
            OpcaoEscolha(
              titulo: '${i + 1}. ${p?.nome ?? 'Vazio'}',
              detalhe: switch (p) {
                null => 'livre',
                final p => '${nomeFormacao(p.formacao)} · ${descreverTropas(p.tropas)}',
              },
              selecionada: i == _posicao,
              aoTocar: () => setState(() {
                _posicao = i;
                _nome.text = p?.nome ?? 'Ataque ${i + 1}';
              }),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _nome,
            maxLength: 24,
            decoration: const InputDecoration(labelText: 'Nome'),
            onChanged: (_) => setState(() {}),
          ),
          if (ocupada != null) ...[
            Mensagem(.atencao, 'Atenção: substitui "${ocupada.nome}".'),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: nome.isEmpty ? null : () => Navigator.of(context).pop((_posicao, nome)),
            child: Text('Salvar na posição ${_posicao + 1}'),
          ),
        ],
      ),
    );
  }
}
