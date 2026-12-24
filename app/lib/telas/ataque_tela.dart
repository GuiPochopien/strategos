import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'folhas_combate.dart';
import 'relatorio_tela.dart';
import 'guia.dart';

/// Tipos de ataque do protótipo. O cerco ainda não existe nas regras (decisão 14).
const _tiposAtaque = [
  ('invasao', 'toma províncias do alvo; parte das construções delas é destruída e o resto passa a você.'),
  ('saque', 'leva parte do ouro, da comida, da pedra e do ferro do alvo.'),
];

/// Montagem do ataque (protótipo "Atacar"): tipo, quantas tropas de cada tipo enviar e
/// formação. O custo vem da prévia do servidor; a força do alvo não aparece antes da batalha.
class AtaqueTela extends StatefulWidget {
  const AtaqueTela({
    super.key,
    required this.api,
    required this.estado,
    required this.alvo,
    required this.relatorio,
    required this.aoMudar,
  });

  final JogoApi api;
  final EstadoImperio estado;
  final Alvo alvo;

  /// Última espionagem válida do alvo, se houver.
  final (DateTime, RelatorioEspionagem)? relatorio;
  final VoidCallback aoMudar;

  @override
  State<AtaqueTela> createState() => _AtaqueTelaState();
}

class _AtaqueTelaState extends State<AtaqueTela> {
  String _tipo = _tiposAtaque.first.$1;
  String? _formacao;

  /// Tipos de soldado que o jogador tem (os espiões não lutam).
  late final List<String> _tropasDisponiveis = [
    for (final t in widget.estado.militar.tiposTropa)
      if (t != 'espioes' && (widget.estado.tropas[t] ?? 0) > 0) t,
  ];

  /// Começa mandando todas as tropas; o jogador tira o que quiser deixar em casa.
  late final Map<String, TextEditingController> _quantidades = {
    for (final t in _tropasDisponiveis) t: TextEditingController(text: '${widget.estado.tropas[t]}'),
  };

  (Atacar, ResultadoCombate)? _previa;
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    for (final c in _quantidades.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, int> get _tropas => {
    for (final MapEntry(:key, :value) in _quantidades.entries) key: int.tryParse(value.text) ?? 0,
  };

  int get _totalEnviado => _tropas.values.fold(0, (a, b) => a + b);

  Atacar get _pedido => Atacar(alvo: widget.alvo.id, tipo: _tipo, tropas: _tropas, formacao: _formacao);

  void _mudou(VoidCallback f) => setState(() {
    f();
    _previa = null;
    _erro = null;
  });

  Future<void> _executar(Future<void> Function() f) async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await f();
    } on ErroJogo catch (e) {
      _erro = e.mensagem;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _verCusto() => _executar(() async {
    final pedido = _pedido;
    _previa = (pedido, await widget.api.previaCombate(pedido));
  });

  Future<void> _confirmar(Atacar pedido) => _executar(() async {
    final r = await widget.api.acaoCombate(pedido);
    if (!mounted) return;
    switch (r) {
      case CombateAceito(batalha: final relatorio?, :final voltaEm):
        widget.aoMudar();
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => RelatorioTela(
              relatorio: relatorio,
              ataque: true,
              oponente: widget.alvo.nome,
              em: DateTime.now(),
              voltaEm: voltaEm,
            ),
          ),
        );
      case CombateAceito():
        widget.aoMudar();
        Navigator.of(context).pop();
      case CombateRecusado(:final mensagem):
        _previa = null;
        _erro = mensagem;
    }
  });

  @override
  Widget build(BuildContext context) {
    final guia = GuiaControlador.of(context);
    final guiado = guia != null && guia.guiaAtacar && widget.alvo.treino;
    final tiposEnviados = _tropas.values.where((n) => n > 0).length;
    // "montar composição" pede mais de um tipo de tropa no mesmo ataque
    final faltaComposicao = guiado && guia.guiaComposicao && tiposEnviados < 2;
    final a = widget.alvo;
    final c = widget.estado.combate;
    final relatorio = widget.relatorio;
    return Scaffold(
      appBar: AppBar(title: Text('Atacar ${a.nome}')),
      body: ListView(
        // monta a tela inteira, também o que está fora dela: o guia do tutorial precisa achar o botão do passo
        scrollCacheExtent: telaInteira,
        padding: const .fromLTRB(20, 16, 20, 24),
        children: [
          Container(
            padding: const .all(12),
            decoration: BoxDecoration(
              color: Cores.cartao,
              border: Border.all(color: Cores.borda),
              borderRadius: .circular(8),
            ),
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Relatório do espião', style: TextStyle(fontWeight: .w600, fontSize: 13)),
                    ),
                    Text(
                      relatorio == null ? 'nenhum válido' : '${haQuanto(relatorio.$1, DateTime.now())} · válido',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: .w600,
                        color: relatorio == null ? Cores.textoSuave : Cores.verde,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  relatorio == null
                      ? '${civilizacaoExibida(a.civilizacao)} · ${inteiro(a.provincias)} províncias. Espione antes para saber o que enfrenta.'
                      : descreverEspionagem(relatorio.$2),
                  style: const TextStyle(fontSize: 13, color: Cores.textoMedio),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const TituloSecao('Tipo de ataque'),
          Grade(
            colunas: 3,
            filhos: [
              for (final (id, _) in _tiposAtaque)
                _BotaoTipo(nome: nomeTipoAtaque(id), escolhido: id == _tipo, aoTocar: () => _mudou(() => _tipo = id)),
              const _BotaoTipo(nome: 'Cerco', escolhido: false, detalhe: 'em breve'),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Se vencer: ${_tiposAtaque.firstWhere((t) => t.$1 == _tipo).$2}',
            style: const TextStyle(fontSize: 13, color: Cores.textoMedio),
          ),
          const SizedBox(height: 16),
          if (faltaComposicao) ...[
            Mensagem(
              .atencao,
              _tropasDisponiveis.length < 2
                  ? 'Atenção: este passo pede dois tipos de tropa no mesmo ataque. Treine outro tipo na aba Exército.'
                  : 'Atenção: mande pelo menos dois tipos de tropa juntos.',
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              const Expanded(child: TituloSecao('Tropas')),
              TextButton(
                onPressed: () => _mudou(() {
                  for (final t in _tropasDisponiveis) {
                    _quantidades[t]!.text = '${widget.estado.tropas[t]}';
                  }
                }),
                child: const Text('Mandar todas'),
              ),
            ],
          ),
          if (_tropasDisponiveis.isEmpty)
            const Text('Você não tem soldados. Treine tropas na aba Exército.')
          else
            for (final t in _tropasDisponiveis) ...[
              _LinhaQuantidade(
                tipo: t,
                disponivel: widget.estado.tropas[t] ?? 0,
                controlador: _quantidades[t]!,
                aoMudar: () => _mudou(() {}),
              ),
              const SizedBox(height: 8),
            ],
          Text(
            'O resto fica em casa e defende o império.',
            style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
          ),
          const SizedBox(height: 16),
          const TituloSecao('Formação'),
          for (final (id, detalhe, custo) in [
            (null, 'sem efeito', null),
            for (final f in c.formacoesAtaque)
              (
                f.id,
                descreverEfeitos(f.efeitos) + (f.civilizacao != null ? ' · exclusiva' : ''),
                f.custoOuroPorSoldado > 0 ? '${numeroCurto(f.custoOuroPorSoldado)} ouro/soldado' : null,
              ),
          ]) ...[
            OpcaoEscolha(
              titulo: nomeFormacao(id),
              detalhe: detalhe,
              direita: custo,
              selecionada: id == _formacao,
              aoTocar: () => _mudou(() => _formacao = id),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          if (_previa case (final pedido, final resultado))
            switch (resultado) {
              CombateAceito() => Column(
                crossAxisAlignment: .stretch,
                children: [
                  if (resultado.forcaAtaqueEstimada case final forca?) ...[
                    _Comparacao(forcaAtaque: forca, relatorio: widget.relatorio?.$2),
                    const SizedBox(height: 8),
                  ],
                  CaixaLinhas(linhas: linhasPrevia(resultado)),
                  if (resultado.minutosRetorno case final m? when m > 0) ...[
                    const SizedBox(height: 8),
                    Mensagem(
                      .atencao,
                      'Atenção: as tropas voltam em ${minutos(m)}, com o que conquistarem. '
                      'Até lá, não defendem o império.',
                    ),
                  ],
                  if (resultado.encerraProtecao) ...[
                    const SizedBox(height: 8),
                    const Aviso(
                      titulo: 'Fim da proteção',
                      texto: 'Atacar agora encerra a sua proteção de iniciante: você também passa a poder ser atacado.',
                    ),
                  ],
                  const SizedBox(height: 12),
                  AlvoGuia(
                    ativo: guiado && !faltaComposicao,
                    balaoNoTopo: true,
                    texto: 'Tudo pronto: toque para atacar.',
                    child: FilledButton(
                      onPressed: _ocupado ? null : () => _confirmar(pedido),
                      child: Text('Atacar com ${inteiro(pedido.tropas.values.fold(0, (a, b) => a + b))}'),
                    ),
                  ),
                ],
              ),
              CombateRecusado(:final mensagem) => Mensagem(.falta, 'Não dá: $mensagem.'),
            }
          else
            AlvoGuia(
              ativo: guiado && !faltaComposicao && _totalEnviado > 0,
              balaoNoTopo: true,
              texto: 'Todas as tropas já vão no ataque. Toque para ver o custo antes de confirmar.',
              child: OutlinedButton(
                onPressed: _totalEnviado > 0 && !_ocupado ? _verCusto : null,
                child: Text('${inteiro(_totalEnviado)} soldados · ${c.turnosAtaque} turnos · ver custo'),
              ),
            ),
          if (_erro case final e?) Padding(padding: const .only(top: 8), child: Mensagem(.falta, e)),
        ],
      ),
    );
  }
}

/// Força estimada do próprio ataque (do servidor) ao lado da defesa estimada pelo espião,
/// como a "Chance estimada" do protótipo: uma faixa, porque o relatório tem margem de erro.
class _Comparacao extends StatelessWidget {
  const _Comparacao({required this.forcaAtaque, required this.relatorio});

  final double forcaAtaque;

  /// Relatório válido do espião; sem ele não há com o que comparar.
  final RelatorioEspionagem? relatorio;

  @override
  Widget build(BuildContext context) {
    final defesa = relatorio?.forcaDefesaEstimada;
    final margem = relatorio?.margemErro ?? 0;
    // A defesa real fica entre defesa/(1+m) e defesa/(1−m); a razão ataque/defesa, entre estes dois.
    final faixa = defesa == null || defesa <= 0
        ? null
        : (forcaAtaque * (1 - margem) / defesa, forcaAtaque * (1 + margem) / defesa);
    final (texto, cor) = switch (faixa) {
      null => ('sem relatório do espião', Cores.textoSuave),
      (final a, _) when a > 1 => ('vantagem sua', Cores.verde),
      (_, final b) when b < 1 => ('vantagem dele', Cores.carmim),
      _ => ('incerto', Cores.ouroVelho),
    };
    return Container(
      padding: const .all(12),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Row(
            crossAxisAlignment: .baseline,
            textBaseline: .alphabetic,
            children: [
              const Expanded(
                child: Text('Força do seu ataque', style: TextStyle(fontWeight: .w600)),
              ),
              Text(inteiro(forcaAtaque.round()), style: estiloNumero.copyWith(fontSize: 22, color: Cores.carmim)),
            ],
          ),
          if (faixa case (final a, final b)) ...[
            const SizedBox(height: 6),
            CaixaLinhas(
              linhas: [
                ('Defesa estimada pelo espião', '${inteiro(defesa!.round())} (±${percentual(margem)})'),
                ('Ataque ÷ defesa', '${decimal(a, casas: 2)} a ${decimal(b, casas: 2)}'),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'O ataque vence acima de 1: $texto.',
              style: TextStyle(fontSize: 13, fontWeight: .w600, color: cor),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            faixa == null
                ? 'Espione o alvo para comparar com a defesa dele. Sem espionagem recente, o ataque vai às cegas.'
                : 'Estimativa: o espião mediu a defesa contra o seu exército daquela hora, e a sorte de cada '
                      'tipo de tropa só é sorteada na batalha.',
            style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
          ),
        ],
      ),
    );
  }
}

class _BotaoTipo extends StatelessWidget {
  const _BotaoTipo({required this.nome, required this.escolhido, this.aoTocar, this.detalhe});

  final String nome;
  final bool escolhido;
  final VoidCallback? aoTocar;
  final String? detalhe;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: aoTocar == null ? 0.55 : 1,
      child: Material(
        color: escolhido ? Cores.carmim : Cores.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: .circular(8),
          side: BorderSide(color: escolhido ? Cores.carmim : Cores.borda),
        ),
        child: InkWell(
          onTap: aoTocar,
          borderRadius: .circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Column(
              mainAxisAlignment: .center,
              children: [
                Text(
                  nome,
                  style: TextStyle(fontWeight: .w600, fontSize: 13, color: escolhido ? Colors.white : Cores.texto),
                ),
                if (detalhe case final d?) Text(d, style: const TextStyle(fontSize: 11, color: Cores.textoSuave)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Uma linha de tropa: nome, quantos há e quantos mandar.
class _LinhaQuantidade extends StatelessWidget {
  const _LinhaQuantidade({
    required this.tipo,
    required this.disponivel,
    required this.controlador,
    required this.aoMudar,
  });

  final String tipo;
  final int disponivel;
  final TextEditingController controlador;
  final VoidCallback aoMudar;

  void _definir(int n) {
    controlador.text = '${n.clamp(0, disponivel)}';
    aoMudar();
  }

  @override
  Widget build(BuildContext context) {
    final atual = int.tryParse(controlador.text) ?? 0;
    return Container(
      padding: const .only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: Cores.cartao,
        border: Border.all(color: atual > disponivel ? corErro(context) : Cores.borda),
        borderRadius: .circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(rotuloRecurso(tipo), style: const TextStyle(fontWeight: .w600)),
                Text('de ${inteiro(disponivel)}', style: estiloRotulo),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Menos 10',
            onPressed: atual > 0 ? () => _definir(atual - 10) : null,
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 64,
            child: TextField(
              key: Key('tropa_$tipo'),
              controller: controlador,
              textAlign: .center,
              keyboardType: .number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: estiloNumero,
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
              ),
              onChanged: (_) => aoMudar(),
            ),
          ),
          IconButton(
            tooltip: 'Mais 10',
            onPressed: atual < disponivel ? () => _definir(atual + 10) : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}
