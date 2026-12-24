import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'estratagemas_secao.dart';
import 'painel_acao.dart';
import 'guia.dart';
import 'marchas_secao.dart';

/// Aba Exército do protótipo: tropas atuais com a parte de cada tipo no exército,
/// botão de treinar por tipo, o exercício militar e a formação de defesa.
class ExercitoPainel extends StatelessWidget {
  const ExercitoPainel({
    super.key,
    required this.estado,
    required this.ultimaAcao,
    required this.abrirAcao,
    required this.mudarFormacaoDefesa,
    required this.comprarEstratagema,
    required this.usarEstratagema,
    this.recarregar,
  });

  final EstadoImperio estado;

  /// Mensagem "Feito" da última ação, se houver.
  final String? ultimaAcao;
  final void Function(TipoAcao tipo, {String? opcao}) abrirAcao;
  final VoidCallback comprarEstratagema;
  final void Function(String tipo) usarEstratagema;
  final VoidCallback mudarFormacaoDefesa;

  /// Pede o estado de novo ao servidor (quando um exército em marcha chega).
  final VoidCallback? recarregar;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final m = e.militar;
    final espioes = e.tropas['espioes'] ?? 0;
    final guiaTreinar = GuiaControlador.of(context)?.guiaAcao(.treinar) ?? false;
    return ListView(
      // monta a tela inteira, também o que está fora dela: o guia do tutorial precisa achar o botão do passo
      scrollCacheExtent: telaInteira,
      padding: const .fromLTRB(20, 16, 20, 24),
      children: [
        const Text('EXÉRCITO', style: estiloTituloTela),
        Text(
          '${inteiro(m.soldados)} soldados · limite ${inteiro(m.limiteExercito)} (fração da população) · '
          '${inteiro(espioes)} espiões',
          style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
        ),
        const SizedBox(height: 16),
        MarchasSecao(marchas: e.marchas, aoChegar: recarregar ?? () {}),
        const Text('Tropas', style: estiloTitulo),
        const SizedBox(height: 8),
        for (final tipo in m.tiposTropa) ...[
          _LinhaTropa(
            guiado: guiaTreinar && tipo == _tipoDoTutorial(e),
            tipo: tipo,
            quantidade: e.tropas[tipo] ?? 0,
            fora: e.tropasFora[tipo] ?? 0,
            // espiões ficam fora da conta do exército
            parte: tipo == 'espioes' || m.soldados == 0 ? null : (e.tropas[tipo] ?? 0) / m.soldados,
            custo: m.custoTreino[tipo] ?? const {},
            treinar: () => abrirAcao(.treinar, opcao: tipo),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          'Cada ${inteiro(m.treinoPorLote)} unidades gastam ${m.turnosPorLote} ${m.turnosPorLote == 1 ? 'turno' : 'turnos'} de treino.',
          style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
        ),
        const SizedBox(height: 16),
        const Text('Exercício militar', style: estiloTitulo),
        const SizedBox(height: 8),
        BotaoAcao(
          titulo: 'Fazer exercício',
          detalhe: m.exerciciosRestantesHoje > 0
              ? '${variacao(m.moralExercicio, casas: 0)} moral · '
                    '${inteiro((m.custoExercicio['ouro'] ?? 0).ceil())} ouro · '
                    '${inteiro(m.custoExercicio['turnos'] ?? 0)} turno · '
                    '${m.exerciciosRestantesHoje} ${m.exerciciosRestantesHoje == 1 ? 'restante' : 'restantes'} hoje'
              : 'já feito hoje · volte amanhã',
          destaque: m.exerciciosRestantesHoje > 0,
          aoTocar: m.exerciciosRestantesHoje > 0 ? () => abrirAcao(.exercicio) : null,
        ),
        const SizedBox(height: 8),
        UltimaAcao(ultimaAcao),
        const SizedBox(height: 16),
        const Text('Formação de defesa', style: estiloTitulo),
        const SizedBox(height: 8),
        AlvoGuia(
          ativo: GuiaControlador.of(context)?.guiaFormacao ?? false,
          texto: 'Toque para escolher a formação de defesa. Não custa nada.',
          child: BotaoAcao(
            titulo: nomeFormacao(e.formacaoDefesa),
            detalhe: e.formacaoDefesa == null
                ? 'sem formação · toque para escolher (não custa nada)'
                : [
                    for (final f in e.combate.formacoesDefesa)
                      if (f.id == e.formacaoDefesa) descreverEfeitos(f.efeitos),
                  ].join(),
            destaque: e.formacaoDefesa == null,
            aoTocar: mudarFormacaoDefesa,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'A formação de ataque se escolhe a cada ataque, na aba Atacar.',
          style: TextStyle(fontSize: 12, color: Cores.textoSuave),
        ),
        const SizedBox(height: 16),
        EstratagemasSecao(estado: e, comprar: comprarEstratagema, usar: usarEstratagema),
      ],
    );
  }
}

class _LinhaTropa extends StatelessWidget {
  const _LinhaTropa({
    this.guiado = false,
    required this.tipo,
    required this.quantidade,
    this.fora = 0,
    required this.parte,
    required this.custo,
    required this.treinar,
  });

  /// O guia do tutorial aponta para o botão de treinar desta tropa.
  final bool guiado;
  final String tipo;
  final int quantidade;

  /// Unidades deste tipo fora de casa, voltando de um ataque.
  final int fora;

  /// Fração do exército (0 a 1), ou null para espiões.
  final double? parte;
  final Map<String, double> custo;
  final VoidCallback treinar;

  @override
  Widget build(BuildContext context) {
    final parte = this.parte;
    return Container(
      padding: const .symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: .stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(rotuloRecurso(tipo), style: const TextStyle(fontWeight: .w600, fontSize: 13)),
                    ),
                    Text(
                      parte == null
                          ? inteiro(quantidade)
                          : '${inteiro((parte * 100).round())}% · ${inteiro(quantidade)}'
                                '${fora > 0 ? ' + ${inteiro(fora)} em marcha' : ''}',
                      style: const TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
                if (parte != null) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: .circular(3),
                    child: LinearProgressIndicator(
                      value: parte,
                      minHeight: 6,
                      color: Cores.carmim,
                      backgroundColor: const Color(0xFFE8E0D2),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text('Cada unidade: ${listaCusto(custo)}', style: estiloRotulo),
              ],
            ),
          ),
          const SizedBox(width: 10),
          AlvoGuia(
            ativo: guiado,
            texto: 'Toque no + para treinar ${rotulo(tipo)}.',
            child: IconButton.outlined(
              tooltip: 'Treinar ${rotulo(tipo)}',
              onPressed: treinar,
              style: IconButton.styleFrom(
                fixedSize: const Size.square(44),
                backgroundColor: Cores.fundo,
                side: const BorderSide(color: Cores.borda),
                shape: RoundedRectangleBorder(borderRadius: .circular(8)),
              ),
              icon: const Text('+', style: TextStyle(fontSize: 18, color: Cores.texto)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tropa que o guia do tutorial sugere treinar: a primeira que o império ainda não tem (sem contar os
/// espiões), porque um passo seguinte pede dois tipos de tropa no mesmo ataque.
String? _tipoDoTutorial(EstadoImperio e) {
  final soldados = [
    for (final t in e.militar.tiposTropa)
      if (t != 'espioes') t,
  ];
  return soldados.where((t) => (e.tropas[t] ?? 0) == 0).firstOrNull ?? soldados.firstOrNull;
}
