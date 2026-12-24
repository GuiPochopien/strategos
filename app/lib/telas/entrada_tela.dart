import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'civilizacao_textos.dart';
import 'componentes.dart';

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

  /// "Fundar Império do Leste" (com o nome digitado).
  String get _textoBotao {
    final nome = _nomeImperio.text.trim();
    return nome.isEmpty ? 'Fundar império' : 'Fundar $nome';
  }

  @override
  void dispose() {
    _nomeJogador.dispose();
    _nomeImperio.dispose();
    super.dispose();
  }

  Future<void> _fundar() async {
    if (!_form.currentState!.validate()) return;
    if (_civilizacao == null) {
      setState(() => _erro = 'Falta escolher a civilização.');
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
            const Text('FUNDAR IMPÉRIO', style: estiloTituloTela),
            const SizedBox(height: 16),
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
              maxLength: 24,
              decoration: const InputDecoration(
                labelText: 'Nome do império',
                helperText: 'Até 24 letras. Os outros jogadores veem este nome.',
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
              validator: (v) => _tamanho(v, 3, 24),
            ),
            const SizedBox(height: 20),
            const TituloSecao('Civilização'),
            const Text('Define vantagens, desvantagens e uma formação exclusiva.', style: estiloNota),
            const SizedBox(height: 10),
            RadioGroup<String>(
              groupValue: _civilizacao,
              onChanged: (v) => setState(() => _civilizacao = v),
              child: Column(
                children: [
                  for (final c in widget.info.civilizacoes)
                    Padding(
                      padding: const .only(bottom: 10),
                      child: _CartaoCivilizacao(
                        civilizacao: c,
                        padroes: widget.info.padroes,
                        escolhida: c.id == _civilizacao,
                        aoTocar: () => setState(() => _civilizacao = c.id),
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
              if (_erro case final e?) ...[Mensagem(.falta, e), const SizedBox(height: 8)],
              FilledButton(onPressed: _enviando ? null : _fundar, child: Text(_textoBotao)),
            ],
          ),
        ),
      ),
    );
  }

  static String? _tamanho(String? v, int min, int max) {
    final n = (v ?? '').trim().length;
    return n < min || n > max ? 'Use de $min a $max letras.' : null;
  }
}

/// Uma civilização na lista: escudo, nome e lema; a escolhida abre com vantagens, desvantagens,
/// a formação exclusiva e as etiquetas (muralha máxima, turnos do ataque).
class _CartaoCivilizacao extends StatelessWidget {
  const _CartaoCivilizacao({
    required this.civilizacao,
    required this.padroes,
    required this.escolhida,
    required this.aoTocar,
  });

  final Civilizacao civilizacao;
  final Padroes padroes;
  final bool escolhida;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final c = civilizacao;
    final vantagens = vantagensCivilizacao(c);
    final desvantagens = desvantagensCivilizacao(c);
    return Card(
      margin: .zero,
      color: Cores.cartao,
      elevation: escolhida ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: .circular(12),
        side: BorderSide(color: escolhida ? Cores.carmim : Cores.borda, width: escolhida ? 2 : 1),
      ),
      clipBehavior: .antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Padding(
          padding: const .fromLTRB(14, 10, 6, 10),
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Row(
                children: [
                  Brasao(civilizacao: c.id, largura: escolhida ? 44 : 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      children: [
                        Text(
                          civilizacaoExibida(c.nome),
                          style: TextStyle(
                            fontFamily: 'Cinzel',
                            fontWeight: .w700,
                            fontSize: escolhida ? 18 : 16,
                            color: escolhida ? Cores.carmim : Cores.texto,
                          ),
                        ),
                        if (lemas[c.id] case final lema?) Text(lema, style: estiloNota),
                      ],
                    ),
                  ),
                  Radio<String>(value: c.id),
                ],
              ),
              if (escolhida)
                Padding(
                  padding: const .fromLTRB(0, 8, 8, 4),
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: [
                      const Divider(height: 1),
                      if (vantagens.isNotEmpty) ...[
                        const _Rotulo('VANTAGENS'),
                        for (final v in vantagens) _Efeito(texto: v, bonus: true),
                      ],
                      if (desvantagens.isNotEmpty) ...[
                        const _Rotulo('DESVANTAGENS'),
                        for (final d in desvantagens) _Efeito(texto: d, bonus: false),
                      ],
                      for (final f in c.formacoes) ...[
                        const _Rotulo('FORMAÇÃO EXCLUSIVA'),
                        Text(
                          nomeFormacaoExclusiva(f),
                          style: const TextStyle(fontSize: 15, fontWeight: .w700, color: Cores.texto),
                        ),
                        if (fraseFormacaoExclusiva(f) case final frase when frase.isNotEmpty)
                          Padding(
                            padding: const .only(top: 2),
                            child: Text(
                              frase,
                              style: const TextStyle(fontSize: 13, color: Cores.textoMedio, height: 1.35),
                            ),
                          ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [for (final t in etiquetasCivilizacao(c, padroes)) _Etiqueta(t)],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rótulo de seção dentro do cartão ("VANTAGENS").
class _Rotulo extends StatelessWidget {
  const _Rotulo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .only(top: 12, bottom: 4),
    child: Text(texto, style: estiloRotulo.copyWith(letterSpacing: 1, fontWeight: .w700)),
  );
}

/// "+ Ataque +5%" (verde) ou "− População máxima −10%" (vermelho).
class _Efeito extends StatelessWidget {
  const _Efeito({required this.texto, required this.bonus});

  final String texto;
  final bool bonus;

  @override
  Widget build(BuildContext context) {
    final cor = bonus ? Cores.verde : Cores.falta;
    return Padding(
      padding: const .symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: .start,
        children: [
          SizedBox(
            width: 18,
            child: Text(
              bonus ? '+' : '−',
              style: TextStyle(fontSize: 15, fontWeight: .w700, color: cor),
            ),
          ),
          Expanded(
            child: Text(texto, style: const TextStyle(fontSize: 14, color: Cores.texto)),
          ),
        ],
      ),
    );
  }
}

/// Etiqueta neutra arredondada ("Muralha até nível 20").
class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Container(
    padding: const .symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Cores.fundo,
      borderRadius: .circular(999),
      border: Border.all(color: Cores.borda),
    ),
    child: Text(texto, style: const TextStyle(fontSize: 12, color: Cores.textoMedio)),
  );
}
