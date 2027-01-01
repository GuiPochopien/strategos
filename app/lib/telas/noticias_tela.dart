import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';

/// Se a notícia foi boa, ruim ou indiferente para o próprio império (cor da barra à esquerda).
enum Tom { bom, ruim, neutro }

String _umTipo(String tipo) => switch (tipo) {
  'saque' => 'um saque',
  'invasao' => 'uma invasão',
  'cerco' => 'um cerco',
  _ => 'um ataque',
};

String _provincias(int n) => n == 1 ? '1 província' : '${inteiro(n)} províncias';

/// O texto da notícia, escrito do ponto de vista de quem lê.
(String, Tom) textoNoticia(Noticia n) => switch (n) {
  NoticiaBatalha() => _textoBatalha(n),
  NoticiaEspionagemSofrida(:final espiao) => ('Espiões de ${espiao.nome} falharam ao espionar você.', .neutro),
  NoticiaSabotagemFeita(sucesso: true, :final alvo, :final corteProducao, :final sabotadaAte) => (
    'Você sabotou ${alvo.nome}: produção ${corteProducao == null ? 'cortada' : '−${percentual(corteProducao)}'}'
        '${sabotadaAte == null ? '' : ' até ${dataHora(sabotadaAte)}'}.',
    .bom,
  ),
  NoticiaSabotagemFeita(:final alvo, :final chance, :final espioesPerdidos) => (
    'Sua sabotagem contra ${alvo.nome} falhou (chance de ${percentual(chance)}) e ele sabe quem foi. '
        '${qtd(espioesPerdidos)} espiões perdidos.',
    .ruim,
  ),
  NoticiaEspionagemFeita(:final alvo, :final chance) => (
    'Seus espiões viram o exército de ${alvo.nome} (chance de ${percentual(chance)}).',
    .bom,
  ),
  NoticiaEspionagemFalhou(:final alvo, :final chance, :final espioesPerdidos) => (
    'Sua espionagem contra ${alvo.nome} falhou (chance de ${percentual(chance)}). '
        '${qtd(espioesPerdidos)} espiões perdidos.',
    .ruim,
  ),
  NoticiaSabotagemSofrida(sucesso: true) => ('Sua produção foi sabotada, e não se sabe por quem.', .ruim),
  NoticiaSabotagemSofrida(:final sabotador) => (
    'Sabotadores${sabotador == null ? '' : ' de ${sabotador.nome}'} foram pegos no seu território.',
    .neutro,
  ),
  NoticiaEntrada(:final imperio) => (
    '${imperio.nome} (${civilizacaoExibida(imperio.civilizacaoNome)}) entrou no round.',
    .neutro,
  ),
  NoticiaTregua(:final imperio) => ('${imperio.nome} pediu trégua.', .neutro),
  NoticiaAlianca(:final imperio, :final alianca, entrou: false) => (
    '${imperio.nome} criou a aliança [${alianca.sigla}] ${alianca.nome}.',
    .neutro,
  ),
  NoticiaAlianca(:final imperio, :final alianca) => (
    '${imperio.nome} entrou na aliança [${alianca.sigla}] ${alianca.nome}.',
    .neutro,
  ),
  NoticiaInimiga(:final alianca, :final inimiga) => (
    '[${alianca.sigla}] ${alianca.nome} declarou guerra a [${inimiga.sigla}] ${inimiga.nome}.',
    .neutro,
  ),
};

(String, Tom) _textoBatalha(NoticiaBatalha b) {
  final a = b.atacante.nomeComSigla, d = b.defensor.nomeComSigla;
  final invasao = b.tipoAtaque == 'invasao';
  final tomou = b.provinciasTomadas > 0 ? ' e tomou ${_provincias(b.provinciasTomadas)}' : '';
  final texto = switch ((b.papel, b.atacanteVenceu)) {
    ('ataque', true) =>
      invasao
          ? (b.provinciasTomadas > 0
                ? 'Você invadiu $d e tomou ${_provincias(b.provinciasTomadas)}.'
                : 'Você venceu a invasão de $d, mas não tomou províncias.')
          : 'Você venceu ${_umTipo(b.tipoAtaque)} contra $d.',
    ('ataque', false) => 'Seu ataque contra $d fracassou (${nomeTipoAtaque(b.tipoAtaque).toLowerCase()}).',
    ('defesa', false) => 'Você resistiu a ${_umTipo(b.tipoAtaque)} de $a.',
    ('defesa', true) => invasao ? '$a invadiu você$tomou.' : '$a venceu ${_umTipo(b.tipoAtaque)} contra você.',
    (_, true) => invasao ? '$a invadiu $d$tomou.' : '$a venceu ${_umTipo(b.tipoAtaque)} contra $d.',
    (_, false) => '$d resistiu a ${_umTipo(b.tipoAtaque)} de $a.',
  };
  final p = (b.prestigio ?? 0).round();
  final prestigio = p == 0 ? '' : ' ${variacao(p, casas: 0)} prestígio.';
  final tom = switch (b.venceu) {
    true => Tom.bom,
    false => Tom.ruim,
    null => Tom.neutro,
  };
  // decisão 35: batalhas entre alianças inimigas ganham destaque
  // decisão 42: só os dois lados sabem que o engano funcionou
  final engano = !b.enganoFuncionou
      ? ''
      : b.papel == 'defesa'
      ? ' O engano funcionou: ele atacou achando que você era fraco.'
      : ' Você foi enganado: o alvo parecia fraco.';
  return ('${b.entreInimigos ? 'Guerra! ' : ''}$texto$prestigio$engano', tom);
}

/// Uma notícia como no protótipo: barra colorida à esquerda, texto e "há quanto".
class ItemNoticia extends StatelessWidget {
  const ItemNoticia({super.key, required this.noticia, required this.agora});

  final Noticia noticia;
  final DateTime agora;

  @override
  Widget build(BuildContext context) {
    final (texto, tom) = textoNoticia(noticia);
    final cor = switch (tom) {
      .bom => Cores.verde,
      .ruim => Cores.carmim,
      .neutro => Cores.borda,
    };
    return Container(
      margin: const .only(bottom: 8),
      padding: const .only(left: 10),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: cor, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Text(texto, style: const TextStyle(fontSize: 13)),
          Text(haQuanto(noticia.em, agora), style: const TextStyle(fontSize: 11, color: Cores.textoSuave)),
        ],
      ),
    );
  }
}

/// Seção "Notícias" da aba Império: as mais recentes e um botão para a lista inteira.
class NoticiasResumo extends StatefulWidget {
  const NoticiasResumo({super.key, required this.api, required this.estado, this.quantas = 4});

  final JogoApi api;

  /// Quando o estado muda (ação, turno), as notícias são lidas de novo.
  final EstadoImperio estado;
  final int quantas;

  @override
  State<NoticiasResumo> createState() => _NoticiasResumoState();
}

class _NoticiasResumoState extends State<NoticiasResumo> {
  late Future<List<Noticia>> _noticias = widget.api.noticias();

  @override
  void didUpdateWidget(NoticiasResumo antigo) {
    super.didUpdateWidget(antigo);
    if (!identical(antigo.estado, widget.estado)) _noticias = widget.api.noticias();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Noticia>>(
      future: _noticias,
      builder: (context, snap) {
        final lista = snap.data;
        final agora = DateTime.now();
        return Column(
          crossAxisAlignment: .stretch,
          children: [
            Row(
              children: [
                const Expanded(child: Text('Notícias', style: estiloTitulo)),
                if (lista != null && lista.length > widget.quantas)
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context)
                            .push(MaterialPageRoute<void>(builder: (_) => NoticiasTela(api: widget.api))),
                    child: const Text('Ver todas'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            if (snap.hasError)
              const Text(
                'Não foi possível carregar as notícias.',
                style: TextStyle(fontSize: 12, color: Cores.textoSuave),
              )
            else if (lista == null)
              const Text('Carregando…', style: TextStyle(fontSize: 12, color: Cores.textoSuave))
            else if (lista.isEmpty)
              const Text('Nada aconteceu no round ainda.', style: TextStyle(fontSize: 12, color: Cores.textoSuave))
            else
              for (final n in lista.take(widget.quantas)) ItemNoticia(noticia: n, agora: agora),
          ],
        );
      },
    );
  }
}

/// Todas as notícias recentes do round.
class NoticiasTela extends StatelessWidget {
  const NoticiasTela({super.key, required this.api});

  final JogoApi api;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notícias')),
      body: FutureBuilder<List<Noticia>>(
        future: api.noticias(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          final lista = snap.data;
          if (lista == null) return const Center(child: CircularProgressIndicator());
          final agora = DateTime.now();
          return ListView(
            padding: const .fromLTRB(20, 16, 20, 24),
            children: [for (final n in lista) ItemNoticia(noticia: n, agora: agora)],
          );
        },
      ),
    );
  }
}

/// Histórico público de um império (página do oponente): batalhas, entrada e tréguas.
class HistoricoPublico extends StatefulWidget {
  const HistoricoPublico({super.key, required this.api, required this.imperio});

  final JogoApi api;
  final String imperio;

  @override
  State<HistoricoPublico> createState() => _HistoricoPublicoState();
}

class _HistoricoPublicoState extends State<HistoricoPublico> {
  late final Future<List<Noticia>> _noticias = widget.api.noticias(imperio: widget.imperio);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Noticia>>(
      future: _noticias,
      builder: (context, snap) {
        final lista = snap.data;
        final agora = DateTime.now();
        const suave = TextStyle(fontSize: 12, color: Cores.textoSuave);
        return Column(
          crossAxisAlignment: .stretch,
          children: [
            const Text('Histórico público', style: estiloTitulo),
            const SizedBox(height: 8),
            if (snap.hasError)
              const Text('Não foi possível carregar o histórico.', style: suave)
            else if (lista == null)
              const Text('Carregando…', style: suave)
            else if (lista.isEmpty)
              const Text('Nenhuma batalha ou trégua até agora.', style: suave)
            else
              for (final n in lista) ItemNoticia(noticia: n, agora: agora),
          ],
        );
      },
    );
  }
}
