import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'noticias_tela.dart';

String _umTipo(String tipo) => switch (tipo) {
  'saque' => 'um saque',
  'invasao' => 'uma invasão',
  _ => 'um ataque',
};

String _ataque(AtaqueSofrido a) {
  final perdas = a.perdas.entries.where((e) => e.value > 0).map((e) => '${inteiro(e.value)} ${rotulo(e.key)}');
  final levou = [
    for (final r in ['ouro', 'comida', 'pedra', 'ferro'])
      if ((a.levou[r] ?? 0) >= 1) '${inteiro(a.levou[r]!.floor())} $r',
    if ((a.levou['provincias'] ?? 0) >= 1) '${inteiro(a.levou['provincias']!)} províncias',
  ];
  final p = a.prestigio.round();
  return [
    a.venceu
        ? 'Você resistiu a ${_umTipo(a.tipo)} de ${a.atacante}.'
        : '${a.atacante} venceu ${_umTipo(a.tipo)} contra você.',
    if (levou.isNotEmpty) 'Levou ${levou.join(', ')}.',
    if (perdas.isNotEmpty) 'Você perdeu ${perdas.join(', ')}.',
    if (p != 0) '${variacao(p, casas: 0)} prestígio.',
  ].join(' ');
}

String _volta(Marcha m) {
  final tropas = [
    for (final t in ordemTropas)
      if ((m.tropas[t] ?? 0) > 0) '${inteiro(m.tropas[t]!)} ${rotulo(t)}',
  ];
  final saque = listaCusto({for (final e in m.saque.entries) e.key: e.value.floorToDouble()}, separador: ', ');
  return [
    'Seu exército voltou${m.alvo == null ? '' : ' do ataque a ${m.alvo}'}',
    if (tropas.isNotEmpty) ' com ${tropas.join(', ')}',
    if (saque.isNotEmpty) ', trazendo $saque',
    '.',
  ].join();
}

/// As linhas do relatório, da mais importante para a menos.
List<(String, Tom)> linhasAusencia(Ausencia a) {
  final d = a.desgaste;
  final desgaste = [
    if ((d['prestigio'] ?? 0) != 0) 'prestígio ${variacao(d['prestigio']!.round(), casas: 0)}',
    if ((d['muralha'] ?? 0) != 0) 'muralha ${variacao(d['muralha']!, casas: 0)}',
    if ((d['moral'] ?? 0) != 0) 'moral ${variacao(d['moral']!, casas: 0)}',
  ];
  final espioes = <String, int>{};
  for (final e in a.espioes) {
    espioes[e] = (espioes[e] ?? 0) + 1;
  }
  final sabotadores = <String, int>{};
  for (final s in a.sabotagens) {
    if (s.sabotador case final nome?) sabotadores[nome] = (sabotadores[nome] ?? 0) + 1;
  }
  return [
    for (final at in a.ataques) (_ataque(at), at.venceu ? Tom.bom : Tom.ruim),
    for (final m in a.voltas) (_volta(m), Tom.bom),
    for (final MapEntry(:key, :value) in espioes.entries)
      ('Espiões de $key falharam ao espionar você${value > 1 ? ' ($value vezes)' : ''}.', Tom.neutro),
    for (final s in a.sabotagens.where((s) => s.sucesso))
      (
        'Sua produção foi sabotada${s.sabotadaAte == null ? '' : ' até ${dataHora(s.sabotadaAte!)}'}, '
            'e não se sabe por quem.',
        Tom.ruim,
      ),
    for (final MapEntry(:key, :value) in sabotadores.entries)
      ('Sabotadores de $key foram pegos no seu território${value > 1 ? ' ($value vezes)' : ''}.', Tom.neutro),
    if (a.protecaoAcabou) ('Sua proteção de iniciante acabou: agora podem atacar você.', Tom.ruim),
    if (a.treguaAcabou) ('Sua trégua acabou.', Tom.neutro),
    if (a.turnosPerdidos > 0)
      (
        'Você perdeu ${inteiro(a.turnosPerdidos)} turnos por estar no máximo. Volte antes para não desperdiçar.',
        Tom.ruim,
      ),
    if (a.turnosGanhos > 0) ('+${inteiro(a.turnosGanhos)} turnos pelo relógio.', Tom.bom),
    if (desgaste.isNotEmpty)
      ('Desgaste de ${a.diasDesgaste} ${a.diasDesgaste == 1 ? 'dia' : 'dias'}: ${desgaste.join(', ')}.', Tom.ruim),
  ];
}

/// Folha "Enquanto você esteve fora", mostrada ao abrir o jogo quando há novidade.
Future<void> mostrarAusencia(BuildContext context, Ausencia a, {required VoidCallback abrirRelatorios}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(12))),
      builder: (contexto) => SafeArea(
        child: Padding(
          padding: const .fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: .stretch,
            mainAxisSize: .min,
            children: [
              const Text('ENQUANTO VOCÊ ESTEVE FORA', style: estiloTituloTela),
              Text(
                'Desde a sua última ação, ${haQuanto(a.desde, DateTime.now())}.',
                style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [for (final (texto, tom) in linhasAusencia(a)) _Linha(texto: texto, tom: tom)],
                ),
              ),
              const SizedBox(height: 8),
              if (a.ataques.isNotEmpty) ...[
                OutlinedButton(
                  onPressed: () {
                    Navigator.of(contexto).pop();
                    abrirRelatorios();
                  },
                  child: const Text('Ver relatórios'),
                ),
                const SizedBox(height: 8),
              ],
              FilledButton(onPressed: () => Navigator.of(contexto).pop(), child: const Text('Continuar')),
            ],
          ),
        ),
      ),
    );

class _Linha extends StatelessWidget {
  const _Linha({required this.texto, required this.tom});

  final String texto;
  final Tom tom;

  @override
  Widget build(BuildContext context) => Container(
    margin: const .only(bottom: 8),
    padding: const .only(left: 10),
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: switch (tom) {
            .bom => Cores.verde,
            .ruim => Cores.carmim,
            .neutro => Cores.borda,
          },
          width: 3,
        ),
      ),
    ),
    child: Text(texto, style: const TextStyle(fontSize: 13)),
  );
}
