import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'atacar_tela.dart';
import 'combate_textos.dart';
import 'ausencia_folha.dart';
import 'encerramento_tela.dart';
import 'estratagemas_secao.dart';
import 'exercito_tela.dart';
import 'explicacoes.dart';
import 'folhas_combate.dart';
import 'imperio_tela.dart';
import 'painel_acao.dart';
import 'predefinicoes.dart';
import 'treino_folha.dart';
import 'alianca_tela.dart';
import 'ranking_tela.dart';
import 'relatorio_tela.dart';
import 'tutorial_cartao.dart';
import 'tutorial_conclusao.dart';
import 'tutorial_rolagem.dart';
import 'guia.dart';
import 'velho_general.dart';

/// Casca do jogo depois de entrar no round: carrega o estado do servidor e mostra
/// cabeçalho (brasão, nome, turnos) + aba escolhida + barra de navegação.
class JogoTela extends StatefulWidget {
  const JogoTela({super.key, required this.api, required this.sair});

  final JogoApi api;
  final Future<void> Function() sair;

  @override
  State<JogoTela> createState() => _JogoTelaState();
}

class _JogoTelaState extends State<JogoTela> {
  late Future<EstadoImperio> _estado = widget.api.estado();

  /// Última leitura que chegou: continua na tela enquanto a próxima carrega.
  EstadoImperio? _ultimo;
  Aba _aba = .imperio;

  /// Resultado da última ação, mostrado abaixo dos botões de ação.
  /// Mensagem "Feito" da última ação confirmada (some ao trocar de tela).
  String? _ultimaAcao;

  @override
  void initState() {
    super.initState();
    _verAusencia();
  }

  /// Uma vez ao abrir o jogo: se algo aconteceu desde a última ação, mostra o resumo.
  Future<void> _verAusencia() async {
    final Ausencia a;
    try {
      a = await widget.api.ausencia();
      await _estado;
    } on Object {
      return; // sem relatório, o jogo segue normal
    }
    if (!mounted || !a.temNovidade) return;
    await mostrarAusencia(
      context,
      a,
      abrirRelatorios: () =>
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RelatoriosTela(api: widget.api))),
    );
  }

  void _recarregar() {
    setState(() {
      _estado = widget.api.estado();
    });
  }

  /// " e gasta 2 ouro por turno" (manutenção de uma obra), ou nada.
  String _gasto(Map<String, double>? gasto) {
    final itens = [
      for (final MapEntry(:key, :value) in (gasto ?? const <String, double>{}).entries)
        if (value > 0) '${qtd(value)} $key',
    ];
    return itens.isEmpty ? '' : ' e gasta ${itens.join(' e ')} por turno';
  }

  /// Abre a folha da ação com as opções e os custos que o servidor mandou no estado.
  Future<void> _abrirAcao(TipoAcao tipo, {String? opcao}) async {
    final acao = switch (tipo) {
      .governar => 'governar',
      .construir => 'construir',
      .demolir => 'demolir',
      .explorar => 'explorar',
      .treinar => 'treinar',
      .dispensar => 'dispensar',
      .reforcarMuralha => 'reforcar_muralha',
      .exercicio => 'exercicio',
    };
    if (!GuiaControlador.permite(context, acao, tipo: opcao)) return;
    final e = _ultimo!;
    final m = e.militar;
    // no tutorial, a folha já abre com o que o passo pede
    final guia = GuiaControlador.of(context);
    final guiado = guia != null && guia.guiaAcao(tipo);
    final requisito = guiado ? guia.requisito : null;
    if (requisito case RequisitoConstruir(:final construcoes) when opcao == null) {
      // a construção pedida que o império tem menos (num passo de duas, uma de cada vez)
      opcao = (construcoes.toList()..sort((a, b) => (e.construcoes[a] ?? 0).compareTo(e.construcoes[b] ?? 0))).first;
    }
    final resumo = await mostrarPainelAcao(
      context,
      api: widget.api,
      tipo: tipo,
      recursos: e.recursos,
      turnos: e.turnos,
      saldoAgora: e.relogio ? e.producaoPorTurno : null,
      msPorTurno: e.economia?.msPorTurno,
      opcoes: switch (tipo) {
        .construir => e.tiposConstrucao,
        .treinar => m.tiposTropa,
        // só o que o império tem
        .demolir => [
          for (final t in e.tiposConstrucao)
            if ((e.construcoes[t] ?? 0) > 0) t,
        ],
        .dispensar => [
          for (final t in m.tiposTropa)
            if ((e.tropas[t] ?? 0) > 0) t,
        ],
        _ => const [],
      },
      opcaoInicial: opcao,
      quantidadeInicial: switch (requisito) {
        RequisitoGovernarLote(:final n) => n,
        _ => 1,
      },
      detalhe: switch (tipo) {
        .construir when e.economia != null => (c) => _frase(
          '${oQueConstrucaoFaz(c)}. Custa ${listaCusto(e.economia!.obras[c]?.custo ?? const {}, separador: ', ')}'
          '${_gasto(e.economia!.obras[c]?.gasto)}',
        ),
        .construir => (c) => _frase(oQueConstrucaoFaz(c)),
        .demolir =>
          (c) =>
              'Você tem ${e.construcoes[c] ?? 0}. Cada uma devolve '
              '${listaCusto(e.economia?.obras[c]?.devolve ?? const {}, separador: ', ')} e libera a província.',
        .dispensar => (t) => 'Você tem ${e.tropas[t] ?? 0}. Saem na hora, sem custo, e param de gastar manutenção.',
        .treinar => (t) => '${listaCusto(m.custoTreino[t] ?? const {})} por unidade',
        .reforcarMuralha => (_) => 'Nível ${e.muralha} de ${m.muralhaMaximo}',
        .exercicio => (_) => '${variacao(m.moralExercicio, casas: 0)} moral · restam ${m.exerciciosRestantesHoje} hoje',
        _ => null,
      },
    );
    if (resumo == null || !mounted) return;
    _depoisDaAcao(resumo);
  }

  /// Folha "Treinar tropas". No tutorial, já vem com uma unidade da tropa que o passo sugere.
  Future<void> _treinar() async {
    if (!GuiaControlador.permite(context, 'treinar')) return;
    final e = _ultimo!;
    final guiado = GuiaControlador.of(context)?.guiaAcao(.treinar) ?? false;
    final sugerida = guiado ? tipoDoTutorial(e) : null;
    final resumo = await mostrarFolhaTreino(context, api: widget.api, estado: e, inicial: {?sugerida: 1});
    if (resumo == null || !mounted) return;
    _depoisDaAcao(resumo);
  }

  /// Exercício militar: um por dia, feito com um toque (sem folha de quantidade).
  Future<void> _fazerExercicio() async {
    if (!GuiaControlador.permite(context, 'exercicio')) return;
    final m = _ultimo!.militar;
    try {
      final r = await widget.api.acao(const Exercicio(1));
      if (!mounted) return;
      switch (r) {
        case AcaoAceita():
          _depoisDaAcao('Feito: exercício militar, ${variacao(m.moralExercicio, casas: 0)} moral.');
        case AcaoRecusada(:final motivo, :final mensagem):
          _avisar(textoRecusa(motivo, mensagem, recursos: _ultimo!.recursos, turnos: _ultimo!.turnos).$2);
      }
    } on ErroJogo catch (erro) {
      if (mounted) _avisar(erro.mensagem);
    }
  }

  void _depoisDaAcao(String resumo) {
    setState(() => _ultimaAcao = resumo);
    _recarregar();
  }

  void _avisar(String texto) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(texto)));

  /// Troca a defesa em uso com um toque (não custa nada).
  Future<void> _escolherDefesa(int? posicao) async {
    final e = _ultimo!;
    if (posicao == e.defesaAtiva || !GuiaControlador.permite(context, 'formacao_defesa')) return;
    try {
      final r = await widget.api.acaoCombate(EscolherDefesa(posicao));
      if (!mounted) return;
      switch (r) {
        case CombateAceito():
          final nome = switch (posicao) {
            null => 'todas as tropas',
            defesaDaCivilizacao => nomeFormacao(e.formacaoCivilizacao.defesa),
            final i => e.defesasSalvas[i]?.nome ?? 'a defesa escolhida',
          };
          _depoisDaAcao('Feito: agora defende com $nome.');
        case CombateRecusado(:final motivo, :final mensagem):
          _avisar(textoRecusa(motivo, mensagem).$2);
      }
    } on ErroJogo catch (erro) {
      if (mounted) _avisar(erro.mensagem);
    }
  }

  Future<void> _editarPredefinicao({required bool defesa, required int posicao}) async {
    if (!GuiaControlador.permite(context, 'predefinicao')) return;
    final resumo = await editarPredefinicao(
      context,
      api: widget.api,
      estado: _ultimo!,
      defesa: defesa,
      posicao: posicao,
    );
    if (resumo == null || !mounted) return;
    _depoisDaAcao(resumo);
  }

  /// A defesa pedida na aba Atacar: escolhe uma pronta ou abre a montagem.
  Future<void> _defesaPeloAtacar() async {
    final pedido = await pedirDefesa(context, estado: _ultimo!);
    if (pedido == null || !mounted) return;
    if (pedido.montar) {
      await _editarPredefinicao(defesa: true, posicao: pedido.posicao ?? 0);
    } else {
      await _escolherDefesa(pedido.posicao);
    }
  }

  Future<void> _pedirTregua() async {
    if (!GuiaControlador.permite(context, 'tregua')) return;
    final r = await confirmarCombate(
      context,
      api: widget.api,
      pedido: const IniciarTregua(),
      titulo: 'Pedir trégua',
      explicacao: 'Ninguém ataca você enquanto durar. Atacar, espionar ou sabotar encerra a trégua.',
      estado: _ultimo,
    );
    if (r == null || !mounted) return;
    _depoisDaAcao(
      'Feito: trégua${r.treguaAte == null ? '' : ' até ${dataHora(r.treguaAte!)}'}, '
      'por ${listaRecursos(r.custo, qtd)}.',
    );
  }

  /// Parecer fraco (decisão 42): por algumas horas, os espiões inimigos veem metade da sua força.
  Future<void> _parecerFraco() async {
    if (!GuiaControlador.permite(context, 'parecer_fraco')) return;
    final r = await confirmarCombate(
      context,
      api: widget.api,
      pedido: const ParecerFraco(),
      titulo: 'Parecer fraco',
      explicacao:
          'Por algumas horas, quem espionar você vê metade da sua força e pode atacar achando que vai ganhar. '
          'Espiões muito bons percebem o truque. A batalha usa a sua força de verdade.',
      estado: _ultimo,
    );
    if (r == null || !mounted) return;
    _depoisDaAcao('Feito: você parece fraco${r.fracoAte == null ? '' : ' até ${dataHora(r.fracoAte!)}'}.');
  }

  Future<void> _tutorial(PedidoTutorial pedido) async {
    final r = await confirmarTutorial(context, api: widget.api, pedido: pedido);
    if (r == null || !mounted) return;
    // a tela de conclusão aparece quando o estado novo chegar (_verPassosRecebidos)
    if (pedido is PularTutorial) _pulou = r.recompensa;
    _recarregar();
  }

  bool _encerramentoVisto = false;

  bool _acabou(EstadoImperio e) => !DateTime.now().isBefore(e.roundFim);

  /// O round acabou: o resultado abre sozinho uma vez por abertura do app (depois, pela faixa no topo).
  void _verEncerramento(EstadoImperio e) {
    if (_encerramentoVisto || !_acabou(e)) return;
    _encerramentoVisto = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _abrirEncerramento());
  }

  Future<void> _abrirEncerramento({bool avisarSeNaoHouver = false}) async {
    final Encerramento? r;
    try {
      r = await widget.api.encerramento();
    } on Object {
      return; // sem resultado, o império continua na tela
    }
    if (!mounted) return;
    if (r == null) {
      if (avisarSeNaoHouver) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nenhum round seu terminou ainda. O resultado aparece no fim do round.')),
        );
      }
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (c) => EncerramentoTela(encerramento: r!, voltar: ('Ver meu império', () => Navigator.of(c).pop())),
      ),
    );
  }

  bool _boasVindasVistas = false;

  /// Boas-vindas do Velho General: uma vez por abertura do app, enquanto o império não recebeu nenhum
  /// passo do tutorial obrigatório (logo depois de fundar). Pular nelas abre a folha "Pular o tutorial".
  void _verBoasVindas(EstadoImperio e) {
    final t = e.tutorial;
    if (_boasVindasVistas || !t.obrigatorio || t.passos.isEmpty || t.recebidos > 0) return;
    _boasVindasVistas = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final (_, dias) = e.diaDoRound(DateTime.now());
      final comecar = await mostrarBoasVindas(context, nomeImperio: e.nome, passos: t.passos.length, dias: dias);
      if (!mounted) return;
      if (!comecar) {
        await _tutorial(const PularTutorial());
      } else if (e.relogio) {
        // Pacote B: o tutorial em rolagem (o guia continua apontando o passo quando o jogador volta)
        await _abrirTutorialRolagem();
      }
    });
  }

  /// Tutorial em rolagem (Pacote B): também no menu, como manual.
  Future<void> _abrirTutorialRolagem() async {
    final e = _ultimo;
    if (e == null) return;
    final destino = await Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (c) => TutorialRolagem(
          estado: e,
          ir: (d) => Navigator.of(c).pop(d),
          receberTudo: () => Navigator.of(c).pop(const PularTutorial()),
        ),
      ),
    );
    if (!mounted) return;
    switch (destino) {
      case final PularTutorial p:
        await _tutorial(p);
      case DestinoTutorial.construir:
        await _abrirAcao(.construir);
      case DestinoTutorial.explorar:
        await _abrirAcao(.explorar);
      case DestinoTutorial.demolir:
        await _abrirAcao(.demolir);
      case DestinoTutorial.treinar:
        setState(() => _aba = .exercito);
        await _treinar();
      case DestinoTutorial.defesa:
        setState(() => _aba = .exercito);
      case DestinoTutorial.imposto:
        setState(() => _aba = .imperio);
        await mostrarExplicacao(context, Quadro.ouro, e, api: widget.api, aoMudarImposto: _recarregar);
      case DestinoTutorial.atacar:
        setState(() => _aba = .atacar);
      case DestinoTutorial.alianca:
        setState(() => _aba = .alianca);
      case DestinoTutorial.ranking:
        setState(() => _aba = .ranking);
    }
  }

  /// O jogador pulou o tutorial: o que recebeu ao pular (para a tela "Tutorial pulado").
  RecompensaTutorial? _pulou;

  /// Compara o tutorial antes e depois da leitura: passos recebidos (a recompensa vem sozinha com a
  /// ação) ganham o cartão "Passo concluído"; o último, a tela de conclusão.
  void _verPassosRecebidos(Tutorial antes, Tutorial depois) {
    final novos = passosRecebidos(antes, depois);
    if (novos.isEmpty || antes.passos.isEmpty) return;
    final pulou = _pulou;
    _pulou = null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (depois.concluido) {
        await mostrarTutorialConcluido(
          context,
          pulado: pulou != null,
          recompensa: pulou ?? somarRecompensas(depois.passos.map((p) => p.recompensa)),
        );
      } else {
        await mostrarPassoConcluido(context, tutorial: depois, novos: novos);
      }
    });
  }

  Future<void> _estratagema(EstadoImperio e, PedidoEstratagema pedido) async {
    final acao = pedido is ComprarEstratagemas ? 'comprar_estratagema' : 'estratagema';
    if (!GuiaControlador.permite(context, acao)) return;
    final r = await confirmarEstratagema(context, api: widget.api, estado: e, pedido: pedido);
    if (r == null || !mounted) return;
    _depoisDaAcao(switch (pedido) {
      ComprarEstratagemas(:final n) =>
        'Feito: ${n == 1 ? '1 estratagema comprado' : '$n estratagemas comprados'} por ${r.custoPrestigio.round()} de prestígio.',
      UsarEstratagema(:final tipo) => 'Feito: ${nomeEstratagema(tipo)} em ação.',
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<EstadoImperio>(
      future: _estado,
      builder: (context, snap) {
        if (snap.data case final e?) {
          if (!identical(e, _ultimo)) {
            final guia = GuiaControlador.of(context);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              guia?.aoPular = () => _tutorial(const PularTutorial());
              guia?.atualizar(e.tutorial);
            });
            if (_ultimo case final antes?) _verPassosRecebidos(antes.tutorial, e.tutorial);
            _verBoasVindas(e);
            _verEncerramento(e);
          }
          _ultimo = e;
        }
        final e = _ultimo;
        if (e == null) {
          return Scaffold(
            body: Center(
              child: snap.hasError
                  ? _Erro(mensagem: '${snap.error}', tentar: _recarregar, sair: widget.sair)
                  : const CircularProgressIndicator(),
            ),
          );
        }
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: .stretch,
              children: [
                _Cabecalho(
                  estado: e,
                  aoGanharTurno: _recarregar,
                  atualizar: _recarregar,
                  verResultado: () => _abrirEncerramento(avisarSeNaoHouver: true),
                  abrirTutorial: _abrirTutorialRolagem,
                  sair: widget.sair,
                ),
                if (_acabou(e)) _FaixaFim(abrir: _abrirEncerramento),
                if (snap.hasError)
                  _Erro(mensagem: '${snap.error}', tentar: _recarregar, sair: widget.sair)
                else
                  Expanded(
                    child: switch (_aba) {
                      .imperio => ImperioPainel(
                        api: widget.api,
                        estado: e,
                        ultimaAcao: _ultimaAcao,
                        abrirAcao: _abrirAcao,
                        recarregar: _recarregar,
                        abrirAba: (a) => setState(() => _aba = a),
                        receberTutorial: (p) => _tutorial(ReceberPasso(p.passo)),
                        pularTutorial: () => _tutorial(const PularTutorial()),
                      ),
                      .exercito => ExercitoPainel(
                        estado: e,
                        ultimaAcao: _ultimaAcao,
                        abrirAcao: _abrirAcao,
                        treinar: _treinar,
                        fazerExercicio: _fazerExercicio,
                        escolherDefesa: _escolherDefesa,
                        editarPredefinicao: _editarPredefinicao,
                        comprarEstratagema: () => _estratagema(e, const ComprarEstratagemas(1)),
                        usarEstratagema: (tipo) => _estratagema(e, UsarEstratagema(tipo)),
                        recarregar: _recarregar,
                      ),
                      .atacar => AtacarPainel(
                        api: widget.api,
                        estado: e,
                        ultimaAcao: _ultimaAcao,
                        mudarDefesa: _defesaPeloAtacar,
                        pedirTregua: _pedirTregua,
                        parecerFraco: _parecerFraco,
                        editarAtaque: (i) => _editarPredefinicao(defesa: false, posicao: i),
                        aoMudar: _recarregar,
                      ),
                      .alianca => AliancaPainel(api: widget.api, estado: e, aoMudar: _recarregar),
                      .ranking => RankingPainel(api: widget.api, estado: e),
                    },
                  ),
              ],
            ),
          ),
          bottomNavigationBar: _BarraAbas(
            atual: _aba,
            guiada: GuiaControlador.of(context)?.abaGuiada,
            escolher: (a) => setState(() => _aba = a),
          ),
        );
      },
    );
  }
}

/// Cabeçalho do protótipo: brasão, nome do império, civilização · dia · províncias, e turnos.
class _Cabecalho extends StatelessWidget {
  const _Cabecalho({
    required this.estado,
    required this.aoGanharTurno,
    required this.atualizar,
    required this.verResultado,
    required this.abrirTutorial,
    required this.sair,
  });

  /// Tutorial em rolagem, que fica como manual.
  final VoidCallback abrirTutorial;

  final EstadoImperio estado;
  final VoidCallback aoGanharTurno;
  final VoidCallback atualizar;

  /// Resultado do último round terminado (fim do round).
  final VoidCallback verResultado;
  final Future<void> Function() sair;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    return Container(
      padding: const .fromLTRB(20, 16, 8, 12),
      decoration: const BoxDecoration(
        color: Cores.cartao,
        border: Border(bottom: BorderSide(color: Cores.borda)),
      ),
      child: Row(
        children: [
          Brasao(civilizacao: e.civilizacaoId),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                // o nome inteiro numa linha: se não couber, a letra diminui (pedido do dono)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    // decisão 35: a sigla da aliança vem antes do nome, como nas listas
                    e.alianca == null ? e.nome : '[${e.alianca!.sigla}] ${e.nome}',
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, fontSize: 18, letterSpacing: 0.4),
                  ),
                ),
                Text(
                  '${civilizacaoExibida(e.civilizacao)} · ${inteiro(e.provincias)} províncias · ${e.fimDoRound(DateTime.now())}',
                  style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                ),
              ],
            ),
          ),
          _Turnos(estado: e, aoGanharTurno: aoGanharTurno),
          PopupMenuButton<VoidCallback>(
            tooltip: 'Menu',
            icon: const Icon(Icons.more_vert, color: Cores.textoSuave),
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(value: atualizar, child: const Text('Atualizar')),
              PopupMenuItem(value: abrirTutorial, child: const Text('Tutorial e manual')),
              PopupMenuItem(value: verResultado, child: const Text('Último resultado')),
              PopupMenuItem(value: sair, child: const Text('Sair')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Faixa no topo depois do fim do round: abre o resultado.
class _FaixaFim extends StatelessWidget {
  const _FaixaFim({required this.abrir});

  final VoidCallback abrir;

  @override
  Widget build(BuildContext context) => Material(
    color: Cores.carmim,
    child: InkWell(
      key: const Key('faixa_fim'),
      onTap: abrir,
      child: const Padding(
        padding: .symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.emoji_events, color: Cores.ouroVelho, size: 20),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'O round acabou. Ver o resultado e as medalhas',
                style: TextStyle(color: Cores.textoClaro, fontWeight: .w600),
              ),
            ),
            Icon(Icons.chevron_right, color: Cores.textoClaro),
          ],
        ),
      ),
    ),
  );
}

/// "TURNOS 56/108" e a contagem até o próximo; ao chegar a zero, pede o estado de novo.
class _Turnos extends StatefulWidget {
  const _Turnos({required this.estado, required this.aoGanharTurno});

  final EstadoImperio estado;
  final VoidCallback aoGanharTurno;

  @override
  State<_Turnos> createState() => _TurnosState();
}

class _TurnosState extends State<_Turnos> {
  Timer? _timer;
  DateTime? _proximo;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  @override
  void didUpdateWidget(_Turnos antigo) {
    super.didUpdateWidget(antigo);
    if (!identical(antigo.estado, widget.estado)) _iniciar();
  }

  void _iniciar() {
    _timer?.cancel();
    final ms = widget.estado.msAteProximoTurno;
    _proximo = ms == null ? null : DateTime.now().add(Duration(milliseconds: ms));
    if (_proximo == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (DateTime.now().isAfter(_proximo!)) {
        _timer?.cancel();
        widget.aoGanharTurno();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.estado;
    final proximo = _proximo;
    return Semantics(
      button: true,
      label: e.energia == null ? 'Saber mais sobre os turnos' : 'Saber mais sobre a energia',
      child: InkWell(
        onTap: () => mostrarExplicacao(context, Quadro.turnos, e),
        borderRadius: .circular(6),
        child: Padding(padding: const .symmetric(horizontal: 6, vertical: 2), child: _conteudo(e, proximo)),
      ),
    );
  }

  Widget _conteudo(EstadoImperio e, DateTime? proximo) {
    if (e.energia case final en?) return _energia(e, en);
    return Column(
      crossAxisAlignment: .end,
      children: [
        const Row(
          mainAxisSize: .min,
          children: [
            Text('TURNOS', style: TextStyle(fontSize: 11, color: Cores.textoSuave, letterSpacing: 0.7)),
            SizedBox(width: 3),
            Icon(Icons.info_outline, size: 12, color: Cores.textoSuave),
          ],
        ),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${e.turnos}'),
              TextSpan(
                text: '/${e.turnosMaximo}',
                style: const TextStyle(fontWeight: .w500, fontSize: 12, color: Cores.textoSuave),
              ),
            ],
          ),
          style: estiloNumero.copyWith(fontSize: 18),
        ),
        Text(
          proximo == null ? 'no máximo' : '+1 em ${duracao(proximo.difference(DateTime.now()))}',
          style: const TextStyle(fontSize: 11, color: Cores.textoSuave, fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}

extension on _TurnosState {
  /// Energia (decisão 40): o valor, uma barra e quando enche ("cheia em 2h10").
  Widget _energia(EstadoImperio e, Energia en) {
    final falta = en.maximo - e.turnos;
    final cheiaEm = falta <= 0 ? null : Duration(minutes: (falta / en.porHora * 60).ceil());
    return SizedBox(
      width: 96,
      child: Column(
        crossAxisAlignment: .end,
        children: [
          // a letra diminui se não couber (fontes maiores no celular)
          const FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: .min,
              children: [
                Text('ENERGIA', style: TextStyle(fontSize: 11, color: Cores.textoSuave, letterSpacing: 0.7)),
                SizedBox(width: 3),
                Icon(Icons.info_outline, size: 12, color: Cores.textoSuave),
              ],
            ),
          ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${e.turnos}'),
                TextSpan(
                  text: '/${en.maximo}',
                  style: const TextStyle(fontWeight: .w500, fontSize: 12, color: Cores.textoSuave),
                ),
              ],
            ),
            style: estiloNumero.copyWith(fontSize: 18),
          ),
          const SizedBox(height: 2),
          ClipRRect(
            borderRadius: .circular(3),
            child: LinearProgressIndicator(
              value: (e.turnos / en.maximo).clamp(0, 1).toDouble(),
              minHeight: 5,
              color: Cores.carmim,
              backgroundColor: Cores.borda,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            cheiaEm == null ? 'cheia' : 'cheia em ${duracao(cheiaEm)}',
            style: const TextStyle(fontSize: 11, color: Cores.textoSuave, fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}

class _BarraAbas extends StatelessWidget {
  const _BarraAbas({required this.atual, required this.guiada, required this.escolher});

  final Aba atual;

  /// Aba para onde o guia do tutorial leva (destacada se não for a atual).
  final Aba? guiada;
  final ValueChanged<Aba> escolher;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Cores.cartao,
        border: Border(top: BorderSide(color: Cores.borda)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final a in Aba.values)
              Expanded(
                child: AlvoGuia(
                  ativo: a == guiada && a != atual,
                  texto: a == Aba.imperio ? 'Toque em Império para receber a recompensa.' : 'Toque em ${a.rotulo}.',
                  raio: 0,
                  child: Semantics(
                    selected: a == atual,
                    button: true,
                    child: InkWell(
                      onTap: () => escolher(a),
                      child: Container(
                        padding: const .symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: a == atual ? Cores.carmim : Colors.transparent, width: 2),
                          ),
                        ),
                        child: Text(
                          a.rotulo,
                          textAlign: .center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: a == atual ? .w700 : .w500,
                            color: a == atual ? Cores.carmim : Cores.textoMedio,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Erro extends StatelessWidget {
  const _Erro({required this.mensagem, required this.tentar, required this.sair});

  final String mensagem;
  final VoidCallback tentar;
  final Future<void> Function() sair;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const .all(24),
      child: Column(
        mainAxisSize: .min,
        children: [
          Text(mensagem, textAlign: .center),
          const SizedBox(height: 16),
          FilledButton(onPressed: tentar, child: const Text('Tentar de novo')),
          TextButton(onPressed: sair, child: const Text('Sair')),
        ],
      ),
    );
  }
}

String _frase(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
