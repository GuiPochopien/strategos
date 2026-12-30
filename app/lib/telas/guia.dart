import 'package:material_ui/material_ui.dart';

import '../modelos.dart';
import '../tema.dart';
import 'painel_acao.dart';
import 'tutorial_cartao.dart';
import 'tutorial_conclusao.dart';
import 'velho_general.dart';

/// Guia do tutorial, como nos jogos de hoje: a tela escurece, só o botão do próximo passo fica aceso
/// (com contorno dourado) e um balão diz o que fazer e o que o passo dá. Cada tela decide o que destacar a partir do passo guiado; o
/// controlador só sabe qual é o passo (vem do servidor, no estado) e se o jogador ocultou o guia.
class GuiaControlador extends ChangeNotifier {
  Tutorial? _tutorial;
  bool _oculto = false;

  /// Atualiza com o tutorial do último estado lido do servidor.
  void atualizar(Tutorial t) {
    _tutorial = t;
    notifyListeners();
  }

  bool get oculto => _oculto;

  /// Pula o tutorial (a tela do jogo registra; o botão fica na pílula do guia).
  VoidCallback? aoPular;

  /// O tutorial do último estado lido.
  Tutorial? get tutorial => _tutorial;

  /// "Passo 3 de 9": a posição do passo atual (1 a N) e o total.
  (int, int)? get numeroPasso {
    final t = _tutorial;
    final a = t?.atual;
    if (t == null || a == null) return null;
    return (t.passos.indexOf(a) + 1, t.passos.length);
  }

  set oculto(bool v) {
    if (v == _oculto) return;
    _oculto = v;
    notifyListeners();
  }

  /// O tutorial ainda tem algo a fazer (mesmo com o guia oculto).
  bool get emAndamento => _tutorial != null && _tutorial!.passos.isNotEmpty && !_tutorial!.concluido;

  /// O guia (tela escurecida) faz parte do tutorial obrigatório; sem ele, fica só o cartão no Império.
  bool get _ligado => !_oculto && emAndamento && _tutorial!.obrigatorio;

  /// Há uma recompensa a receber: o guia leva até ela antes do próximo passo.
  bool get aReceber => _ligado && _tutorial!.aReceber;

  /// O requisito do passo que o guia está mostrando (null sem passo, guia oculto ou recompensa a receber).
  RequisitoTutorial? get requisito => _ligado && !aReceber ? _tutorial!.atual?.requisito : null;

  /// Aba onde o jogador precisa estar agora.
  Aba? get abaGuiada => aReceber ? Aba.imperio : (requisito == null ? null : abaDoRequisito(requisito!));

  /// O passo guiado é feito por esta ação em lote.
  bool guiaAcao(TipoAcao tipo) => switch ((requisito, tipo)) {
    (RequisitoConstruir(), TipoAcao.construir) => true,
    (RequisitoGovernarLote(), TipoAcao.governar) => true,
    (RequisitoSimples(tipo: 'explorar'), TipoAcao.explorar) => true,
    (RequisitoSimples(tipo: 'treinar'), TipoAcao.treinar) => true,
    _ => false,
  };

  String? get _tipoSimples => switch (requisito) {
    RequisitoSimples(:final tipo) => tipo,
    _ => null,
  };

  /// O passo guiado é espionar ou atacar um império de treino, ou escolher a formação de defesa.
  bool get guiaEspionar => _tipoSimples == 'espionar_treino';
  bool get guiaAtacar => _tipoSimples == 'composicao' || _tipoSimples == 'atacar_treino';
  bool get guiaComposicao => _tipoSimples == 'composicao';
  bool get guiaFormacao => _tipoSimples == 'formacao_defesa';

  /// O passo guiado é feito com este pedido de combate (para destacar o Confirmar da folha).
  bool guiaPedido(PedidoCombate p) => switch (p) {
    Espionar() => guiaEspionar,
    EscolherDefesa() => guiaFormacao,
    SalvarPredefinicao(defesa: true, predefinicao: _?) => guiaFormacao,
    _ => false,
  };

  /// Tutorial obrigatório: a ação vale agora? Se não, avisa o jogador, traz o guia de volta (se estava
  /// oculto) e devolve false. Só evita abrir uma folha à toa: quem recusa de verdade é o servidor.
  bool liberado(BuildContext context, String acao, {String? tipo}) {
    final t = _tutorial;
    if (t == null || t.permite(acao, tipo: tipo)) return true;
    if (_oculto) {
      _oculto = false;
      notifyListeners();
    }
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            t.aReceber
                ? 'Receba a recompensa do passo do tutorial (no Império) para seguir, ou pule o tutorial.'
                : 'Primeiro o passo do tutorial (siga o guia), ou pule o tutorial.',
          ),
        ),
      );
    return false;
  }

  /// Antes, [liberado] sem precisar de um guia por perto. O tutorial saiu do app (decisão 45): nenhuma folha é
  /// barrada nem avisada aqui. Num round antigo com o tutorial obrigatório, quem recusa é o servidor, e o cartão do
  /// Império oferece pular.
  static bool permite(BuildContext context, String acao, {String? tipo}) => true;

  static GuiaControlador? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GuiaHerdado>()?.notifier;
}

/// Abas da barra inferior, na ordem do protótipo.
enum Aba {
  imperio('Império'),
  exercito('Exército'),
  atacar('Atacar'),
  alianca('Aliança'),
  ranking('Ranking');

  const Aba(this.rotulo);

  final String rotulo;
}

Aba abaDoRequisito(RequisitoTutorial r) => switch (r) {
  RequisitoConstruir() || RequisitoGovernarLote() => Aba.imperio,
  RequisitoSimples(tipo: 'explorar') => Aba.imperio,
  RequisitoSimples(tipo: 'treinar' || 'formacao_defesa') => Aba.exercito,
  RequisitoSimples() => Aba.atacar,
};

/// Põe o guia ao alcance de todas as telas, inclusive folhas e páginas abertas por cima
/// (fica acima do Navigator, no `builder` do MaterialApp).
class GuiaEscopo extends StatefulWidget {
  const GuiaEscopo({super.key, required this.child});

  final Widget child;

  @override
  State<GuiaEscopo> createState() => _GuiaEscopoState();
}

class _GuiaEscopoState extends State<GuiaEscopo> {
  final _controlador = GuiaControlador();

  @override
  void dispose() {
    _controlador.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _GuiaHerdado(notifier: _controlador, child: widget.child);
}

class _GuiaHerdado extends InheritedNotifier<GuiaControlador> {
  const _GuiaHerdado({required super.notifier, required super.child});
}

/// Destaca [child] quando [ativo]: contorno dourado que pulsa algumas vezes e um balão com [texto].
/// Só aparece na tela de cima (uma folha aberta esconde os destaques da tela de baixo) e com o guia ligado.
class AlvoGuia extends StatefulWidget {
  const AlvoGuia({
    super.key,
    required this.ativo,
    required this.texto,
    required this.child,
    this.raio = 8,
    this.balaoNoTopo = false,
  });

  final bool ativo;
  final String texto;

  /// O balão fica no alto da tela, longe do alvo (numa folha, para não cobrir o custo).
  final bool balaoNoTopo;
  final Widget child;
  final double raio;

  @override
  State<AlvoGuia> createState() => _AlvoGuiaState();
}

class _AlvoGuiaState extends State<AlvoGuia> with SingleTickerProviderStateMixin {
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  late final _pulso = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  bool _mostrando = false;

  @override
  void dispose() {
    _pulso.dispose();
    super.dispose();
  }

  void _atualizar(bool mostrar) {
    if (mostrar == _mostrando) return;
    _mostrando = mostrar;
    // O Overlay não pode mudar durante o build: o balão entra (ou sai) depois do quadro.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _mostrando != mostrar) return;
      if (!mostrar) {
        _portal.hide();
        _pulso.reset();
        return;
      }
      _portal.show();
      // pulsa algumas vezes e para (um pulso sem fim prenderia os testes e cansa a vista)
      _pulso.repeat(reverse: true, count: 4);
      Scrollable.ensureVisible(context, alignment: 0.4, duration: const Duration(milliseconds: 300));
    });
  }

  /// Onde o balão cabe: abaixo do alvo, ou acima se o alvo estiver na metade de baixo da tela;
  /// alinhado à esquerda, ao centro ou à direita conforme o lado da tela.
  (Alignment alvo, Alignment balao, Offset desvio) _posicao() {
    final caixa = context.findRenderObject();
    final tela = MediaQuery.sizeOf(context);
    if (caixa is! RenderBox || !caixa.hasSize) {
      return (Alignment.bottomCenter, Alignment.topCenter, const Offset(0, 3));
    }
    final centro = caixa.localToGlobal(caixa.size.center(Offset.zero));
    final acima = centro.dy > tela.height * 0.55;
    final x = centro.dx < tela.width / 3 ? -1.0 : (centro.dx > tela.width * 2 / 3 ? 1.0 : 0.0);
    return (Alignment(x, acima ? -1 : 1), Alignment(x, acima ? 1 : -1), Offset(0, acima ? -3 : 3));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // o buraco da máscara segue o alvo quando a lista rola
    final rolagem = Scrollable.maybeOf(context)?.position;
    if (rolagem != _rolagem) {
      _rolagem?.removeListener(_rolou);
      _rolagem = rolagem?..addListener(_rolou);
    }
  }

  ScrollPosition? _rolagem;

  void _rolou() {
    if (_mostrando && mounted) setState(() {});
  }

  @override
  void deactivate() {
    _rolagem?.removeListener(_rolou);
    _rolagem = null;
    super.deactivate();
  }

  RenderBox? _caixa() => switch (context.findRenderObject()) {
    final RenderBox c when c.attached && c.hasSize => c,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final guia = GuiaControlador.of(context);
    final rotaDeCima = ModalRoute.of(context)?.isCurrent ?? true;
    final mostrar = widget.ativo && guia != null && !guia.oculto && rotaDeCima;
    _atualizar(mostrar);
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (_) {
          final (alvo, balao, desvio) = _posicao();
          final tamanho = _caixa()?.size ?? Size.zero;
          final numero = guia?.numeroPasso;
          final obrigatorio = guia?.tutorial?.obrigatorio ?? false;
          return Positioned.fill(
            child: Stack(
              children: [
                // fora do alvo, nenhum toque passa
                Positioned.fill(
                  child: _Bloqueio(alvo: _caixa, folga: _folga),
                ),
                // a sombra, com um buraco no alvo (segue o alvo como o balão)
                Positioned(
                  left: 0,
                  top: 0,
                  width: tamanho.width,
                  height: tamanho.height,
                  child: CompositedTransformFollower(
                    link: _link,
                    showWhenUnlinked: false,
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _Mascara(raio: widget.raio + _folga, folga: _folga),
                      ),
                    ),
                  ),
                ),
                if (widget.balaoNoTopo)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: .fromLTRB(16, numero == null ? 16 : 64, 16, 0),
                        child: _Balao(
                          titulo: _tituloBalao(guia),
                          frase: _fraseBalao(guia),
                          texto: widget.texto,
                          recompensa: _recompensaBalao(guia),
                          setaEmCima: null,
                          setaX: 0,
                          ocultar: obrigatorio ? null : () => guia?.oculto = true,
                        ),
                      ),
                    ),
                  )
                else
                  Positioned(
                    width: 280,
                    child: CompositedTransformFollower(
                      link: _link,
                      showWhenUnlinked: false,
                      targetAnchor: alvo,
                      followerAnchor: balao,
                      offset: desvio * 4,
                      child: _Balao(
                        titulo: _tituloBalao(guia),
                        frase: _fraseBalao(guia),
                        texto: widget.texto,
                        recompensa: _recompensaBalao(guia),
                        setaEmCima: balao.y < 0,
                        setaX: balao.x,
                        ocultar: obrigatorio ? null : () => guia?.oculto = true,
                      ),
                    ),
                  ),
                if (numero != null)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      bottom: false,
                      child: Center(
                        child: _Pilula(passo: numero.$1, total: numero.$2, pular: guia?.aoPular),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
        child: AnimatedBuilder(
          animation: _pulso,
          builder: (context, child) => Container(
            foregroundDecoration: mostrar
                ? BoxDecoration(
                    borderRadius: .circular(widget.raio),
                    border: Border.all(
                      color: Color.lerp(Cores.ouroVelho, Cores.carmim, _pulso.value)!,
                      width: 2.5 + _pulso.value,
                    ),
                  )
                : null,
            child: child,
          ),
          child: widget.child,
        ),
      ),
    );
  }

  /// Espaço aceso em volta do alvo.
  static const _folga = 6.0;

  static String? _tituloBalao(GuiaControlador? guia) {
    if (guia == null) return null;
    if (guia.aReceber) return 'Recompensa do passo';
    return switch (guia.requisito) {
      final r? => instrucaoPasso(r).$1,
      null => null,
    };
  }

  static String? _fraseBalao(GuiaControlador? guia) => switch (guia?.tutorial?.atual) {
    final passo? => fraseDoGeneral(passo.passo),
    null => null,
  };

  static List<(String, int)> _recompensaBalao(GuiaControlador? guia) {
    final passo = guia?.tutorial?.atual;
    return passo == null ? const [] : linhasRecompensa(passo.recompensa);
  }
}

/// Recebe todos os toques fora do alvo (assim só o alvo responde). Confere a posição do alvo na hora
/// do toque, então vale mesmo com a folha subindo ou a lista rolando.
class _Bloqueio extends LeafRenderObjectWidget {
  const _Bloqueio({required this.alvo, required this.folga});

  final RenderBox? Function() alvo;
  final double folga;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBloqueio(alvo, folga);

  @override
  void updateRenderObject(BuildContext context, _RenderBloqueio renderObject) => renderObject
    ..alvo = alvo
    ..folga = folga;
}

class _RenderBloqueio extends RenderBox {
  _RenderBloqueio(this.alvo, this.folga);

  RenderBox? Function() alvo;
  double folga;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTestSelf(Offset position) {
    final a = alvo();
    if (a == null) return true;
    final buraco = (a.localToGlobal(Offset.zero) & a.size).inflate(folga);
    return !buraco.contains(localToGlobal(position));
  }
}

/// A sombra da tela, pintada em volta do alvo (o tamanho deste quadro é o do alvo).
class _Mascara extends CustomPainter {
  const _Mascara({required this.raio, required this.folga});

  final double raio;
  final double folga;

  @override
  void paint(Canvas canvas, Size size) {
    final buraco = RRect.fromRectAndRadius((Offset.zero & size).inflate(folga), .circular(raio));
    final sombra = Path()
      ..fillType = .evenOdd
      ..addRect(const Rect.fromLTRB(-5000, -5000, 5000, 5000))
      ..addRRect(buraco);
    canvas.drawPath(sombra, Paint()..color = const Color(0xB8140F0A));
  }

  @override
  bool shouldRepaint(_Mascara antiga) => antiga.raio != raio || antiga.folga != folga;
}

/// "TUTORIAL · PASSO 3 DE 9" e o botão de pular, no alto da tela escurecida.
class _Pilula extends StatelessWidget {
  const _Pilula({required this.passo, required this.total, required this.pular});

  final int passo;
  final int total;
  final VoidCallback? pular;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .only(top: 10),
    child: Material(
      color: Cores.texto,
      shape: const StadiumBorder(side: BorderSide(color: Cores.ouroVelho)),
      child: Padding(
        padding: const .only(left: 16, right: 4),
        child: Row(
          mainAxisSize: .min,
          children: [
            Flexible(
              child: Text(
                'TUTORIAL · PASSO $passo DE $total',
                maxLines: 1,
                overflow: .ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cinzel',
                  fontWeight: .w700,
                  fontSize: 12,
                  letterSpacing: 0.6,
                  color: Cores.ouroVelho,
                ),
              ),
            ),
            if (pular != null)
              TextButton(
                onPressed: pular,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  foregroundColor: Colors.white,
                  textStyle: const TextStyle(fontSize: 13, fontWeight: .w600),
                ),
                child: const Text('Pular o tutorial'),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Balao extends StatelessWidget {
  const _Balao({
    required this.titulo,
    required this.frase,
    required this.texto,
    required this.recompensa,
    required this.setaEmCima,
    required this.setaX,
    required this.ocultar,
  });

  final String? titulo;
  final String texto;

  /// A fala do Velho General no passo (null: só a instrução).
  final String? frase;

  /// Itens da recompensa do passo ("Mina", 1), um por linha.
  final List<(String, int)> recompensa;

  /// A seta sai de cima do balão (alvo acima dele), de baixo, ou não aparece (null);
  /// [setaX] de −1 (esquerda) a 1 (direita).
  final bool? setaEmCima;
  final double setaX;

  /// Ocultar o guia (só fora do tutorial obrigatório).
  final VoidCallback? ocultar;

  @override
  Widget build(BuildContext context) {
    final seta = Align(
      alignment: Alignment(setaX * 0.85, 0),
      child: CustomPaint(
        size: const Size(18, 9),
        painter: _Seta(paraCima: setaEmCima ?? false),
      ),
    );
    final caixa = Stack(
      children: [
        Material(
          color: Cores.cartao,
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: .circular(12),
            side: const BorderSide(color: Cores.ouroVelho, width: 1.5),
          ),
          child: Padding(
            padding: .fromLTRB(14, 12, ocultar == null ? 14 : 34, 12),
            child: Column(
              crossAxisAlignment: .start,
              mainAxisSize: .min,
              children: [
                if (frase case final f?) ...[
                  Row(
                    crossAxisAlignment: .start,
                    children: [
                      const RetratoGeneral(tamanho: 44),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            const RotuloGeneral(),
                            const SizedBox(height: 2),
                            Text(
                              '“$f”',
                              style: const TextStyle(
                                fontSize: 13,
                                fontStyle: .italic,
                                color: Cores.textoMedio,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                if (titulo case final t?) ...[
                  Text(
                    t,
                    style: const TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, fontSize: 15, color: Cores.carmim),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(texto, style: const TextStyle(fontSize: 14, color: Cores.texto, height: 1.35)),
                if (recompensa.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'PRESENTE DO PASSO',
                    style: TextStyle(fontSize: 11, fontWeight: .w600, letterSpacing: 1, color: Cores.textoSuave),
                  ),
                  for (final (nome, n) in recompensa)
                    Padding(
                      padding: const .only(top: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(nome, style: const TextStyle(fontSize: 13, color: Cores.textoMedio)),
                          ),
                          Text(
                            '+$n',
                            style: const TextStyle(fontSize: 13, fontWeight: .w700, color: Cores.verde),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        if (ocultar case final f?)
          Positioned(
            top: 4,
            right: 4,
            child: Semantics(
              label: 'Ocultar o guia',
              button: true,
              child: InkWell(
                onTap: f,
                borderRadius: .circular(12),
                child: const Padding(
                  padding: .all(4),
                  child: Icon(Icons.close, size: 16, color: Cores.textoSuave),
                ),
              ),
            ),
          ),
      ],
    );
    return switch (setaEmCima) {
      null => caixa,
      true => Column(mainAxisSize: .min, children: [seta, caixa]),
      false => Column(mainAxisSize: .min, children: [caixa, seta]),
    };
  }
}

/// Triângulo da seta do balão, na cor do balão.
class _Seta extends CustomPainter {
  const _Seta({required this.paraCima});

  final bool paraCima;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path();
    if (paraCima) {
      p
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height);
    } else {
      p
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0);
    }
    canvas.drawPath(p..close(), Paint()..color = Cores.ouroVelho);
  }

  @override
  bool shouldRepaint(_Seta antiga) => antiga.paraCima != paraCima;
}

/// `scrollCacheExtent` das abas com alvos do guia: a lista monta tudo, e o botão do passo existe mesmo abaixo
/// da dobra (sem isso, numa tela pequena o guia não acharia o alvo e a tela escura não apareceria).
const telaInteira = ScrollCacheExtent.pixels(100000);
