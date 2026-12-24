/// Peças visuais do protótipo usadas em mais de uma aba.
library;

import 'package:material_ui/material_ui.dart';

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

/// Botão de ação do protótipo: título e uma linha de custo/contexto.
/// Sem [aoTocar], aparece apagado (ação ainda não existe).
class BotaoAcao extends StatelessWidget {
  const BotaoAcao({super.key, required this.titulo, required this.detalhe, this.aoTocar, this.destaque = false});

  final String titulo;
  final String detalhe;
  final VoidCallback? aoTocar;
  final bool destaque;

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
                  Text(
                    detalhe,
                    style: TextStyle(
                      fontSize: 11,
                      color: destaque ? Colors.white.withValues(alpha: 0.85) : Cores.textoSuave,
                    ),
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
    child: Text(texto, style: estiloTitulo),
  );
}
