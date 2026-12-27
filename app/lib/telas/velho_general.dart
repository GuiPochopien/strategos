import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// O mentor do tutorial (aprovado pelo dono no canvas "Strategos: mentor e roteiro do tutorial").
const nomeMentor = 'Velho General';
const nomeMentorMaiusculo = 'VELHO GENERAL';

/// Retrato redondo do Velho General (assets/mentor/velho_general.png, com a borda dourada).
class RetratoGeneral extends StatelessWidget {
  const RetratoGeneral({super.key, this.tamanho = 80});

  final double tamanho;

  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/mentor/velho_general.png', width: tamanho, height: tamanho, semanticLabel: nomeMentor);
}

/// A frase do Velho General em cada passo do tutorial, pelo nome do passo no config.
/// Passo desconhecido (config novo): sem frase, só a instrução.
String? fraseDoGeneral(String passo) => switch (passo) {
  'construir_mina' => 'Todo império começa no chão que pisa. Pedra e ferro erguem muralhas e armam soldados.',
  'construir_fazenda_e_mercado' => 'Um exército marcha com o estômago, e o ouro paga cada passo.',
  'explorar' => 'Quem não conhece a terra não sabe onde crescer. Cada província nova é espaço para construir.',
  'governar_em_lote_5' => 'Governar é colher sem pressa. Cada turno traz ouro, comida e gente.',
  'treinar_tropas' => 'Sem soldados, a melhor estratégia é só um desejo.',
  'salvar_formacao' => 'Invencível é quem se prepara antes que o inimigo chegue.',
  'espionar_imperio_treino' => 'Conheça o inimigo e a si mesmo, e não temerá cem batalhas.',
  'montar_composicao' => 'A infantaria segura, a cavalaria rompe. Quem mistura as forças decide a luta.',
  'atacar_imperio_treino' => 'A vitória é de quem escolhe a hora. Mas quem vai à guerra demora a voltar: enquanto marcham, as tropas não guardam a sua casa.',
  _ => null,
};

/// "O VELHO GENERAL", acima das falas dele.
class RotuloGeneral extends StatelessWidget {
  const RotuloGeneral({super.key});

  @override
  Widget build(BuildContext context) => Text(
    nomeMentor.toUpperCase(),
    style: const TextStyle(fontSize: 11, fontWeight: .w700, letterSpacing: 1.5, color: Cores.carmim),
  );
}

/// Fala do Velho General, entre aspas e em itálico.
class FalaGeneral extends StatelessWidget {
  const FalaGeneral(this.texto, {super.key, this.textAlign});

  final String texto;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    '“$texto”',
    textAlign: textAlign,
    style: const TextStyle(fontSize: 15, fontStyle: .italic, color: Cores.textoMedio, height: 1.45),
  );
}

/// Boas-vindas do Velho General em três telas, logo depois de fundar o império.
/// Devolve true para começar o treino e false para pular o tutorial.
Future<bool> mostrarBoasVindas(
  BuildContext context, {
  required String nomeImperio,
  required int passos,
  required int dias,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Cores.fundo,
        child: _BoasVindas(nomeImperio: nomeImperio, passos: passos, dias: dias),
      ),
    ) ??
    true;

class _BoasVindas extends StatefulWidget {
  const _BoasVindas({required this.nomeImperio, required this.passos, required this.dias});

  final String nomeImperio;
  final int passos;

  /// Duração real do round, em dias.
  final int dias;

  @override
  State<_BoasVindas> createState() => _BoasVindasState();
}

class _BoasVindasState extends State<_BoasVindas> {
  int _pagina = 0;

  @override
  Widget build(BuildContext context) {
    final ultima = _pagina == 2;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const .fromLTRB(24, 8, 24, 20),
            child: Column(
              crossAxisAlignment: .stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'BOAS-VINDAS',
                        style: TextStyle(fontSize: 12, fontWeight: .w600, letterSpacing: 1.5, color: Cores.textoSuave),
                      ),
                    ),
                    TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Pular')),
                  ],
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: switch (_pagina) {
                      0 => _Pagina1(nomeImperio: widget.nomeImperio),
                      1 => _Pagina2(dias: widget.dias),
                      _ => _Pagina3(passos: widget.passos),
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: .center,
                  children: [
                    for (var i = 0; i < 3; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const .symmetric(horizontal: 4),
                        width: i == _pagina ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _pagina ? Cores.carmim : Cores.borda,
                          borderRadius: .circular(4),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: ultima ? () => Navigator.of(context).pop(true) : () => setState(() => _pagina++),
                  child: Text(ultima ? 'Começar o treino' : 'Continuar'),
                ),
                if (ultima)
                  TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Pular o tutorial')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _estiloTitulo = TextStyle(fontFamily: 'Cinzel', fontSize: 25, fontWeight: .w700, color: Cores.texto, height: 1.2);
const _estiloCorpo = TextStyle(fontSize: 16, color: Cores.textoMedio, height: 1.5);

class _Pagina1 extends StatelessWidget {
  const _Pagina1({required this.nomeImperio});

  final String nomeImperio;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 24),
      const RetratoGeneral(tamanho: 200),
      const SizedBox(height: 18),
      const RotuloGeneral(),
      const SizedBox(height: 12),
      Text('Salve, governante do $nomeImperio.', textAlign: .center, style: _estiloTitulo),
      const SizedBox(height: 14),
      const Text(
        'Servi a muitos reis. Vi impérios nascerem do nada e outros caírem em um só dia. Agora sirvo a você.',
        textAlign: .center,
        style: _estiloCorpo,
      ),
    ],
  );
}

class _Pagina2 extends StatelessWidget {
  const _Pagina2({required this.dias});

  final int dias;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: .stretch,
    children: [
      const SizedBox(height: 16),
      Row(
        children: [
          const RetratoGeneral(tamanho: 72),
          const SizedBox(width: 12),
          // a duração real do round (o texto antigo dizia sempre 14 dias)
          Expanded(child: FalaGeneral('Em $dias dias, o mundo decide quem governa. Três coisas fazem um império.')),
        ],
      ),
      const SizedBox(height: 20),
      const _Pilar(
        icone: Icons.account_balance_outlined,
        titulo: 'Crescer',
        texto: 'Construa, explore novas províncias e deixe o tempo colher ouro, comida e gente.',
      ),
      const _Pilar(
        icone: Icons.shield_outlined,
        titulo: 'Proteger',
        texto: 'Erga a muralha, treine tropas e escolha como o império se defende.',
      ),
      const _Pilar(
        icone: Icons.flag_outlined,
        titulo: 'Conquistar',
        texto: 'Espione antes de agir e ataque na hora certa para ganhar prestígio.',
      ),
    ],
  );
}

class _Pilar extends StatelessWidget {
  const _Pilar({required this.icone, required this.titulo, required this.texto});

  final IconData icone;
  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
    margin: const .only(bottom: 12),
    padding: const .all(14),
    decoration: BoxDecoration(
      color: Cores.cartao,
      border: Border.all(color: Cores.borda),
      borderRadius: .circular(12),
    ),
    child: Row(
      crossAxisAlignment: .start,
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: const Color(0xFFF6E7E2),
          child: Icon(icone, color: Cores.carmim, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Text(titulo, style: estiloSecao.copyWith(color: Cores.texto)),
              const SizedBox(height: 3),
              Text(texto, style: const TextStyle(fontSize: 14, color: Cores.textoMedio, height: 1.4)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Pagina3 extends StatelessWidget {
  const _Pagina3({required this.passos});

  final int passos;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 24),
      const RetratoGeneral(tamanho: 170),
      const SizedBox(height: 18),
      Text('Vou te ensinar o básico em $passos passos.', textAlign: .center, style: _estiloTitulo),
      const SizedBox(height: 14),
      const Text(
        'Faça o que eu pedir e, a cada passo, você ganha um presente para o império.',
        textAlign: .center,
        style: _estiloCorpo,
      ),
    ],
  );
}
