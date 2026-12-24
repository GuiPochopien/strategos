import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'civilizacao_textos.dart';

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

  /// "Fundar império · CARTAGO" depois de escolher a civilização.
  String get _textoBotao {
    final c = widget.info.civilizacoes.where((c) => c.id == _civilizacao).firstOrNull;
    return c == null ? 'Fundar império' : 'Fundar império · ${civilizacaoExibida(c.nome)}';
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
              decoration: const InputDecoration(
                labelText: 'Nome do império',
                helperText: 'O nome que você escolher para o seu império, como "Império do Leste".',
              ),
              validator: (v) => _tamanho(v, 3, 30),
            ),
            const SizedBox(height: 20),
            const Text('Civilização', style: estiloTitulo),
            const SizedBox(height: 2),
            const Text(
              'A civilização do seu império. Define os bônus, as penalidades e a formação exclusiva.',
              style: TextStyle(fontSize: 12, color: Cores.textoSuave),
            ),
            const SizedBox(height: 6),
            const _Legenda(),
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
              if (_erro case final e?)
                Padding(
                  padding: const .only(bottom: 8),
                  child: Text(e, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              FilledButton(onPressed: _enviando ? null : _fundar, child: Text(_textoBotao)),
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
}

/// "▲ bônus  ▼ penalidade  ⛉ formação exclusiva", acima da lista.
class _Legenda extends StatelessWidget {
  const _Legenda();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [
        _ItemLegenda(icone: Icons.arrow_drop_up, texto: 'bônus', cor: Cores.verde),
        _ItemLegenda(icone: Icons.arrow_drop_down, texto: 'penalidade', cor: Cores.carmim),
        _ItemLegenda(icone: Icons.shield_outlined, texto: 'formação exclusiva', cor: _corFormacao),
      ],
    );
  }
}

class _ItemLegenda extends StatelessWidget {
  const _ItemLegenda({required this.icone, required this.texto, required this.cor});

  final IconData icone;
  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: .min,
    children: [
      Icon(icone, size: 16, color: cor),
      const SizedBox(width: 2),
      Text(texto, style: TextStyle(fontSize: 12, color: cor)),
    ],
  );
}

/// Texto da etiqueta de formação: ouro velho escurecido, para ler bem sobre o cartão.
const _corFormacao = Color(0xFF7A5E1F);

/// Uma civilização na lista: escudo, nome, lema e etiquetas de bônus, penalidades e formação.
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
    return Card(
      margin: .zero,
      color: escolhida ? const Color(0xFFFFFDF8) : Cores.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: .circular(12),
        side: BorderSide(color: escolhida ? Cores.carmim : Cores.borda, width: 1.5),
      ),
      clipBehavior: .antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Padding(
          padding: const .fromLTRB(14, 12, 6, 14),
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Row(
                children: [
                  Brasao(civilizacao: c.id, largura: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      children: [
                        Text(
                          civilizacaoExibida(c.nome),
                          style: const TextStyle(
                            fontFamily: 'Cinzel',
                            fontWeight: .w700,
                            fontSize: 17,
                            color: Cores.texto,
                          ),
                        ),
                        if (lemas[c.id] case final lema?)
                          Text(lema, style: const TextStyle(fontSize: 12.5, color: Cores.textoSuave)),
                      ],
                    ),
                  ),
                  Radio<String>(value: c.id),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const .only(right: 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in efeitosCivilizacao(c, padroes))
                      e.bonus
                          ? _Etiqueta(texto: e.texto, icone: Icons.arrow_drop_up, cor: Cores.verde, fundo: _fundoBonus)
                          : _Etiqueta(
                              texto: e.texto,
                              icone: Icons.arrow_drop_down,
                              cor: Cores.carmim,
                              fundo: _fundoPenalidade,
                            ),
                    for (final f in c.formacoes)
                      _Etiqueta(
                        texto: nomeFormacaoExclusiva(f),
                        icone: Icons.shield_outlined,
                        cor: _corFormacao,
                        borda: Cores.ouroVelho,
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

const _fundoBonus = Color(0xFFE6F0E8);
const _fundoPenalidade = Color(0xFFF6E3DF);

/// Etiqueta arredondada com ícone: verde (bônus), carmim (penalidade) ou contorno de ouro (formação).
class _Etiqueta extends StatelessWidget {
  const _Etiqueta({required this.texto, required this.icone, required this.cor, this.fundo, this.borda});

  final String texto;
  final IconData icone;
  final Color cor;
  final Color? fundo;
  final Color? borda;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const .fromLTRB(4, 4, 10, 4),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: .circular(999),
        border: borda == null ? null : Border.all(color: borda!),
      ),
      child: Row(
        mainAxisSize: .min,
        children: [
          Icon(icone, size: 16, color: cor),
          const SizedBox(width: 2),
          Flexible(
            child: Text(
              texto,
              style: TextStyle(fontSize: 12, fontWeight: .w600, color: cor),
            ),
          ),
        ],
      ),
    );
  }
}
