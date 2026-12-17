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
  });

  final String rotulo;
  final String valor;
  final String? sufixo;
  final String? detalhe;
  final bool detalheNegativo;

  /// Valor é uma palavra (ex.: terreno), não um número.
  final bool texto;

  @override
  Widget build(BuildContext context) {
    return Container(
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
