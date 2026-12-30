import 'package:flutter_test/flutter_test.dart';
import 'package:strategos/modelos.dart';

import 'apoio.dart';

void main() {
  test('tutorial obrigatório: só a ação do passo atual (receber e pular sempre valem)', () {
    final estado = respostaDemo('estado');
    tutorialCom({})(estado);
    final livre = Tutorial.fromJson(estado['tutorial'] as Map<String, dynamic>);
    expect(livre.permite('explorar'), isTrue); // sem obrigatorio, o app não trava nada
    estado['tutorial']['obrigatorio'] = true;
    final t = Tutorial.fromJson(estado['tutorial'] as Map<String, dynamic>);
    expect(t.atual!.passo, 'construir_mina');
    expect(t.permite('construir', tipo: 'mina'), isTrue);
    expect(t.permite('construir'), isTrue);
    expect(t.permite('construir', tipo: 'casa'), isFalse);
    expect(t.permite('explorar'), isFalse);
    expect(t.permite('sabotar'), isFalse);
    expect([t.permite('governar'), t.permite('pular_tutorial'), t.permite('tutorial')], [false, true, true]);
  });

  testWidgets('sem tutorial: nada de boas-vindas, tela escura nem manual no menu', (tester) async {
    // mesmo um império que não recebeu nada (round antigo, tutorial obrigatório) não vê guia nem boas-vindas
    await abrirLogado(tester, ajustarEstado: guiado({}));
    await tester.pumpAndSettle();
    expect(find.text('Começar o treino'), findsNothing);
    // só o cartão do Império (a pílula da tela escura, que também diria o passo, não aparece)
    expect(find.textContaining('TUTORIAL · PASSO'), findsOneWidget);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Tutorial e manual'), findsNothing);
  });

  testWidgets('round antigo com tutorial pendente: só o cartão, que entrega as recompensas que faltam', (tester) async {
    final api = await abrirLogado(tester, ajustarEstado: guiado({}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pular o tutorial').first);
    await tester.pumpAndSettle();
    expect(api.pedidosTutorial.last, {'rota': 'previa', 'acao': 'pular_tutorial'});
  });
}
