import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/encerramento_tela.dart';
import 'package:strategos/tema.dart';

import 'apoio.dart';

void main() {
  final json = respostaDemo('encerramento');
  final fim = Encerramento.doJson(json)!;

  test('lê o resultado do round do demo', () {
    expect(fim.nomeRound, 'Alfa 1');
    expect(fim.total, greaterThan(1));
    expect(fim.medalhas, isNotEmpty);
    expect(fim.podio('dominio').map((m) => m.posicao), [1, 2, 3]);
    for (final m in fim.minhas) {
      expect(m.ranking == 'alianca' || m.id == fim.imperioId, isTrue);
    }
    expect(fim.rankings.keys, isNot(contains('alianca')));
    expect(Encerramento.doJson({'encerrado': null}), isNull);
  });

  testWidgets('a tela mostra as medalhas, as posições e entra no próximo round', (tester) async {
    telaGrande(tester);
    var entrou = false;
    final comProximo = {
      'encerrado': {
        ...json['encerrado'] as Map<String, dynamic>,
        'proximo': {
          'nome': 'Alfa 2',
          'inicio': '2027-01-01T12:00:00Z',
          'fim': '2027-01-15T12:00:00Z',
          'temImperio': false,
        },
      },
    };
    await tester.pumpWidget(
      MaterialApp(
        theme: temaStrategos(),
        home: EncerramentoTela(encerramento: Encerramento.doJson(comProximo)!, entrarNoProximo: () => entrou = true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('FIM DO ROUND'), findsOneWidget);
    expect(find.text('Suas posições'), findsOneWidget);
    for (final m in fim.minhas) {
      expect(find.text(m.titulo), findsWidgets);
    }
    final vencedor = fim.podio('dominio').first;
    expect(find.textContaining(vencedor.nome), findsWidgets);
    await tester.ensureVisible(find.byKey(const Key('entrar_proximo')));
    expect(find.text('Entrar no Alfa 2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('entrar_proximo')));
    expect(entrou, isTrue);
  });

  testWidgets('quando o round acaba, o resultado abre sozinho e volta ao império', (tester) async {
    await abrirLogado(
      tester,
      encerramento: json,
      ajustarEstado: (e) {
        tutorialCom(null)(e);
        (e['round'] as Map<String, dynamic>)['fim'] = DateTime.now()
            .subtract(const Duration(hours: 1))
            .toUtc()
            .toIso8601String();
      },
    );
    await tester.pumpAndSettle();
    expect(find.text('FIM DO ROUND'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('voltar_encerramento')));
    await tester.tap(find.byKey(const Key('voltar_encerramento')));
    await tester.pumpAndSettle();
    expect(find.text('FIM DO ROUND'), findsNothing);
    // a faixa no topo abre de novo
    await tester.tap(find.byKey(const Key('faixa_fim')));
    await tester.pumpAndSettle();
    expect(find.text('FIM DO ROUND'), findsOneWidget);
  });

  testWidgets('sem império no round novo, o resultado do anterior vem antes da entrada', (tester) async {
    final semProximoImperio = {
      'encerrado': {
        ...json['encerrado'] as Map<String, dynamic>,
        'proximo': {
          'nome': 'Alfa 2',
          'inicio': '2027-01-01T12:00:00Z',
          'fim': '2027-01-15T12:00:00Z',
          'temImperio': false,
        },
      },
    };
    await abrirLogado(tester, temImperio: false, encerramento: semProximoImperio);
    await tester.pumpAndSettle();
    expect(find.text('FIM DO ROUND'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('entrar_proximo')));
    await tester.tap(find.byKey(const Key('entrar_proximo')));
    await tester.pumpAndSettle();
    expect(find.text('FIM DO ROUND'), findsNothing);
  });
}
