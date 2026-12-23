import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';

/// Primeira entrada no round: nome do jogador (só na primeira vez), nome do império e civilização.
class EntradaTela extends StatefulWidget {
  const EntradaTela({super.key, required this.api, required this.info, required this.aoEntrar});

  final JogoApi api;
  final InfoRound info;
  final VoidCallback aoEntrar;

  @override
  State<EntradaTela> createState() => _EntradaTelaState();
}

class _EntradaTelaState extends State<EntradaTela> {
  final _form = GlobalKey<FormState>();
  final _nomeJogador = TextEditingController();
  final _nomeImperio = TextEditingController();
  String? _civilizacao;
  bool _enviando = false;
  String? _erro;

  bool get _primeiraVez => widget.info.nomeExibicao == null;

  @override
  void dispose() {
    _nomeJogador.dispose();
    _nomeImperio.dispose();
    super.dispose();
  }

  Future<void> _fundar() async {
    if (!_form.currentState!.validate()) return;
    if (_civilizacao == null) {
      setState(() => _erro = 'Escolha uma civilização');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await widget.api.entrar(
        nomeExibicao: _primeiraVez ? _nomeJogador.text.trim() : null,
        nomeImperio: _nomeImperio.text.trim(),
        civilizacao: _civilizacao!,
      );
      widget.aoEntrar();
    } on ErroJogo catch (e) {
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Round ${widget.info.nome}')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const .all(20),
          children: [
            const Text('Fundar um império', style: estiloTitulo),
            const SizedBox(height: 12),
            if (_primeiraVez) ...[
              TextFormField(
                controller: _nomeJogador,
                decoration: const InputDecoration(labelText: 'Seu nome no jogo'),
                validator: (v) => _tamanho(v, 3, 24),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _nomeImperio,
              decoration: const InputDecoration(labelText: 'Nome do império'),
              validator: (v) => _tamanho(v, 3, 30),
            ),
            const SizedBox(height: 20),
            const Text('Civilização', style: estiloTitulo),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _civilizacao,
              onChanged: (v) => setState(() => _civilizacao = v),
              child: Column(
                children: [
                  for (final c in widget.info.civilizacoes)
                    Padding(
                      padding: const .only(bottom: 8),
                      child: Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: .circular(8),
                          side: BorderSide(
                            color: c.id == _civilizacao ? Cores.carmim : Cores.borda,
                            width: c.id == _civilizacao ? 1.5 : 1,
                          ),
                        ),
                        clipBehavior: .antiAlias,
                        child: RadioListTile<String>(
                          value: c.id,
                          controlAffinity: .trailing,
                          secondary: Brasao(casca: Casca.de(c.id), largura: 32),
                          title: Text(civilizacaoExibida(c.nome), style: const TextStyle(fontWeight: .w600)),
                          subtitle: Text(_descricao(c), style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
                          isThreeLine: true,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      // Fixo embaixo e dentro da área segura: não fica escondido atrás dos botões do Android.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const .fromLTRB(20, 8, 20, 12),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            children: [
              if (_erro case final e?)
                Padding(
                  padding: const .only(bottom: 8),
                  child: Text(e, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              FilledButton(onPressed: _enviando ? null : _fundar, child: const Text('Fundar império')),
            ],
          ),
        ),
      ),
    );
  }

  static String? _tamanho(String? v, int min, int max) {
    final n = (v ?? '').trim().length;
    return n < min || n > max ? 'Entre $min e $max caracteres' : null;
  }

  /// Exibe bônus e penalidades como vêm do config (ex.: "ouro mercados 1,12").
  static String _descricao(Civilizacao c) {
    String lista(Map<String, dynamic> m) =>
        m.isEmpty ? 'nenhum' : m.entries.map((e) => '${rotulo(e.key)} ${_valor(e.value)}').join(', ');
    return 'Bônus: ${lista(c.bonus)}\nPenalidade: ${lista(c.penalidade)}';
  }

  static String _valor(Object? v) => switch (v) {
    final num n => decimal(n, casas: n == n.roundToDouble() ? 0 : 2),
    final Map<String, dynamic> m => '(${m.entries.map((e) => '${rotulo(e.key)} ${_valor(e.value)}').join(', ')})',
    _ => '$v',
  };
}
