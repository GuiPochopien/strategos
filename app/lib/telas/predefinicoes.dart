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

/// Uma grade de cartões, dois por linha (pedido do dono): "Todas as tropas" e a formação da civilização em cima,
/// os espaços montados pelo jogador embaixo, e um "+" para mais espaços no futuro.
class _GradeFormacoes extends StatelessWidget {
  const _GradeFormacoes({required this.cartoes});

  final List<Widget> cartoes;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: .stretch,
    children: [
      Grade(colunas: 2, filhos: cartoes),
      const SizedBox(height: 8),
      const _CartaoMais(),
    ],
  );
}

/// Os cartões de defesa: todas as tropas, a formação da civilização e as defesas montadas (ou "Montar defesa").
/// Um toque num cartão pronto chama [escolher]; num vazio, [editar]. "Editar" muda uma defesa montada.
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
    final civAtende = civ?.atende(e.formacoesGerais ? _soldadosEmCasa(e) : e.tropasCivilizacao.defesa) ?? false;
    return _GradeFormacoes(
      cartoes: [
        // decisão 48: um cartão só para todas as tropas; a formação da civilização entra sozinha quando elas atendem
        _CartaoFormacao(
          chave: const Key('defesa_todas'),
          icone: Icons.groups,
          titulo: e.formacoesGerais ? 'Todas as tropas' : 'Defesa total',
          linhas: e.formacoesGerais
              ? const ['Todas em casa defendem', 'Sem formação']
              : [_linhaBonus(e, _soldadosEmCasa(e), defesa: true) ?? 'Todas em casa defendem'],
          emUso: e.defesaAtiva == null || (!e.formacoesGerais && e.defesaAtiva == defesaDaCivilizacao),
          aoTocar: () => escolher(null),
        ),
        // com as formações gerais (rounds antigos), a da civilização tem cartão próprio
        if (civ != null && e.formacoesGerais)
          _CartaoFormacao(
            chave: const Key('defesa_civilizacao'),
            icone: Icons.flag,
            titulo: nomeFormacao(civ.id),
            linhas: !civAtende
                ? ['Falta tropa: ${textoRequisitos(civ)}']
                : e.formacoesGerais
                ? const ['Da civilização', 'Todas em casa defendem']
                // decisão 34: a montagem da civilização (o jeito dela se proteger), com as tropas que entram
                : ['Montagem da civilização', ..._linhasTropas(e.tropasCivilizacao.defesa)],
            emUso: e.defesaAtiva == defesaDaCivilizacao,
            bloqueado: !civAtende && e.defesaAtiva != defesaDaCivilizacao,
            aoTocar: () => escolher(defesaDaCivilizacao),
          ),
        for (final (i, p) in e.defesasSalvas.indexed)
          AlvoGuia(
            ativo: guiado && i == alvoGuia,
            texto: 'Toque para montar a sua defesa: quais tropas defendem.',
            child: p == null
                ? _CartaoVazio(chave: Key('criar_defesa_$i'), aoTocar: () => editar(i))
                : _CartaoFormacao(
                    chave: Key('defesa_$i'),
                    icone: Icons.shield,
                    titulo: p.nome,
                    linhas: _linhasMontada(e, p, defesa: true),
                    emUso: e.defesaAtiva == i,
                    aoTocar: () => escolher(i),
                    editar: () => editar(i),
                  ),
          ),
      ],
    );
  }
}

/// "20 infantaria", "10 arqueiros": uma tropa por linha.
List<String> _linhasTropas(Map<String, int> tropas) => [
  for (final t in ordemTropas)
    if ((tropas[t] ?? 0) > 0) '${qtd(tropas[t]!)} ${rotulo(t)}',
];

/// A formação da civilização no papel, se ela tiver uma.
Formacao? _formacaoCiv(EstadoImperio e, {required bool defesa}) => defesa
    ? _formacao(e.combate.formacoesDefesa, e.formacaoCivilizacao.defesa)
    : _formacao(e.combate.formacoesAtaque, e.formacaoCivilizacao.ataque);

/// "Bônus Testudo ativo" quando a formação da civilização vale para estas tropas (decisão 34: ela vale sozinha);
/// senão, quanto falta ("Faltam 1.500 de infantaria para ativar", decisões 48 e 49). Null sem formação da
/// civilização nesse lado ou sem tropas.
String? _linhaBonus(EstadoImperio e, Map<String, int> tropas, {required bool defesa}) {
  final f = _formacaoCiv(e, defesa: defesa);
  if (f == null || tropas.values.every((q) => q == 0)) return null;
  return switch (faltaParaFormacao(f, tropas)) {
    null => 'Bônus ${nomeFormacao(f.id)} ativo',
    final falta => 'Faltam $falta para ativar',
  };
}

/// As linhas de um espaço montado. Sem formações gerais (decisão 49), só o bônus, contando só as tropas em casa (as que
/// lutam de verdade); nos rounds antigos, a formação escolhida e uma tropa por linha.
List<String> _linhasMontada(EstadoImperio e, Predefinicao p, {required bool defesa}) => e.formacoesGerais
    ? [nomeFormacao(p.formacao), ..._linhasTropas(p.tropas)]
    : [
        ?_linhaBonus(e, {
          for (final MapEntry(:key, :value) in p.tropas.entries) key: value.clamp(0, e.tropas[key] ?? 0),
        }, defesa: defesa),
      ];

/// Cartão da grade: ícone, nome, algumas linhas curtas, "EM USO" quando é a defesa escolhida e "Editar" nos
/// espaços montados.
class _CartaoFormacao extends StatelessWidget {
  const _CartaoFormacao({
    required this.chave,
    required this.icone,
    required this.titulo,
    required this.linhas,
    this.emUso = false,
    this.bloqueado = false,
    this.aoTocar,
    this.editar,
  });

  final Key chave;
  final IconData icone;
  final String titulo;
  final List<String> linhas;
  final bool emUso;
  final bool bloqueado;
  final VoidCallback? aoTocar;
  final VoidCallback? editar;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: emUso,
    button: true,
    enabled: !bloqueado,
    child: Opacity(
      opacity: bloqueado ? 0.5 : 1,
      child: Material(
        key: chave,
        color: emUso ? Cores.selecionado : Cores.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: .circular(10),
          side: BorderSide(color: emUso ? Cores.carmim : Cores.borda, width: emUso ? 2 : 1),
        ),
        child: InkWell(
          onTap: bloqueado ? null : aoTocar,
          borderRadius: .circular(10),
          child: Padding(
            padding: const .fromLTRB(10, 10, 10, 6),
            child: Column(
              crossAxisAlignment: .center,
              children: [
                Icon(icone, size: 22, color: emUso ? Cores.carmim : Cores.textoMedio),
                const SizedBox(height: 4),
                Text(
                  titulo,
                  textAlign: .center,
                  style: const TextStyle(fontWeight: .w700, fontSize: 13),
                ),
                const SizedBox(height: 2),
                for (final l in linhas)
                  Text(
                    l,
                    textAlign: .center,
                    style: const TextStyle(fontSize: 11.5, color: Cores.textoSuave),
                  ),
                const Spacer(),
                if (emUso)
                  const Padding(
                    padding: .only(top: 4),
                    child: Text(
                      'EM USO',
                      style: TextStyle(fontSize: 11, fontWeight: .w700, color: Cores.carmim, letterSpacing: 1),
                    ),
                  ),
                if (editar case final ed?)
                  TextButton(
                    onPressed: ed,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Editar'),
                  )
                else
                  const SizedBox(height: 6),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Espaço livre: um toque abre a montagem (as tropas que vão e a formação).
class _CartaoVazio extends StatelessWidget {
  const _CartaoVazio({required this.chave, required this.aoTocar});

  final Key chave;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Material(
    key: chave,
    color: Cores.fundo,
    shape: RoundedRectangleBorder(
      borderRadius: .circular(10),
      side: const BorderSide(color: Cores.ouroVelho),
    ),
    child: InkWell(
      onTap: aoTocar,
      borderRadius: .circular(10),
      child: Padding(
        padding: const .all(10),
        child: Column(
          mainAxisAlignment: .center,
          children: [
            const Icon(Icons.add_circle_outline, size: 26, color: Cores.ouroVelho),
            const SizedBox(height: 4),
            const Text('Espaço livre', style: TextStyle(fontWeight: .w700, fontSize: 13)),
          ],
        ),
      ),
    ),
  );
}

/// O "+" para mais espaços (pedido do dono: fica à vista para quando houver mais formações personalizadas).
class _CartaoMais extends StatelessWidget {
  const _CartaoMais();

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: 0.6,
    child: Container(
      padding: const .symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(10),
      ),
      child: const Row(
        mainAxisAlignment: .center,
        children: [
          Icon(Icons.add, size: 18, color: Cores.textoMedio),
          SizedBox(width: 6),
          Text('Mais espaços · em breve', style: TextStyle(fontSize: 12.5, color: Cores.textoMedio)),
        ],
      ),
    ),
  );
}

/// Seções da aba Exército: Defesa (escolha com um toque) e Ataque (os ataques montados), em grade.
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
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        const TituloSecao('Defesa'),
        const Text('Escolha quem defende o império. Um toque troca, sem custo.', style: estiloNota),
        const SizedBox(height: 8),
        DefesaOpcoes(estado: e, escolher: escolherDefesa, editar: editarDefesa),
        const SizedBox(height: 12),
        const TituloSecao('Ataque'),
        const Text('Na hora de atacar, um toque num destes preenche as tropas.', style: estiloNota),
        const SizedBox(height: 8),
        AtaquesOpcoes(estado: e, editar: editarAtaque),
      ],
    );
  }
}

/// Os ataques em grade: todas as tropas, a montagem da civilização e os espaços montados (aba Exército e aba Atacar).
class AtaquesOpcoes extends StatelessWidget {
  const AtaquesOpcoes({super.key, required this.estado, required this.editar});

  final EstadoImperio estado;
  final void Function(int posicao) editar;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final civAtaque = _formacao(e.combate.formacoesAtaque, e.formacaoCivilizacao.ataque);
    return _GradeFormacoes(
      cartoes: [
        _CartaoFormacao(
          chave: const Key('ataque_todas'),
          icone: Icons.groups,
          titulo: e.formacoesGerais ? 'Todas as tropas' : 'Ataque total',
          linhas: e.formacoesGerais
              ? const ['Todas em casa atacam']
              : [_linhaBonus(e, _soldadosEmCasa(e), defesa: false) ?? 'Todas em casa atacam'],
        ),
        if (civAtaque != null && e.formacoesGerais)
          _CartaoFormacao(
            chave: const Key('ataque_civilizacao'),
            icone: Icons.flag,
            titulo: nomeFormacao(civAtaque.id),
            linhas: e.formacoesGerais
                ? const ['Da civilização', 'Todas em casa atacam']
                : ['Montagem da civilização', ..._linhasTropas(e.tropasCivilizacao.ataque)],
          ),
        for (final (i, p) in e.ataquesSalvos.indexed)
          p == null
              ? _CartaoVazio(chave: Key('criar_ataque_$i'), aoTocar: () => editar(i))
              : _CartaoFormacao(
                  chave: Key('ataque_$i'),
                  icone: Icons.gps_fixed,
                  titulo: p.nome,
                  linhas: _linhasMontada(e, p, defesa: false),
                  aoTocar: () => editar(i),
                  editar: () => editar(i),
                ),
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
          const TituloTela('DEFESA'),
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
    // começa com o que já estava salvo (até o que há em casa, decisão 49) ou com tudo o que o império tem em casa
    for (final t in _tipos)
      t: TextEditingController(
        text: campoDeUnidades(_atual == null ? _emCasa(t) : (_atual.tropas[t] ?? 0).clamp(0, _emCasa(t))),
      ),
  };
  bool _ocupado = false;
  String? _erro;

  /// O último arredondamento do passo de 100, até a próxima mudança.
  String? _aviso;

  int _emCasa(String tipo) => _e.tropas[tipo] ?? 0;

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
    for (final MapEntry(:key, :value) in _campos.entries) key: unidadesDoCampo(value.text),
  };

  List<Formacao> get _formacoes => _defesa ? _e.combate.formacoesDefesa : _e.combate.formacoesAtaque;

  void _mudou() => setState(() {
    _erro = null;
    _aviso = null;
  });

  void _somar(String tipo, int delta) {
    final c = _campos[tipo]!;
    c.text = campoDeUnidades((unidadesDoCampo(c.text) + delta).clamp(0, _emCasa(tipo)));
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
    final escolhida = _e.formacoesGerais ? _formacoes.where((f) => f.id == _formacao).firstOrNull : null;
    final formacaoVale = escolhida == null || escolhida.atende(tropas);
    final nome = _nome.text.trim();
    final foraPasso = _campos.values.any((c) => foraDoPasso(c.text));
    // decisão 49: só com as tropas em casa
    final acima = [
      for (final t in _tipos)
        if ((tropas[t] ?? 0) > _emCasa(t)) t,
    ];
    final pronto = total > 0 && nome.isNotEmpty && formacaoVale && !foraPasso && acima.isEmpty;
    return SingleChildScrollView(
      padding: const .fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          TituloTela(_defesa ? 'MONTAR DEFESA' : 'MONTAR ATAQUE'),
          const SizedBox(height: 4),
          Text(
            _defesa
                ? 'Escolha quantas tropas de cada tipo defendem. Não custa nada.'
                : 'Escolha quantas tropas de cada tipo atacam. Não custa nada.',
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
              linhas: ['Em casa: ${qtd(_emCasa(t))}'],
              campo: _campos[t]!,
              aoMudar: _mudou,
              somar: (d) => _somar(t, d),
              maximo: _emCasa(t),
              aoArredondar: (aviso) {
                _mudou();
                setState(() => _aviso = aviso);
              },
            ),
            const SizedBox(height: 6),
          ],
          if (_aviso case final a?) ...[Mensagem(.atencao, a), const SizedBox(height: 8)],
          if (foraPasso) ...[const Text(avisoPasso, style: estiloNota), const SizedBox(height: 8)],
          for (final t in acima) ...[
            Mensagem(.falta, 'Falta tropa: você tem ${qtd(_emCasa(t))} de ${rotulo(t)} em casa.'),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 10),
          if (_e.formacoesGerais) ...[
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
          ] else if (_formacaoCiv(_e, defesa: _defesa) case final f?) ...[
            // decisão 34: a montagem é só de tropas; a formação da civilização vale sozinha quando elas atendem
            switch (avisoFormacao(f, tropas)) {
              null => Mensagem(.feito, 'Feito: com estas tropas, vale a ${nomeFormacao(f.id)} da sua civilização.'),
              final aviso => Mensagem(.atencao, aviso),
            },
            const SizedBox(height: 8),
          ],
          Mensagem(
            .atencao,
            _defesa
                ? 'Atenção: com esta defesa em uso, só estas tropas defendem. As outras não lutam nem morrem.'
                : 'Atenção: o ataque salvo aparece na tela de ataque. Um toque preenche as tropas.',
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
                  : () => _enviar(
                      Predefinicao(
                        nome: nome,
                        defesa: _defesa,
                        tropas: tropas,
                        formacao: _e.formacoesGerais ? _formacao : null,
                      ),
                    ),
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
