import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import 'painel_acao.dart';

/// Tela principal: números do império (todos vindos do servidor) e o painel de ações.
class ImperioTela extends StatefulWidget {
  const ImperioTela({super.key, required this.api, required this.sair});

  final JogoApi api;
  final Future<void> Function() sair;

  @override
  State<ImperioTela> createState() => _ImperioTelaState();
}

class _ImperioTelaState extends State<ImperioTela> {
  late Future<EstadoImperio> _estado = widget.api.estado();

  void _recarregar() {
    setState(() {
      _estado = widget.api.estado();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<EstadoImperio>(
      future: _estado,
      builder: (context, snap) {
        final e = snap.data;
        return Scaffold(
          appBar: AppBar(
            title: Text(e?.nome ?? 'Strategos'),
            actions: [
              IconButton(onPressed: _recarregar, icon: const Icon(Icons.refresh), tooltip: 'Atualizar'),
              IconButton(onPressed: widget.sair, icon: const Icon(Icons.logout), tooltip: 'Sair'),
            ],
          ),
          body: switch (snap) {
            AsyncSnapshot(hasError: true, :final error) => Center(child: Text('$error')),
            AsyncSnapshot(data: final e?) => RefreshIndicator(
              onRefresh: () async => _recarregar(),
              child: _Conteudo(estado: e, api: widget.api, recarregar: _recarregar),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        );
      },
    );
  }
}

class _Conteudo extends StatelessWidget {
  const _Conteudo({required this.estado, required this.api, required this.recarregar});

  final EstadoImperio estado;
  final JogoApi api;
  final VoidCallback recarregar;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final texto = Theme.of(context).textTheme;
    return ListView(
      padding: const .all(12),
      children: [
        Text('${e.civilizacao} · ${e.terreno} · round ${e.roundNome}', style: texto.bodySmall),
        const SizedBox(height: 8),
        _Turnos(estado: e, aoGanharTurno: recarregar),
        _Secao(
          titulo: 'Recursos',
          linhas: [
            for (final r in recursos)
              (rotulo(r), inteiro(e.recursos[r] ?? 0), '${variacao(e.producaoPorTurno[r] ?? 0)}/turno'),
          ],
        ),
        _Secao(
          titulo: 'Império',
          linhas: [
            ('Províncias', inteiro(e.provincias), '${inteiro(e.provinciasLivres)} livres'),
            ('População', inteiro(e.populacao), 'máx. ${inteiro(e.capacidadePopulacao)}'),
            ('Moral', decimal(e.moral), null),
            ('Prestígio', decimal(e.prestigio), null),
          ],
        ),
        _Secao(
          titulo: 'Construções',
          linhas: [for (final t in e.tiposConstrucao) (rotulo(t), inteiro(e.construcoes[t] ?? 0), null)],
        ),
        if (e.tropas.isNotEmpty)
          _Secao(
            titulo: 'Tropas',
            linhas: [for (final MapEntry(:key, :value) in e.tropas.entries) (rotulo(key), inteiro(value), null)],
          ),
        _Secao(
          titulo: 'Custos agora',
          linhas: [
            (
              'Construir (cada)',
              'ouro ${inteiro((e.custoConstruir['ouro'] ?? 0).ceil())}, pedra ${inteiro((e.custoConstruir['pedra'] ?? 0).ceil())}',
              '${inteiro(e.custoConstruir['turnos'] ?? 0)} turno(s)',
            ),
            (
              'Explorar (próxima)',
              'ouro ${inteiro((e.custoExplorar['ouro'] ?? 0).ceil())}',
              '${inteiro(e.custoExplorar['turnos'] ?? 0)} turnos',
            ),
          ],
        ),
        PainelAcao(api: api, tiposConstrucao: e.tiposConstrucao, aoExecutar: recarregar),
      ],
    );
  }
}

/// Turnos disponíveis e contagem até o próximo; ao chegar a zero, pede o estado de novo.
class _Turnos extends StatefulWidget {
  const _Turnos({required this.estado, required this.aoGanharTurno});

  final EstadoImperio estado;
  final VoidCallback aoGanharTurno;

  @override
  State<_Turnos> createState() => _TurnosState();
}

class _TurnosState extends State<_Turnos> {
  Timer? _timer;
  DateTime? _proximo;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  @override
  void didUpdateWidget(_Turnos antigo) {
    super.didUpdateWidget(antigo);
    if (!identical(antigo.estado, widget.estado)) _iniciar();
  }

  void _iniciar() {
    _timer?.cancel();
    final ms = widget.estado.msAteProximoTurno;
    _proximo = ms == null ? null : DateTime.now().add(Duration(milliseconds: ms));
    if (_proximo == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (DateTime.now().isAfter(_proximo!)) {
        _timer?.cancel();
        widget.aoGanharTurno();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.estado;
    final proximo = _proximo;
    return Card(
      child: ListTile(
        title: Text('${e.turnos} turnos', style: Theme.of(context).textTheme.titleLarge),
        subtitle: Text(
          proximo == null
              ? 'No máximo (${e.turnosMaximo}): turnos não acumulam mais'
              : 'Próximo em ${duracao(proximo.difference(DateTime.now()))} · máximo ${e.turnosMaximo}',
        ),
      ),
    );
  }
}

class _Secao extends StatelessWidget {
  const _Secao({required this.titulo, required this.linhas});

  final String titulo;

  /// (rótulo, valor, detalhe opcional)
  final List<(String, String, String?)> linhas;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const .all(12),
        child: Column(
          crossAxisAlignment: .stretch,
          children: [
            Text(titulo, style: Theme.of(context).textTheme.titleMedium),
            for (final (rotulo, valor, detalhe) in linhas)
              Padding(
                padding: const .symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(rotulo)),
                    Text(valor, style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                    if (detalhe != null)
                      SizedBox(
                        width: 120,
                        child: Text(detalhe, textAlign: .end, style: Theme.of(context).textTheme.bodySmall),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
