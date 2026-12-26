import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'guia.dart';
import 'painel_acao.dart';
import 'treino_folha.dart';

/// Predefinições de ataque e de defesa (decisão 31): três posições; a primeira é da formação própria da
/// civilização, se ela tiver uma. Cada uma guarda quantas tropas de cada tipo vão e a formação, que só vale
/// se a composição tem a parte mínima de cada tropa que ela pede.

Future<T?> _folha<T>(BuildContext context, Widget conteudo) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Cores.fundo,
  shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
  showDragHandle: true,
  builder: (context) => Padding(
    padding: .only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(child: conteudo),
  ),
);

/// A posição [posicao] é a da formação própria da civilização.
bool posicaoDaCivilizacao(EstadoImperio e, int posicao) => e.posicaoCivilizacao != null && posicao == 0;

/// Posição em que o guia do tutorial pede para salvar a defesa: a da civilização, se for de defesa;
/// senão a primeira livre fora dela.
int posicaoParaDefesa(EstadoImperio e) {
  if (e.posicaoCivilizacao case (defesa: true, formacao: _)) return 0;
  for (final (i, p) in e.predefinicoes.indexed) {
    if (!posicaoDaCivilizacao(e, i) && p == null) return i;
  }
  return e.predefinicoes.length - 1;
}

/// Seção da aba Exército: a defesa em uso e as três predefinições.
class PredefinicoesSecao extends StatelessWidget {
  const PredefinicoesSecao({super.key, required this.estado, required this.editar, required this.escolherDefesa});

  final EstadoImperio estado;
  final void Function(int posicao) editar;
  final VoidCallback escolherDefesa;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final guiado = GuiaControlador.of(context)?.guiaFormacao ?? false;
    final defesa = e.defesa;
    final alvoGuia = posicaoParaDefesa(e);
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        const TituloSecao('Defesa'),
        BotaoAcao(
          titulo: defesa?.nome ?? 'Todas as tropas',
          detalhe: defesa == null
              ? 'Sem formação. Todas as tropas em casa defendem.'
              : '${nomeFormacao(defesa.formacao)} · ${descreverTropas(defesa.tropas)}',
          aoTocar: e.predefinicoes.any((p) => p?.defesa ?? false) ? escolherDefesa : null,
        ),
        const SizedBox(height: 16),
        const TituloSecao('Predefinições'),
        const Text(
          'Monte como suas tropas atacam ou defendem. A formação só vale com a parte mínima de cada tropa.',
          style: estiloNota,
        ),
        const SizedBox(height: 8),
        for (final (i, p) in e.predefinicoes.indexed) ...[
          AlvoGuia(
            ativo: guiado && i == alvoGuia,
            texto: 'Toque para montar a sua defesa: quantas tropas e qual formação.',
            child: OpcaoEscolha(
              titulo: switch ((p, posicaoDaCivilizacao(e, i))) {
                (final p?, _) => '${i + 1}. ${p.nome}',
                (null, true) => '${i + 1}. ${nomeFormacao(e.posicaoCivilizacao!.formacao)} (da civilização)',
                (null, false) => '${i + 1}. Livre',
              },
              detalhe: switch (p) {
                final p? =>
                  '${p.defesa ? 'Defesa' : 'Ataque'}${i == e.defesaAtiva ? ' em uso' : ''} · '
                      '${nomeFormacao(p.formacao)} · ${descreverTropas(p.tropas)}',
                null => 'Toque para criar',
              },
              selecionada: i == e.defesaAtiva,
              aoTocar: () => editar(i),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// Folha para criar, mudar ou apagar a predefinição da posição [posicao]. Devolve o resumo ("Feito: …").
Future<String?> editarPredefinicao(
  BuildContext context, {
  required JogoApi api,
  required EstadoImperio estado,
  required int posicao,
}) => _folha(context, _EditarPredefinicao(api: api, estado: estado, posicao: posicao));

class _EditarPredefinicao extends StatefulWidget {
  const _EditarPredefinicao({required this.api, required this.estado, required this.posicao});

  final JogoApi api;
  final EstadoImperio estado;
  final int posicao;

  @override
  State<_EditarPredefinicao> createState() => _EditarPredefinicaoState();
}

class _EditarPredefinicaoState extends State<_EditarPredefinicao> {
  late final EstadoImperio _e = widget.estado;
  late final Predefinicao? _atual = _e.predefinicoes.elementAtOrNull(widget.posicao);
  late final bool _fixa = posicaoDaCivilizacao(_e, widget.posicao);
  late final List<String> _tipos = [
    for (final t in _e.militar.tiposTropa)
      if (t != 'espioes') t,
  ];

  /// De defesa? Na posição da civilização, o papel segue a formação dela; numa nova, defesa se ainda não há uma.
  late bool _defesa = switch ((_atual, _e.posicaoCivilizacao)) {
    _ when _fixa => _e.posicaoCivilizacao!.defesa,
    (final p?, _) => p.defesa,
    _ => !_e.predefinicoes.any((p) => p?.defesa ?? false),
  };
  late String? _formacao = _fixa ? _e.posicaoCivilizacao!.formacao : _atual?.formacao;
  late final _nome = TextEditingController(text: _atual?.nome ?? _nomePadrao());
  late final Map<String, TextEditingController> _campos = {
    // começa com o que já estava salvo ou com tudo o que o império tem em casa
    for (final t in _tipos)
      t: TextEditingController(text: '${_atual == null ? _e.tropas[t] ?? 0 : _atual.tropas[t] ?? 0}'),
  };
  bool _ocupado = false;
  String? _erro;

  String _nomePadrao() =>
      _fixa ? nomeFormacao(_e.posicaoCivilizacao!.formacao) : '${_defesa ? 'Defesa' : 'Ataque'} ${widget.posicao + 1}';

  @override
  void dispose() {
    _nome.dispose();
    for (final c in _campos.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, int> get _tropas => {
    for (final MapEntry(:key, :value) in _campos.entries) key: (int.tryParse(value.text) ?? 0).clamp(0, 1 << 30),
  };

  List<Formacao> get _formacoes {
    final todas = _defesa ? _e.combate.formacoesDefesa : _e.combate.formacoesAtaque;
    return _fixa
        ? [
            for (final f in todas)
              if (f.id == _formacao) f,
          ]
        : todas;
  }

  void _mudou() => setState(() => _erro = null);

  void _somar(String tipo, int delta) {
    final c = _campos[tipo]!;
    c.text = '${((int.tryParse(c.text) ?? 0) + delta).clamp(0, 1 << 30)}';
    _mudou();
  }

  Future<void> _enviar(Predefinicao? p) async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final r = await widget.api.acaoCombate(SalvarPredefinicao(widget.posicao, p));
      if (!mounted) return;
      switch (r) {
        case CombateAceito():
          Navigator.of(context).pop(p == null ? 'Feito: "${_atual?.nome}" apagada.' : 'Feito: "${p.nome}" salva.');
        case CombateRecusado(:final motivo, :final mensagem):
          setState(() => _erro = textoRecusa(motivo, mensagem).$2);
      }
    } on ErroJogo catch (e) {
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final guiado = GuiaControlador.of(context)?.guiaFormacao ?? false;
    final tropas = _tropas;
    final total = tropas.values.fold(0, (s, q) => s + q);
    final escolhida = _formacoes.where((f) => f.id == _formacao).firstOrNull;
    final formacaoVale = escolhida == null || escolhida.atende(tropas);
    final nome = _nome.text.trim();
    final pronto = total > 0 && nome.isNotEmpty && formacaoVale && (!_fixa || escolhida != null);
    return SingleChildScrollView(
      padding: const .fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Text(_defesa ? 'PREDEFINIÇÃO DE DEFESA' : 'PREDEFINIÇÃO DE ATAQUE', style: estiloTituloTela),
          const SizedBox(height: 4),
          Text(
            _fixa
                ? 'A formação da sua civilização. Escolha quantas tropas vão nela.'
                : 'Escolha quantas tropas vão e a formação. Não custa nada.',
            style: estiloNota,
          ),
          const SizedBox(height: 12),
          if (!_fixa) ...[
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Ataque'), icon: Icon(Icons.flag_outlined)),
                ButtonSegment(value: true, label: Text('Defesa'), icon: Icon(Icons.shield_outlined)),
              ],
              selected: {_defesa},
              onSelectionChanged: (s) => setState(() {
                final eraPadrao = _nome.text == _nomePadrao();
                _defesa = s.first;
                if (eraPadrao) _nome.text = _nomePadrao();
                if (!_formacoes.any((f) => f.id == _formacao)) _formacao = null;
                _erro = null;
              }),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _nome,
            maxLength: 24,
            decoration: const InputDecoration(labelText: 'Nome'),
            onChanged: (_) => _mudou(),
          ),
          const TituloSecao('Tropas'),
          for (final t in _tipos) ...[
            LinhaQuantidade(
              chave: Key('predefinicao_$t'),
              tipo: t,
              linhas: ['Você tem ${inteiro(_e.tropas[t] ?? 0)}'],
              campo: _campos[t]!,
              aoMudar: _mudou,
              somar: (d) => _somar(t, d),
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 10),
          const TituloSecao('Formação'),
          for (final (id, f) in [if (!_fixa) (null, null), for (final f in _formacoes) (f.id, f)]) ...[
            OpcaoEscolha(
              titulo: nomeFormacao(id),
              detalhe: f == null ? 'sem efeito' : detalheFormacao(f),
              selecionada: id == _formacao,
              bloqueada: f != null && !f.atende(tropas),
              aoTocar: () => setState(() => _formacao = id),
            ),
            const SizedBox(height: 8),
          ],
          if (escolhida != null && !formacaoVale) ...[
            Mensagem(.falta, 'Falta tropa: ${nomeFormacao(escolhida.id)} ${textoRequisitos(escolhida)}.'),
            const SizedBox(height: 8),
          ],
          Mensagem(
            .atencao,
            _defesa
                ? 'Atenção: com esta defesa em uso, só estas tropas defendem. As outras não lutam nem morrem.'
                : 'Atenção: o ataque salvo aparece na tela de ataque. Um toque preenche as tropas e a formação.',
          ),
          const SizedBox(height: 12),
          if (_erro case final m?) ...[Mensagem(.falta, m), const SizedBox(height: 8)],
          AlvoGuia(
            ativo: guiado && _defesa && pronto,
            balaoNoTopo: true,
            texto: 'Toque para salvar a sua defesa.',
            child: FilledButton(
              onPressed: !pronto || _ocupado
                  ? null
                  : () => _enviar(Predefinicao(nome: nome, defesa: _defesa, tropas: tropas, formacao: _formacao)),
              child: Text('Salvar ${nome.isEmpty ? 'predefinição' : nome}'),
            ),
          ),
          if (_atual case final p?) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: _ocupado ? null : () => _enviar(null),
              style: TextButton.styleFrom(foregroundColor: Cores.falta),
              child: Text('Apagar ${p.nome}'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Folha para escolher a defesa em uso: uma predefinição de defesa ou todas as tropas, sem formação.
/// Não custa nada. Devolve true se mudou.
Future<bool?> escolherDefesa(BuildContext context, {required JogoApi api, required EstadoImperio estado}) =>
    _folha(context, _EscolherDefesa(api: api, estado: estado));

class _EscolherDefesa extends StatefulWidget {
  const _EscolherDefesa({required this.api, required this.estado});

  final JogoApi api;
  final EstadoImperio estado;

  @override
  State<_EscolherDefesa> createState() => _EscolherDefesaState();
}

class _EscolherDefesaState extends State<_EscolherDefesa> {
  late int? _escolhida = widget.estado.defesaAtiva;
  bool _ocupado = false;
  String? _erro;

  Future<void> _salvar() async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final r = await widget.api.acaoCombate(EscolherDefesa(_escolhida));
      if (!mounted) return;
      switch (r) {
        case CombateAceito():
          Navigator.of(context).pop(true);
        case CombateRecusado(:final motivo, :final mensagem):
          setState(() => _erro = textoRecusa(motivo, mensagem).$2);
      }
    } on ErroJogo catch (e) {
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.estado;
    final escolhida = _escolhida == null ? null : e.predefinicoes[_escolhida!];
    return SingleChildScrollView(
      padding: const .fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          const Text('DEFESA EM USO', style: estiloTituloTela),
          const SizedBox(height: 4),
          const Text('Vale para todos os ataques que você sofrer. Não custa nada.', style: estiloNota),
          const SizedBox(height: 12),
          OpcaoEscolha(
            titulo: 'Todas as tropas',
            detalhe: 'sem formação',
            selecionada: _escolhida == null,
            aoTocar: () => setState(() => _escolhida = null),
          ),
          const SizedBox(height: 8),
          for (final (i, p) in e.predefinicoes.indexed)
            if (p != null && p.defesa) ...[
              OpcaoEscolha(
                titulo: p.nome,
                detalhe: '${nomeFormacao(p.formacao)} · ${descreverTropas(p.tropas)}',
                selecionada: _escolhida == i,
                aoTocar: () => setState(() => _escolhida = i),
              ),
              const SizedBox(height: 8),
            ],
          Mensagem(
            .atencao,
            escolhida == null
                ? 'Atenção: todas as tropas em casa defendem, sem formação. Num ataque forte, todas podem morrer.'
                : 'Atenção: só as tropas de ${escolhida.nome} defendem, com ${nomeFormacao(escolhida.formacao)}.',
          ),
          const SizedBox(height: 12),
          if (_erro case final m?) ...[Mensagem(.falta, m), const SizedBox(height: 8)],
          FilledButton(
            onPressed: _ocupado || _escolhida == e.defesaAtiva ? null : _salvar,
            child: Text(escolhida == null ? 'Defender com todas as tropas' : 'Defender com ${escolhida.nome}'),
          ),
        ],
      ),
    );
  }
}
