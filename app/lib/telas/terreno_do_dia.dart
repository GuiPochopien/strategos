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
  'colina' => Icons.landslide, // um morro (a montanha fica com os picos)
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

/// "Troca em 5 h" / "Troca em menos de 1 h": a contagem para o próximo terreno.
String textoTrocaTerreno(Duration falta) {
  final horas = falta.inHours;
  return horas < 1 ? 'Troca em menos de 1 h' : 'Troca em $horas h';
}

/// Quadro pequeno da aba Império (Terreno e Impostos lado a lado): rótulo, valor grande, uma linha de efeito
/// e uma nota curta. O toque abre a folha com os detalhes.
class QuadroSituacao extends StatelessWidget {
  const QuadroSituacao({
    super.key,
    required this.rotulo,
    required this.icone,
    required this.valor,
    required this.efeito,
    required this.nota,
    this.corEfeito = Cores.verde,
    this.aoTocar,
    this.semantica,
  });

  final String rotulo;
  final IconData icone;
  final String valor;
  final String efeito;
  final String nota;
  final Color corEfeito;
  final VoidCallback? aoTocar;
  final String? semantica;

  @override
  Widget build(BuildContext context) => Semantics(
    button: aoTocar != null,
    label: semantica,
    excludeSemantics: semantica != null,
    child: Material(
      color: Cores.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: .circular(10),
        side: const BorderSide(color: Cores.ouroVelho),
      ),
      child: InkWell(
        onTap: aoTocar,
        borderRadius: .circular(10),
        child: Padding(
          padding: const .all(12),
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Row(
                children: [
                  Icon(icone, color: Cores.carmim, size: 18),
                  const SizedBox(width: 6),
                  Expanded(child: Text(rotulo, style: estiloRotulo)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                valor,
                style: const TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, fontSize: 18),
              ),
              Text(
                efeito,
                style: TextStyle(fontSize: 12.5, fontWeight: .w600, color: corEfeito),
              ),
              const Spacer(),
              Text(nota, style: estiloNota),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Quadro "Terreno": o terreno de hoje (o mesmo para todos), o efeito e quando muda.
class CartaoTerreno extends StatelessWidget {
  const CartaoTerreno({super.key, required this.clima, required this.inicioRound, this.agora});

  final ClimaDoDia clima;
  final DateTime inicioRound;

  /// Relógio (para os testes); null = agora.
  final DateTime? agora;

  @override
  Widget build(BuildContext context) {
    final efeitos = textosClima(clima.efeito(clima.hoje));
    final troca = textoTrocaTerreno(ateMudarTerreno(inicioRound, agora ?? DateTime.now()));
    return QuadroSituacao(
      rotulo: 'Terreno',
      icone: _icone(clima.hoje),
      valor: nomeClima(clima.hoje),
      efeito: efeitos.isEmpty ? 'Sem efeito' : efeitos.join(' · '),
      nota: troca,
      aoTocar: () => mostrarClima(context, clima, inicioRound: inicioRound),
      semantica: 'Terreno: ${nomeClima(clima.hoje)}. Toque para ver os quatro terrenos.',
    );
  }
}

/// Quadro "Impostos": a taxa, o efeito por turno e o toque para ajustar.
class CartaoImposto extends StatelessWidget {
  const CartaoImposto({super.key, required this.imposto, this.ajustar});

  final Imposto imposto;
  final VoidCallback? ajustar;

  @override
  Widget build(BuildContext context) {
    final i = imposto;
    final acima = i.taxa > i.padrao + 1e-9;
    final abaixo = i.taxa < i.padrao - 1e-9;
    return QuadroSituacao(
      rotulo: 'Impostos',
      icone: Icons.account_balance,
      valor: '${(i.taxa * 100).round()}%',
      efeito: acima
          ? 'Moral cai, povo foge'
          : abaixo
          ? 'Moral sobe, menos ouro'
          : 'Sem efeito na moral',
      corEfeito: acima ? Cores.falta : Cores.verde,
      nota: ajustar == null ? 'Taxa fixa' : 'Toque para ajustar',
      aoTocar: ajustar,
      semantica: 'Impostos: ${(i.taxa * 100).round()}%. Toque para ajustar.',
    );
  }
}

/// Folha do clima: o que é, o de hoje e todos os climas possíveis (o de amanhã é surpresa).
Future<void> mostrarClima(BuildContext context, ClimaDoDia clima, {required DateTime inicioRound}) =>
    showModalBottomSheet<void>(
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
              const TituloTela('TERRENO'),
              const SizedBox(height: 8),
              Text(
                'Um terreno por dia, igual para todos os impérios. '
                '${textoTrocaTerreno(ateMudarTerreno(inicioRound, DateTime.now()))}.',
                style: const TextStyle(fontSize: 14, height: 1.4),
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
