import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';

/// Seção "Em marcha" da aba Exército: exércitos voltando de ataques, com o tempo que falta e o saque.
/// Enquanto marcham, as tropas não defendem nem podem ser enviadas de novo.
class MarchasSecao extends StatefulWidget {
  const MarchasSecao({super.key, required this.marchas, required this.aoChegar});

  final List<Marcha> marchas;

  /// Chamado quando uma marcha chega (para recarregar o estado do servidor).
  final VoidCallback aoChegar;

  @override
  State<MarchasSecao> createState() => _MarchasSecaoState();
}

class _MarchasSecaoState extends State<MarchasSecao> {
  Timer? _relogio;
  Timer? _chegada;

  @override
  void initState() {
    super.initState();
    _agendar();
  }

  @override
  void didUpdateWidget(MarchasSecao antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.marchas != widget.marchas) _agendar();
  }

  /// Atualiza a contagem a cada 30 s e recarrega o estado quando a primeira marcha chega.
  void _agendar() {
    _relogio?.cancel();
    _chegada?.cancel();
    if (widget.marchas.isEmpty) return;
    _relogio = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
    // só agenda se ainda falta: uma marcha já vencida não pede recarga atrás de recarga
    final falta = widget.marchas.first.voltaEm.difference(DateTime.now());
    if (falta > Duration.zero) _chegada = Timer(falta + const Duration(seconds: 1), widget.aoChegar);
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _chegada?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.marchas.isEmpty) return const SizedBox.shrink();
    final agora = DateTime.now();
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        const TituloSecao('Em marcha'),
        for (final m in widget.marchas) ...[_CartaoMarcha(marcha: m, agora: agora), const SizedBox(height: 8)],
        const Text(
          'Até chegarem, essas tropas não defendem o império nem podem atacar.',
          style: TextStyle(fontSize: 12, color: Cores.textoSuave),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _CartaoMarcha extends StatelessWidget {
  const _CartaoMarcha({required this.marcha, required this.agora});

  final Marcha marcha;
  final DateTime agora;

  @override
  Widget build(BuildContext context) {
    final m = marcha;
    final de = [if (m.tipo case final t?) nomeTipoAtaque(t), ?m.alvo].join(' a ');
    return Container(
      padding: const .all(12),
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
              const Icon(Icons.directions_walk, size: 18, color: Cores.carmim),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  de.isEmpty ? 'Voltando do ataque' : 'Voltando: $de',
                  style: const TextStyle(fontWeight: .w600),
                ),
              ),
              Text(
                'chega em ${faltaPara(m.voltaEm, agora)}',
                style: const TextStyle(fontWeight: .w600, color: Cores.carmim),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // uma linha por tropa e por recurso (pedido do dono: nada embolado numa linha só)
          const _Subtitulo('Tropas'),
          for (final t in ordemTropas)
            if ((m.tropas[t] ?? 0) > 0) LinhaValor(rotulo: rotuloRecurso(t), valor: inteiro(m.tropas[t]!)),
          if (m.saque.values.any((v) => v.floor() > 0)) ...[
            const _Subtitulo('Saque a caminho'),
            for (final r in const ['ouro', 'comida', 'pedra', 'ferro'])
              if ((m.saque[r] ?? 0).floor() > 0)
                LinhaValor(rotulo: rotuloRecurso(r), valor: '+${inteiro(m.saque[r]!.floor())}', cor: Cores.verde),
          ],
          const Divider(height: 12),
          LinhaValor(rotulo: 'Chegada', valor: dataHora(m.voltaEm)),
        ],
      ),
    );
  }
}

class _Subtitulo extends StatelessWidget {
  const _Subtitulo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .only(top: 6),
    child: Text(
      texto,
      style: const TextStyle(fontSize: 13, fontWeight: .w700, color: Cores.textoMedio),
    ),
  );
}
