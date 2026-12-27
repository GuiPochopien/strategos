import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'velho_general.dart';
import 'componentes.dart';
import 'tutorial_cartao.dart';

/// Passos que eram a receber em [antes] e agora estão recebidos em [depois] (na ordem do tutorial).
List<PassoTutorial> passosRecebidos(Tutorial antes, Tutorial depois) {
  final jaRecebidos = {
    for (final p in antes.passos)
      if (p.recebido) p.passo,
  };
  return [
    for (final p in depois.passos)
      if (p.recebido && !jaRecebidos.contains(p.passo)) p,
  ];
}

/// Soma das recompensas de vários passos.
RecompensaTutorial somarRecompensas(Iterable<RecompensaTutorial> rs) {
  Map<String, int> somar(Iterable<Map<String, int>> ms) {
    final total = <String, int>{};
    for (final m in ms) {
      m.forEach((k, v) => total[k] = (total[k] ?? 0) + v);
    }
    return total;
  }

  return RecompensaTutorial(
    construcoes: somar(rs.map((r) => r.construcoes)),
    recursos: somar(rs.map((r) => r.recursos)),
    turnos: rs.fold(0, (s, r) => s + r.turnos),
    tropas: somar(rs.map((r) => r.tropas)),
    estratagemas: rs.fold(0, (s, r) => s + r.estratagemas),
    energia: rs.any((r) => r.energia),
  );
}

/// Linhas "Mina … +1" de uma recompensa, na ordem: construções, recursos, turnos, tropas, estratagemas.
/// Recursos e tropas já vêm ×[fatorExibicao] (números maiores, só na exibição).
List<(String, int)> linhasRecompensa(RecompensaTutorial r) => [
  for (final MapEntry(:key, :value) in r.construcoes.entries) (rotuloRecurso(key), value),
  for (final MapEntry(:key, :value) in r.recursos.entries) (rotuloRecurso(key), value * fatorExibicao),
  if (r.turnos > 0) (r.energia ? 'Energia' : 'Turnos', r.turnos),
  for (final MapEntry(:key, :value) in r.tropas.entries) (rotuloRecurso(key), value * fatorExibicao),
  if (r.estratagemas > 0) (r.estratagemas == 1 ? 'Estratagema' : 'Estratagemas', r.estratagemas),
];

/// O que o passo fez, no particípio: "Mina construída", "Província explorada".
String passoFeito(RequisitoTutorial r) => switch (r) {
  RequisitoConstruir(:final construcoes) when construcoes.length == 1 =>
    '${rotuloRecurso(construcoes.first)} ${const {'mina', 'fazenda', 'casa'}.contains(construcoes.first) ? 'construída' : 'construído'}',
  RequisitoConstruir(:final construcoes) => '${rotuloRecurso(construcoes.map(rotulo).join(' e '))} construídos',
  RequisitoGovernarLote(:final n) => '$n turnos governados',
  RequisitoSimples(tipo: 'explorar') => 'Província explorada',
  RequisitoSimples(tipo: 'treinar') => 'Tropas treinadas',
  RequisitoSimples(tipo: 'formacao_defesa') => 'Defesa salva',
  RequisitoSimples(tipo: 'espionar_treino') => 'Império de treino espionado',
  RequisitoSimples(tipo: 'composicao') => 'Ataque com dois tipos de tropa',
  RequisitoSimples(tipo: 'atacar_treino') => 'Império de treino atacado',
  RequisitoSimples(:final tipo) => rotuloRecurso(tipo),
};

/// Cartão "Passo concluído": o que recebeu, o progresso e o próximo passo.
Future<void> mostrarPassoConcluido(
  BuildContext context, {
  required Tutorial tutorial,
  required List<PassoTutorial> novos,
}) {
  final total = tutorial.passos.length;
  final numeros = [for (final p in novos) tutorial.passos.indexWhere((q) => q.passo == p.passo) + 1];
  final titulo = numeros.length == 1
      ? 'PASSO ${numeros.first} DE $total CONCLUÍDO'
      : 'PASSOS ${numeros.sublist(0, numeros.length - 1).join(', ')} E ${numeros.last} CONCLUÍDOS';
  final proximo = tutorial.atual;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => Dialog(
      backgroundColor: Cores.fundo,
      insetPadding: const .symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: .circular(16)),
      child: Padding(
        padding: const .fromLTRB(22, 24, 22, 20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            const Center(child: RetratoGeneral(tamanho: 104)),
            const SizedBox(height: 12),
            Text(
              titulo,
              textAlign: .center,
              style: estiloRotulo.copyWith(letterSpacing: 1, color: Cores.verde),
            ),
            const SizedBox(height: 4),
            Text(passoFeito(novos.last.requisito), textAlign: .center, style: estiloTituloTela.copyWith(fontSize: 20)),
            const SizedBox(height: 8),
            const FalaGeneral('Bem feito. Tome, um presente para o seu império.', textAlign: .center),
            const SizedBox(height: 14),
            CaixaRecompensa(
              recompensa: somarRecompensas(novos.map((p) => p.recompensa)),
              titulo: 'O $nomeMentorMaiusculo TE DEU',
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: .circular(3),
              child: LinearProgressIndicator(
                value: total == 0 ? 1 : tutorial.recebidos / total,
                minHeight: 6,
                color: Cores.verde,
                backgroundColor: Cores.borda,
              ),
            ),
            const SizedBox(height: 6),
            Text('${tutorial.recebidos} de $total passos', textAlign: .end, style: estiloNota),
            if (proximo != null) ...[
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: 'Próximo: ',
                      style: TextStyle(fontWeight: .w700),
                    ),
                    TextSpan(text: '${instrucaoPasso(proximo.requisito).$1}.'),
                  ],
                ),
                style: const TextStyle(fontSize: 14, color: Cores.texto),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Próximo passo')),
            const SizedBox(height: 8),
            const Text('A recompensa já entrou no seu império.', textAlign: .center, style: estiloNota),
          ],
        ),
      ),
    ),
  );
}

/// Tela de fim do tutorial (concluído ou pulado), com tudo o que o jogador recebeu.
Future<void> mostrarTutorialConcluido(
  BuildContext context, {
  required RecompensaTutorial recompensa,
  required bool pulado,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (context) => Dialog.fullscreen(
    backgroundColor: Cores.fundo,
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const .fromLTRB(24, 32, 24, 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: .stretch,
              children: [
                const Center(child: RetratoGeneral(tamanho: 180)),
                const SizedBox(height: 16),
                Text(
                  pulado ? 'TUTORIAL PULADO' : 'TUTORIAL CONCLUÍDO',
                  textAlign: .center,
                  style: estiloRotulo.copyWith(letterSpacing: 1.5, color: Cores.verde),
                ),
                const SizedBox(height: 6),
                TituloTela('AGORA O IMPÉRIO É SEU', centro: true),
                const SizedBox(height: 10),
                FalaGeneral(
                  pulado
                      ? 'Quem já conhece a guerra dispensa o treino. Todas as ações estão liberadas. '
                            'Que a estratégia te guie.'
                      : 'Você já sabe crescer, se defender e atacar. O resto se aprende no campo. '
                            'Que a estratégia te guie.',
                  textAlign: .center,
                ),
                const SizedBox(height: 20),
                CaixaRecompensa(recompensa: recompensa, titulo: 'PRESENTES DO TREINO'),
                const SizedBox(height: 24),
                FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Começar a jogar')),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

/// "VOCÊ RECEBEU" (ou outro [titulo]) e uma linha por item, com o número em verde.
class CaixaRecompensa extends StatelessWidget {
  const CaixaRecompensa({super.key, required this.recompensa, this.titulo = 'VOCÊ RECEBEU'});

  final RecompensaTutorial recompensa;
  final String titulo;

  @override
  Widget build(BuildContext context) {
    final linhas = linhasRecompensa(recompensa);
    return Container(
      padding: const .fromLTRB(14, 10, 14, 6),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(10),
      ),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Text(titulo, style: estiloRotulo.copyWith(letterSpacing: 1)),
          if (linhas.isEmpty)
            const LinhaValor(rotulo: 'Nada desta vez', valor: '—', negrito: false)
          else
            for (final (rotulo, n) in linhas) LinhaValor(rotulo: rotulo, valor: '+${inteiro(n)}', cor: Cores.verde),
        ],
      ),
    );
  }
}
