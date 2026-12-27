import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'componentes.dart';
import 'tutorial_cartao.dart';
import 'velho_general.dart';

/// Para onde leva o botão de um trecho do tutorial em rolagem.
enum DestinoTutorial { construir, explorar, treinar, defesa, demolir, imposto, atacar, alianca, ranking }

/// Tutorial em rolagem (Pacote B): uma página contínua em dez trechos, cada um com uma ideia, um número real do
/// império e uma ação. Rolar é livre; quem já conhece desce até o fim e recebe as recompensas que faltam (as
/// mesmas do tutorial em passos). Depois do tutorial, a página fica no menu como manual.
class TutorialRolagem extends StatelessWidget {
  const TutorialRolagem({super.key, required this.estado, required this.ir, required this.receberTudo});

  final EstadoImperio estado;

  /// Fecha a página e leva o jogador à ação do trecho.
  final void Function(DestinoTutorial destino) ir;

  /// Fim da página: entrega as recompensas que faltam (o mesmo que pular o tutorial).
  final VoidCallback receberTudo;

  /// Os passos do tutorial do config que cada trecho cobre (o passo some se o config não o tiver).
  static const _passosDoTrecho = {
    4: ['construir_mina', 'construir_fazenda_e_mercado'],
    5: ['explorar', 'treinar_tropas'],
    7: ['salvar_formacao'],
    8: ['espionar_imperio_treino'],
    9: ['montar_composicao', 'atacar_imperio_treino'],
  };

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final t = e.tutorial;
    final ec = e.economia;
    final (_, dias) = e.diaDoRound(DateTime.now());
    final minutos = ec == null ? null : (ec.msPorTurno / 60000).round();
    final energia = e.energia;
    final obra = ec?.obras['mina'];
    String saldo(String r) => variacaoQtd(e.producaoPorTurno[r] ?? 0);
    List<PassoTutorial> passos(int trecho) => [
      for (final nome in _passosDoTrecho[trecho] ?? const <String>[]) ...t.passos.where((p) => p.passo == nome),
    ];

    final trechos = <_Trecho>[
      _Trecho(
        titulo: 'O que está em jogo',
        fala:
            'Esta guerra dura $dias dias. No fim, vence quem tiver mais Domínio: terras, riqueza, exército e prestígio.',
        linhas: [('Duração da guerra', '$dias dias'), ('Termina', e.fimDoRound(DateTime.now()))],
        acao: ('Ver o ranking', DestinoTutorial.ranking),
      ),
      _Trecho(
        titulo: 'Seu império agora',
        fala: 'Quatro recursos sustentam tudo: ouro paga, comida alimenta, pedra constrói e ferro arma.',
        linhas: [
          for (final r in const ['ouro', 'comida', 'pedra', 'ferro']) (rotuloRecurso(r), qtd(e.recursos[r] ?? 0)),
        ],
      ),
      _Trecho(
        titulo: 'O tempo trabalha',
        fala: minutos == null
            ? 'Os turnos chegam sozinhos, mesmo com o app fechado. Gaste-os bem.'
            : 'A cada $minutos minutos o império produz e gasta sozinho, mesmo com o app fechado. '
                  'Toque num recurso no Império para ver quem produz e quem gasta.',
        linhas: [
          for (final r in const ['ouro', 'comida', 'pedra', 'ferro']) ('${rotuloRecurso(r)} por turno', saldo(r)),
        ],
      ),
      _Trecho(
        titulo: 'A corrente',
        fala: 'Cada obra gera alguma coisa e consome outra. Uma mina dá pedra e ferro, mas come comida e ouro.',
        linhas: [
          if (obra != null) ...[
            ('Uma mina custa', itensRecursos(obra.custo).join(', ')),
            ('Produz por turno', itensRecursos(obra.producao).join(', ')),
            if (obra.gasto.values.any((v) => v > 0)) ('Gasta por turno', itensRecursos(obra.gasto).join(', ')),
          ],
        ],
        acao: ('Construir', DestinoTutorial.construir),
        passos: passos(4),
      ),
      _Trecho(
        titulo: 'Gente',
        fala: 'Obras sem gente não produzem. Casas abrigam o povo; cada soldado é alguém que deixou de trabalhar.',
        linhas: [
          ('População', '${qtd(e.populacao)} de ${qtd(e.capacidadePopulacao)}'),
          if (ec != null) ...[
            ('Trabalhando', qtd(ec.trabalho.trabalhadores)),
            ('Soldados', qtd(ec.trabalho.soldados)),
            if (ec.trabalho.vagasSemGente > 0) ('Vagas sem gente', qtd(ec.trabalho.vagasSemGente)),
          ],
          ('Províncias', inteiro(e.provincias)),
        ],
        acao: ('Explorar', DestinoTutorial.explorar),
        acao2: ('Treinar tropas', DestinoTutorial.treinar),
        passos: passos(5),
      ),
      _Trecho(
        titulo: 'Quando falta',
        fala: 'Se um recurso cai sem parar, corte o que gasta: demolir uma obra, dispensar tropas ou baixar o imposto.',
        linhas: [
          for (final a in ec?.avisos ?? const <AvisoRecurso>[])
            if (a.acaba) ('${rotuloRecurso(a.recurso)} acaba', textoPrazoCurto(a.falta)),
          if (e.imposto case final i?) ('Imposto', '${inteiro((i.taxa * 100).round())}%'),
        ],
        acao: e.relogio ? ('Demolir', DestinoTutorial.demolir) : null,
        acao2: ('Imposto', DestinoTutorial.imposto),
      ),
      _Trecho(
        titulo: 'Enquanto você dorme',
        fala:
            'Os outros jogam enquanto você descansa. A muralha e a defesa trabalham por você; '
            'a trégua fecha as portas por um tempo; parecer fraco engana os espiões.',
        linhas: [('Muralha', 'nível ${inteiro(e.muralha)}'), ('Soldados em casa', qtd(e.militar.soldados))],
        acao: ('Escolher a defesa', DestinoTutorial.defesa),
        passos: passos(7),
      ),
      _Trecho(
        titulo: 'Conheça o inimigo',
        fala:
            'Ataque sem informação e perca o exército. Espione primeiro, mas lembre: o espião pode errar, '
            'e o inimigo pode fingir ser fraco.',
        linhas: [
          if (energia != null) ...[
            ('Energia', '${inteiro(e.turnos)} de ${inteiro(energia.maximo)}'),
            if (energia.acoes['espionar'] case final c?) ('Espionar gasta', '${numeroCurto(c)} de energia'),
          ],
          ('Espiões', qtd(e.tropas['espioes'] ?? 0)),
        ],
        acao: ('Ver os alvos', DestinoTutorial.atacar),
        passos: passos(8),
      ),
      _Trecho(
        titulo: 'A primeira batalha',
        fala: 'Ataque um império de treino com mais de um tipo de tropa. Depois, leia no relatório por que venceu.',
        linhas: [if (energia?.acoes['atacar'] case final c?) ('Atacar gasta', '${numeroCurto(c)} de energia')],
        acao: ('Atacar', DestinoTutorial.atacar),
        passos: passos(9),
      ),
      _Trecho(
        titulo: 'Você não está só',
        fala: 'Sozinho se vai rápido; em aliança se vai longe. Aliados não se atacam e dividem o que os espiões veem.',
        linhas: [('Sua aliança', e.alianca == null ? 'nenhuma' : '[${e.alianca!.sigla}] ${e.alianca!.nome}')],
        acao: ('Aliança', DestinoTutorial.alianca),
        acao2: ('Ranking', DestinoTutorial.ranking),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const TituloTela('TUTORIAL')),
      body: ListView(
        padding: const .fromLTRB(20, 8, 20, 32),
        children: [
          const Row(
            children: [
              RetratoGeneral(tamanho: 64),
              SizedBox(width: 12),
              Expanded(child: FalaGeneral('Desça com calma. Cada trecho mostra o seu império de verdade.')),
            ],
          ),
          const SizedBox(height: 16),
          for (final (i, tr) in trechos.indexed) ...[
            _CartaoTrecho(numero: i + 1, trecho: tr, ir: ir),
            const SizedBox(height: 14),
          ],
          if (t.passos.isNotEmpty && !t.concluido) ...[
            const Mensagem(.atencao, 'Atenção: ao receber agora, você ganha de uma vez as recompensas que faltam.'),
            const SizedBox(height: 10),
            FilledButton(
              key: const Key('receberTutorial'),
              onPressed: receberTudo,
              child: Text('Receber as recompensas (${t.passos.length - t.recebidos} passos)'),
            ),
          ] else
            const Mensagem(.feito, 'Feito: as recompensas do tutorial já são suas. Esta página fica no menu.'),
        ],
      ),
    );
  }
}

/// "7 h", "40 min".
String textoPrazoCurto(Duration d) => d.inHours >= 1 ? '${d.inHours} h' : '${d.inMinutes} min';

class _Trecho {
  const _Trecho({
    required this.titulo,
    required this.fala,
    this.linhas = const [],
    this.acao,
    this.acao2,
    this.passos = const [],
  });

  final String titulo;
  final String fala;
  final List<(String, String)> linhas;
  final (String, DestinoTutorial)? acao;
  final (String, DestinoTutorial)? acao2;

  /// Passos do tutorial que este trecho cobre, com a recompensa.
  final List<PassoTutorial> passos;
}

class _CartaoTrecho extends StatelessWidget {
  const _CartaoTrecho({required this.numero, required this.trecho, required this.ir});

  final int numero;
  final _Trecho trecho;
  final void Function(DestinoTutorial destino) ir;

  @override
  Widget build(BuildContext context) {
    final tr = trecho;
    return Container(
      padding: const .fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(10),
      ),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          TituloSecao('$numero. ${tr.titulo}'),
          FalaGeneral(tr.fala),
          if (tr.linhas.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final (rotulo, valor) in tr.linhas) LinhaValor(rotulo: rotulo, valor: valor, negrito: false),
          ],
          for (final p in tr.passos)
            LinhaValor(
              rotulo: p.recebido
                  ? 'Feito · ${textoRecompensa(p.recompensa)}'
                  : 'Presente · ${textoRecompensa(p.recompensa)}',
              valor: p.recebido ? 'recebido' : (p.cumprido ? 'a receber' : 'a fazer'),
              cor: p.recebido ? Cores.verde : Cores.ouroVelho,
            ),
          if (tr.acao != null || tr.acao2 != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                for (final (i, a) in [?tr.acao, ?tr.acao2].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      key: Key('trecho_${numero}_${a.$2.name}'),
                      onPressed: () => ir(a.$2),
                      child: Text(a.$1),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
