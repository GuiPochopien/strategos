import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Login do jogador. As telas só conhecem esta interface.
abstract interface class Sessao {
  bool get logado;

  /// Emite a cada login ou logout.
  Stream<bool> get mudancas;

  Future<void> entrar(String email, String senha);

  /// Cria a conta. Devolve false se o Supabase exigir confirmação por e-mail antes do login.
  Future<bool> criarConta(String email, String senha);

  Future<void> sair();
}

class SupabaseSessao implements Sessao {
  SupabaseSessao(this._auth);

  final GoTrueClient _auth;

  @override
  bool get logado => _auth.currentSession != null;

  @override
  Stream<bool> get mudancas => _auth.onAuthStateChange.map((e) => e.session != null);

  @override
  Future<void> entrar(String email, String senha) =>
      _comMensagem(() => _auth.signInWithPassword(email: email, password: senha));

  @override
  Future<bool> criarConta(String email, String senha) async {
    final r = await _comMensagem(() => _auth.signUp(email: email, password: senha));
    return r.session != null;
  }

  @override
  Future<void> sair() => _auth.signOut();

  Future<T> _comMensagem<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on AuthException catch (e) {
      throw Exception(e.message);
    }
  }
}
