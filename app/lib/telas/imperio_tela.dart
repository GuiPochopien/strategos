import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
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
class ImperioPainel extends StatelessWidget {
  const ImperioPainel({
    super.key,
    required this.api,
    required this.estado,
    required this.ultimaAcao,
    required this.abrirAcao,
    required this.recarregar,
    required this.abrirAba,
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
  final ValueChanged<PassoTutorial> receberTutorial;
  final VoidCallback pularTutorial;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final comidaPorTurno = e.producaoPorTurno['comida'] ?? 0;
    final protegido = e.protegidoAte.isAfter(DateTime.now());
    final guia = GuiaControlador.of(context);
    bool guiaAcao(TipoAcao t) => guia?.guiaAcao(t) ?? false;
    return RefreshIndicator(
      onRefresh: () async => recarregar(),
      child: ListView(
        // monta a tela inteira, também o que está fora dela: o guia do tutorial precisa achar o botão do passo
        scrollCacheExtent: telaInteira,
        padding: const .fromLTRB(20, 16, 20, 24),
        children: [
          if (e.tutorial.passos.isNotEmpty && !e.tutorial.concluido) ...[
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
          const _TituloGrade(
            titulo: 'Recursos',
            ajuda: 'Quanto você tem e quanto muda a cada turno gasto. Toque num quadro para saber mais.',
          ),
          Grade(
            colunas: 3,
            filhos: [
              for (final r in recursos)
                Indicador(
                  rotulo: rotuloRecurso(r),
                  valor: inteiro(e.recursos[r] ?? 0),
                  detalhe: '${variacao(e.producaoPorTurno[r] ?? 0)}/turno',
                  detalheNegativo: (e.producaoPorTurno[r] ?? 0) < 0,
                  aoTocar: () => _explicar(context, Quadro.values.byName(r)),
                ),
              Indicador(
                rotulo: 'População',
                valor: inteiro(e.populacao),
                detalhe: 'máx. ${inteiro(e.capacidadePopulacao)}',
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
          const _TituloGrade(titulo: 'Situação', ajuda: 'O terreno de hoje, sua fama e o tamanho da economia.'),
          if (e.clima case final clima?) ...[
            CartaoTerrenoDoDia(clima: clima, inicioRound: e.roundInicio),
            const SizedBox(height: 8),
          ],
          Grade(
            colunas: 2,
            filhos: [
              Indicador(
                rotulo: 'Prestígio',
                valor: inteiro(e.prestigio),
                aoTocar: () => _explicar(context, Quadro.prestigio),
              ),
              Indicador(
                rotulo: 'Riqueza/turno',
                valor: inteiro(e.riquezaPorTurno),
                aoTocar: () => _explicar(context, Quadro.riqueza),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _PosicaoRanking(api: api, estado: e, abrir: () => abrirAba(.ranking)),
          if (comidaPorTurno < 0) ...[
            const SizedBox(height: 16),
            Aviso(
              titulo: 'Fome à vista',
              texto:
                  'A comida cai ${decimal(-comidaPorTurno)} por turno. Sem comida, a população '
                  'encolhe e a moral cai. Construa fazendas.',
            ),
          ],
          if ((e.producaoPorTurno['ouro'] ?? 0) < 0) ...[
            const SizedBox(height: 16),
            Aviso(
              titulo: 'Ouro em queda',
              texto:
                  'O exército custa ${decimal(-(e.producaoPorTurno['ouro'] ?? 0))} de ouro a mais do que você rende '
                  'por turno. Quando o ouro acabar, ${percentual(e.militar.desercaoPorTurno)} de cada tropa deserta a '
                  'cada turno. Construa mercados ou suba o imposto.',
            ),
          ],
          if (e.desgaste.algumEfeito) ...[
            const SizedBox(height: 16),
            Aviso(titulo: 'Desgaste', texto: _textoDesgaste(e)),
          ],
          if (e.sabotadaAte case final ate?) ...[
            const SizedBox(height: 16),
            Aviso(
              titulo: 'Produção sabotada',
              texto:
                  'Sabotadores inimigos cortaram ${percentual(e.combate.corteSabotagem)} da sua produção '
                  'até ${dataHora(ate)}. Mais espiões dificultam novas sabotagens.',
            ),
          ],
          if (protegido) ...[
            const SizedBox(height: 16),
            Aviso(titulo: 'Proteção de novato', texto: 'Ninguém pode atacar você até ${dataHora(e.protegidoAte)}.'),
          ],
          const SizedBox(height: 16),
          const Text('Ações', style: estiloTitulo),
          const SizedBox(height: 8),
          Grade(
            colunas: 2,
            filhos: [
              AlvoGuia(
                ativo: guiaAcao(.governar),
                texto: 'Toque em Governar: cada turno gasto recolhe a produção do império.',
                child: BotaoAcao(
                  titulo: 'Governar',
                  detalhe: 'Por turno',
                  itens: _itensGovernar(e),
                  destaque: true,
                  aoTocar: () => abrirAcao(.governar),
                ),
              ),
              AlvoGuia(
                ativo: guiaAcao(.explorar),
                texto: 'Toque em Explorar para ganhar uma província nova.',
                child: BotaoAcao(
                  titulo: 'Explorar',
                  detalhe: '+1 província',
                  itens: [
                    '${inteiro((e.custoExplorar['ouro'] ?? 0).ceil())} ouro',
                    '${inteiro(e.custoExplorar['turnos'] ?? 0)} turnos',
                  ],
                  aoTocar: () => abrirAcao(.explorar),
                ),
              ),
              AlvoGuia(
                ativo: guiaAcao(.construir),
                texto: 'Toque em Construir.',
                child: BotaoAcao(
                  titulo: 'Construir',
                  detalhe: 'Províncias livres',
                  itens: [inteiro(e.provinciasLivres)],
                  aoTocar: () => abrirAcao(.construir),
                ),
              ),
              BotaoAcao(
                titulo: 'Exército',
                detalhe: 'Soldados',
                itens: ['${inteiro(e.soldados)} / ${inteiro(e.militar.limiteExercito)}'],
                aoTocar: () => abrirAba(.exercito),
              ),
              BotaoAcao(titulo: 'Atacar', detalhe: 'Alvos e relatórios', aoTocar: () => abrirAba(.atacar)),
              BotaoAcao(
                titulo: 'Reforçar muralha',
                detalhe: e.muralha >= e.militar.muralhaMaximo ? 'Nível ${e.muralha} (máximo)' : 'Nível ${e.muralha}',
                itens: [
                  if (e.muralha < e.militar.muralhaMaximo)
                    '${inteiro((e.militar.custoMuralha['pedra'] ?? 0).ceil())} pedra',
                ],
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
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Próxima construção: ${inteiro((e.custoConstruir['ouro'] ?? 0).ceil())} ouro, '
            '${inteiro((e.custoConstruir['pedra'] ?? 0).ceil())} pedra, '
            '${inteiro(e.custoConstruir['turnos'] ?? 0)} ${(e.custoConstruir['turnos'] ?? 0) == 1 ? 'turno' : 'turnos'}.',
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

  /// "+42 ouro", "+30 comida", … (produção líquida de um turno gasto).
  static List<String> _itensGovernar(EstadoImperio e) => [
    for (final r in recursos)
      if ((e.producaoPorTurno[r] ?? 0).truncate() != 0)
        '${variacao(e.producaoPorTurno[r]!, casas: 0)} ${rotuloRecurso(r).toLowerCase()}',
  ];

  /// "Na virada do dia, em 6h12: prestígio 412 → 399; muralha 9 → 8; moral −1 (sem ação militar)."
  static String _textoDesgaste(EstadoImperio e) {
    final d = e.desgaste;
    final partes = [
      if (d.prestigio != 0) 'prestígio ${inteiro(e.prestigio)} → ${inteiro(e.prestigio + d.prestigio)}',
      if (d.muralha != 0) 'muralha ${e.muralha} → ${e.muralha + d.muralha}',
      if (d.moral != 0) 'moral ${variacao(d.moral, casas: 0)} (sem ação militar: faça um exercício)',
    ];
    return 'Na virada do dia, em ${duracao(Duration(milliseconds: d.msAteVirada))}: ${partes.join('; ')}.';
  }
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

/// Domínio (posição) e Estratego (ELO), como no protótipo; tocar abre a aba Ranking.
class _PosicaoRanking extends StatefulWidget {
  const _PosicaoRanking({required this.api, required this.estado, required this.abrir});

  final JogoApi api;
  final EstadoImperio estado;
  final VoidCallback abrir;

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
        return InkWell(
          onTap: widget.abrir,
          borderRadius: .circular(8),
          child: Grade(
            colunas: 2,
            filhos: [
              Indicador(rotulo: 'Domínio', valor: posicao == null ? '—' : '$posicaoº lugar', texto: true),
              Indicador(rotulo: 'Estratego', valor: inteiro(widget.estado.elo.round())),
            ],
          ),
        );
      },
    );
  }
}
