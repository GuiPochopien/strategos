import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../modelos.dart';
import 'jogo_api.dart';
import 'sessao.dart';

/// Modo demonstração: mostra as telas com respostas reais do servidor gravadas em
/// `assets/demo/` (geradas a partir do banco local). Nada é calculado nem gravado.
class DemoJogoApi implements JogoApi {
  DemoJogoApi({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  bool _entrou = false;

  static const _avisoAcao =
      'Modo demonstração: as ações não são executadas. Ligue o app a um servidor Supabase para jogar.';

  Future<Map<String, dynamic>> _ler(String nome) async =>
      jsonDecode(await _bundle.loadString('assets/demo/$nome.json')) as Map<String, dynamic>;

  @override
  Future<InfoRound> round() async => InfoRound.fromJson(await _ler(_entrou ? 'round' : 'round_sem_imperio'));

  @override
  Future<EstadoImperio> estado() async => EstadoImperio.fromJson(await _ler('estado'));

  @override
  Future<ResultadoAcao> previa(PedidoAcao pedido) async {
    if (pedido case Construir(tipo: 'mercado', n: 5)) {
      return ResultadoAcao.fromJson(await _ler('previa_construir'));
    }
    throw const ErroJogo('demo', 'Modo demonstração: só há prévia de exemplo para construir 5 mercados.');
  }

  @override
  Future<ResultadoAcao> acao(PedidoAcao pedido) async => throw const ErroJogo('demo', _avisoAcao);

  @override
  Future<void> entrar({String? nomeExibicao, required String nomeImperio, required String civilizacao}) async {
    _entrou = true;
  }
}

/// Sessão de demonstração: aceita qualquer e-mail e senha.
class DemoSessao implements Sessao {
  final _mudancas = StreamController<bool>.broadcast();
  bool _logado = false;

  @override
  bool get logado => _logado;

  @override
  Stream<bool> get mudancas => _mudancas.stream;

  void _definir(bool v) {
    _logado = v;
    _mudancas.add(v);
  }

  @override
  Future<void> entrar(String email, String senha) async => _definir(true);

  @override
  Future<bool> criarConta(String email, String senha) async {
    _definir(true);
    return true;
  }

  @override
  Future<void> sair() async => _definir(false);
}
