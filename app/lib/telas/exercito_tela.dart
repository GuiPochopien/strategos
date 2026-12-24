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

/// Aba Exército do protótipo: as tropas do império (com a parte de cada tipo no exército), um botão
/// para treinar vários tipos de uma vez, o exercício militar, a formação de defesa e os ataques salvos.
class ExercitoPainel extends StatelessWidget {
  const ExercitoPainel({
    super.key,
    required this.estado,
    required this.ultimaAcao,
    required this.abrirAcao,
    required this.treinar,
    required this.mudarFormacaoDefesa,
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
  final VoidCallback mudarFormacaoDefesa;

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
        const Text('EXÉRCITO', style: estiloTituloTela),
        Text(
          '${inteiro(m.soldados)} / ${inteiro(m.limiteExercito)} soldados · ${inteiro(espioes)} espiões',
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
            parte: tipo == 'espioes' || m.soldados == 0 ? null : (e.tropas[tipo] ?? 0) / m.soldados,
          ),
          const SizedBox(height: 6),
        ],
        const SizedBox(height: 4),
        AlvoGuia(
          ativo: guiaTreinar,
          texto: 'Toque em Treinar tropas e escolha quantas de cada tipo.',
          child: BotaoAcao(
            titulo: 'Treinar tropas',
            detalhe: 'Vários tipos de uma vez',
            itens: ['${inteiro(m.treinoPorLote)} por turno'],
            destaque: true,
            aoTocar: treinar,
          ),
        ),
        const SizedBox(height: 8),
        UltimaAcao(ultimaAcao),
        const SizedBox(height: 16),
        const Text('Exercício militar', style: estiloTitulo),
        const SizedBox(height: 8),
        BotaoAcao(
          titulo: 'Fazer exercício',
          detalhe: restantes > 0 ? 'Restam $restantes hoje' : 'Feito hoje. Volte amanhã.',
          itens: [
            if (restantes > 0) ...[
              '${variacao(m.moralExercicio, casas: 0)} moral',
              '${inteiro((m.custoExercicio['ouro'] ?? 0).ceil())} ouro',
              '${inteiro(m.custoExercicio['turnos'] ?? 0)} turno',
            ],
          ],
          aoTocar: restantes > 0 ? () => abrirAcao(.exercicio) : null,
        ),
        const SizedBox(height: 16),
        const Text('Formação de defesa', style: estiloTitulo),
        const SizedBox(height: 8),
        AlvoGuia(
          ativo: GuiaControlador.of(context)?.guiaFormacao ?? false,
          texto: 'Toque para escolher a formação de defesa. Não custa nada.',
          child: BotaoAcao(
            titulo: nomeFormacao(e.formacaoDefesa),
            detalhe: e.formacaoDefesa == null
                ? 'Sem efeito. Toque para escolher.'
                : [
                    for (final f in e.combate.formacoesDefesa)
                      if (f.id == e.formacaoDefesa) descreverEfeitos(f.efeitos),
                  ].join(),
            destaque: e.formacaoDefesa == null,
            aoTocar: mudarFormacaoDefesa,
          ),
        ),
        const SizedBox(height: 16),
        const Text('Ataques salvos', style: estiloTitulo),
        const SizedBox(height: 8),
        for (final (i, p) in e.predefinicoesAtaque.indexed) ...[
          CaixaLinhas(
            linhas: [
              if (p == null)
                ('${i + 1}. Vazio', 'monte e salve na tela de ataque')
              else ...[
                ('${i + 1}. ${p.nome}', nomeFormacao(p.formacao)),
                ('Tropas', descreverTropas(p.tropas)),
              ],
            ],
          ),
          const SizedBox(height: 6),
        ],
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
                Text('+${inteiro(fora)} em marcha', style: const TextStyle(fontSize: 12, color: Cores.ouroVelho)),
                const SizedBox(width: 10),
              ],
              Text(
                inteiro(quantidade),
                style: const TextStyle(fontSize: 15, fontWeight: .w700, fontFeatures: [FontFeature.tabularFigures()]),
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
