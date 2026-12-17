import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api/demo.dart';
import 'api/supabase_jogo_api.dart';
import 'api/sessao.dart';
import 'app.dart';

/// Configuração por --dart-define (nada de chave no código):
///   `--dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co`
///   `--dart-define=SUPABASE_KEY=CHAVE-PUBLICAVEL` (a chave anon/publishable do projeto)
/// Sem essas duas, o app abre no modo demonstração.
const _url = String.fromEnvironment('SUPABASE_URL');
const _chave = String.fromEnvironment('SUPABASE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_url.isEmpty || _chave.isEmpty) {
    runApp(StrategosApp(sessao: DemoSessao(), api: DemoJogoApi(), demo: true));
    return;
  }
  final supabase = await Supabase.initialize(url: _url, publishableKey: _chave);
  runApp(StrategosApp(sessao: SupabaseSessao(supabase.client.auth), api: SupabaseJogoApi(supabase.client)));
}
