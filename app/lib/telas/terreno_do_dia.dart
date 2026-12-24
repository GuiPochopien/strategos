import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';

/// "Cavalaria ataca +20%", "Defesa +10%", "Minas +50%", "Ataques +1 turno": um texto por efeito do
/// terreno do dia, montado com os números que o servidor mandou (config do round).
List<String> textosClima(EfeitoClima e) => [
  for (final MapEntry(key: tropa, value: m) in e.ataqueTropa.entries)
    if (m != 1) '${rotuloRecurso(tropa)} ataca ${_pct(m)}',
  if (e.defesa != 1) 'Defesa ${_pct(e.defesa)}',
  for (final MapEntry(key: tipo, value: m) in e.producaoConstrucao.entries)
    if (m != 1) '${_plural(tipo)} ${_pct(m)}',
  if (e.turnosAtaque != 0)
    'Ataques ${e.turnosAtaque > 0 ? '+' : '−'}${e.turnosAtaque.abs()} ${e.turnosAtaque.abs() == 1 ? 'turno' : 'turnos'}',
];

/// 1,2 → "+20%"; 0,9 → "−10%".
String _pct(double fator) {
  final p = ((fator - 1) * 100).round();
  return '${p >= 0 ? '+' : '−'}${p.abs()}%';
}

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

/// Quanto falta para o terreno mudar: na próxima virada de dia do round (a cada 24 h desde o início).
Duration ateMudarTerreno(DateTime inicioRound, DateTime agora) {
  final passado = agora.difference(inicioRound);
  if (passado.isNegative) return -passado;
  const dia = Duration(hours: 24);
  return dia * (passado.inMinutes ~/ dia.inMinutes + 1) - passado;
}

/// "14 h" ou "40 min".
String _tempoCurto(Duration d) => d.inHours >= 1 ? '${d.inHours} h' : '${d.inMinutes.clamp(1, 59)} min';

/// Cartão "Terreno do dia" na aba Império: o terreno de hoje (o mesmo para todos), o efeito e quando
/// muda. O toque mostra os quatro terrenos.
class CartaoTerrenoDoDia extends StatelessWidget {
  const CartaoTerrenoDoDia({super.key, required this.clima, required this.inicioRound, this.agora});

  final ClimaDoDia clima;
  final DateTime inicioRound;

  /// Relógio (para os testes); null = agora.
  final DateTime? agora;

  @override
  Widget build(BuildContext context) {
    final efeitos = textosClima(clima.efeito(clima.hoje));
    final falta = ateMudarTerreno(inicioRound, agora ?? DateTime.now());
    return Semantics(
      button: true,
      label: 'Terreno do dia: ${nomeClima(clima.hoje)}. Toque para ver os quatro terrenos.',
      excludeSemantics: true,
      child: Material(
        color: Cores.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: .circular(10),
          side: const BorderSide(color: Cores.ouroVelho),
        ),
        child: InkWell(
          onTap: () => mostrarClima(context, clima),
          borderRadius: .circular(10),
          child: Padding(
            padding: const .fromLTRB(12, 12, 12, 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: Cores.avisoFundo, borderRadius: .circular(10)),
                  child: Icon(_icone(clima.hoje), color: Cores.carmim, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: .start,
                    children: [
                      Text('Terreno do dia', style: estiloRotulo),
                      Text(
                        nomeClima(clima.hoje),
                        style: const TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, fontSize: 18),
                      ),
                      Text(
                        efeitos.isEmpty ? 'Sem efeito hoje' : '${efeitos.join(' · ')} para todos',
                        style: const TextStyle(fontSize: 13, fontWeight: .w600, color: Cores.verde),
                      ),
                      Text('Muda em ${_tempoCurto(falta)}. Amanhã é surpresa.', style: estiloNota),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Cores.textoSuave),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Folha do clima: o que é, o de hoje e todos os climas possíveis (o de amanhã é surpresa).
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
          const Text('TERRENO DO DIA', style: estiloTituloTela),
          const SizedBox(height: 8),
          const Text(
            'Todo dia o terreno muda e vale para todos os impérios. Ninguém sabe qual vem amanhã: '
            'aproveite o de hoje para atacar, se defender ou produzir.',
            style: TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 12),
          for (final nome in clima.efeitos.keys)
            _LinhaClima(
              nome: nome,
              efeitos: textosClima(clima.efeito(nome)),
              etiqueta: nome == clima.hoje ? 'Hoje' : null,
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
