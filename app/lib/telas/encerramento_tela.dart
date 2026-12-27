import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'componentes.dart';
import 'ranking_tela.dart' show TipoRanking;

/// Cor de cada medalha do config (a ordem é a das posições: 1º, 2º, 3º).
Color corDaMedalha(int posicao) => switch (posicao) {
  1 => Cores.ouroVelho,
  2 => const Color(0xFF9A9A9A),
  _ => const Color(0xFFA8683A),
};

TipoRanking _tipo(String ranking) => TipoRanking.values.byName(ranking);

/// Fim do round (decisão 37): as medalhas do jogador, a posição dele em cada ranking, os pódios e o próximo round.
/// Tudo vem pronto do servidor (/encerramento); a tela só mostra.
class EncerramentoTela extends StatelessWidget {
  const EncerramentoTela({super.key, required this.encerramento, this.entrarNoProximo, this.voltar});

  final Encerramento encerramento;

  /// Botão "Entrar no `round`", quando o próximo round já está aberto e o jogador ainda não entrou.
  final VoidCallback? entrarNoProximo;

  /// Botão de saída (some quando há o de entrar no próximo round), com o texto ("Ver meu império": o round acabou, mas o império ainda pode ser visto).
  final (String, VoidCallback)? voltar;

  @override
  Widget build(BuildContext context) {
    final e = encerramento;
    final proximo = e.proximo;
    final podeEntrar = proximo != null && !proximo.temImperio && entrarNoProximo != null;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const .fromLTRB(20, 24, 20, 24),
          children: [
            const TituloTela('FIM DO ROUND', centro: true),
            const SizedBox(height: 4),
            Text(
              '${e.nomeRound} · ${e.total} impérios',
              textAlign: .center,
              style: const TextStyle(color: Cores.textoSuave),
            ),
            const SizedBox(height: 20),
            _SuasMedalhas(encerramento: e),
            const SizedBox(height: 20),
            const TituloSecao('Suas posições'),
            for (final k in rankingsDoRound) _posicao(e, k),
            const SizedBox(height: 20),
            for (final k in rankingsDoRound)
              if (e.podio(k).isNotEmpty) _Podio(ranking: k, medalhas: e.podio(k), proprio: e),
            const SizedBox(height: 8),
            if (podeEntrar) ...[
              Mensagem(.feito, 'Feito: o round "${proximo.nome}" já começou. Funde um novo império.'),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('entrar_proximo'),
                onPressed: entrarNoProximo,
                child: Text('Entrar no ${proximo.nome}'),
              ),
            ] else if (proximo == null)
              const Mensagem(.atencao, 'Atenção: o próximo round ainda não começou. Volte em breve.'),
            // com o botão de entrar, a saída é ele
            if (voltar case (final rotulo, final f) when !podeEntrar) ...[
              const SizedBox(height: 8),
              OutlinedButton(key: const Key('voltar_encerramento'), onPressed: f, child: Text(rotulo)),
            ],
          ],
        ),
      ),
    );
  }

  /// "Domínio … 3º de 12", "Alianças … sem aliança", "Saque … sem pontos".
  Widget _posicao(Encerramento e, String k) {
    final rotulo = _tipo(k).rotulo;
    if (k == 'alianca') {
      final v = e.aliancas.voce;
      return LinhaValor(
        rotulo: rotulo,
        valor: v == null ? 'sem aliança' : '${v.posicao}º de ${e.aliancas.lista.length} · [${v.sigla}]',
        negrito: v != null,
      );
    }
    final v = e.rankings[k]?.voce;
    if (v == null || (v.valor <= 0 && k != 'dominio' && k != 'estratego')) {
      return LinhaValor(rotulo: rotulo, valor: 'sem pontos', negrito: false);
    }
    return LinhaValor(
      rotulo: rotulo,
      valor: '${v.posicao}º de ${e.total} · ${rankingsEmQuantidade.contains(k) ? qtd(v.valor) : inteiro(v.valor)}',
      cor: v.posicao <= 3 ? Cores.ouroVelho : null,
    );
  }
}

/// Medalhas do jogador; sem nenhuma, uma frase de consolo do Velho General.
class _SuasMedalhas extends StatelessWidget {
  const _SuasMedalhas({required this.encerramento});

  final Encerramento encerramento;

  @override
  Widget build(BuildContext context) {
    final e = encerramento;
    return Container(
      padding: const .all(16),
      decoration: BoxDecoration(
        color: Cores.avisoFundo,
        border: Border.all(color: Cores.ouroVelho),
        borderRadius: .circular(10),
      ),
      child: Column(
        children: [
          Text(e.imperioNome, textAlign: .center, style: estiloTituloTela.copyWith(fontSize: 18)),
          const SizedBox(height: 12),
          if (e.minhas.isEmpty)
            const Text(
              'Nenhuma medalha desta vez. "Quem conhece o inimigo e a si mesmo não teme cem batalhas." '
              'O próximo round é seu.',
              textAlign: .center,
              style: TextStyle(color: Cores.textoMedio, height: 1.4),
            )
          else
            Wrap(
              alignment: .center,
              spacing: 12,
              runSpacing: 12,
              children: [for (final m in e.minhas) _MedalhaGrande(medalha: m)],
            ),
        ],
      ),
    );
  }
}

class _MedalhaGrande extends StatelessWidget {
  const _MedalhaGrande({required this.medalha});

  final MedalhaRound medalha;

  @override
  Widget build(BuildContext context) {
    final m = medalha;
    return SizedBox(
      width: 130,
      child: Column(
        children: [
          _Disco(posicao: m.posicao, tamanho: 48),
          const SizedBox(height: 6),
          Text(
            m.titulo,
            textAlign: .center,
            style: const TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, color: Cores.carmim),
          ),
          Text(
            '${m.posicao}º em ${_tipo(m.ranking).rotulo}',
            textAlign: .center,
            style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
          ),
        ],
      ),
    );
  }
}

/// Disco da medalha com a posição.
class _Disco extends StatelessWidget {
  const _Disco({required this.posicao, this.tamanho = 26});

  final int posicao;
  final double tamanho;

  @override
  Widget build(BuildContext context) => Container(
    width: tamanho,
    height: tamanho,
    alignment: .center,
    decoration: BoxDecoration(
      color: corDaMedalha(posicao),
      shape: .circle,
      border: Border.all(color: Cores.cartao, width: 2),
      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1))],
    ),
    child: Text(
      '$posicao',
      style: estiloNumero.copyWith(fontSize: tamanho * 0.42, fontWeight: .w700, color: Cores.cartao),
    ),
  );
}

/// Pódio de um ranking: título do vencedor e os medalhistas.
class _Podio extends StatelessWidget {
  const _Podio({required this.ranking, required this.medalhas, required this.proprio});

  final String ranking;
  final List<MedalhaRound> medalhas;
  final Encerramento proprio;

  @override
  Widget build(BuildContext context) {
    final tipo = _tipo(ranking);
    return Padding(
      padding: const .only(bottom: 16),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          TituloSecao('${tipo.rotulo} · ${medalhas.first.titulo}'),
          for (final m in medalhas)
            Builder(
              builder: (context) {
                final meu = proprio.minhas.any((x) => x.ranking == m.ranking && x.id == m.id);
                return Container(
                  margin: const .only(bottom: 6),
                  padding: const .symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: meu ? Cores.selecionado : Cores.cartao,
                    border: Border.all(color: meu ? Cores.carmim : Cores.borda),
                    borderRadius: .circular(8),
                  ),
                  child: Row(
                    children: [
                      _Disco(posicao: m.posicao),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          m.ranking == 'alianca' && m.sigla != null ? '[${m.sigla}] ${m.nome}' : m.nomeComSigla,
                          overflow: .ellipsis,
                          style: const TextStyle(fontWeight: .w600),
                        ),
                      ),
                      Text(
                        rankingsEmQuantidade.contains(m.ranking) ? qtd(m.valor) : inteiro(m.valor),
                        style: estiloNumero.copyWith(fontWeight: .w700),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
