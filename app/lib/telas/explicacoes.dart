import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'guia.dart';

/// Quadros da aba Império que abrem uma explicação ao toque.
enum Quadro { ouro, comida, pedra, ferro, populacao, moral, prestigio, riqueza, terreno, turnos }

/// O que um quadro é, como se ganha e como se perde: textos curtos (os detalhes ficam para o manual).
/// Os números que aparecem vêm do servidor (config do round); nenhum número de regra fica no app.
typedef Explicacao = ({String titulo, String valor, String oQueE, List<String> ganha, List<String> perde});

Explicacao explicacao(Quadro q, EstadoImperio e) => switch (q) {
  Quadro.ouro => (
    titulo: 'Ouro',
    valor: inteiro(e.recursos['ouro'] ?? 0),
    oQueE: 'A moeda do império.',
    ganha: ['Mercados', 'Províncias livres', 'Imposto da população', 'Saques'],
    perde: ['Construir, explorar e treinar', 'Manutenção das tropas (todo turno)', 'Ser saqueado'],
  ),
  Quadro.comida => (
    titulo: 'Comida',
    valor: inteiro(e.recursos['comida'] ?? 0),
    oQueE: 'Alimenta a população e o exército.',
    ganha: ['Fazendas', 'Províncias livres', 'Saques'],
    perde: ['A população come (todo turno)', 'As tropas comem (todo turno)', 'A marcha de cada ataque', 'Ser saqueado'],
  ),
  Quadro.pedra => (
    titulo: 'Pedra',
    valor: inteiro(e.recursos['pedra'] ?? 0),
    oQueE: 'Material de obra.',
    ganha: ['Minas (rendem mais em alguns terrenos)', 'Províncias livres', 'Saques'],
    perde: [
      'Construir (cada obra sai mais cara)',
      'Reforçar a muralha',
      'Manutenção da muralha (todo turno)',
      'Tropas de cerco',
      'Ser saqueado',
    ],
  ),
  Quadro.ferro => (
    titulo: 'Ferro',
    valor: inteiro(e.recursos['ferro'] ?? 0),
    oQueE: 'Material de armas.',
    ganha: ['Minas', 'Saques'],
    perde: ['Treinar tropas', 'Ser saqueado'],
  ),
  Quadro.populacao => (
    titulo: 'População',
    valor: inteiro(e.populacao),
    oQueE: 'Seus habitantes: pagam imposto e formam o exército.',
    ganha: [
      'Cresce a cada turno gasto, se houver comida',
      'Casas e províncias aumentam o máximo',
      'Imposto baixo acelera o crescimento',
    ],
    perde: ['Fome', 'Imposto alto freia o crescimento'],
  ),
  Quadro.moral => (
    titulo: 'Moral',
    valor: inteiro(e.moral),
    oQueE: 'O ânimo do império: com moral alta, as tropas lutam melhor.',
    ganha: ['Exercício militar', 'Vitórias', 'Imposto baixo'],
    perde: ['Derrotas', 'Dias sem nenhuma ação militar', 'Fome', 'Imposto alto'],
  ),
  Quadro.prestigio => (
    titulo: 'Prestígio',
    valor: inteiro(e.prestigio),
    oQueE: 'A fama do império: conta no ranking e compra estratagemas.',
    ganha: ['Explorar e construir', 'Vencer batalhas e defender-se', 'Espionar com sucesso'],
    perde: ['Um pouco a cada virada de dia', 'Comprar estratagemas'],
  ),
  Quadro.riqueza => (
    titulo: 'Riqueza',
    valor: inteiro(e.riquezaPorTurno),
    oQueE: 'Uma nota do tamanho da sua economia (não é dinheiro guardado). Conta no ranking.',
    ganha: ['Mais construções e províncias'],
    perde: ['Perder províncias e construções'],
  ),
  Quadro.terreno => (
    titulo: 'Terreno',
    valor: rotulo(e.terreno),
    oQueE: 'Sorteado quando o império foi fundado; não muda.',
    ganha: [
      'Terrenos altos (colina, montanha) defendem melhor e têm minas mais produtivas',
      'Floresta também ajuda a defesa',
    ],
    perde: ['Na planície, a cavalaria inimiga ataca mais forte'],
  ),
  Quadro.turnos => (
    titulo: 'Turnos',
    valor: '${e.turnos}/${e.turnosMaximo}',
    oQueE: 'A energia do império: toda ação gasta turnos, e cada turno gasto faz o império produzir.',
    ganha: [
      '1 turno a cada ${inteiro((60 / e.turnosPorHora).round())} minutos, mesmo com o app fechado',
      'Até ${e.turnosMaximo} guardados (${inteiro((e.turnosMaximo / e.turnosPorHora).round())} horas)',
    ],
    perde: ['Qualquer ação (governar, construir, atacar…)', 'Contador cheio: os que chegariam se perdem'],
  ),
};

/// Abre a folha do quadro. No ouro, [api] e [aoMudarImposto] dão acesso ao imposto.
Future<void> mostrarExplicacao(
  BuildContext context,
  Quadro q,
  EstadoImperio e, {
  JogoApi? api,
  VoidCallback? aoMudarImposto,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Cores.fundo,
  shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
  builder: (contexto) {
    final x = explicacao(q, e);
    final imposto = e.imposto;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const .fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            Row(
              children: [
                Expanded(child: Text(x.titulo, style: estiloTitulo.copyWith(fontSize: 20))),
                Text(x.valor, style: estiloNumero.copyWith(fontSize: 22)),
              ],
            ),
            const SizedBox(height: 8),
            Text(x.oQueE, style: const TextStyle(fontSize: 14, height: 1.4)),
            const SizedBox(height: 12),
            _Lista(titulo: 'Ganha com', itens: x.ganha, bonus: true),
            const SizedBox(height: 8),
            _Lista(titulo: 'Perde com', itens: x.perde, bonus: false),
            if (q == Quadro.ouro && api != null && imposto != null && imposto.ajustavel) ...[
              const SizedBox(height: 8),
              _LinhaImposto(
                imposto: imposto,
                ajustar: () async {
                  Navigator.of(contexto).pop();
                  if (!GuiaControlador.permite(context, 'imposto')) return;
                  final mudou = await mostrarImposto(context, api: api, imposto: imposto);
                  if (mudou) aoMudarImposto?.call();
                },
              ),
            ],
          ],
        ),
      ),
    );
  },
);

class _Lista extends StatelessWidget {
  const _Lista({required this.titulo, required this.itens, required this.bonus});

  final String titulo;
  final List<String> itens;
  final bool bonus;

  @override
  Widget build(BuildContext context) {
    final cor = bonus ? Cores.verde : Cores.carmim;
    return Container(
      padding: const .fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(10),
      ),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Row(
            children: [
              Icon(bonus ? Icons.arrow_drop_up : Icons.arrow_drop_down, color: cor, size: 22),
              Text(
                titulo,
                style: TextStyle(fontWeight: .w600, fontSize: 13, color: cor),
              ),
            ],
          ),
          for (final i in itens)
            Padding(
              padding: const .only(left: 8, top: 4),
              child: Text('•  $i', style: const TextStyle(fontSize: 13.5, height: 1.35)),
            ),
        ],
      ),
    );
  }
}

class _LinhaImposto extends StatelessWidget {
  const _LinhaImposto({required this.imposto, required this.ajustar});

  final Imposto imposto;
  final VoidCallback ajustar;

  @override
  Widget build(BuildContext context) => Container(
    padding: const .fromLTRB(14, 6, 8, 6),
    decoration: BoxDecoration(
      color: Cores.cartao,
      border: Border.all(color: Cores.borda),
      borderRadius: .circular(10),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Imposto '),
                TextSpan(
                  text: percentual(imposto.taxa),
                  style: const TextStyle(fontWeight: .w700),
                ),
              ],
            ),
          ),
        ),
        OutlinedButton(
          onPressed: ajustar,
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
          child: const Text('Ajustar'),
        ),
      ],
    ),
  );
}

/// Folha do imposto: escolhe a taxa, vê o efeito (o ouro por turno vem da prévia do servidor) e confirma.
/// Devolve true se a taxa mudou.
Future<bool> mostrarImposto(BuildContext context, {required JogoApi api, required Imposto imposto}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
      builder: (_) => FolhaImposto(api: api, imposto: imposto),
    ) ??
    false;

class FolhaImposto extends StatefulWidget {
  const FolhaImposto({super.key, required this.api, required this.imposto});

  final JogoApi api;
  final Imposto imposto;

  @override
  State<FolhaImposto> createState() => _FolhaImpostoState();
}

class _FolhaImpostoState extends State<FolhaImposto> {
  late int _pontos = _emPontos(widget.imposto.taxa);
  ResultadoAcao? _previa;
  bool _ocupado = false;
  String? _erro;

  static int _emPontos(double taxa) => (taxa * 100).round();

  List<int> get _opcoes {
    final i = widget.imposto;
    final passo = _emPontos(i.passo);
    return [for (var p = _emPontos(i.minima); p <= _emPontos(i.maxima); p += passo) p];
  }

  @override
  void initState() {
    super.initState();
    _verEfeito();
  }

  Future<void> _executar(Future<void> Function() f) async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await f();
    } on ErroJogo catch (e) {
      _erro = e.mensagem;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _verEfeito() => _executar(() async {
    final pontos = _pontos;
    final r = await widget.api.previa(DefinirImposto(pontos));
    if (pontos == _pontos) _previa = r;
  });

  Future<void> _confirmar() => _executar(() async {
    final r = await widget.api.acao(DefinirImposto(_pontos));
    if (!mounted) return;
    switch (r) {
      case AcaoAceita():
        Navigator.of(context).pop(true);
      case AcaoRecusada(:final mensagem):
        _erro = mensagem;
    }
  });

  @override
  Widget build(BuildContext context) {
    final i = widget.imposto;
    final taxa = _pontos / 100;
    final moral = i.moralPorTurno(taxa);
    final crescimento = i.fatorCrescimento(taxa) - 1;
    final ouro = switch (_previa) {
      AcaoAceita(:final ouroPorTurnoDepois?) => ouroPorTurnoDepois,
      _ => null,
    };
    return SafeArea(
      child: Padding(
        padding: const .fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            Text('Imposto', style: estiloTitulo.copyWith(fontSize: 20)),
            const SizedBox(height: 4),
            const Text(
              'Imposto alto rende mais ouro, mas tira moral e freia a população. Imposto baixo faz o contrário.',
              style: TextStyle(fontSize: 13, color: Cores.textoSuave),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in _opcoes)
                  ChoiceChip(
                    label: Text('$p%'),
                    selected: p == _pontos,
                    onSelected: _ocupado
                        ? null
                        : (_) {
                            setState(() {
                              _pontos = p;
                              _previa = null;
                            });
                            _verEfeito();
                          },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            CaixaLinhas(
              linhas: [
                ('Ouro por turno', ouro == null ? '…' : variacao(ouro)),
                ('Moral por turno', moral == 0 ? 'sem mudança' : variacao(moral, casas: 2)),
                (
                  'Crescimento da população',
                  crescimento.abs() < 1e-9
                      ? 'normal'
                      : '${percentual(crescimento.abs())} ${crescimento > 0 ? 'mais rápido' : 'mais devagar'}',
                ),
              ],
            ),
            if (_erro case final e?) ...[
              const SizedBox(height: 8),
              Text(e, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _ocupado || _pontos == _emPontos(i.taxa) ? null : _confirmar,
              child: Text('Mudar imposto para $_pontos%'),
            ),
          ],
        ),
      ),
    );
  }
}
