import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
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
    required this.mudarFormacaoDefesa,
    required this.pedirTregua,
    required this.aoMudar,
  });

  final JogoApi api;
  final EstadoImperio estado;

  /// Mensagem "Feito" da última ação, se houver.
  final String? ultimaAcao;
  final VoidCallback mudarFormacaoDefesa;
  final VoidCallback pedirTregua;

  /// Uma ação de combate mudou o império: o estado precisa ser lido de novo.
  final VoidCallback aoMudar;

  @override
  State<AtacarPainel> createState() => _AtacarPainelState();
}

class _AtacarPainelState extends State<AtacarPainel> {
  late Future<ListaAlvos> _alvos = widget.api.alvos();

  @override
  void didUpdateWidget(AtacarPainel antigo) {
    super.didUpdateWidget(antigo);
    // estado novo (ação, turno) pode mudar alcance, proteção e espionagens
    if (!identical(antigo.estado, widget.estado)) _alvos = widget.api.alvos();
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
            ? lista?.alvos.where((a) => a.treino && (guia.guiaEspionar || a.impedimento == null)).firstOrNull
            : null;
        return RefreshIndicator(
          onRefresh: () async {
            setState(() => _alvos = widget.api.alvos());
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
                        const Text('ATACAR', style: estiloTituloTela),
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
              const SizedBox(height: 16),
              _SuaDefesa(
                estado: widget.estado,
                mudarFormacao: widget.mudarFormacaoDefesa,
                pedirTregua: widget.pedirTregua,
              ),
              const SizedBox(height: 8),
              UltimaAcao(widget.ultimaAcao),
              const SizedBox(height: 16),
              const TituloSecao('Alvos'),
              if (snap.hasError)
                Mensagem(.falta, '${snap.error}')
              else if (lista == null)
                const Center(child: CircularProgressIndicator())
              else if (lista.alvos.isEmpty)
                const Text('Nenhum outro império neste round ainda.')
              else
                for (final a in lista.alvos) ...[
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
          ),
        );
      },
    );
  }
}

/// Formação de defesa (em destaque se não há nenhuma), proteção e trégua.
class _SuaDefesa extends StatelessWidget {
  const _SuaDefesa({required this.estado, required this.mudarFormacao, required this.pedirTregua});

  final EstadoImperio estado;
  final VoidCallback mudarFormacao;
  final VoidCallback pedirTregua;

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
        if (e.formacaoDefesa == null) ...[
          const Aviso(
            titulo: 'Sem formação de defesa',
            texto: 'Seu exército se defende sem formação. Escolha uma: não custa nada e vale até você mudar.',
          ),
          const SizedBox(height: 8),
        ],
        BotaoAcao(
          titulo: 'Formação: ${nomeFormacao(e.formacaoDefesa)}',
          detalhe: e.formacaoDefesa == null
              ? 'Sem efeito. Toque para escolher.'
              : [
                  for (final f in c.formacoesDefesa)
                    if (f.id == e.formacaoDefesa) descreverEfeitos(f.efeitos),
                ].join(),
          destaque: e.formacaoDefesa == null,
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
            itens: [
              for (final r in const ['ouro', 'comida', 'pedra', 'ferro'])
                if ((c.custoTregua[r] ?? 0) > 0) '${numeroCurto(c.custoTregua[r]!)} $r',
            ],
            aoTocar: pedirTregua,
          ),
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

/// Alvo da lista: brasão da civilização, nome, dados públicos e situação.
class _CartaoAlvo extends StatelessWidget {
  const _CartaoAlvo({required this.alvo, required this.aoTocar});

  final Alvo alvo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final a = alvo;
    final impedimento = a.impedimento;
    final (situacao, cor) = switch ((impedimento, a.espionagem)) {
      (final String i, _) => (i, Cores.textoSuave),
      (null, final EspionagemValida _) => ('espionado', Cores.verde),
      (null, null) => ('no alcance', Cores.textoMedio),
    };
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
                        a.nome,
                        style: const TextStyle(fontFamily: 'Cinzel', fontWeight: .w700),
                      ),
                      Text(
                        [
                          civilizacaoExibida(a.civilizacao),
                          '${inteiro(a.provincias)} províncias',
                          'prestígio ${inteiro(a.prestigio)}',
                          if (a.treino) 'treino' else ?a.dono,
                        ].join(' · '),
                        style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  situacao,
                  style: TextStyle(fontSize: 12, fontWeight: .w600, color: cor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
