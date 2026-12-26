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

/// Defesas e ataques montados (decisão 31). A defesa em uso é escolhida com um toque: todas as tropas sem
/// formação, todas com a formação da civilização (se ela tiver uma de defesa) ou uma das defesas montadas pelo
/// jogador. Cada montagem guarda quantas tropas de cada tipo vão e a formação, que só vale se a composição tem
/// a parte mínima de cada tropa que ela pede.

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

/// Posição em que o guia do tutorial pede para montar a defesa: a primeira livre (ou a primeira, se todas
/// estiverem ocupadas).
int posicaoParaDefesa(EstadoImperio e) {
  final livre = e.defesasSalvas.indexWhere((p) => p == null);
  return livre >= 0 ? livre : 0;
}

/// Tropas em casa (sem espiões), para conferir a formação da civilização.
Map<String, int> _soldadosEmCasa(EstadoImperio e) => {
  for (final MapEntry(:key, :value) in e.tropas.entries)
    if (key != 'espioes') key: value,
};

/// A formação [id] na lista dada, se estiver lá.
Formacao? _formacao(List<Formacao> lista, String? id) => lista.where((f) => f.id == id).firstOrNull;

/// As opções de defesa: todas as tropas, a formação da civilização e as defesas montadas (ou "Criar defesa").
/// Um toque numa opção pronta chama [escolher]; numa vazia, [editar]. "Editar" muda uma defesa montada.
class DefesaOpcoes extends StatelessWidget {
  const DefesaOpcoes({super.key, required this.estado, required this.escolher, required this.editar});

  final EstadoImperio estado;
  final void Function(int? posicao) escolher;
  final void Function(int posicao) editar;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final guiado = GuiaControlador.of(context)?.guiaFormacao ?? false;
    final alvoGuia = posicaoParaDefesa(e);
    final civ = _formacao(e.combate.formacoesDefesa, e.formacaoCivilizacao.defesa);
    final civAtende = civ?.atende(_soldadosEmCasa(e)) ?? false;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        OpcaoEscolha(
          titulo: 'Todas as tropas',
          detalhe: 'Sem formação. Todas as tropas em casa defendem.',
          selecionada: e.defesaAtiva == null,
          aoTocar: () => escolher(null),
        ),
        const SizedBox(height: 8),
        if (civ != null) ...[
          OpcaoEscolha(
            titulo: '${nomeFormacao(civ.id)} (da civilização)',
            detalhe: civAtende
                ? 'Todas as tropas em casa, com a ${nomeFormacao(civ.id)}.'
                : 'Falta tropa: ${textoRequisitos(civ)}.',
            selecionada: e.defesaAtiva == defesaDaCivilizacao,
            bloqueada: !civAtende && e.defesaAtiva != defesaDaCivilizacao,
            aoTocar: () => escolher(defesaDaCivilizacao),
          ),
          const SizedBox(height: 8),
        ],
        for (final (i, p) in e.defesasSalvas.indexed) ...[
          AlvoGuia(
            ativo: guiado && i == alvoGuia,
            texto: 'Toque para montar a sua defesa: quantas tropas e qual formação.',
            child: p == null
                ? OpcaoEscolha(
                    key: Key('criar_defesa_$i'),
                    titulo: '+ Criar defesa',
                    detalhe: 'Escolha as tropas que defendem e a formação.',
                    selecionada: false,
                    aoTocar: () => editar(i),
                  )
                : _OpcaoMontada(
                    chave: Key('defesa_$i'),
                    predefinicao: p,
                    selecionada: e.defesaAtiva == i,
                    aoTocar: () => escolher(i),
                    editar: () => editar(i),
                  ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// Uma defesa ou um ataque montado, com o botão "Editar".
class _OpcaoMontada extends StatelessWidget {
  const _OpcaoMontada({
    required this.chave,
    required this.predefinicao,
    required this.selecionada,
    required this.aoTocar,
    required this.editar,
  });

  final Key chave;
  final Predefinicao predefinicao;
  final bool selecionada;
  final VoidCallback? aoTocar;
  final VoidCallback editar;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OpcaoEscolha(
          key: chave,
          titulo: predefinicao.nome,
          detalhe: '${nomeFormacao(predefinicao.formacao)} · ${descreverTropas(predefinicao.tropas)}',
          selecionada: selecionada,
          aoTocar: aoTocar,
        ),
      ),
      TextButton(onPressed: editar, child: const Text('Editar')),
    ],
  );
}

/// Seções da aba Exército: Defesa (escolha com um toque) e Ataque (os ataques montados).
class PredefinicoesSecao extends StatelessWidget {
  const PredefinicoesSecao({
    super.key,
    required this.estado,
    required this.escolherDefesa,
    required this.editarDefesa,
    required this.editarAtaque,
  });

  final EstadoImperio estado;
  final void Function(int? posicao) escolherDefesa;
  final void Function(int posicao) editarDefesa;
  final void Function(int posicao) editarAtaque;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final civAtaque = _formacao(e.combate.formacoesAtaque, e.formacaoCivilizacao.ataque);
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        const TituloSecao('Defesa'),
        const Text('Escolha quem defende o império. Um toque troca, sem custo.', style: estiloNota),
        const SizedBox(height: 8),
        DefesaOpcoes(estado: e, escolher: escolherDefesa, editar: editarDefesa),
        const SizedBox(height: 8),
        const TituloSecao('Ataque'),
        const Text(
          'Ataques montados aparecem na tela de ataque: um toque preenche as tropas e a formação.',
          style: estiloNota,
        ),
        const SizedBox(height: 8),
        if (civAtaque != null) ...[
          OpcaoEscolha(
            titulo: '${nomeFormacao(civAtaque.id)} (da civilização)',
            detalhe: 'Todas as tropas em casa, com a ${nomeFormacao(civAtaque.id)}. Pronto na tela de ataque.',
            selecionada: false,
          ),
          const SizedBox(height: 8),
        ],
        for (final (i, p) in e.ataquesSalvos.indexed) ...[
          p == null
              ? OpcaoEscolha(
                  key: Key('criar_ataque_$i'),
                  titulo: '+ Criar ataque',
                  detalhe: 'Escolha as tropas que atacam e a formação.',
                  selecionada: false,
                  aoTocar: () => editarAtaque(i),
                )
              : _OpcaoMontada(
                  chave: Key('ataque_$i'),
                  predefinicao: p,
                  selecionada: false,
                  aoTocar: () => editarAtaque(i),
                  editar: () => editarAtaque(i),
                ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// O que a folha de defesa (aberta na aba Atacar) pediu: escolher uma defesa ou montar a da posição.
typedef PedidoDefesa = ({bool montar, int? posicao});

/// Folha com as opções de defesa (aba Atacar).
Future<PedidoDefesa?> pedirDefesa(BuildContext context, {required EstadoImperio estado}) => _folha(
  context,
  Builder(
    builder: (context) => SingleChildScrollView(
      padding: const .fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          const Text('DEFESA', style: estiloTituloTela),
          const SizedBox(height: 4),
          const Text('Vale para todos os ataques que você sofrer. Um toque troca, sem custo.', style: estiloNota),
          const SizedBox(height: 12),
          DefesaOpcoes(
            estado: estado,
            escolher: (i) => Navigator.of(context).pop((montar: false, posicao: i)),
            editar: (i) => Navigator.of(context).pop((montar: true, posicao: i)),
          ),
        ],
      ),
    ),
  ),
);

/// Folha para montar, mudar ou apagar a defesa ([defesa]) ou o ataque da posição [posicao].
/// Devolve o resumo ("Feito: …").
Future<String?> editarPredefinicao(
  BuildContext context, {
  required JogoApi api,
  required EstadoImperio estado,
  required bool defesa,
  required int posicao,
}) => _folha(context, _EditarPredefinicao(api: api, estado: estado, defesa: defesa, posicao: posicao));

class _EditarPredefinicao extends StatefulWidget {
  const _EditarPredefinicao({required this.api, required this.estado, required this.defesa, required this.posicao});

  final JogoApi api;
  final EstadoImperio estado;
  final bool defesa;
  final int posicao;

  @override
  State<_EditarPredefinicao> createState() => _EditarPredefinicaoState();
}

class _EditarPredefinicaoState extends State<_EditarPredefinicao> {
  late final EstadoImperio _e = widget.estado;
  late final bool _defesa = widget.defesa;
  late final Predefinicao? _atual = (_defesa ? _e.defesasSalvas : _e.ataquesSalvos).elementAtOrNull(widget.posicao);
  late final List<String> _tipos = [
    for (final t in _e.militar.tiposTropa)
      if (t != 'espioes') t,
  ];
  late String? _formacao = _atual?.formacao;
  late final _nome = TextEditingController(text: _atual?.nome ?? _nomePadrao());
  late final Map<String, TextEditingController> _campos = {
    // começa com o que já estava salvo ou com tudo o que o império tem em casa
    for (final t in _tipos)
      t: TextEditingController(text: '${_atual == null ? _e.tropas[t] ?? 0 : _atual.tropas[t] ?? 0}'),
  };
  bool _ocupado = false;
  String? _erro;

  String _nomePadrao() => '${_defesa ? 'Defesa' : 'Ataque'} ${widget.posicao + 1}';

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

  List<Formacao> get _formacoes => _defesa ? _e.combate.formacoesDefesa : _e.combate.formacoesAtaque;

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
      final r = await widget.api.acaoCombate(
        SalvarPredefinicao(defesa: _defesa, posicao: widget.posicao, predefinicao: p),
      );
      if (!mounted) return;
      switch (r) {
        case CombateAceito():
          Navigator.of(context).pop(p == null ? 'Feito: ${_atual?.nome} apagado.' : 'Feito: ${p.nome} salvo.');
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
    final pronto = total > 0 && nome.isNotEmpty && formacaoVale;
    return SingleChildScrollView(
      padding: const .fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Text(_defesa ? 'MONTAR DEFESA' : 'MONTAR ATAQUE', style: estiloTituloTela),
          const SizedBox(height: 4),
          Text(
            _defesa
                ? 'Escolha quantas tropas defendem e a formação. Não custa nada.'
                : 'Escolha quantas tropas atacam e a formação. Não custa nada.',
            style: estiloNota,
          ),
          const SizedBox(height: 12),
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
          for (final (id, f) in [(null, null), for (final f in _formacoes) (f.id, f)]) ...[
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
              child: Text('Salvar ${nome.isEmpty ? (_defesa ? 'defesa' : 'ataque') : nome}'),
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
