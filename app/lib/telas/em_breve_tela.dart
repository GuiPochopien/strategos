import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Abas do protótipo cujas regras ainda não existem no servidor (fase 2).
/// Mostram o que vem, sem números inventados.
class EmBreveTela extends StatelessWidget {
  const EmBreveTela.exercito({super.key})
    : titulo = 'Exército',
      texto =
          'Treinar tropas (infantaria, arqueiros, lanceiros, cavalaria, cerco), '
          'montar a composição e escolher a formação. Até 5 formações salvas para usar no ataque.';

  const EmBreveTela.atacar({super.key})
    : titulo = 'Atacar',
      texto =
          'Escolher um alvo no alcance, ler o relatório do espião, o tipo de ataque e a formação, '
          'e ver a chance estimada antes de confirmar. Depois, o relatório da batalha explica por que venceu ou perdeu.';

  const EmBreveTela.ranking({super.key})
    : titulo = 'Ranking',
      texto = 'Domínio e Estratego do round, com a sua posição sempre visível no fim da lista.';

  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const .all(20),
      children: [
        Text(titulo, style: estiloTitulo.copyWith(fontSize: 18)),
        const SizedBox(height: 12),
        Container(
          padding: const .symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Cores.avisoFundo,
            border: Border.all(color: Cores.ouroVelho),
            borderRadius: .circular(8),
          ),
          child: Column(
            crossAxisAlignment: .start,
            children: [
              const Text('Em breve', style: TextStyle(fontWeight: .w600, fontSize: 13)),
              const SizedBox(height: 2),
              Text(texto, style: const TextStyle(fontSize: 13, color: Cores.textoMedio)),
            ],
          ),
        ),
      ],
    );
  }
}
