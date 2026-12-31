import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'predefinicoes.dart';
import 'oponente_tela.dart';
import 'relatorio_tela.dart';
import 'guia.dart';

/// Aba Atacar: a própria defesa (formação, proteção, trégua) e a lista de alvos com
/// o que é público. Tocar num alvo abre a página do oponente.
class AtacarPainel extends StatefulWidget {
  const AtacarPainel({
    super.key,
    required this.api,
    required this.estado,
    required this.ultimaAcao,
    required this.mudarDefesa,
    required this.pedirTregua,
    this.parecerFraco,
    required this.editarAtaque,
    required this.aoMudar,
  });

  final JogoApi api;
  final EstadoImperio estado;

  /// Mensagem "Feito" da última ação, se houver.
  final String? ultimaAcao;
  final VoidCallback mudarDefesa;
  final VoidCallback pedirTregua;

  /// Parecer fraco (decisão 42); null num round sem energia.
  final VoidCallback? parecerFraco;

  /// Abre a montagem do ataque da posição (os mesmos da aba Exército).
  final void Function(int posicao) editarAtaque;

  /// Uma ação de combate mudou o império: o estado precisa ser lido de novo.
  final VoidCallback aoMudar;

  @override
  State<AtacarPainel> createState() => _AtacarPainelState();
}

class _AtacarPainelState extends State<AtacarPainel> {
  late Future<ListaAlvos> _alvos = widget.api.alvos();

  /// Como a lista aparece (decisão 48): a ordem do servidor (os mais perto no Domínio), Domínio ou Estratego.
  _Ordem _ordem = .proximos;
  final _busca = TextEditingController();

  @override
  void didUpdateWidget(AtacarPainel antigo) {
    super.didUpdateWidget(antigo);
    // estado novo (ação, turno) pode mudar alcance, proteção e espionagens
    if (!identical(antigo.estado, widget.estado)) _alvos = widget.api.alvos(busca: _busca.text.trim());
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  /// Busca pelo nome no round todo (vazia: volta aos mais perto no Domínio).
  void _buscar() {
    final alvos = widget.api.alvos(busca: _busca.text.trim());
    setState(() {
      _alvos = alvos;
    });
  }

  Future<void> _abrirOponente(Alvo alvo) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OponenteTela(api: widget.api, estado: widget.estado, alvo: alvo, aoMudar: widget.aoMudar),
      ),
    );
  }

  void _abrirRelatorios() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RelatoriosTela(api: widget.api)));

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ListaAlvos>(
      future: _alvos,
      builder: (context, snap) {
        final lista = snap.data;
        // no tutorial, o guia aponta o primeiro império de treino que dá para atacar
        final guia = GuiaControlador.of(context);
        final guiaAlvo = guia != null && (guia.guiaEspionar || guia.guiaAtacar);
        final primeiroTreino = guiaAlvo
            ? lista?.alvos
                  .where((a) => a.treino && (guia.guiaEspionar ? a.espionavel : a.impedimento == null))
                  .firstOrNull
            : null;
        return RefreshIndicator(
          onRefresh: () async {
            _buscar();
            await _alvos;
          },
          child: ListView(
            padding: const .fromLTRB(20, 16, 20, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      children: [
                        const TituloTela('ATACAR'),
                        Text(
                          lista == null
                              ? 'Carregando alvos…'
                              : 'Alcance: impérios de ${inteiro(lista.alcanceMin)} a ${inteiro(lista.alcanceMax)} províncias',
                          style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                        ),
                      ],
                    ),
                  ),
                  TextButton(onPressed: _abrirRelatorios, child: const Text('Relatórios')),
                ],
              ),
              const SizedBox(height: 8),
              UltimaAcao(widget.ultimaAcao),
              const SizedBox(height: 8),
              // a tela é de ataque: os ataques vêm antes da defesa (decisão 48)
              const TituloSecao('Seus ataques'),
              const Text('Ao atacar um alvo, um toque num destes preenche as tropas.', style: estiloNota),
              const SizedBox(height: 8),
              AtaquesOpcoes(estado: widget.estado, editar: widget.editarAtaque),
              const SizedBox(height: 16),
              _SuaDefesa(
                estado: widget.estado,
                mudarFormacao: widget.mudarDefesa,
                pedirTregua: widget.pedirTregua,
                parecerFraco: widget.parecerFraco,
              ),
              const SizedBox(height: 16),
              const TituloSecao('Alvos'),
              Text(
                lista?.busca == null
                    ? 'Os impérios mais perto de você no Domínio, dentro do alcance, e os de treino.'
                    : 'Impérios do round com "${lista!.busca}" no nome. Fora do alcance não dá para atacar.',
                style: estiloNota,
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('buscaAlvo'),
                controller: _busca,
                textInputAction: .search,
                decoration: InputDecoration(
                  hintText: 'Buscar império pelo nome',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _busca.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpar a busca',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _busca.clear();
                            _buscar();
                          },
                        ),
                ),
                onSubmitted: (_) => _buscar(),
              ),
              const SizedBox(height: 10),
              if (snap.hasError)
                Mensagem(.falta, '${snap.error}')
              else if (lista == null)
                const Center(child: CircularProgressIndicator())
              else if (lista.alvos.isEmpty)
                Text(
                  lista.busca == null ? 'Nenhum outro império no seu alcance ainda.' : 'Nenhum império com esse nome.',
                )
              else ...[
                Wrap(
                  spacing: 6,
                  children: [
                    for (final o in _Ordem.values)
                      ChoiceChip(
                        key: Key('ordem_${o.name}'),
                        label: Text(o.rotulo),
                        selected: o == _ordem,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _ordem = o),
                        selectedColor: Cores.carmim,
                        backgroundColor: Cores.cartao,
                        side: BorderSide(color: o == _ordem ? Cores.carmim : Cores.borda),
                        labelStyle: TextStyle(
                          color: o == _ordem ? Cores.textoClaro : Cores.textoMedio,
                          fontWeight: o == _ordem ? .w700 : .w500,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final a in _ordem.ordenar(lista.alvos)) ...[
                  AlvoGuia(
                    ativo: a == primeiroTreino,
                    texto: guia!.guiaEspionar
                        ? 'Toque num império de treino para espionar.'
                        : 'Toque num império de treino para atacar.',
                    child: _CartaoAlvo(alvo: a, aoTocar: () => _abrirOponente(a)),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Formação de defesa (em destaque se não há nenhuma), proteção e trégua.
class _SuaDefesa extends StatelessWidget {
  const _SuaDefesa({required this.estado, required this.mudarFormacao, required this.pedirTregua, this.parecerFraco});

  final EstadoImperio estado;
  final VoidCallback mudarFormacao;
  final VoidCallback pedirTregua;
  final VoidCallback? parecerFraco;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final agora = DateTime.now();
    final protegido = agora.isBefore(e.protegidoAte);
    final treguaAte = e.treguaAte;
    final emTregua = treguaAte != null && agora.isBefore(treguaAte);
    final c = e.combate;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        const TituloSecao('Sua defesa'),
        BotaoAcao(
          titulo: switch (e.defesaAtiva) {
            // decisão 48: sem formações gerais, a da civilização entra sozinha no "com todas"
            null || defesaDaCivilizacao when !e.formacoesGerais => 'Defender com todas',
            defesaDaCivilizacao => '${nomeFormacao(e.formacaoCivilizacao.defesa)} (da civilização)',
            _ => e.defesa?.nome ?? 'Todas as tropas',
          },
          detalhe: switch ((e.defesaAtiva, e.defesa)) {
            (defesaDaCivilizacao, _) when !e.formacoesGerais =>
              'Todas as tropas em casa defendem. Toque para escolher ou montar uma defesa.',
            (defesaDaCivilizacao, _) => 'Todas as tropas em casa, com a formação. Toque para trocar.',
            (_, final d?) when !e.formacoesGerais => descreverTropas(d.tropas),
            (_, final d?) => '${nomeFormacao(d.formacao)} · ${descreverTropas(d.tropas)}',
            _ => 'Todas as tropas em casa defendem. Toque para escolher ou montar uma defesa.',
          },
          destaque: e.defesaAtiva == null,
          aoTocar: mudarFormacao,
        ),
        const SizedBox(height: 8),
        if (protegido)
          _Situacao('Protegido até ${dataHora(e.protegidoAte)}: ninguém pode atacar você.')
        else if (emTregua)
          _Situacao('Em trégua até ${dataHora(treguaAte)}: ninguém pode atacar você.')
        else
          BotaoAcao(
            titulo: 'Pedir trégua',
            detalhe: '${numeroCurto(c.duracaoTreguaHoras)} h sem ataques',
            itens: itensRecursos(c.custoTregua),
            aoTocar: pedirTregua,
          ),
        // decisão 42: parecer fraco para os espiões inimigos (gasta energia)
        if (e.energia case final en? when parecerFraco != null) ...[
          const SizedBox(height: 8),
          if (e.fracoAte case final ate? when agora.isBefore(ate))
            _Situacao('Contraespionagem ativa até ${dataHora(ate)}: os espiões inimigos veem metade da sua força.')
          else
            BotaoAcao(
              titulo: 'Contraespionagem',
              detalhe: 'Os espiões inimigos veem metade da sua força',
              itens: ['${numeroCurto(en.acoes['parecer_fraco'] ?? 0)} turnos'],
              aoTocar: parecerFraco,
            ),
        ],
      ],
    );
  }
}

class _Situacao extends StatelessWidget {
  const _Situacao(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Container(
    padding: const .symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: Cores.cartao,
      border: Border.all(color: Cores.borda),
      borderRadius: .circular(8),
    ),
    child: Text(texto, style: const TextStyle(fontSize: 13, color: Cores.textoMedio)),
  );
}

/// Ordem da lista de alvos. Os impérios de treino ficam sempre no fim.
enum _Ordem {
  proximos('Mais perto'),
  dominio('Domínio'),
  estratego('Estratego');

  const _Ordem(this.rotulo);

  final String rotulo;

  List<Alvo> ordenar(List<Alvo> alvos) {
    if (this == proximos) return alvos;
    int valor(Alvo a) => (this == dominio ? a.dominio : a.elo) ?? 0;
    return [...alvos]..sort((a, b) {
      if (a.treino != b.treino) return a.treino ? 1 : -1;
      return valor(b).compareTo(valor(a));
    });
  }
}

/// Alvo da lista: brasão da civilização, nome, dados públicos e situação.
class _CartaoAlvo extends StatelessWidget {
  const _CartaoAlvo({required this.alvo, required this.aoTocar});

  final Alvo alvo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final a = alvo;
    final impedimento = a.impedimento;
    final cor = impedimento != null
        ? Cores.textoSuave
        : a.espionagem != null
        ? Cores.verde
        : Cores.textoMedio;
    return Opacity(
      opacity: impedimento == null ? 1 : 0.7,
      child: Material(
        color: Cores.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: .circular(10),
          side: const BorderSide(color: Cores.borda),
        ),
        child: InkWell(
          onTap: aoTocar,
          borderRadius: .circular(10),
          child: Padding(
            padding: const .symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Brasao(civilizacao: a.civilizacaoId, largura: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: .start,
                    children: [
                      Text(
                        a.nomeComSigla,
                        style: const TextStyle(fontFamily: 'Cinzel', fontWeight: .w700),
                      ),
                      Text(
                        [
                          civilizacaoExibida(a.civilizacao),
                          '${inteiro(a.provincias)} províncias',
                          // a força só como comparação (o número é trabalho do espião)
                          if (a.forcaTexto case final f?) f else 'prestígio ${inteiro(a.prestigio)}',
                          if (a.treino) 'treino' else ?a.dono,
                        ].join(' · '),
                        style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                      ),
                      if (a.dominio != null && !a.treino)
                        Text(
                          'Domínio ${inteiro(a.dominio!)} · Estratego ${inteiro(a.elo ?? 0)}',
                          style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // etiqueta de largura fixa: o nome do alvo não fica apertado (pedido do dono)
                Container(
                  width: 78,
                  padding: const .symmetric(vertical: 3),
                  decoration: BoxDecoration(
                    border: Border.all(color: cor.withValues(alpha: 0.5)),
                    borderRadius: .circular(20),
                  ),
                  child: Text(
                    a.etiqueta,
                    textAlign: .center,
                    maxLines: 1,
                    style: TextStyle(fontSize: 11, fontWeight: .w600, color: cor),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
