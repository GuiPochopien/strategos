import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api/jogo_api.dart';
import 'api/sessao.dart';
import 'modelos.dart';
import 'telas/entrada_tela.dart';
import 'telas/imperio_tela.dart';
import 'telas/login_tela.dart';

class StrategosApp extends StatelessWidget {
  const StrategosApp({super.key, required this.sessao, required this.api, this.demo = false});

  final Sessao sessao;
  final JogoApi api;

  /// Mostra uma faixa avisando que é o modo demonstração.
  final bool demo;

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: 'Strategos',
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: const Color(0xFF8B5A2B)),
        visualDensity: .compact,
      ),
      home: Portao(sessao: sessao, api: api),
    );
    if (!demo) return app;
    return Directionality(
      textDirection: .ltr,
      child: Banner(message: 'DEMO', location: .bottomStart, child: app),
    );
  }
}

/// Decide a tela inicial: login, entrada no round ou império.
class Portao extends StatefulWidget {
  const Portao({super.key, required this.sessao, required this.api});

  final Sessao sessao;
  final JogoApi api;

  @override
  State<Portao> createState() => _PortaoState();
}

class _PortaoState extends State<Portao> {
  late final StreamSubscription<bool> _inscricao;
  late bool _logado = widget.sessao.logado;
  Future<InfoRound>? _round;

  @override
  void initState() {
    super.initState();
    _inscricao = widget.sessao.mudancas.listen(
      (logado) => setState(() {
        _logado = logado;
        _round = null;
      }),
    );
  }

  @override
  void dispose() {
    _inscricao.cancel();
    super.dispose();
  }

  void _recarregar() {
    setState(() {
      _round = widget.api.round();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_logado) return LoginTela(sessao: widget.sessao);
    _round ??= widget.api.round();
    return FutureBuilder<InfoRound>(
      future: _round,
      builder: (context, snap) {
        if (snap.hasError) {
          return _Aviso(
            mensagem: snap.error.toString(),
            acao: ('Tentar de novo', _recarregar),
            sair: widget.sessao.sair,
          );
        }
        final info = snap.data;
        if (info == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        if (info.temImperio) return ImperioTela(api: widget.api, sair: widget.sessao.sair);
        if (info.podeEntrar) return EntradaTela(api: widget.api, info: info, aoEntrar: _recarregar);
        return _Aviso(
          mensagem: 'As inscrições do round "${info.nome}" estão encerradas. Aguarde o próximo round.',
          sair: widget.sessao.sair,
        );
      },
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.mensagem, required this.sair, this.acao});

  final String mensagem;
  final (String, VoidCallback)? acao;
  final Future<void> Function() sair;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Strategos')),
      body: Center(
        child: Padding(
          padding: const .all(24),
          child: Column(
            mainAxisSize: .min,
            children: [
              Text(mensagem, textAlign: .center),
              const SizedBox(height: 16),
              if (acao case (final rotulo, final f)) FilledButton(onPressed: f, child: Text(rotulo)),
              TextButton(onPressed: sair, child: const Text('Sair')),
            ],
          ),
        ),
      ),
    );
  }
}
