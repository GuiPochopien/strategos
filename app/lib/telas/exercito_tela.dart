import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'componentes.dart';
import 'estratagemas_secao.dart';
import 'painel_acao.dart';
import 'guia.dart';
import 'marchas_secao.dart';
import 'predefinicoes.dart';

/// Aba Exército do protótipo: as tropas do império (com a parte de cada tipo no exército), um botão
/// para treinar vários tipos de uma vez, o exercício militar, a defesa em uso e as predefinições.
class ExercitoPainel extends StatelessWidget {
  const ExercitoPainel({
    super.key,
    required this.estado,
    required this.ultimaAcao,
    required this.abrirAcao,
    required this.treinar,
    required this.fazerExercicio,
    required this.escolherDefesa,
    required this.editarPredefinicao,
    required this.comprarEstratagema,
    required this.usarEstratagema,
    this.recarregar,
  });

  final EstadoImperio estado;

  /// Mensagem "Feito" da última ação, se houver.
  final String? ultimaAcao;
  final void Function(TipoAcao tipo, {String? opcao}) abrirAcao;

  /// Abre a folha "Treinar tropas".
  final VoidCallback treinar;
  final VoidCallback comprarEstratagema;
  final void Function(String tipo) usarEstratagema;

  /// Faz o exercício militar do dia (um toque, sem folha).
  final VoidCallback fazerExercicio;

  /// Troca a defesa em uso (null = todas as tropas; [defesaDaCivilizacao]; ou a posição de uma montada).
  final void Function(int? posicao) escolherDefesa;

  /// Monta ou muda a defesa ([defesa] true) ou o ataque da posição.
  final void Function({required bool defesa, required int posicao}) editarPredefinicao;

  /// Pede o estado de novo ao servidor (quando um exército em marcha chega).
  final VoidCallback? recarregar;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final m = e.militar;
    final espioes = e.tropas['espioes'] ?? 0;
    final guiaTreinar = GuiaControlador.of(context)?.guiaAcao(.treinar) ?? false;
    final restantes = m.exerciciosRestantesHoje;
    return ListView(
      // monta a tela inteira, também o que está fora dela: o guia do tutorial precisa achar o botão do passo
      scrollCacheExtent: telaInteira,
      padding: const .fromLTRB(20, 16, 20, 24),
      children: [
        const TituloTela('EXÉRCITO'),
        Text(
          '${qtd(m.soldados)} / ${qtd(m.limiteExercito)} soldados · '
          '${qtd(espioes)}${m.limiteEspioes == null ? '' : ' / ${qtd(m.limiteEspioes!)}'} espiões',
          style: const TextStyle(fontSize: 13, color: Cores.textoSuave),
        ),
        const SizedBox(height: 16),
        MarchasSecao(marchas: e.marchas, aoChegar: recarregar ?? () {}),
        const Text('Tropas', style: estiloTitulo),
        const SizedBox(height: 8),
        for (final tipo in m.tiposTropa) ...[
          _LinhaTropa(
            tipo: tipo,
            quantidade: e.tropas[tipo] ?? 0,
            fora: e.tropasFora[tipo] ?? 0,
            // espiões ficam fora da conta do exército
            // parte do exército inteiro, contando quem está em marcha (a soma dá 100%)
            parte: tipo == 'espioes' || m.soldados == 0
                ? (tipo == 'espioes' ? null : 0)
                : ((e.tropas[tipo] ?? 0) + (e.tropasFora[tipo] ?? 0)) / m.soldados,
          ),
          const SizedBox(height: 6),
        ],
        const SizedBox(height: 4),
        AlvoGuia(
          ativo: guiaTreinar,
          texto: 'Toque em Treinar tropas e escolha quantas de cada tipo.',
          child: BotaoAcao(
            titulo: 'Treinar tropas',
            // economia pelo relógio: treinar não gasta turnos (o limite é o do exército)
            itens: e.relogio ? const [] : ['${qtd(m.treinoPorLote)} por turno'],
            destaque: true,
            aoTocar: treinar,
          ),
        ),
        // decisão 41: dispensar tropas, na hora e sem custo
        if (e.relogio && m.soldados + espioes > 0) ...[
          const SizedBox(height: 8),
          BotaoAcao(titulo: 'Dispensar tropas', aoTocar: () => abrirAcao(.dispensar)),
        ],
        const SizedBox(height: 8),
        UltimaAcao(ultimaAcao),
        const SizedBox(height: 16),
        const Text('Exercício militar', style: estiloTitulo),
        const SizedBox(height: 8),
        BotaoAcao(
          titulo: restantes > 0 ? 'Fazer exercício' : 'Exercício feito hoje',
          detalhe: restantes > 0 ? null : 'O próximo ${_proximoDia(e)}.',
          itens: [
            if (restantes > 0) ...[
              '${variacao(m.moralExercicio, casas: 0)} moral',
              '${qtd(m.custoExercicio['ouro'] ?? 0)} ouro',
              if ((m.custoExercicio['turnos'] ?? 0) > 0) textoTurnos((m.custoExercicio['turnos'] ?? 0).toInt()),
            ],
          ],
          aoTocar: restantes > 0 ? fazerExercicio : null,
          // pedido do dono: disponível, ganha a cor forte dos botões; depois de usado, fica apagado até o dia virar
          destaque: restantes > 0,
        ),
        const SizedBox(height: 16),
        PredefinicoesSecao(
          estado: e,
          escolherDefesa: escolherDefesa,
          editarDefesa: (i) => editarPredefinicao(defesa: true, posicao: i),
          editarAtaque: (i) => editarPredefinicao(defesa: false, posicao: i),
        ),
        const SizedBox(height: 10),
        EstratagemasSecao(estado: e, comprar: comprarEstratagema, usar: usarEstratagema),
      ],
    );
  }
}

class _LinhaTropa extends StatelessWidget {
  const _LinhaTropa({required this.tipo, required this.quantidade, this.fora = 0, required this.parte});

  final String tipo;
  final int quantidade;

  /// Unidades deste tipo fora de casa, voltando de um ataque.
  final int fora;

  /// Fração do exército (0 a 1), ou null para espiões.
  final double? parte;

  @override
  Widget build(BuildContext context) {
    final parte = this.parte;
    return Container(
      padding: const .symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Row(
            children: [
              Icon(iconeDoTipo(tipo), size: 18, color: Cores.textoMedio),
              const SizedBox(width: 8),
              Expanded(
                child: Text(rotuloRecurso(tipo), style: const TextStyle(fontWeight: .w600, fontSize: 14)),
              ),
              if (fora > 0) ...[
                Text('+${qtd(fora)} em marcha', style: const TextStyle(fontSize: 12, color: Cores.ouroVelho)),
                const SizedBox(width: 10),
              ],
              Text(
                qtd(quantidade),
                style: const TextStyle(fontSize: 15, fontWeight: .w700, fontFeatures: [FontFeature.tabularFigures()]),
              ),
              // parte do exército (sem espiões), arredondada para baixo
              if (parte != null)
                SizedBox(
                  width: 52,
                  child: Text(
                    '${(parte * 100 + 1e-9).floor()}%',
                    textAlign: .right,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Cores.textoSuave,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
          if (parte != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: .circular(3),
              child: LinearProgressIndicator(
                value: parte,
                minHeight: 5,
                color: Cores.carmim,
                backgroundColor: const Color(0xFFE8E0D2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tropa que o guia do tutorial sugere treinar: a primeira que o império ainda não tem (sem contar os
/// espiões), porque um passo seguinte pede dois tipos de tropa no mesmo ataque.
String? tipoDoTutorial(EstadoImperio e) {
  final soldados = [
    for (final t in e.militar.tiposTropa)
      if (t != 'espioes') t,
  ];
  return soldados.where((t) => (e.tropas[t] ?? 0) == 0).firstOrNull ?? soldados.firstOrNull;
}

/// Quando o próximo dia do round começa (os dias contam a cada 24 h desde o início): "em 5 h" ou "em menos de 1 h".
String _proximoDia(EstadoImperio e) {
  final desdeInicio = DateTime.now().difference(e.roundInicio);
  final falta = const Duration(hours: 24) - Duration(minutes: desdeInicio.inMinutes % (24 * 60));
  return falta.inHours >= 1 ? 'em ${falta.inHours} h' : 'em menos de 1 h';
}
