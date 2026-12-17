import 'package:material_ui/material_ui.dart';

import '../api/sessao.dart';
import '../tema.dart';

class LoginTela extends StatefulWidget {
  const LoginTela({super.key, required this.sessao});

  final Sessao sessao;

  @override
  State<LoginTela> createState() => _LoginTelaState();
}

class _LoginTelaState extends State<LoginTela> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  bool _criarConta = false;
  bool _enviando = false;
  String? _mensagem;

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _enviando = true;
      _mensagem = null;
    });
    try {
      final email = _email.text.trim();
      if (_criarConta) {
        final logou = await widget.sessao.criarConta(email, _senha.text);
        if (!logou) _mensagem = 'Conta criada. Confirme pelo link enviado ao seu e-mail e depois entre.';
      } else {
        await widget.sessao.entrar(email, _senha.text);
      }
    } catch (e) {
      _mensagem = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const .all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: .stretch,
                children: [
                  const Center(child: Brasao(casca: Casca(Cores.carmim, Cores.fundo), largura: 56)),
                  const SizedBox(height: 12),
                  Text('Strategos', style: texto.headlineMedium, textAlign: .center),
                  const SizedBox(height: 4),
                  const Text(
                    '“Toda guerra é baseada no engano.”',
                    style: TextStyle(fontStyle: .italic, color: Cores.textoSuave),
                    textAlign: .center,
                  ),
                  const SizedBox(height: 28),
                  TextFormField(
                    controller: _email,
                    decoration: const InputDecoration(labelText: 'E-mail'),
                    keyboardType: .emailAddress,
                    autofillHints: const [AutofillHints.email],
                    validator: (v) => (v ?? '').contains('@') ? null : 'Informe um e-mail',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _senha,
                    decoration: const InputDecoration(labelText: 'Senha'),
                    obscureText: true,
                    validator: (v) => (v ?? '').length >= 6 ? null : 'Mínimo de 6 caracteres',
                    onFieldSubmitted: (_) => _enviar(),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _enviando ? null : _enviar,
                    child: Text(_criarConta ? 'Criar conta' : 'Entrar'),
                  ),
                  TextButton(
                    onPressed: _enviando ? null : () => setState(() => _criarConta = !_criarConta),
                    child: Text(_criarConta ? 'Já tenho conta' : 'Criar uma conta'),
                  ),
                  if (_mensagem case final m?) Text(m, textAlign: .center),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
