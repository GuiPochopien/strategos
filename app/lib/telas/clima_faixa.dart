import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';

/// "Cavalaria ataca 20% mais forte", "Minas produzem 50% mais"...: um texto por efeito do clima,
/// montado com os números que o servidor mandou (config do round).
List<String> textosClima(EfeitoClima e) => [
  for (final MapEntry(key: tropa, value: m) in e.ataqueTropa.entries)
    if (m != 1) '${rotuloRecurso(tropa)} ataca ${percentual((m - 1).abs())} ${m > 1 ? 'mais forte' : 'mais fraca'}',
  if (e.defesa != 1) 'Defesas ${percentual((e.defesa - 1).abs())} ${e.defesa > 1 ? 'mais fortes' : 'mais fracas'}',
  for (final MapEntry(key: tipo, value: m) in e.producaoConstrucao.entries)
    if (m != 1) '${_plural(tipo)} produzem ${percentual((m - 1).abs())} ${m > 1 ? 'mais' : 'menos'}',
  if (e.turnosAtaque != 0)
    'Ataques gastam ${e.turnosAtaque.abs()} ${e.turnosAtaque.abs() == 1 ? 'turno' : 'turnos'} '
        '${e.turnosAtaque > 0 ? 'a mais' : 'a menos'}',
];

String _plural(String construcao) => rotuloRecurso(switch (construcao) {
  'quartel' => 'quarteis',
  final c => '${c}s',
}).replaceAll('quarteis', 'quartéis');

String nomeClima(String clima) => rotuloRecurso(clima);

IconData _icone(String clima) => switch (clima) {
  'planicie' => Icons.grass,
  'floresta' => Icons.park,
  'colina' => Icons.landscape,
  'montanha' => Icons.terrain,
  _ => Icons.wb_sunny_outlined,
};

/// Faixa do clima do dia no topo do Império; o toque abre a explicação.
class FaixaClima extends StatelessWidget {
  const FaixaClima({super.key, required this.clima});

  final ClimaDoDia clima;

  @override
  Widget build(BuildContext context) {
    final efeitos = textosClima(clima.efeito(clima.hoje));
    return Semantics(
      button: true,
      label: 'Saber mais sobre o clima do dia',
      child: InkWell(
        onTap: () => mostrarClima(context, clima),
        borderRadius: .circular(10),
        child: Container(
          padding: const .fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: Cores.avisoFundo,
            border: Border.all(color: Cores.ouroVelho),
            borderRadius: .circular(10),
          ),
          child: Row(
            children: [
              Icon(_icone(clima.hoje), color: Cores.carmim),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Clima do dia: '),
                          TextSpan(
                            text: nomeClima(clima.hoje),
                            style: const TextStyle(fontWeight: .w700),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontSize: 13.5),
                    ),
                    if (efeitos.isNotEmpty)
                      Text(efeitos.join(' · '), style: const TextStyle(fontSize: 12.5, color: Cores.textoMedio)),
                    if (clima.amanha case final a?)
                      Text('Amanhã: ${nomeClima(a)}', style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
                  ],
                ),
              ),
              const Icon(Icons.info_outline, size: 16, color: Cores.textoSuave),
            ],
          ),
        ),
      ),
    );
  }
}

/// Folha do clima: o que é, o de hoje, o de amanhã e todos os climas possíveis.
Future<void> mostrarClima(BuildContext context, ClimaDoDia clima) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Cores.fundo,
  shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
  builder: (_) => SafeArea(
    child: SingleChildScrollView(
      padding: const .fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        mainAxisSize: .min,
        children: [
          Text('Clima do dia', style: estiloTitulo.copyWith(fontSize: 20)),
          const SizedBox(height: 8),
          const Text(
            'Todo dia o clima muda, e vale para todos os impérios ao mesmo tempo. '
            'Use a seu favor: escolha o melhor dia para atacar, se defender ou produzir.',
            style: TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 12),
          for (final nome in clima.efeitos.keys)
            _LinhaClima(
              nome: nome,
              efeitos: textosClima(clima.efeito(nome)),
              etiqueta: nome == clima.hoje ? 'Hoje' : (nome == clima.amanha ? 'Amanhã' : null),
            ),
          if (clima.amanha == clima.hoje && clima.amanha != null)
            const Padding(
              padding: .only(top: 4),
              child: Text(
                'Amanhã o clima continua o mesmo.',
                style: TextStyle(fontSize: 12.5, color: Cores.textoSuave),
              ),
            ),
        ],
      ),
    ),
  ),
);

class _LinhaClima extends StatelessWidget {
  const _LinhaClima({required this.nome, required this.efeitos, this.etiqueta});

  final String nome;
  final List<String> efeitos;
  final String? etiqueta;

  @override
  Widget build(BuildContext context) {
    final destaque = etiqueta != null;
    return Container(
      margin: const .only(bottom: 8),
      padding: const .fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: destaque ? Cores.avisoFundo : Cores.cartao,
        border: Border.all(color: destaque ? Cores.ouroVelho : Cores.borda),
        borderRadius: .circular(10),
      ),
      child: Row(
        children: [
          Icon(_icone(nome), color: destaque ? Cores.carmim : Cores.textoSuave),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(nomeClima(nome), style: const TextStyle(fontWeight: .w600)),
                Text(
                  efeitos.isEmpty ? 'Sem efeito' : efeitos.join(' · '),
                  style: const TextStyle(fontSize: 12.5, color: Cores.textoMedio),
                ),
              ],
            ),
          ),
          if (etiqueta case final t?)
            Container(
              padding: const .symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: Cores.carmim, borderRadius: .circular(10)),
              child: Text(
                t,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: .w600),
              ),
            ),
        ],
      ),
    );
  }
}
