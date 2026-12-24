import 'package:flutter_test/flutter_test.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/guia.dart';
import 'package:strategos/telas/painel_acao.dart';

import 'apoio.dart';

/// Tutorial com os passos da lista já cumpridos e recebidos; os outros por fazer.
void Function(Map<String, dynamic>) tutorialCom(Set<String> feitos) => (estado) {
  for (final p in (estado['tutorial']['passos'] as List).cast<Map<String, dynamic>>()) {
    final feito = feitos.contains(p['passo']);
    p['cumprido'] = feito;
    p['recebido'] = feito;
  }
};

void main() {
  test('guia: recompensa a receber vem antes; depois o próximo passo e a aba dele', () {
    final g = GuiaControlador();
    final passos = Tutorial.fromJson(respostaDemo('estado')['tutorial'] as Map<String, dynamic>);
    g.atualizar(passos);
    expect(g.aReceber, isTrue);
    expect(g.abaGuiada, Aba.imperio);
    expect(g.requisito, isNull);

    final estado = respostaDemo('estado');
    tutorialCom({'construir_mina', 'construir_fazenda_e_mercado', 'explorar', 'governar_em_lote_5'})(estado);
    g.atualizar(Tutorial.fromJson(estado['tutorial'] as Map<String, dynamic>));
    expect(g.aReceber, isFalse);
    expect(g.guiaAcao(TipoAcao.treinar), isTrue);
    expect(g.abaGuiada, Aba.exercito);

    g.oculto = true;
    expect([g.abaGuiada, g.requisito], [null, null]);
    expect(g.emAndamento, isTrue);
  });

  testWidgets('guia: aponta Receber; o × oculta e "Mostrar o guia" traz de volta', (tester) async {
    await abrirLogado(tester);
    const balao = 'Passo cumprido! Toque para receber a recompensa.';
    expect(find.text(balao), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Ocultar o guia'));
    await tester.pumpAndSettle();
    expect(find.text(balao), findsNothing);
    await tester.tap(find.text('Mostrar o guia'));
    await tester.pumpAndSettle();
    expect(find.text(balao), findsOneWidget);
  });

  testWidgets('guia: construir uma mina passo a passo, com a mina já escolhida', (tester) async {
    final api = await abrirLogado(tester, ajustarEstado: tutorialCom({}));
    expect(find.text('Toque em Construir.'), findsOneWidget);
    await tester.tap(find.text('Construir'));
    await tester.pumpAndSettle();
    expect(find.text('Toque em Construir.'), findsNothing); // a folha esconde o destaque da tela de baixo
    expect(find.textContaining('Toque em Ver custo'), findsOneWidget);
    await tester.tap(find.text('Ver custo'));
    await tester.pumpAndSettle();
    expect(api.previas.last, {'acao': 'construir', 'tipo': 'mina', 'n': 1});
    expect(find.text('Tudo certo? Toque em Confirmar.'), findsOneWidget);
  });

  testWidgets('guia: governar em lote já abre com a quantidade do passo', (tester) async {
    final api = await abrirLogado(
      tester,
      ajustarEstado: tutorialCom({'construir_mina', 'construir_fazenda_e_mercado', 'explorar'}),
    );
    expect(find.textContaining('Toque em Governar'), findsOneWidget);
    await tester.tap(find.text('Governar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver custo'));
    await tester.pumpAndSettle();
    expect(api.previas.last, {'acao': 'governar', 'n': 5});
  });

  testWidgets('guia: o passo de treinar leva à aba Exército e ao + da primeira tropa', (tester) async {
    await abrirLogado(
      tester,
      ajustarEstado: tutorialCom({'construir_mina', 'construir_fazenda_e_mercado', 'explorar', 'governar_em_lote_5'}),
    );
    expect(find.text('Toque em Exército.'), findsOneWidget);
    await tester.tap(find.text('Exército').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Toque no + para treinar'), findsOneWidget);
  });
}
