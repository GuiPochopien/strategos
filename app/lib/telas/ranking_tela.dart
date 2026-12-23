import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';

/// As duas classificações do protótipo.
enum TipoRanking {
  dominio('Domínio', 'Províncias, riqueza, força do exército e prestígio, somados.'),
  estratego('Estratego (ELO)', 'ELO das batalhas: vencer quem é mais forte rende mais.');

  const TipoRanking(this.rotulo, this.explicacao);

  final String rotulo;
  final String explicacao;
}

/// Aba Ranking: Domínio e Estratego do round, com o próprio império sempre visível.
/// Só mostra os totais que o servidor manda; nada é calculado aqui.
class RankingPainel extends StatefulWidget {
  const RankingPainel({super.key, required this.api, required this.estado});

  final JogoApi api;

  /// Estado do próprio império: quando muda (ação, turno), o ranking é lido de novo.
  final EstadoImperio estado;

  @override
  State<RankingPainel> createState() => _RankingPainelState();
}

class _RankingPainelState extends State<RankingPainel> {
  late Future<Ranking> _ranking = widget.api.ranking();
  TipoRanking _tipo = .dominio;

  @override
  void didUpdateWidget(RankingPainel antigo) {
    super.didUpdateWidget(antigo);
    if (!identical(antigo.estado, widget.estado)) _ranking = widget.api.ranking();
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
        final classificacao = r == null ? null : (_tipo == .dominio ? r.dominio : r.estratego);
        return RefreshIndicator(
          onRefresh: _atualizar,
          child: ListView(
            padding: const .fromLTRB(20, 16, 20, 24),
            children: [
              Text('Ranking', style: estiloTitulo.copyWith(fontSize: 20)),
              Text(
                r == null
                    ? (snap.hasError ? 'Não foi possível carregar o ranking.' : 'Carregando…')
                    : '${r.nomeRound} · dia ${r.dia} de ${r.dias} · ${inteiro(r.total)} '
                          '${r.total == 1 ? 'império' : 'impérios'}',
                style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
              ),
              const SizedBox(height: 14),
              SegmentedButton<TipoRanking>(
                segments: [for (final t in TipoRanking.values) ButtonSegment(value: t, label: Text(t.rotulo))],
                selected: {_tipo},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _tipo = s.single),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: Cores.carmim,
                  selectedForegroundColor: Cores.textoClaro,
                  foregroundColor: Cores.textoMedio,
                  side: const BorderSide(color: Cores.borda),
                ),
              ),
              const SizedBox(height: 10),
              Text(_tipo.explicacao, style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
              const SizedBox(height: 12),
              if (snap.hasError)
                TextButton(onPressed: _atualizar, child: const Text('Tentar de novo'))
              else if (classificacao != null) ...[
                for (final l in classificacao.lista) _Linha(linha: l),
                if (classificacao.voceForaDaLista) ...[
                  const Padding(
                    padding: .symmetric(vertical: 2),
                    child: Center(
                      child: Text('⋯', style: TextStyle(fontSize: 18, color: Cores.textoSuave)),
                    ),
                  ),
                  _Linha(linha: classificacao.voce!),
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
  const _Linha({required this.linha});

  final LinhaRanking linha;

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
          Brasao(casca: Casca.de(l.civilizacao), largura: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(
                  l.proprio ? '${l.nome} (você)' : l.nome,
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
          Text(inteiro(l.valor), style: estiloNumero.copyWith(fontSize: 15)),
        ],
      ),
    );
  }
}
