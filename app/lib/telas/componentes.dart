/// Peças visuais do protótipo usadas em mais de uma aba.
library;

import 'package:material_ui/material_ui.dart';

import '../formatos.dart';
import '../tema.dart';

/// Grade de cartões de mesma largura, como os `grid-template-columns` do protótipo.
class Grade extends StatelessWidget {
  const Grade({super.key, required this.colunas, required this.filhos});

  final int colunas;
  final List<Widget> filhos;

  @override
  Widget build(BuildContext context) {
    final linhas = <Widget>[];
    for (var i = 0; i < filhos.length; i += colunas) {
      if (i > 0) linhas.add(const SizedBox(height: 8));
      linhas.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: .stretch,
            children: [
              for (var j = i; j < i + colunas; j++) ...[
                if (j > i) const SizedBox(width: 8),
                Expanded(child: j < filhos.length ? filhos[j] : const SizedBox()),
              ],
            ],
          ),
        ),
      );
    }
    return Column(children: linhas);
  }
}

/// Cartão pequeno: rótulo em cima, número em negrito, detalhe opcional embaixo.
class Indicador extends StatelessWidget {
  const Indicador({
    super.key,
    required this.rotulo,
    required this.valor,
    this.sufixo,
    this.detalhe,
    this.detalheNegativo = false,
    this.texto = false,
    this.aoTocar,
  });

  final String rotulo;
  final String valor;
  final String? sufixo;
  final String? detalhe;
  final bool detalheNegativo;

  /// Valor é uma palavra (ex.: terreno), não um número.
  final bool texto;

  /// Toque no quadro (ex.: abrir a explicação); sem ele o quadro não reage.
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final quadro = Container(
      padding: const .all(10),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Text(rotulo, style: estiloRotulo),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: valor),
                if (sufixo case final s?)
                  TextSpan(
                    text: s,
                    style: const TextStyle(fontWeight: .w500, fontSize: 11, color: Cores.textoSuave),
                  ),
              ],
            ),
            style: texto ? estiloNumero.copyWith(fontSize: 14) : estiloNumero,
          ),
          if (detalhe case final d?)
            Text(
              d,
              style: estiloRotulo.copyWith(
                color: detalheNegativo ? Theme.of(context).colorScheme.error : null,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
    if (aoTocar == null) return quadro;
    return Semantics(
      button: true,
      label: 'Saber mais sobre $rotulo',
      child: InkWell(onTap: aoTocar, borderRadius: .circular(8), child: quadro),
    );
  }
}

/// Botão de ação do protótipo: título, uma linha curta ([detalhe]) e, se houver, os números em [itens]
/// ("+24 ouro", "5 turnos"), que quebram linha só entre um item e outro. Sem [aoTocar], aparece apagado.
class BotaoAcao extends StatelessWidget {
  const BotaoAcao({
    super.key,
    required this.titulo,
    this.detalhe,
    this.itens = const [],
    this.aoTocar,
    this.destaque = false,
  });

  final String titulo;
  final String? detalhe;
  final List<String> itens;
  final VoidCallback? aoTocar;
  final bool destaque;

  TextStyle get _estiloDetalhe =>
      TextStyle(fontSize: 11, color: destaque ? Colors.white.withValues(alpha: 0.85) : Cores.textoSuave);

  @override
  Widget build(BuildContext context) {
    final ativo = aoTocar != null;
    final corTexto = destaque ? Colors.white : Cores.texto;
    return Opacity(
      opacity: ativo ? 1 : 0.55,
      child: Material(
        color: destaque ? Cores.carmim : Cores.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: .circular(8),
          side: BorderSide(color: destaque ? Cores.carmim : Cores.borda),
        ),
        child: InkWell(
          onTap: aoTocar,
          borderRadius: .circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const .symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: .start,
                mainAxisAlignment: .center,
                children: [
                  Text(
                    titulo,
                    style: TextStyle(fontWeight: .w600, color: corTexto),
                  ),
                  if (detalhe case final d?) Text(d, style: _estiloDetalhe),
                  if (itens.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 10,
                      runSpacing: 2,
                      children: [
                        for (final i in itens)
                          Text(
                            i.replaceAll(' ', '\u00A0'),
                            style: _estiloDetalhe.copyWith(
                              fontSize: 12,
                              fontWeight: .w600,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Caixa de alerta com borda dourada (o "Desgaste" do protótipo).
class Aviso extends StatelessWidget {
  const Aviso({super.key, required this.titulo, required this.texto});

  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const .symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Cores.avisoFundo,
        border: Border.all(color: Cores.ouroVelho),
        borderRadius: .circular(8),
      ),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Text(titulo, style: const TextStyle(fontWeight: .w600, fontSize: 13)),
          Text(texto, style: const TextStyle(fontSize: 13, color: Cores.textoMedio)),
        ],
      ),
    );
  }
}

/// Caixa de linhas "rótulo … valor", como a prévia de custo.
class CaixaLinhas extends StatelessWidget {
  const CaixaLinhas({super.key, required this.linhas});

  final List<(String, String)> linhas;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const .all(12),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Column(
        children: [
          for (final (rotulo, valor) in linhas)
            Padding(
              padding: const .symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: .start,
                children: [
                  Expanded(
                    child: Text(rotulo, style: const TextStyle(fontSize: 13, color: Cores.textoMedio)),
                  ),
                  Flexible(
                    child: Text(
                      valor,
                      textAlign: .end,
                      style: const TextStyle(fontWeight: .w600, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Opção de uma lista de escolha única (formações), com destaque carmim quando escolhida.
class OpcaoEscolha extends StatelessWidget {
  const OpcaoEscolha({
    super.key,
    required this.titulo,
    required this.detalhe,
    required this.selecionada,
    this.aoTocar,
    this.direita,
  });

  final String titulo;
  final String detalhe;
  final bool selecionada;
  final VoidCallback? aoTocar;

  /// Texto curto à direita (ex.: custo).
  final String? direita;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selecionada,
      button: true,
      child: Material(
        color: selecionada ? Cores.selecionado : Cores.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: .circular(8),
          side: BorderSide(color: selecionada ? Cores.carmim : Cores.borda),
        ),
        child: InkWell(
          onTap: aoTocar,
          borderRadius: .circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const .symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      children: [
                        Text(titulo, style: const TextStyle(fontWeight: .w600, fontSize: 13)),
                        Text(detalhe, style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
                      ],
                    ),
                  ),
                  if (direita case final d?)
                    Padding(
                      padding: const .only(left: 8),
                      child: Text(d, style: const TextStyle(fontWeight: .w600, fontSize: 13)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Título de seção em Cinzel, com o espaço de baixo do protótipo.
class TituloSecao extends StatelessWidget {
  const TituloSecao(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .only(bottom: 8),
    child: Text(texto, style: estiloSecao),
  );
}

/// Linha "rótulo … valor" do guia de estilo: rótulo à esquerda, número à direita e alinhado.
/// Ganho em verde e perda em vermelho ficam por conta de [cor].
class LinhaValor extends StatelessWidget {
  const LinhaValor({super.key, required this.rotulo, required this.valor, this.cor, this.negrito = true});

  final String rotulo;
  final String valor;
  final Color? cor;
  final bool negrito;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: .start,
      // rótulo e valor dividem a largura; o valor fica encostado à direita e quebra a linha se for longo
      mainAxisAlignment: .spaceBetween,
      children: [
        Flexible(
          child: Text(rotulo, style: const TextStyle(fontSize: 14, color: Cores.textoMedio)),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            valor,
            textAlign: .end,
            style: TextStyle(
              fontSize: 14,
              fontWeight: negrito ? .w600 : .w400,
              color: cor ?? Cores.texto,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Os três tipos de mensagem do guia de estilo.
enum TipoMensagem {
  /// "Feito: ..." (verde).
  feito,

  /// "Atenção: ..." (ouro).
  atencao,

  /// "Falta ..." / erro (vermelho).
  falta,
}

/// Mensagem padronizada: ícone, cor e o texto (que já começa com Feito, Atenção ou Falta).
class Mensagem extends StatelessWidget {
  const Mensagem(this.tipo, this.texto, {super.key});

  final TipoMensagem tipo;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final (fundo, cor, icone, borda) = switch (tipo) {
      .feito => (Cores.feitoFundo, Cores.verde, Icons.check, null),
      .atencao => (Cores.avisoFundo, Cores.atencao, Icons.warning_amber_rounded, Cores.ouroVelho),
      .falta => (Cores.faltaFundo, Cores.falta, Icons.close, null),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const .symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: fundo,
          borderRadius: .circular(8),
          border: borda == null ? null : Border.all(color: borda),
        ),
        child: Row(
          crossAxisAlignment: .start,
          children: [
            Icon(icone, size: 18, color: cor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texto,
                style: TextStyle(fontSize: 14, fontWeight: .w500, color: cor, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uma linha da tabela de custo: quanto custa, quanto o império tem e com quanto fica.
typedef LinhaCusto = ({String rotulo, double custa, double tem, double fica});

/// Tabela de custo do guia de estilo (Custo / Tem / Depois; Depois já conta a produção dos turnos gastos), com um rodapé opcional.
/// Linha que fica negativa aparece em vermelho.
class TabelaCusto extends StatelessWidget {
  const TabelaCusto({super.key, required this.linhas, this.rodape = const []});

  final List<LinhaCusto> linhas;

  /// Linhas "rótulo … valor" embaixo da tabela (o que muda depois da ação).
  final List<Widget> rodape;

  static const _num = TextStyle(fontSize: 14, fontFeatures: [FontFeature.tabularFigures()]);
  static const _cab = TextStyle(fontSize: 12, fontWeight: .w600, color: Cores.textoSuave);

  Widget _linha(List<Widget> celulas, {bool ultima = false}) => Container(
    padding: const .symmetric(vertical: 8),
    decoration: BoxDecoration(
      border: ultima ? null : const Border(bottom: BorderSide(color: Cores.borda)),
    ),
    child: Row(
      children: [
        Expanded(flex: 5, child: celulas[0]),
        for (final c in celulas.skip(1))
          Expanded(
            flex: 4,
            child: Align(alignment: .centerRight, child: c),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Container(
    padding: const .fromLTRB(14, 4, 14, 8),
    decoration: BoxDecoration(
      color: Cores.cartao,
      border: Border.all(color: Cores.borda),
      borderRadius: .circular(10),
    ),
    child: Column(
      crossAxisAlignment: .stretch,
      children: [
        _linha(const [
          SizedBox.shrink(),
          Text('Custo', style: _cab),
          Text('Tem', style: _cab),
          Text('Depois', style: _cab),
        ]),
        for (final (i, l) in linhas.indexed)
          _linha([
            Text(l.rotulo, style: const TextStyle(fontSize: 14)),
            Text(inteiro(l.custa.ceil()), style: _num.copyWith(fontWeight: .w600)),
            Text(inteiro(l.tem), style: _num),
            Text(inteiro(l.fica), style: _num.copyWith(color: l.fica < 0 ? Cores.falta : null)),
          ], ultima: i == linhas.length - 1 && rodape.isEmpty),
        if (rodape.isNotEmpty) ...[const Divider(), ...rodape],
      ],
    ),
  );
}

/// Colunas para [n] quadros, no máximo [maximo], sem deixar a última linha quase vazia:
/// 6 em 3 + 3 (e não 5 + 1), 5 numa linha só, 7 em 4 + 3.
int colunasEquilibradas(int n, int maximo) {
  if (n <= maximo) return n.clamp(1, maximo);
  final linhas = (n / maximo).ceil();
  return (n / linhas).ceil();
}

/// Grade de escolha única do guia de estilo: quadros do mesmo tamanho, com ícone e nome.
class GradeOpcoes extends StatelessWidget {
  const GradeOpcoes({
    super.key,
    required this.opcoes,
    required this.selecionada,
    required this.aoEscolher,
    this.colunas = 5,
  });

  final List<String> opcoes;
  final String? selecionada;
  final ValueChanged<String> aoEscolher;
  final int colunas;

  @override
  Widget build(BuildContext context) => Grade(
    colunas: colunasEquilibradas(opcoes.length, colunas),
    filhos: [
      for (final o in opcoes)
        _QuadroOpcao(
          rotulo: rotuloRecurso(o),
          icone: iconeDoTipo(o),
          on: o == selecionada,
          aoTocar: () => aoEscolher(o),
        ),
    ],
  );
}

class _QuadroOpcao extends StatelessWidget {
  const _QuadroOpcao({required this.rotulo, required this.icone, required this.on, required this.aoTocar});

  final String rotulo;
  final IconData icone;
  final bool on;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final cor = on ? Cores.carmim : Cores.textoMedio;
    return Semantics(
      selected: on,
      button: true,
      label: rotulo,
      excludeSemantics: true,
      child: Material(
        color: on ? Cores.selecionado : Cores.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: .circular(10),
          side: BorderSide(color: on ? Cores.carmim : Cores.borda, width: on ? 1.5 : 1),
        ),
        child: InkWell(
          onTap: aoTocar,
          borderRadius: .circular(10),
          child: SizedBox(
            height: 68,
            child: Column(
              mainAxisAlignment: .center,
              children: [
                Icon(icone, size: 22, color: cor),
                const SizedBox(height: 4),
                Padding(
                  padding: const .symmetric(horizontal: 4),
                  // nome inteiro: diminui a letra em vez de cortar ("Lanceiros", "Cavalaria")
                  child: FittedBox(
                    fit: .scaleDown,
                    child: Text(
                      rotulo,
                      maxLines: 1,
                      style: TextStyle(fontSize: 12, fontWeight: on ? .w600 : .w500, color: cor),
                    ),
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

/// Ícone de um tipo de construção ou de tropa (só aparência).
IconData iconeDoTipo(String tipo) => switch (tipo) {
  'mina' => Icons.hardware,
  'mercado' => Icons.storefront,
  'fazenda' => Icons.agriculture,
  'casa' => Icons.home_outlined,
  'quartel' => Icons.shield_outlined,
  'infantaria' => Icons.person_outline,
  'lanceiros' => Icons.north,
  'arqueiros' => Icons.gps_fixed,
  'cavalaria' => Icons.directions_run,
  'cerco' => Icons.fort,
  'espioes' => Icons.visibility_outlined,
  _ => Icons.category_outlined,
};

/// A mensagem "Feito" da última ação confirmada, embaixo dos botões de ação (nada se não houver).
class UltimaAcao extends StatelessWidget {
  const UltimaAcao(this.texto, {super.key});

  final String? texto;

  @override
  Widget build(BuildContext context) => switch (texto) {
    null => const SizedBox.shrink(),
    final t => Padding(padding: const .only(top: 4), child: Mensagem(.feito, t)),
  };
}
