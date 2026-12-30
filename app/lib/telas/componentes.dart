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
    this.nota,
    this.texto = false,
    this.aoTocar,
  });

  final String rotulo;
  final String valor;
  final String? sufixo;
  final String? detalhe;
  final bool detalheNegativo;

  /// Uma linha a mais, em letra suave (ex.: o teto do armazém).
  final String? nota;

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
          // a setinha diz que o quadro abre o detalhe (sem texto de "toque aqui")
          Row(
            children: [
              Expanded(child: Text(rotulo, style: estiloRotulo)),
              if (aoTocar != null) const Icon(Icons.chevron_right, size: 16, color: Cores.textoSuave),
            ],
          ),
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
          if (nota case final n?)
            Text(
              n,
              style: estiloRotulo.copyWith(color: Cores.textoSuave, fontFeatures: const [FontFeature.tabularFigures()]),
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
              // centralizado, como os botões do protótipo (pedido do dono)
              child: Column(
                crossAxisAlignment: .center,
                mainAxisAlignment: .center,
                children: [
                  Text(
                    titulo,
                    textAlign: .center,
                    style: TextStyle(fontWeight: .w600, color: corTexto),
                  ),
                  if (detalhe case final d?) Text(d, textAlign: .center, style: _estiloDetalhe),
                  if (itens.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Wrap(
                      alignment: .center,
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

/// Caixa de alerta com borda dourada (o "Desgaste" do protótipo). [linhas] aparecem uma embaixo da outra.
class Aviso extends StatelessWidget {
  const Aviso({super.key, required this.titulo, this.texto = '', this.linhas = const []});

  final String titulo;
  final String texto;
  final List<String> linhas;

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
          if (texto.isNotEmpty) Text(texto, style: const TextStyle(fontSize: 13, color: Cores.textoMedio)),
          for (final l in linhas)
            Text(
              l,
              style: const TextStyle(fontSize: 14, color: Cores.texto, fontFeatures: [FontFeature.tabularFigures()]),
            ),
        ],
      ),
    );
  }
}

/// Linhas "rótulo … valor" sem caixa, para ir dentro de um cartão (relatório do espião, sabotagem).
class ListaLinhas extends StatelessWidget {
  const ListaLinhas(this.linhas, {super.key});

  final List<(String, String)> linhas;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: .stretch,
    children: [for (final (rotulo, valor) in linhas) LinhaValor(rotulo: rotulo, valor: valor)],
  );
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
    this.bloqueada = false,
  });

  final String titulo;
  final String detalhe;
  final bool selecionada;

  /// Opção que não pode ser escolhida agora (aparece apagada).
  final bool bloqueada;
  final VoidCallback? aoTocar;

  /// Texto curto à direita (ex.: custo).
  final String? direita;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selecionada,
      button: true,
      enabled: !bloqueada,
      child: Opacity(
        opacity: bloqueada ? 0.5 : 1,
        child: Material(
          color: selecionada ? Cores.selecionado : Cores.cartao,
          shape: RoundedRectangleBorder(
            borderRadius: .circular(8),
            side: BorderSide(color: selecionada ? Cores.carmim : Cores.borda),
          ),
          child: InkWell(
            onTap: bloqueada ? null : aoTocar,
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

/// Quadro direto do custo de uma ação (pedido do dono): "Custo" com o que se paga, um item por linha
/// ("1 turno", "226 ouro"), e "Ganha"/"Perde" com o que os turnos produzem. Números inteiros, para baixo.
class QuadroCusto extends StatelessWidget {
  const QuadroCusto({
    super.key,
    required this.custo,
    this.ganha = const [],
    this.perde = const [],
    this.resultado = const [],
    this.rodape = const [],
    this.tituloGanha = 'Ganha',
    this.tituloPerde = 'Perde',
  });

  /// Títulos dos grupos de ganho e perda (nas ações com turnos, "Os 3 turnos rendem").
  final String tituloGanha;
  final String tituloPerde;

  /// O que a ação paga, um item por linha.
  final List<String> custo;

  /// O que o império ganha com a ação (produção dos turnos, recompensa), um item por linha.
  final List<String> ganha;

  /// O que o império perde além do custo (produção negativa nos turnos).
  final List<String> perde;

  /// O que muda em cada recurso no fim (custo + produção dos turnos): texto e se é ganho (verde) ou perda.
  final List<(String, bool)> resultado;

  /// Linhas "rótulo … valor" embaixo (o que muda depois da ação).
  final List<Widget> rodape;

  Widget _grupo(String titulo, List<String> itens, Color? cor) => Padding(
    padding: const .only(bottom: 8),
    child: Column(
      crossAxisAlignment: .start,
      children: [
        Text(
          titulo,
          style: const TextStyle(fontSize: 13, fontWeight: .w700, color: Cores.textoMedio),
        ),
        const SizedBox(height: 2),
        for (final item in itens)
          Padding(
            padding: const .only(left: 4, top: 2),
            child: Text(
              '•  $item',
              style: TextStyle(fontSize: 15, color: cor, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Container(
    padding: const .fromLTRB(14, 12, 14, 4),
    decoration: BoxDecoration(
      color: Cores.cartao,
      border: Border.all(color: Cores.borda),
      borderRadius: .circular(10),
    ),
    child: Column(
      crossAxisAlignment: .stretch,
      children: [
        _grupo('Custo', custo.isEmpty ? const ['nada'] : custo, null),
        if (ganha.isNotEmpty) _grupo(tituloGanha, ganha, Cores.verde),
        if (perde.isNotEmpty) _grupo(tituloPerde, perde, Cores.falta),
        if (resultado.isNotEmpty)
          Padding(
            padding: const .only(bottom: 8),
            child: Column(
              crossAxisAlignment: .start,
              children: [
                const Text(
                  'Saldo',
                  style: TextStyle(fontSize: 13, fontWeight: .w700, color: Cores.textoMedio),
                ),
                const SizedBox(height: 2),
                for (final (item, ganho) in resultado)
                  Padding(
                    padding: const .only(left: 4, top: 2),
                    child: Text(
                      '•  $item',
                      style: TextStyle(
                        fontSize: 15,
                        color: ganho ? Cores.verde : Cores.falta,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (rodape.isNotEmpty) ...[const Divider(height: 8), ...rodape, const SizedBox(height: 8)],
      ],
    ),
  );
}

/// "1 turno", "5 turnos".
String textoTurnos(int n) => n == 1 ? '1 turno' : '${inteiro(n)} turnos';

/// "226 ouro", "5 ferro": um item por recurso maior que zero, arredondado para baixo.
List<String> itensRecursos(Map<String, double> valores) => [
  for (final r in const ['ouro', 'comida', 'pedra', 'ferro'])
    if ((valores[r] ?? 0).floor() > 0) '${qtd(valores[r]!)} ${rotulo(r)}',
];

/// Quadro de uma ação com turnos (pedido do dono, revisto): o que a ação custa (turnos e recursos), o que os turnos
/// gastos rendem enquanto isso e o saldo de cada recurso no fim. Antes só aparecia o saldo, e parecia que construir
/// não custava nada. Sem turnos, só o custo.
QuadroCusto quadroDaAcao({
  required Map<String, double> custo,
  Map<String, double> producao = const {},
  required int turnosGastos,
  List<Widget> rodape = const [],
  List<String> ganha = const [],
}) {
  const recursos = ['ouro', 'comida', 'pedra', 'ferro'];
  final rende = {for (final r in recursos) r: (producao[r] ?? 0).floor()};
  // no modo novo os turnos não produzem: o quadro é só o custo (turnos e recursos), sem "rendem" nem saldo repetido
  if (rende.values.every((v) => v == 0)) {
    // custo negativo é devolução (demolir): vai para "Devolve", não para "Custo"
    final devolve = {
      for (final MapEntry(:key, :value) in custo.entries)
        if (value < 0) key: -value,
    };
    final paga = {
      for (final MapEntry(:key, :value) in custo.entries)
        if (value > 0) key: value,
    };
    return QuadroCusto(
      custo: [if (turnosGastos > 0) textoTurnos(turnosGastos), ...itensRecursos(paga)],
      tituloGanha: devolve.isEmpty ? 'Ganha' : 'Devolve',
      ganha: [...ganha, ...itensRecursos(devolve)],
      rodape: rodape,
    );
  }
  final resultado = <(String, bool)>[
    for (final r in recursos)
      if (((producao[r] ?? 0) - (custo[r] ?? 0)).floor() case final v when v != 0)
        ('${variacaoQtd(v)} ${rotulo(r)}', v > 0),
  ];
  return QuadroCusto(
    custo: [textoTurnos(turnosGastos), ...itensRecursos(custo)],
    tituloGanha: turnosGastos == 1 ? '1 turno rende' : 'Os ${textoTurnos(turnosGastos)} rendem',
    ganha: [
      for (final r in recursos)
        if (rende[r]! > 0) '${variacaoQtd(rende[r]!)} ${rotulo(r)}',
    ],
    tituloPerde: turnosGastos == 1 ? '1 turno consome' : 'Os ${textoTurnos(turnosGastos)} consomem',
    perde: [
      for (final r in recursos)
        if (rende[r]! < 0) '${variacaoQtd(rende[r]!)} ${rotulo(r)}',
    ],
    resultado: resultado,
    rodape: rodape,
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
