import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/noticias_tela.dart';

import 'apoio.dart';

Future<void> navegar(WidgetTester tester) async {
  await esperar(tester);
  await tester.pump(const Duration(seconds: 1));
}

Future<ApiFalsa> abrirAlianca(WidgetTester tester, {Map<String, dynamic> Function()? painel}) async {
  final api = await abrirLogado(tester);
  if (painel != null) api.painelAlianca = painel;
  await tester.tap(find.text('Aliança').last); // aba
  await esperar(tester);
  return api;
}

/// O painel do demo sem aliança: um convite recebido e as alianças do round.
Map<String, dynamic> semAlianca() {
  final p = respostaDemo('alianca');
  final minha = p['alianca'] as Map<String, dynamic>;
  return {
    ...p,
    'alianca': null,
    'convites': [
      {
        'id': '77',
        'em': DateTime.now().toUtc().toIso8601String(),
        'alianca': {'id': minha['id'], 'nome': minha['nome'], 'sigla': minha['sigla']},
      },
    ],
    'pedidos': <Object>[],
    'horasParaEntrar': 0,
  };
}

void main() {
  final demo = PainelAlianca.fromJson(respostaDemo('alianca'));
  final minha = demo.alianca!;

  test('lê o painel da aliança do demo', () {
    expect(minha.sigla, 'LEG');
    expect(minha.cargo, Cargo.lider);
    expect(minha.pode(.dissolver), isTrue);
    expect(minha.membros.where((m) => m.eu).single.cargo, Cargo.lider);
    expect(minha.membros.map((m) => m.cargo), contains(Cargo.conselheiro));
    expect(minha.pedidos, hasLength(1));
    expect(minha.inimigos.single.sigla, 'HRD');
    expect(minha.mural, hasLength(2));
    expect(demo.limites.membrosMax, greaterThan(1));
    expect(const MudarCargo('5', .conselheiro).toJson(), {
      'acao': 'alianca',
      'op': 'cargo',
      'imperio': '5',
      'cargo': 'conselheiro',
    });
  });

  testWidgets('aba Aliança: membros, pedidos, mural, inimigos e o painel do líder', (tester) async {
    await abrirAlianca(tester);
    expect(find.text('LEG'), findsOneWidget);
    expect(find.text('LEGIÃO DO LESTE'), findsOneWidget);
    for (final s in ['Membros', 'Convites', 'Recebidos', 'Enviados', 'Mural', 'Inimigos', 'Painel do líder']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('LÍDER'), findsOneWidget);
    expect(find.text('[HRD] Horda do Norte'), findsOneWidget);
    expect(find.text(minha.mural.first.texto), findsOneWidget);
    expect(find.text('Dissolver aliança'), findsOneWidget);
    expect(find.text('Sair da LEG'), findsOneWidget);
  });

  testWidgets('aceitar um pedido de entrada e escrever no mural', (tester) async {
    final api = await abrirAlianca(tester);
    final pedido = minha.pedidos.single;
    await tester.tap(find.text('Aceitar ${pedido.nome}'));
    await esperar(tester);
    expect(api.pedidosAlianca.last, {
      'rota': 'acao',
      'acao': 'alianca',
      'op': 'responder',
      'convite': pedido.id,
      'aceitar': true,
    });
    expect(find.text('Feito: ${pedido.nome} entrou na aliança.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('texto_mural')), '  Ataque às 20h  ');
    await tester.pump();
    await tester.tap(find.byKey(const Key('escrever_mural')));
    await esperar(tester);
    expect(api.pedidosAlianca.last, {'rota': 'acao', 'acao': 'alianca', 'op': 'mural', 'texto': 'Ataque às 20h'});
  });

  testWidgets('membro: o líder promove e expulsa só depois de confirmar', (tester) async {
    final api = await abrirAlianca(tester);
    final outro = minha.membros.firstWhere((m) => !m.eu);
    await tester.tap(find.byKey(Key('membro_${outro.id}')));
    await navegar(tester);
    expect(find.text('Passar a liderança'), findsOneWidget);
    await tester.tap(find.text('Expulsar ${outro.nome}'));
    await navegar(tester);
    expect(find.text('Expulsar ${outro.nome}?'), findsOneWidget); // pergunta antes
    expect(api.pedidosAlianca, isEmpty);
    await tester.tap(find.byKey(const Key('confirmar')));
    await navegar(tester);
    expect(api.pedidosAlianca.last, {'rota': 'acao', 'acao': 'alianca', 'op': 'expulsar', 'imperio': outro.id});
  });

  testWidgets('recusa do servidor aparece como Falta', (tester) async {
    final api = await abrirAlianca(tester);
    api.respostaAlianca = (_) =>
        const ResultadoAlianca(ok: false, motivo: 'limite', mensagem: 'a aliança pode ter até 3 inimigos');
    await tester.tap(find.text('Tirar dos inimigos'));
    await esperar(tester);
    expect(find.text('Falta: a aliança pode ter até 3 inimigos.'), findsOneWidget);
  });

  testWidgets('sem aliança: convite recebido, fundar e pedir para entrar', (tester) async {
    final api = await abrirAlianca(tester, painel: semAlianca);
    expect(find.text('Convites para você'), findsOneWidget);
    expect(find.text('Entrar na LEG'), findsOneWidget);
    expect(find.text('Alianças do round'), findsOneWidget);
    expect(find.text('Pedir para entrar'), findsWidgets);

    await tester.tap(find.byKey(const Key('fundar_alianca')));
    await navegar(tester);
    await tester.enterText(find.byKey(const Key('nome_alianca')), 'Liga Áurea');
    await tester.enterText(find.byKey(const Key('sigla_alianca')), 'aur');
    await tester.pump();
    await tester.tap(find.text('Criar Liga Áurea'));
    await navegar(tester);
    expect(api.pedidosAlianca.map((p) => p['rota']), ['previa', 'acao']);
    expect(api.pedidosAlianca.last, {
      'rota': 'acao',
      'acao': 'alianca',
      'op': 'criar',
      'nome': 'Liga Áurea',
      'sigla': 'aur',
      'descricao': '',
    });
    expect(find.textContaining('Feito: a aliança [AUR] Liga Áurea foi criada.'), findsOneWidget);
  });

  testWidgets('convidar: todos os impérios sem aliança, com busca (decisão 50)', (tester) async {
    final api = await abrirAlianca(tester);
    final livre = minha.semAlianca.first;
    await tester.ensureVisible(find.byKey(const Key('convidar')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('convidar')));
    await navegar(tester);
    expect(find.text('Convidar ${livre.nome}'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('busca_convidar')), 'zzz');
    await tester.pump();
    expect(find.text('Nenhum império sem aliança com esse nome.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('busca_convidar')), livre.nome.substring(0, 3));
    await tester.pump();
    await tester.tap(find.text('Convidar ${livre.nome}'));
    await navegar(tester);
    expect(api.pedidosAlianca.last, {'rota': 'acao', 'acao': 'alianca', 'op': 'convidar', 'imperio': livre.id});
  });

  testWidgets('sem aliança: abaixo do Domínio mínimo, sem "Pedir para entrar" (decisão 50)', (tester) async {
    await abrirAlianca(
      tester,
      painel: () {
        final p = semAlianca();
        return {
          ...p,
          'meuDominio': 10,
          'aliancas': [
            for (final a in p['aliancas'] as List) {...a as Map<String, dynamic>, 'dominioMinimo': 1000},
          ],
        };
      },
    );
    expect(find.text('Pedir para entrar'), findsNothing);
    expect(find.text('Seu Domínio: 10'), findsWidgets);
    expect(find.textContaining('pede Domínio 1.000'), findsWidgets);
  });

  test('notícias de alianças e de guerra', () {
    final textos = noticiasDoJson(respostaDemo('noticias')).map((n) => textoNoticia(n).$1).toList();
    expect(textos, contains(startsWith('Império do Leste criou a aliança [LEG]')));
    expect(textos.where((t) => t.contains('declarou guerra a [HRD] Horda do Norte')), hasLength(1));
  });
}
