import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'ranking_tela.dart';
import 'terreno_do_dia.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'explicacoes.dart';
import 'noticias_tela.dart';
import 'painel_acao.dart';
import 'tutorial_cartao.dart';
import 'guia.dart';

/// Aba Império do protótipo: recursos, indicadores, ações e construções.
/// Todos os números vêm do servidor; o app só os exibe.
/// O cartão do tutorial no Império. Desligado (decisão 47: o tutorial será repensado); os testes antigos o ligam.
bool mostrarCartaoTutorial = false;

class ImperioPainel extends StatelessWidget {
  const ImperioPainel({
    super.key,
    required this.api,
    required this.estado,
    required this.ultimaAcao,
    required this.abrirAcao,
    required this.recarregar,
    required this.abrirAba,
    required this.abrirRanking,
    required this.receberTutorial,
    required this.pularTutorial,
  });

  final JogoApi api;
  final EstadoImperio estado;

  /// Resultado da última ação, na linha abaixo dos botões (como no protótipo).
  /// Mensagem "Feito" da última ação, se houver.
  final String? ultimaAcao;
  final void Function(TipoAcao tipo) abrirAcao;
  final VoidCallback recarregar;
  final ValueChanged<Aba> abrirAba;

  /// Abre a aba Ranking já na lista pedida (o quadro Domínio abre o Domínio, o Estratego abre o Estratego).
  final ValueChanged<TipoRanking> abrirRanking;
  final ValueChanged<PassoTutorial> receberTutorial;
  final VoidCallback pularTutorial;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final comidaPorTurno = e.producaoPorTurno['comida'] ?? 0;
    final guia = GuiaControlador.of(context);
    bool guiaAcao(TipoAcao t) => guia?.guiaAcao(t) ?? false;
    return RefreshIndicator(
      onRefresh: () async => recarregar(),
      child: ListView(
        // monta a tela inteira, também o que está fora dela: o guia do tutorial precisa achar o botão do passo
        scrollCacheExtent: telaInteira,
        padding: const .fromLTRB(20, 16, 20, 24),
        children: [
          // tutorial fora do app (decisão 47): nem o cartão aparece, também nos rounds antigos que ainda o têm
          if (mostrarCartaoTutorial && e.tutorial.passos.isNotEmpty && !e.tutorial.concluido) ...[
            TutorialCartao(
              tutorial: e.tutorial,
              receber: receberTutorial,
              pular: pularTutorial,
              guiaReceber: guia?.aReceber ?? false,
              guiaOculto: guia?.oculto ?? false,
              mostrarGuia: guia == null ? null : () => guia.oculto = false,
            ),
            const SizedBox(height: 12),
          ],
          _TituloGrade(
            titulo: 'Recursos',
            ajuda: e.relogio
                ? 'Quanto você tem e quanto produz por hora.'
                : 'Quanto você tem e quanto muda a cada turno gasto. Toque num quadro para saber mais.',
          ),
          Grade(
            colunas: 3,
            filhos: [
              for (final r in recursos)
                Indicador(
                  rotulo: rotuloRecurso(r),
                  valor: qtd(e.recursos[r] ?? 0),
                  detalhe: '${variacaoQtd(e.porHora(e.producaoPorTurno[r] ?? 0))}${e.sufixoProducao}',
                  detalheNegativo: (e.producaoPorTurno[r] ?? 0) < 0,
                  aoTocar: () => _explicar(context, Quadro.values.byName(r)),
                ),
              Indicador(
                rotulo: 'População',
                valor: qtd(e.populacao),
                detalhe: 'máx. ${qtd(e.capacidadePopulacao)}',
                aoTocar: () => _explicar(context, Quadro.populacao),
              ),
              Indicador(
                rotulo: 'Moral',
                valor: inteiro(e.moral),
                sufixo: '/${inteiro(e.moralMaximo)}',
                aoTocar: () => _explicar(context, Quadro.moral),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _TituloGrade(titulo: 'Situação', ajuda: 'O terreno de hoje, o imposto, sua fama e o PIB.'),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: .stretch,
              children: [
                if (e.clima case final clima?) ...[
                  Expanded(
                    child: CartaoTerreno(clima: clima, inicioRound: e.roundInicio),
                  ),
                  const SizedBox(width: 8),
                ],
                if (e.imposto case final imposto?)
                  Expanded(
                    child: CartaoImposto(
                      imposto: imposto,
                      ajustar: imposto.ajustavel
                          ? () async {
                              if (!GuiaControlador.permite(context, 'imposto')) return;
                              if (await mostrarImposto(context, api: api, imposto: imposto, estado: e)) recarregar();
                            }
                          : null,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Grade(
            colunas: 2,
            filhos: [
              Indicador(
                rotulo: 'Prestígio',
                valor: inteiro(e.prestigio),
                aoTocar: () => _explicar(context, Quadro.prestigio),
              ),
              Indicador(
                rotulo: 'PIB${e.sufixoProducao}',
                valor: qtd(e.porHora(e.riquezaPorTurno)),
                aoTocar: () => _explicar(context, Quadro.riqueza),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _PosicaoRanking(api: api, estado: e, abrir: abrirRanking),
          // quem trabalha: um quadro só, com o aviso quando falta gente (decisão do dono)
          if (e.economia case final ec?) ...[
            const SizedBox(height: 12),
            _QuadroTrabalho(estado: e, trabalho: ec.trabalho),
          ],
          // economia pelo relógio: avisa quando um recurso vai acabar e quando o armazém já encheu
          if (e.economia case final ec?)
            for (final a
                in ec.avisos
                    .where((a) => (a.acaba && a.falta < _avisoAcaba) || (!a.acaba && a.msAte <= 0))
                    .take(3)) ...[
              const SizedBox(height: 12),
              Aviso(
                titulo: a.acaba ? '${rotuloRecurso(a.recurso)} acabando' : 'Armazém cheio',
                texto: textoAvisoRecurso(a).replaceFirst('Atenção: ', ''),
              ),
            ],
          if (comidaPorTurno < 0 && !e.relogio) ...[
            const SizedBox(height: 16),
            Aviso(
              titulo: 'Fome à vista',
              texto:
                  'A comida cai ${qtd(-comidaPorTurno)} por turno. Sem comida, a população '
                  'encolhe e a moral cai. Construa fazendas.',
            ),
          ],
          if ((e.producaoPorTurno['ouro'] ?? 0) < 0 && !e.relogio) ...[
            const SizedBox(height: 16),
            Aviso(
              titulo: 'Ouro em queda',
              texto:
                  'O exército custa ${qtd(-(e.producaoPorTurno['ouro'] ?? 0))} de ouro a mais do que você rende '
                  'por turno. Quando o ouro acabar, ${percentual(e.militar.desercaoPorTurno)} de cada tropa deserta a '
                  'cada turno. Construa mercados ou suba o imposto.',
            ),
          ],
          if (e.desgaste.algumEfeito) ...[const SizedBox(height: 16), _AvisoDesgaste(desgaste: e.desgaste)],
          if (e.sabotadaAte case final ate?) ...[
            const SizedBox(height: 16),
            Aviso(
              titulo: 'Produção sabotada',
              texto:
                  'Sabotadores inimigos cortaram ${percentual(e.combate.corteSabotagem)} da sua produção '
                  'até ${dataHora(ate)}. Mais espiões dificultam novas sabotagens.',
            ),
          ],
          const SizedBox(height: 16),
          const Text('Ações', style: estiloTitulo),
          const SizedBox(height: 8),
          Grade(
            colunas: 2,
            filhos: [
              // a economia pelo relógio produz sozinha: Governar só existe nos rounds antigos
              if (!e.relogio)
                AlvoGuia(
                  ativo: guiaAcao(.governar),
                  texto: 'Toque em Governar: cada turno gasto recolhe a produção do império.',
                  child: BotaoAcao(titulo: 'Governar', destaque: true, aoTocar: () => abrirAcao(.governar)),
                ),
              AlvoGuia(
                ativo: guiaAcao(.explorar),
                texto: 'Toque em Explorar para ganhar uma província nova.',
                child: BotaoAcao(titulo: 'Explorar', aoTocar: () => abrirAcao(.explorar)),
              ),
              AlvoGuia(
                ativo: guiaAcao(.construir),
                texto: 'Toque em Construir.',
                child: BotaoAcao(titulo: 'Construir', aoTocar: () => abrirAcao(.construir)),
              ),
              // sem construções o botão fica apagado, com o motivo, em vez de abrir e avisar (checklist do reteste)
              if (e.relogio)
                e.tiposConstrucao.any((t) => (e.construcoes[t] ?? 0) > 0)
                    ? BotaoAcao(titulo: 'Demolir', aoTocar: () => abrirAcao(.demolir))
                    : const BotaoAcao(titulo: 'Demolir', detalhe: 'Nada para demolir'),
              BotaoAcao(titulo: 'Exército', aoTocar: () => abrirAba(.exercito)),
              BotaoAcao(titulo: 'Atacar', aoTocar: () => abrirAba(.atacar)),
              BotaoAcao(
                titulo: 'Reforçar muralha',
                detalhe: e.muralha >= e.militar.muralhaMaximo ? 'Nível máximo' : null,
                aoTocar: e.muralha >= e.militar.muralhaMaximo ? null : () => abrirAcao(.reforcarMuralha),
              ),
            ],
          ),
          const SizedBox(height: 8),
          UltimaAcao(ultimaAcao),
          const SizedBox(height: 16),
          const Text('Construções', style: estiloTitulo),
          const SizedBox(height: 8),
          Grade(
            colunas: 3,
            filhos: [
              for (final t in e.tiposConstrucao)
                Indicador(rotulo: rotuloRecurso(t), valor: inteiro(e.construcoes[t] ?? 0)),
              // decisão 50: onde ainda dá para construir
              Indicador(rotulo: 'Províncias livres', valor: inteiro(e.provinciasLivres)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            e.relogio
                // economia pelo relógio: cada tipo tem o seu custo e a sua manutenção (decisão 39)
                ? 'Cada tipo tem o seu custo e gasta um pouco por turno. Cada construção nova deixa a próxima '
                      'mais cara; demolir devolve ${percentual(e.economia!.demolirDevolve)} do custo.'
                // todas as construções custam o mesmo, e cada uma que o império já tem encarece a próxima (decisão 22)
                : 'Todas custam o mesmo: agora ${qtd(e.custoConstruir['ouro'] ?? 0)} ouro, '
                      '${qtd(e.custoConstruir['pedra'] ?? 0)} pedra e '
                      '${textoTurnos((e.custoConstruir['turnos'] ?? 0).toInt())}. Cada construção nova deixa a próxima '
                      'mais cara.',
            style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
          ),
          const SizedBox(height: 16),
          NoticiasResumo(api: api, estado: e),
        ],
      ),
    );
  }

  void _explicar(BuildContext context, Quadro q) =>
      mostrarExplicacao(context, q, estado, api: api, aoMudarImposto: recarregar);
}

/// Título de uma grade de quadros com uma linha de ajuda.
class _TituloGrade extends StatelessWidget {
  const _TituloGrade({required this.titulo, required this.ajuda});

  final String titulo;
  final String ajuda;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .only(bottom: 8),
    child: Column(
      crossAxisAlignment: .start,
      children: [
        Text(titulo, style: estiloTitulo),
        Text(ajuda, style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
      ],
    ),
  );
}

/// Domínio (posição) e Estratego (ELO), como no protótipo; tocar abre a aba Ranking na lista do quadro tocado.
class _PosicaoRanking extends StatefulWidget {
  const _PosicaoRanking({required this.api, required this.estado, required this.abrir});

  final JogoApi api;
  final EstadoImperio estado;
  final ValueChanged<TipoRanking> abrir;

  @override
  State<_PosicaoRanking> createState() => _PosicaoRankingState();
}

class _PosicaoRankingState extends State<_PosicaoRanking> {
  late Future<Ranking> _ranking = widget.api.ranking();

  @override
  void didUpdateWidget(_PosicaoRanking antigo) {
    super.didUpdateWidget(antigo);
    if (!identical(antigo.estado, widget.estado)) _ranking = widget.api.ranking();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Ranking>(
      future: _ranking,
      builder: (context, snap) {
        final posicao = snap.data?.dominio.voce?.posicao;
        return Grade(
          colunas: 2,
          filhos: [
            Indicador(
              rotulo: 'Domínio',
              valor: posicao == null ? '—' : '$posicaoº lugar',
              texto: true,
              aoTocar: () => widget.abrir(.dominio),
            ),
            Indicador(
              rotulo: 'Estratego',
              valor: inteiro(widget.estado.elo.round()),
              aoTocar: () => widget.abrir(.estratego),
            ),
          ],
        );
      },
    );
  }
}

/// Aviso do desgaste: o tempo até a virada no título ("Desgaste · em 3 h", contando para baixo) e o que vai
/// cair, uma linha por efeito ("Prestígio −1"; arredondado para baixo, como todo número do jogo).
class _AvisoDesgaste extends StatefulWidget {
  const _AvisoDesgaste({required this.desgaste});

  final ProximoDesgaste desgaste;

  @override
  State<_AvisoDesgaste> createState() => _AvisoDesgasteState();
}

class _AvisoDesgasteState extends State<_AvisoDesgaste> {
  late final Timer _relogio;

  @override
  void initState() {
    super.initState();
    _relogio = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _relogio.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.desgaste;
    final falta = d.viraEm.difference(DateTime.now());
    final quando = falta.inHours >= 1 ? 'em ${falta.inHours} h' : 'em menos de 1 h';
    return Aviso(
      titulo: 'Desgaste · $quando',
      linhas: [
        if (d.prestigio != 0) 'Prestígio ${variacao(d.prestigio)}',
        if (d.muralha != 0) 'Muralha ${variacao(d.muralha)}',
        if (d.moral != 0) 'Moral ${variacao(d.moral)}',
      ],
    );
  }
}

/// Aviso de recurso acabando só quando falta pouco (checklist do reteste: menos de 4 horas).
const _avisoAcaba = Duration(hours: 4);

/// População e trabalho num quadro só: quantos trabalham, quantos estão no exército, quantos sobram e, se faltar
/// gente para as construções, quanto elas produzem.
class _QuadroTrabalho extends StatelessWidget {
  const _QuadroTrabalho({required this.estado, required this.trabalho});

  final EstadoImperio estado;
  final Trabalho trabalho;

  @override
  Widget build(BuildContext context) {
    final livres = (estado.populacao - trabalho.soldados - trabalho.trabalhadores).clamp(0, double.infinity);
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        const _TituloGrade(
          titulo: 'População',
          ajuda: 'Cada construção precisa de gente trabalhando. Soldados não trabalham.',
        ),
        CaixaLinhas(
          linhas: [
            ('Pessoas', qtd(estado.populacao)),
            ('Trabalhando nas construções', qtd(trabalho.trabalhadores)),
            ('No exército', qtd(trabalho.soldados)),
            ('Sem trabalho', qtd(livres)),
          ],
        ),
        if (trabalho.vagasSemGente > 0) ...[
          const SizedBox(height: 8),
          Mensagem(
            .falta,
            'Faltam ${qtd(trabalho.vagasSemGente)} trabalhadores: as construções produzem '
            '${percentual(trabalho.fracao)}. Construa casas para a população crescer.',
          ),
        ],
      ],
    );
  }
}
