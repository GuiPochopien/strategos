import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'oponente_tela.dart';

/// As classificações: as duas do protótipo, a das alianças e as de batalha (decisão do dono).
enum TipoRanking {
  dominio('Domínio', 'Províncias, PIB, exército e prestígio, somados.'),
  estratego('Estratego', 'ELO das batalhas: vencer quem é mais forte rende mais.'),
  alianca('Alianças', 'Domínio de todos os membros somado; ao lado, a média do Estratego deles.'),
  arrasados('Arrasados', 'Vitórias que deixaram o defensor sem soldados e quase sem recursos.'),
  defesas('Defesas', 'Ataques resistidos.'),
  saque('Saque', 'Ouro, comida, pedra e ferro levados nas vitórias, somados.'),
  conquista('Conquista', 'Províncias tomadas em invasões.'),
  abatidos('Abatidos', 'Soldados inimigos mortos, atacando ou defendendo.');

  const TipoRanking(this.rotulo, this.explicacao);

  final String rotulo;
  final String explicacao;

  /// As de batalha não contam os impérios de treino nem as batalhas contra eles.
  bool get deBatalha => index >= TipoRanking.arrasados.index;

  /// Contado em recursos ou soldados: o valor aparece ×100 (números maiores).
  bool get emQuantidade => this == saque || this == abatidos;
}

/// Aba Ranking: Domínio e Estratego do round, com o próprio império sempre visível.
/// Só mostra os totais que o servidor manda; nada é calculado aqui.
class RankingPainel extends StatefulWidget {
  const RankingPainel({super.key, required this.api, required this.estado, this.tipoInicial = .dominio, this.aoMudar});

  /// Depois de uma ação na página de um império aberto daqui (ataque, espionagem), para recarregar o jogo.
  final VoidCallback? aoMudar;

  /// A lista que abre primeiro (o quadro tocado no Império).
  final TipoRanking tipoInicial;

  final JogoApi api;

  /// Estado do próprio império: quando muda (ação, turno), o ranking é lido de novo.
  final EstadoImperio estado;

  @override
  State<RankingPainel> createState() => _RankingPainelState();
}

class _RankingPainelState extends State<RankingPainel> {
  late Future<Ranking> _ranking = widget.api.ranking();
  late TipoRanking _tipo = widget.tipoInicial;

  @override
  void didUpdateWidget(RankingPainel antigo) {
    super.didUpdateWidget(antigo);
    if (!identical(antigo.estado, widget.estado)) _ranking = widget.api.ranking();
  }

  /// Abre a página do império para atacar: a mesma das listas de alvos (decisão 48), achada pelo nome na busca.
  Future<void> _abrirImperio(LinhaRanking l) async {
    final mensageiro = ScaffoldMessenger.of(context);
    final navegador = Navigator.of(context);
    try {
      final alvo = (await widget.api.alvos(busca: l.nome)).alvos.where((a) => a.id == l.id).firstOrNull;
      if (alvo == null) {
        mensageiro.showSnackBar(SnackBar(content: Text('Não deu para abrir ${l.nome} agora.')));
        return;
      }
      await navegador.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              OponenteTela(api: widget.api, estado: widget.estado, alvo: alvo, aoMudar: widget.aoMudar ?? () {}),
        ),
      );
    } on ErroJogo catch (e) {
      mensageiro.showSnackBar(SnackBar(content: Text(e.mensagem)));
    }
  }

  Future<void> _atualizar() async {
    setState(() => _ranking = widget.api.ranking());
    await _ranking;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Ranking>(
      future: _ranking,
      builder: (context, snap) {
        final r = snap.data;
        final classificacao = r == null
            ? null
            : switch (_tipo) {
                .dominio => r.dominio,
                .estratego => r.estratego,
                .arrasados => r.arrasados,
                .defesas => r.defesas,
                .saque => r.saque,
                .conquista => r.conquista,
                .abatidos => r.abatidos,
                .alianca => null,
              };
        return RefreshIndicator(
          onRefresh: _atualizar,
          child: ListView(
            padding: const .fromLTRB(20, 16, 20, 24),
            children: [
              const TituloTela('RANKING'),
              Text(
                r == null
                    ? (snap.hasError ? 'Não foi possível carregar o ranking.' : 'Carregando…')
                    : '${r.nomeRound} · dia ${r.dia} de ${r.dias} · ${inteiro(r.total)} '
                          '${r.total == 1 ? 'império' : 'impérios'}',
                style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
              ),
              const SizedBox(height: 14),
              // uma linha só, que rola para o lado (checklist do reteste: a grade 3 + 3 + 2 ficava desarrumada)
              SingleChildScrollView(
                scrollDirection: .horizontal,
                child: Row(
                  spacing: 6,
                  children: [
                    for (final t in TipoRanking.values)
                      ChoiceChip(
                        key: Key('ranking_${t.name}'),
                        label: Text(t.rotulo),
                        selected: t == _tipo,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _tipo = t),
                        selectedColor: Cores.carmim,
                        backgroundColor: Cores.cartao,
                        side: BorderSide(color: t == _tipo ? Cores.carmim : Cores.borda),
                        labelStyle: TextStyle(
                          color: t == _tipo ? Cores.textoClaro : Cores.textoMedio,
                          fontWeight: t == _tipo ? .w700 : .w500,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _tipo.deBatalha
                    ? '${_tipo.explicacao} Batalhas contra impérios de treino não contam.'
                    : _tipo.explicacao,
                style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
              ),
              const SizedBox(height: 12),
              if (snap.hasError)
                TextButton(onPressed: _atualizar, child: const Text('Tentar de novo'))
              else if (r != null && _tipo == TipoRanking.alianca) ...[
                if (r.aliancas.lista.isEmpty) const Text('Ainda não há alianças neste round.', style: estiloNota),
                for (final a in r.aliancas.lista) _LinhaAlianca(linha: a),
                if (r.aliancas.voceForaDaLista) ...[
                  const Padding(
                    padding: .symmetric(vertical: 2),
                    child: Center(
                      child: Text('⋯', style: TextStyle(fontSize: 18, color: Cores.textoSuave)),
                    ),
                  ),
                  _LinhaAlianca(linha: r.aliancas.voce!),
                ],
              ] else if (classificacao != null) ...[
                for (final l in classificacao.lista)
                  _Linha(
                    linha: l,
                    emQuantidade: _tipo.emQuantidade,
                    atacar: l.noAlcance ? () => _abrirImperio(l) : null,
                  ),
                if (classificacao.voceForaDaLista) ...[
                  const Padding(
                    padding: .symmetric(vertical: 2),
                    child: Center(
                      child: Text('⋯', style: TextStyle(fontSize: 18, color: Cores.textoSuave)),
                    ),
                  ),
                  _Linha(linha: classificacao.voce!, emQuantidade: _tipo.emQuantidade),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Uma linha: posição, brasão, nome, civilização · dono e o valor.
/// Os três primeiros em ouro; o próprio império em destaque carmim.
class _Linha extends StatelessWidget {
  const _Linha({required this.linha, this.emQuantidade = false, this.atacar});

  final LinhaRanking linha;

  /// No seu alcance: o botão "Atacar" abre a página do império.
  final VoidCallback? atacar;

  /// Saque e abatidos: o valor aparece ×100.
  final bool emQuantidade;

  @override
  Widget build(BuildContext context) {
    final l = linha;
    final podio = l.posicao <= 3;
    final (fundo, borda) = l.proprio
        ? (Cores.selecionado, Cores.carmim)
        : podio
        ? (Cores.avisoFundo, Cores.ouroVelho)
        : (Cores.cartao, Cores.borda);
    return Container(
      margin: const .only(bottom: 6),
      padding: const .symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: fundo,
        border: Border.all(color: borda, width: l.proprio ? 1.5 : 1),
        borderRadius: .circular(8),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '${l.posicao}º',
              style: estiloNumero.copyWith(fontSize: 14, color: podio ? Cores.ouroVelho : Cores.textoSuave),
            ),
          ),
          Brasao(civilizacao: l.civilizacao, largura: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(
                  l.proprio ? '${l.nomeComSigla} (você)' : l.nomeComSigla,
                  style: const TextStyle(fontWeight: .w600, fontSize: 14),
                  overflow: .ellipsis,
                ),
                Text(
                  '${civilizacaoExibida(l.civilizacaoNome)} · ${l.treino ? 'treino' : l.dono ?? ''}',
                  style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                  overflow: .ellipsis,
                ),
              ],
            ),
          ),
          Text(emQuantidade ? qtd(l.valor) : inteiro(l.valor), style: estiloNumero.copyWith(fontSize: 15)),
          if (atacar case final a?) ...[
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: a,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                minimumSize: const Size(0, 36), // o tema dá largura infinita aos botões
                padding: const .symmetric(horizontal: 10),
                foregroundColor: Cores.carmim,
              ),
              child: const Text('Atacar'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Uma aliança: posição, sigla, nome, membros e Estratego médio, e a soma do Domínio.
class _LinhaAlianca extends StatelessWidget {
  const _LinhaAlianca({required this.linha});

  final LinhaAlianca linha;

  @override
  Widget build(BuildContext context) {
    final a = linha;
    final podio = a.posicao <= 3;
    final (fundo, borda) = a.propria
        ? (Cores.selecionado, Cores.carmim)
        : podio
        ? (Cores.avisoFundo, Cores.ouroVelho)
        : (Cores.cartao, Cores.borda);
    return Container(
      margin: const .only(bottom: 6),
      padding: const .symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: fundo,
        border: Border.all(color: borda, width: a.propria ? 1.5 : 1),
        borderRadius: .circular(8),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '${a.posicao}º',
              style: estiloNumero.copyWith(fontSize: 14, color: podio ? Cores.ouroVelho : Cores.textoSuave),
            ),
          ),
          Container(
            padding: const .symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: Cores.carmim, borderRadius: .circular(4)),
            child: Text(a.sigla, style: estiloTitulo.copyWith(color: Cores.textoClaro, fontSize: 12)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(
                  a.propria ? '${a.nome} (sua)' : a.nome,
                  style: const TextStyle(fontWeight: .w600, fontSize: 14),
                  overflow: .ellipsis,
                ),
                Text(
                  '${a.membros} ${a.membros == 1 ? 'membro' : 'membros'} · Estratego médio ${inteiro(a.eloMedio)}',
                  style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                  overflow: .ellipsis,
                ),
              ],
            ),
          ),
          Text(inteiro(a.valor), style: estiloNumero.copyWith(fontSize: 15)),
        ],
      ),
    );
  }
}
