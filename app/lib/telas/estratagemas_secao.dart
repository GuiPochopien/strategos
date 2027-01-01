import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';
import 'painel_acao.dart';

String nomeEstratagema(String tipo) => switch (tipo) {
  'marcha_forcada' => 'Marcha forçada',
  'fortificar' => 'Fortificar',
  'espioes_duplos' => 'Espiões duplos',
  'celeiros_cheios' => 'Celeiros cheios',
  _ => tipo,
};

/// O que o estratagema faz, com os números do config.
String efeitoEstratagema(Estratagemas e, String tipo) => switch (tipo) {
  'marcha_forcada' => 'seu próximo ataque gasta ${-e.marchaForcadaTurnos} turno a menos',
  'fortificar' => '+${e.muralhaTemporaria} de muralha na defesa por ${inteiro(e.duracaoFortificarHoras.round())} horas',
  'espioes_duplos' => 'a próxima espionagem ou sabotagem contra você falha',
  'celeiros_cheios' =>
    '${percentual(-e.manutencaoComida)} menos comida na manutenção das tropas por '
        '${inteiro(e.duracaoCeleirosHoras.round())} horas',
  _ => '',
};

/// Situação de um estratagema em efeito, ou null.
String? situacaoEstratagema(Estratagemas e, String tipo) => switch (tipo) {
  'marcha_forcada' when e.marchaForcada => 'guardada para o próximo ataque',
  'espioes_duplos' when e.espioesDuplos => 'à espera da próxima tentativa inimiga',
  'fortificar' when e.fortificadoAte != null => 'ativo até ${dataHora(e.fortificadoAte!)}',
  'celeiros_cheios' when e.celeirosAte != null => 'ativo até ${dataHora(e.celeirosAte!)}',
  _ => null,
};

/// Seção da aba Exército: quantos o império tem, comprar com prestígio e usar cada um.
class EstratagemasSecao extends StatelessWidget {
  const EstratagemasSecao({super.key, required this.estado, required this.comprar, required this.usar});

  final EstadoImperio estado;
  final VoidCallback comprar;
  final void Function(String tipo) usar;

  @override
  Widget build(BuildContext context) {
    final e = estado.estratagemas;
    final podeComprar = estado.prestigio >= e.custoPrestigio;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        const Text('Estratagemas', style: estiloTitulo),
        const SizedBox(height: 8),
        CaixaLinhas(
          linhas: [
            ('Você tem', '${inteiro(e.disponiveis)} ${e.disponiveis == 1 ? 'estratagema' : 'estratagemas'}'),
            ('Cada um custa', '${inteiro(e.custoPrestigio.round())} de prestígio'),
            ('Seu prestígio', inteiro(estado.prestigio)),
            if (e.usosPor24h case final limite?) ('Usados em 24 h', '${e.usadosEm24h} de $limite'),
          ],
        ),
        if (e.noLimite) ...[
          const SizedBox(height: 8),
          Mensagem(
            .atencao,
            e.liberaEm == null
                ? 'Atenção: você já usou ${e.usosPor24h} estratagemas nas últimas 24 horas.'
                : 'Atenção: você já usou ${e.usosPor24h} estratagemas nas últimas 24 horas. '
                      'O próximo libera em ${dataHora(e.liberaEm!)}.',
          ),
        ],
        const SizedBox(height: 8),
        BotaoAcao(
          titulo: 'Comprar 1 estratagema',
          detalhe: podeComprar ? null : 'Falta prestígio.',
          itens: ['−${inteiro(e.custoPrestigio.round())} prestígio'],
          aoTocar: podeComprar ? comprar : null,
        ),
        const SizedBox(height: 8),
        for (final tipo in tiposEstratagema) ...[
          _Linha(
            tipo: tipo,
            efeito: efeitoEstratagema(e, tipo),
            situacao: situacaoEstratagema(e, tipo),
            usar: e.disponiveis > 0 && !e.ativo(tipo) && !e.noLimite ? () => usar(tipo) : null,
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _Linha extends StatelessWidget {
  const _Linha({required this.tipo, required this.efeito, required this.situacao, required this.usar});

  final String tipo;
  final String efeito;
  final String? situacao;
  final VoidCallback? usar;

  @override
  Widget build(BuildContext context) => Container(
    padding: const .fromLTRB(12, 10, 8, 10),
    decoration: BoxDecoration(
      color: Cores.cartao,
      border: Border.all(color: situacao == null ? Cores.borda : Cores.ouroVelho),
      borderRadius: .circular(8),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Text(nomeEstratagema(tipo), style: const TextStyle(fontWeight: .w600, fontSize: 14)),
              Text(efeito, style: const TextStyle(fontSize: 12, color: Cores.textoMedio)),
              if (situacao == null)
                const Text('Gasta 1 estratagema', style: TextStyle(fontSize: 11, color: Cores.textoSuave)),
              if (situacao case final s?)
                Text(
                  s,
                  style: const TextStyle(fontSize: 12, color: Cores.ouroVelho, fontWeight: .w600),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // decisão 50: aceso (carmim) quando dá para usar; "Usado" depois de usado
        if (usar != null)
          FilledButton(
            onPressed: usar,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 34), textStyle: const TextStyle(fontSize: 13)),
            child: const Text('Usar'),
          )
        else
          OutlinedButton(
            onPressed: null,
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 34), textStyle: const TextStyle(fontSize: 13)),
            child: Text(situacao == null ? 'Usar' : 'Usado'),
          ),
      ],
    ),
  );
}

/// Folha de confirmação: a prévia do servidor e Confirmar.
Future<EstratagemaAceito?> confirmarEstratagema(
  BuildContext context, {
  required JogoApi api,
  required EstadoImperio estado,
  required PedidoEstratagema pedido,
}) => showModalBottomSheet<EstratagemaAceito>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Cores.fundo,
  shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(12))),
  builder: (_) => SafeArea(
    child: _Confirmar(api: api, estado: estado, pedido: pedido),
  ),
);

class _Confirmar extends StatefulWidget {
  const _Confirmar({required this.api, required this.estado, required this.pedido});

  final JogoApi api;
  final EstadoImperio estado;
  final PedidoEstratagema pedido;

  @override
  State<_Confirmar> createState() => _ConfirmarState();
}

class _ConfirmarState extends State<_Confirmar> {
  late final Future<ResultadoEstratagema> _previa = widget.api.previaEstratagema(widget.pedido);
  bool _ocupado = false;
  String? _erro;

  Future<void> _confirmar() async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final r = await widget.api.acaoEstratagema(widget.pedido);
      if (!mounted) return;
      switch (r) {
        case EstratagemaAceito():
          Navigator.of(context).pop(r);
        case EstratagemaRecusado(:final mensagem):
          setState(() => _erro = mensagem);
      }
    } on ErroJogo catch (e) {
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.estado.estratagemas;
    final (titulo, texto) = switch (widget.pedido) {
      ComprarEstratagemas() => (
        'Comprar estratagema',
        'Estratagemas se compram com prestígio e se usam sem gastar turnos nem recursos.',
      ),
      UsarEstratagema(:final tipo) => (nomeEstratagema(tipo), '${_frase(efeitoEstratagema(e, tipo))}.'),
    };
    final prestigio = widget.estado.prestigio.toDouble();
    return Padding(
      padding: const .fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: .stretch,
        mainAxisSize: .min,
        children: [
          TituloTela(titulo.toUpperCase()),
          const SizedBox(height: 8),
          Text(texto, style: const TextStyle(fontSize: 14, color: Cores.textoMedio, height: 1.35)),
          const SizedBox(height: 12),
          FutureBuilder(
            future: _previa,
            builder: (context, snap) => switch (snap) {
              AsyncSnapshot(:final Object error) => Mensagem(.falta, '$error'),
              AsyncSnapshot(data: EstratagemaRecusado(:final motivo, :final mensagem)) => Builder(
                builder: (_) {
                  final (tipo, t) = textoRecusa(motivo, mensagem);
                  return Mensagem(tipo, t);
                },
              ),
              AsyncSnapshot(data: final EstratagemaAceito r) => Column(
                crossAxisAlignment: .stretch,
                children: [
                  switch (widget.pedido) {
                    ComprarEstratagemas() => QuadroCusto(
                      custo: ['${inteiro(r.custoPrestigio.floor())} prestígio'],
                      ganha: [r.n == 1 ? '1 estratagema' : '${r.n} estratagemas'],
                      rodape: [
                        LinhaValor(rotulo: 'Prestígio depois', valor: inteiro((prestigio - r.custoPrestigio).floor())),
                      ],
                    ),
                    UsarEstratagema() => QuadroCusto(
                      custo: const ['1 estratagema'],
                      rodape: [if (r.ate case final ate?) LinhaValor(rotulo: 'Dura até', valor: dataHora(ate))],
                    ),
                  },
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _ocupado ? null : _confirmar,
                    child: Text(switch (widget.pedido) {
                      ComprarEstratagemas(:final n) => n == 1 ? 'Comprar 1 estratagema' : 'Comprar $n estratagemas',
                      UsarEstratagema(:final tipo) => 'Usar ${nomeEstratagema(tipo)}',
                    }),
                  ),
                ],
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
          if (_erro case final m?) ...[const SizedBox(height: 8), Mensagem(.falta, m)],
        ],
      ),
    );
  }
}

String _frase(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
