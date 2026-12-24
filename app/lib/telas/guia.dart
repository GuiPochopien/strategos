import 'package:material_ui/material_ui.dart';

import '../modelos.dart';
import '../tema.dart';
import 'painel_acao.dart';

/// Guia do tutorial, como nos jogos de hoje: um contorno dourado no botão do próximo passo e um
/// balão dizendo o que fazer. Cada tela decide o que destacar a partir do passo guiado; o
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

  set oculto(bool v) {
    if (v == _oculto) return;
    _oculto = v;
    notifyListeners();
  }

  /// O tutorial ainda tem algo a fazer (mesmo com o guia oculto).
  bool get emAndamento => _tutorial != null && _tutorial!.passos.isNotEmpty && !_tutorial!.concluido;

  bool get _ligado => !_oculto && emAndamento;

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
    MudarFormacaoDefesa() => guiaFormacao,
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

  /// [liberado] sem precisar de um guia por perto (sem guia, tudo vale).
  static bool permite(BuildContext context, String acao, {String? tipo}) =>
      of(context)?.liberado(context, acao, tipo: tipo) ?? true;

  static GuiaControlador? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GuiaHerdado>()?.notifier;
}

/// Abas da barra inferior, na ordem do protótipo.
enum Aba {
  imperio('Império'),
  exercito('Exército'),
  atacar('Atacar'),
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
  const AlvoGuia({super.key, required this.ativo, required this.texto, required this.child, this.raio = 8});

  final bool ativo;
  final String texto;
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
          return Positioned(
            width: 250,
            child: CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: alvo,
              followerAnchor: balao,
              offset: desvio,
              child: _Balao(
                texto: widget.texto,
                setaEmCima: balao.y < 0,
                setaX: balao.x,
                ocultar: () => guia?.oculto = true,
              ),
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
}

class _Balao extends StatelessWidget {
  const _Balao({required this.texto, required this.setaEmCima, required this.setaX, required this.ocultar});

  final String texto;

  /// A seta sai de cima do balão (alvo acima dele) ou de baixo; [setaX] de −1 (esquerda) a 1 (direita).
  final bool setaEmCima;
  final double setaX;
  final VoidCallback ocultar;

  @override
  Widget build(BuildContext context) {
    final seta = IgnorePointer(
      child: Align(
        alignment: Alignment(setaX * 0.85, 0),
        child: CustomPaint(
          size: const Size(18, 9),
          painter: _Seta(paraCima: setaEmCima),
        ),
      ),
    );
    final caixa = Stack(
      children: [
        // o balão só informa: os toques passam para o que estiver embaixo (menos o ×)
        IgnorePointer(
          child: Material(
            color: Cores.carmim,
            elevation: 6,
            borderRadius: .circular(10),
            child: Padding(
              padding: const .fromLTRB(12, 8, 32, 8),
              child: Row(
                crossAxisAlignment: .start,
                children: [
                  const Padding(
                    padding: .only(top: 1, right: 8),
                    child: Icon(Icons.touch_app, size: 18, color: Cores.ouroVelho),
                  ),
                  Expanded(
                    child: Text(texto, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35)),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: Semantics(
            label: 'Ocultar o guia',
            button: true,
            child: InkWell(
              onTap: ocultar,
              borderRadius: .circular(12),
              child: const Padding(
                padding: .all(4),
                child: Icon(Icons.close, size: 16, color: Colors.white70),
              ),
            ),
          ),
        ),
      ],
    );
    return Column(mainAxisSize: .min, children: setaEmCima ? [seta, caixa] : [caixa, seta]);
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
    canvas.drawPath(p..close(), Paint()..color = Cores.carmim);
  }

  @override
  bool shouldRepaint(_Seta antiga) => antiga.paraCima != paraCima;
}
