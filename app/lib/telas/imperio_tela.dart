import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'jogo_tela.dart';
import 'painel_acao.dart';

/// Aba Império do protótipo: recursos, indicadores, ações e construções.
/// Todos os números vêm do servidor; o app só os exibe.
class ImperioPainel extends StatefulWidget {
  const ImperioPainel({
    super.key,
    required this.estado,
    required this.api,
    required this.recarregar,
    required this.abrirAba,
  });

  final EstadoImperio estado;
  final JogoApi api;
  final VoidCallback recarregar;
  final ValueChanged<Aba> abrirAba;

  @override
  State<ImperioPainel> createState() => _ImperioPainelState();
}

class _ImperioPainelState extends State<ImperioPainel> {
  /// Linha abaixo das ações com o resultado da última ação, como no protótipo.
  String _ultimaAcao = 'Escolha uma ação: o custo aparece antes de confirmar.';

  Future<void> _abrirAcao(TipoAcao tipo) async {
    final resumo = await mostrarPainelAcao(
      context,
      api: widget.api,
      tipo: tipo,
      tiposConstrucao: widget.estado.tiposConstrucao,
    );
    if (resumo == null || !mounted) return;
    setState(() => _ultimaAcao = resumo);
    widget.recarregar();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.estado;
    final comidaPorTurno = e.producaoPorTurno['comida'] ?? 0;
    final protegido = e.protegidoAte.isAfter(DateTime.now());
    return RefreshIndicator(
      onRefresh: () async => widget.recarregar(),
      child: ListView(
        padding: const .fromLTRB(20, 16, 20, 24),
        children: [
          _Grade(
            colunas: 3,
            filhos: [
              for (final r in recursos)
                _Indicador(
                  rotulo: rotuloRecurso(r),
                  valor: inteiro(e.recursos[r] ?? 0),
                  detalhe: '${variacao(e.producaoPorTurno[r] ?? 0)}/turno',
                  detalheNegativo: (e.producaoPorTurno[r] ?? 0) < 0,
                ),
              _Indicador(
                rotulo: 'População',
                valor: inteiro(e.populacao),
                detalhe: 'máx. ${inteiro(e.capacidadePopulacao)}',
              ),
              _Indicador(rotulo: 'Moral', valor: inteiro(e.moral), sufixo: '/${inteiro(e.moralMaximo)}'),
            ],
          ),
          const SizedBox(height: 8),
          _Grade(
            colunas: 3,
            filhos: [
              _Indicador(rotulo: 'Prestígio', valor: inteiro(e.prestigio)),
              _Indicador(rotulo: 'Riqueza/turno', valor: inteiro(e.riquezaPorTurno)),
              _Indicador(rotulo: 'Terreno', valor: rotulo(e.terreno), texto: true),
            ],
          ),
          if (comidaPorTurno < 0 || protegido) ...[
            const SizedBox(height: 16),
            _Aviso(
              titulo: comidaPorTurno < 0 ? 'Fome à vista' : 'Proteção de novato',
              texto: [
                if (comidaPorTurno < 0)
                  'A comida cai ${decimal(-comidaPorTurno)} por turno. Sem comida, a população '
                      'encolhe e a moral cai. Construa fazendas.',
                if (protegido) 'Ninguém pode atacar você até ${dataHora(e.protegidoAte)}.',
              ].join(' '),
            ),
          ],
          const SizedBox(height: 16),
          const Text('Ações', style: estiloTitulo),
          const SizedBox(height: 8),
          _Grade(
            colunas: 2,
            filhos: [
              _BotaoAcao(
                titulo: 'Governar',
                detalhe: 'gasta turnos e só produz',
                destaque: true,
                aoTocar: () => _abrirAcao(.governar),
              ),
              _BotaoAcao(
                titulo: 'Explorar',
                detalhe:
                    '${inteiro(e.custoExplorar['turnos'] ?? 0)} turnos · '
                    '${inteiro((e.custoExplorar['ouro'] ?? 0).ceil())} ouro',
                aoTocar: () => _abrirAcao(.explorar),
              ),
              _BotaoAcao(
                titulo: 'Construir',
                detalhe: '${inteiro(e.provinciasLivres)} províncias livres',
                aoTocar: () => _abrirAcao(.construir),
              ),
              _BotaoAcao(
                titulo: 'Exército',
                detalhe: e.tropas.isEmpty ? 'em breve' : '${inteiro(_soma(e.tropas))} soldados',
                aoTocar: () => widget.abrirAba(.exercito),
              ),
              _BotaoAcao(titulo: 'Atacar', detalhe: 'em breve', aoTocar: () => widget.abrirAba(.atacar)),
              const _BotaoAcao(titulo: 'Reforçar muralha', detalhe: 'em breve'),
            ],
          ),
          const SizedBox(height: 8),
          Text(_ultimaAcao, style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
          const SizedBox(height: 16),
          const Text('Construções', style: estiloTitulo),
          const SizedBox(height: 8),
          _Grade(
            colunas: 3,
            filhos: [
              for (final t in e.tiposConstrucao)
                _Indicador(rotulo: rotuloRecurso(t), valor: inteiro(e.construcoes[t] ?? 0)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Cada construção: ${inteiro((e.custoConstruir['ouro'] ?? 0).ceil())} ouro, '
            '${inteiro((e.custoConstruir['pedra'] ?? 0).ceil())} pedra, '
            '${inteiro(e.custoConstruir['turnos'] ?? 0)} turno(s).',
            style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
          ),
        ],
      ),
    );
  }

  static num _soma(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);
}

/// Grade de cartões de mesma largura, como os `grid-template-columns` do protótipo.
class _Grade extends StatelessWidget {
  const _Grade({required this.colunas, required this.filhos});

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
class _Indicador extends StatelessWidget {
  const _Indicador({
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
class _BotaoAcao extends StatelessWidget {
  const _BotaoAcao({required this.titulo, required this.detalhe, this.aoTocar, this.destaque = false});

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
class _Aviso extends StatelessWidget {
  const _Aviso({required this.titulo, required this.texto});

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
