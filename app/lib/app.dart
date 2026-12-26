import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api/jogo_api.dart';
import 'api/sessao.dart';
import 'modelos.dart';
import 'tema.dart';
import 'telas/encerramento_tela.dart';
import 'telas/entrada_tela.dart';
import 'telas/jogo_tela.dart';
import 'telas/login_tela.dart';
import 'telas/guia.dart';

class StrategosApp extends StatelessWidget {
  const StrategosApp({super.key, required this.sessao, required this.api, this.demo = false});

  final Sessao sessao;
  final JogoApi api;

  /// Mostra uma faixa avisando que é o modo demonstração.
  final bool demo;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Strategos',
      theme: temaStrategos(),
      // O protótipo é de celular: no navegador largo, a coluna fica no centro.
      builder: (context, child) => GuiaEscopo(
        child: ColoredBox(
          color: Cores.borda,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: .stretch,
                children: [
                  if (demo) const _FaixaDemo(),
                  // nada embaixo dos botões do celular (pedido do dono): a área deles fica de fora em todas as telas,
                  // folhas e páginas; o fundo continua o do pergaminho
                  Expanded(
                    child: ColoredBox(
                      color: Cores.fundo,
                      child: SafeArea(top: false, child: child!),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      home: Portao(sessao: sessao, api: api),
    );
  }
}

class _FaixaDemo extends StatelessWidget {
  const _FaixaDemo();

  @override
  Widget build(BuildContext context) {
    return const Material(
      color: Cores.ouroVelho,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: .symmetric(vertical: 3),
          child: Text(
            'Modo demonstração: respostas de exemplo, nada é gravado',
            textAlign: .center,
            style: TextStyle(fontSize: 11, fontWeight: .w600, color: Cores.texto),
          ),
        ),
      ),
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
  bool _resultadoVisto = false;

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
        if (snap.error case ErroJogo(codigo: 'sem_round_ativo')) {
          // entre um round e outro: o resultado do último, se o jogador jogou
          return _ResultadoAnterior(
            api: widget.api,
            alternativa: _Aviso(
              mensagem: 'Nenhum round em andamento. Aguarde o próximo.',
              acao: ('Tentar de novo', _recarregar),
              sair: widget.sessao.sair,
            ),
          );
        }
        if (snap.hasError) {
          return _Aviso(
            mensagem: snap.error.toString(),
            acao: ('Tentar de novo', _recarregar),
            sair: widget.sessao.sair,
          );
        }
        final info = snap.data;
        if (info == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        if (info.temImperio) return JogoTela(api: widget.api, sair: widget.sessao.sair);
        final semImperio = info.podeEntrar
            ? EntradaTela(api: widget.api, info: info, aoEntrar: _recarregar)
            : _Aviso(
                mensagem: 'As inscrições do round "${info.nome}" estão encerradas. Aguarde o próximo round.',
                sair: widget.sessao.sair,
              );
        // round novo e ainda sem império: antes, o resultado do round anterior (uma vez por abertura do app)
        if (_resultadoVisto) return semImperio;
        return _ResultadoAnterior(
          api: widget.api,
          alternativa: semImperio,
          entrar: info.podeEntrar ? () => setState(() => _resultadoVisto = true) : null,
          continuar: () => setState(() => _resultadoVisto = true),
        );
      },
    );
  }
}

/// Resultado do último round do jogador (EncerramentoTela); sem nenhum, a [alternativa].
class _ResultadoAnterior extends StatefulWidget {
  const _ResultadoAnterior({required this.api, required this.alternativa, this.entrar, this.continuar});

  final JogoApi api;
  final Widget alternativa;
  final VoidCallback? entrar;
  final VoidCallback? continuar;

  @override
  State<_ResultadoAnterior> createState() => _ResultadoAnteriorState();
}

class _ResultadoAnteriorState extends State<_ResultadoAnterior> {
  late final Future<Encerramento?> _resultado = widget.api.encerramento().then<Encerramento?>(
    (r) => r,
    onError: (Object _) => null,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Encerramento?>(
    future: _resultado,
    builder: (context, snap) {
      if (snap.connectionState != .done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      final r = snap.data;
      if (r == null) return widget.alternativa;
      return EncerramentoTela(
        encerramento: r,
        entrarNoProximo: widget.entrar,
        voltar: widget.continuar == null ? null : ('Continuar', widget.continuar!),
      );
    },
  );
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
