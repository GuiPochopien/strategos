import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/jogo_api.dart';
import '../formatos.dart';
import '../modelos.dart';
import '../tema.dart';
import 'combate_textos.dart';
import 'componentes.dart';

/// Aba Aliança (decisão 35). Sem aliança: convites recebidos, fundar uma e as alianças do round. Com aliança:
/// membros, pedidos de entrada, mural, inimigas e o painel do líder. O app só mostra os botões que o cargo
/// permite (a lista vem do servidor), e o servidor confere tudo de novo.
class AliancaPainel extends StatefulWidget {
  const AliancaPainel({super.key, required this.api, required this.estado, required this.aoMudar});

  final JogoApi api;

  /// Estado do próprio império: quando muda, o painel é lido de novo.
  final EstadoImperio estado;

  /// Depois de uma ação aceita (a sigla no topo e as listas de alvos mudam).
  final VoidCallback aoMudar;

  @override
  State<AliancaPainel> createState() => _AliancaPainelState();
}

class _AliancaPainelState extends State<AliancaPainel> {
  late Future<PainelAlianca> _painel = widget.api.alianca();
  (TipoMensagem, String)? _mensagem;
  bool _ocupado = false;

  @override
  void didUpdateWidget(AliancaPainel antigo) {
    super.didUpdateWidget(antigo);
    if (!identical(antigo.estado, widget.estado)) _painel = widget.api.alianca();
  }

  Future<void> _atualizar() async {
    setState(() => _painel = widget.api.alianca());
    await _painel;
  }

  /// Executa a ação e mostra "Feito: [feito]" ou a recusa do servidor.
  Future<bool> _executar(PedidoAlianca pedido, String feito) async {
    if (_ocupado) return false;
    setState(() => _ocupado = true);
    try {
      final r = await widget.api.acaoAlianca(pedido);
      if (!mounted) return r.ok;
      setState(
        () => _mensagem = r.ok ? (.feito, 'Feito: $feito') : (.falta, 'Falta: ${r.mensagem ?? 'não deu certo'}.'),
      );
      if (r.ok) {
        widget.aoMudar();
        _painel = widget.api.alianca();
      }
      return r.ok;
    } on ErroJogo catch (e) {
      if (mounted) setState(() => _mensagem = (.falta, e.mensagem));
      return false;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PainelAlianca>(
      future: _painel,
      builder: (context, snap) {
        final p = snap.data;
        return RefreshIndicator(
          onRefresh: _atualizar,
          child: ListView(
            padding: const .fromLTRB(20, 16, 20, 24),
            children: [
              if (p == null) ...[
                const TituloTela('ALIANÇA'),
                Text(snap.hasError ? 'Não foi possível carregar a aliança.' : 'Carregando…', style: estiloNota),
              ] else if (p.alianca case final a?)
                ..._comAlianca(context, p, a)
              else
                ..._semAlianca(context, p),
            ],
          ),
        );
      },
    );
  }

  Widget? get _avisoMensagem => switch (_mensagem) {
    (final tipo, final texto) => Padding(padding: const .only(bottom: 14), child: Mensagem(tipo, texto)),
    null => null,
  };

  // ---------------------------------------------------------------- sem aliança

  List<Widget> _semAlianca(BuildContext context, PainelAlianca p) {
    final l = p.limites;
    final pedidas = {for (final x in p.pedidos) x.alianca.id};
    final espera = p.horasParaEntrar > 0;
    return [
      const TituloTela('ALIANÇA'),
      Text(
        'Aliados não se atacam, não se espionam nem se sabotam, e veem as espionagens uns dos outros. '
        'Até ${l.membrosMax} membros.',
        style: estiloNota,
      ),
      const SizedBox(height: 14),
      ?_avisoMensagem,
      if (espera) ...[
        Mensagem(
          .atencao,
          'Atenção: você saiu de uma aliança há pouco. Pode entrar em outra em ${p.horasParaEntrar.ceil()} h.',
        ),
        const SizedBox(height: 14),
      ],
      if (p.convites.isNotEmpty) ...[
        const TituloSecao('Convites para você'),
        for (final c in p.convites)
          _Cartao(
            titulo: '[${c.alianca.sigla}] ${c.alianca.nome}',
            detalhe: 'Convite ${haQuanto(c.em, DateTime.now())}',
            acoes: [
              FilledButton(
                key: Key('aceitar_${c.id}'),
                onPressed: _ocupado || espera
                    ? null
                    : () => _executar(ResponderConvite(c.id, aceitar: true), 'você entrou na ${c.alianca.nome}.'),
                child: Text('Entrar na ${c.alianca.sigla}'),
              ),
              TextButton(
                onPressed: _ocupado
                    ? null
                    : () => _executar(ResponderConvite(c.id, aceitar: false), 'convite recusado.'),
                child: const Text('Recusar'),
              ),
            ],
          ),
        const SizedBox(height: 10),
      ],
      if (p.pedidos.isNotEmpty) ...[
        const TituloSecao('Seus pedidos de entrada'),
        for (final c in p.pedidos)
          _Cartao(
            titulo: '[${c.alianca.sigla}] ${c.alianca.nome}',
            detalhe: 'Aguardando a resposta da aliança',
            acoes: [
              TextButton(
                onPressed: _ocupado ? null : () => _executar(CancelarConvite(c.id), 'pedido cancelado.'),
                child: const Text('Cancelar pedido'),
              ),
            ],
          ),
        const SizedBox(height: 10),
      ],
      BotaoAcao(
        key: const Key('fundar_alianca'),
        titulo: 'Criar uma aliança',
        detalhe: 'Você vira o líder e convida quem quiser',
        destaque: true,
        aoTocar: _ocupado || espera ? null : () => _fundar(context, p.limites),
      ),
      const SizedBox(height: 20),
      const TituloSecao('Alianças do round'),
      if (p.aliancas.isEmpty) const Text('Ainda não há alianças neste round.', style: estiloNota),
      for (final a in p.aliancas)
        _Cartao(
          titulo: '[${a.sigla}] ${a.nome}',
          detalhe: [
            '${a.membros} de ${l.membrosMax} membros',
            if (a.lider case final lider?) 'líder: $lider',
            if (a.dominioMinimo > 0) 'pede Domínio ${inteiro(a.dominioMinimo)}',
          ].join(' · '),
          acoes: [
            if (pedidas.contains(a.id))
              const Text('Pedido enviado', style: estiloNota)
            // decisão 50: abaixo do mínimo, sem o botão (o servidor também recusa)
            else if (p.meuDominio case final meu? when meu < a.dominioMinimo)
              Text('Seu Domínio: ${inteiro(meu)}', style: estiloNota)
            else
              OutlinedButton(
                key: Key('pedir_${a.id}'),
                onPressed: _ocupado || espera || a.membros >= l.membrosMax
                    ? null
                    : () => _executar(PedirEntrada(a.id), 'pedido enviado para a ${a.nome}.'),
                child: Text(a.membros >= l.membrosMax ? 'Aliança cheia' : 'Pedir para entrar'),
              ),
          ],
        ),
    ];
  }

  Future<void> _fundar(BuildContext context, LimitesAlianca l) async {
    final pedido = await showModalBottomSheet<CriarAlianca>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
      builder: (_) => _FolhaFundar(api: widget.api, limites: l),
    );
    if (pedido == null) return;
    await _executar(pedido, 'a aliança [${pedido.sigla.toUpperCase()}] ${pedido.nome} foi criada.');
  }

  // ---------------------------------------------------------------- com aliança

  List<Widget> _comAlianca(BuildContext context, PainelAlianca p, MinhaAlianca a) {
    final l = p.limites;
    final agora = DateTime.now();
    final painelDoLider = a.pode(.descricao) || a.pode(.dissolver) || a.pode(.inimigos);
    return [
      Row(
        children: [
          Container(
            padding: const .symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: Cores.carmim, borderRadius: .circular(6)),
            child: Text(a.sigla, style: estiloTitulo.copyWith(color: Cores.textoClaro, fontSize: 16, letterSpacing: 1)),
          ),
          const SizedBox(width: 10),
          Expanded(child: TituloTela(a.nome.toUpperCase())),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        [
          'Você é ${a.cargo.rotulo.toLowerCase()}',
          '${a.membros.length} de ${l.membrosMax} membros',
          if (a.dominioMinimo > 0) 'pede Domínio ${inteiro(a.dominioMinimo)} para entrar',
        ].join(' · '),
        style: estiloNota,
      ),
      if (a.descricao.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          a.descricao,
          style: const TextStyle(fontSize: 14, color: Cores.textoMedio, fontStyle: .italic),
        ),
      ],
      const SizedBox(height: 14),
      ?_avisoMensagem,

      // membros
      const TituloSecao('Membros'),
      for (final m in a.membros)
        _LinhaMembro(membro: m, aoTocar: _acoesSobre(a, m).isEmpty ? null : () => _folhaMembro(context, a, m, l)),
      if (a.pode(.convidar)) ...[
        const SizedBox(height: 8),
        BotaoAcao(
          key: const Key('convidar'),
          titulo: 'Convidar império',
          aoTocar: _ocupado || a.membros.length >= l.membrosMax ? null : () => _convidar(context, a),
        ),
      ],
      const SizedBox(height: 18),

      // convites da aliança numa seção só (pedido do dono): os recebidos (pedidos de entrada) e os enviados
      if (a.pode(.responderPedido) || a.pode(.convidar) || a.pedidos.isNotEmpty || a.convites.isNotEmpty) ...[
        const TituloSecao('Convites'),
        const _Subtitulo('Recebidos'),
        if (a.pedidos.isEmpty) const Text('Nenhum pedido para entrar.', style: estiloNota),
        for (final c in a.pedidos)
          _Cartao(
            titulo: c.nome,
            detalhe: 'Pediu para entrar · ${c.provincias} províncias · ${haQuanto(c.em, agora)}',
            acoes: [
              if (a.pode(.responderPedido)) ...[
                FilledButton(
                  key: Key('aceitar_pedido_${c.id}'),
                  onPressed: _ocupado
                      ? null
                      : () => _executar(ResponderConvite(c.id, aceitar: true), '${c.nome} entrou na aliança.'),
                  child: Text('Aceitar ${c.nome}'),
                ),
                TextButton(
                  onPressed: _ocupado
                      ? null
                      : () => _executar(ResponderConvite(c.id, aceitar: false), 'pedido de ${c.nome} recusado.'),
                  child: const Text('Recusar'),
                ),
              ],
            ],
          ),
        const SizedBox(height: 10),
        const _Subtitulo('Enviados'),
        if (a.convites.isEmpty) const Text('Nenhum convite esperando resposta.', style: estiloNota),
        for (final c in a.convites)
          _Cartao(
            titulo: c.nome,
            detalhe: 'Aguardando a resposta · ${haQuanto(c.em, agora)}',
            acoes: [
              if (a.pode(.convidar))
                TextButton(
                  onPressed: _ocupado ? null : () => _executar(CancelarConvite(c.id), 'convite cancelado.'),
                  child: const Text('Cancelar convite'),
                ),
            ],
          ),
        const SizedBox(height: 18),
      ],

      // mural
      const TituloSecao('Mural'),
      if (a.pode(.mural)) _Mural(limite: l.textoMax, ocupado: _ocupado, escrever: _escrever),
      const SizedBox(height: 8),
      if (a.mural.isEmpty) const Text('Nenhum recado ainda.', style: estiloNota),
      for (final r in a.mural) _Recado(recado: r, agora: agora),
      const SizedBox(height: 18),

      // inimigos
      const TituloSecao('Inimigos'),
      Text(
        'Vitória contra um inimigo dá ${percentual(l.prestigioExtraContraInimigo)} a mais de prestígio. '
        'Até ${l.inimigosMax} inimigos.',
        style: estiloNota,
      ),
      const SizedBox(height: 6),
      if (a.inimigos.isEmpty) const Text('Nenhum inimigo marcado.', style: estiloNota),
      for (final i in a.inimigos)
        _Cartao(
          titulo: '[${i.sigla}] ${i.nome}',
          acoes: [
            if (a.pode(.inimigos))
              TextButton(
                onPressed: _ocupado
                    ? null
                    : () => _executar(MarcarInimiga(i.id, inimiga: false), '${i.nome} não é mais inimigo.'),
                child: const Text('Tirar dos inimigos'),
              ),
          ],
        ),
      if (a.inimigoDe.isNotEmpty) ...[
        const SizedBox(height: 6),
        Mensagem(
          .atencao,
          'Atenção: ${a.inimigoDe.map((x) => '[${x.sigla}] ${x.nome}').join(', ')} '
          '${a.inimigoDe.length == 1 ? 'marcou' : 'marcaram'} vocês como inimigo.',
        ),
      ],
      const SizedBox(height: 18),

      // painel do líder
      if (painelDoLider) ...[
        const TituloSecao('Painel do líder'),
        Grade(
          colunas: 2,
          filhos: [
            if (a.pode(.inimigos))
              BotaoAcao(
                key: const Key('marcar_inimiga'),
                titulo: 'Marcar inimigo',
                aoTocar: _ocupado || a.inimigos.length >= l.inimigosMax ? null : () => _marcarInimiga(context, p, a),
              ),
            if (a.pode(.descricao))
              BotaoAcao(
                key: const Key('editar_descricao'),
                titulo: 'Editar descrição',
                aoTocar: _ocupado ? null : () => _editarDescricao(context, a, l),
              ),
            if (a.pode(.descricao))
              BotaoAcao(
                key: const Key('dominio_minimo'),
                titulo: 'Domínio mínimo',
                aoTocar: _ocupado ? null : () => _editarMinimo(context, a),
              ),
            if (a.pode(.dissolver))
              BotaoAcao(
                key: const Key('dissolver'),
                titulo: 'Dissolver aliança',
                aoTocar: _ocupado
                    ? null
                    : () async {
                        if (await _confirmar(
                          context,
                          'Dissolver a ${a.nome}?',
                          'Todos saem, os convites e os inimigos somem e cada um espera '
                              '${l.esperaHorasAoSair.round()} h para entrar em outra aliança.',
                          'Dissolver ${a.sigla}',
                        )) {
                          await _executar(const DissolverAlianca(), 'a aliança foi dissolvida.');
                        }
                      },
              ),
          ],
        ),
        const SizedBox(height: 18),
      ],
      OutlinedButton(
        key: const Key('sair_alianca'),
        onPressed: _ocupado
            ? null
            : () async {
                final lider = a.cargo == Cargo.lider && a.membros.length > 1;
                if (lider) {
                  setState(
                    () => _mensagem = (
                      .falta,
                      'Falta passar a liderança: toque num membro e escolha "Passar a liderança" antes de sair.',
                    ),
                  );
                  return;
                }
                if (await _confirmar(
                  context,
                  'Sair da ${a.nome}?',
                  'Você espera ${l.esperaHorasAoSair.round()} h para entrar em outra aliança.',
                  'Sair da ${a.sigla}',
                )) {
                  await _executar(const SairDaAlianca(), 'você saiu da ${a.nome}.');
                }
              },
        child: Text('Sair da ${a.sigla}'),
      ),
    ];
  }

  /// O que o jogador pode fazer com um membro, pelo cargo dos dois.
  List<(String, PedidoAlianca, String, bool)> _acoesSobre(MinhaAlianca a, MembroAlianca m) {
    if (m.eu) return const [];
    final nivel = {Cargo.lider: 2, Cargo.conselheiro: 1, Cargo.membro: 0};
    return [
      if (a.pode(.mudarCargo) && m.cargo == Cargo.membro)
        ('Tornar conselheiro', MudarCargo(m.id, .conselheiro), '${m.nome} agora é conselheiro.', false),
      if (a.pode(.mudarCargo) && m.cargo == Cargo.conselheiro)
        ('Tornar membro', MudarCargo(m.id, .membro), '${m.nome} agora é membro.', false),
      if (a.pode(.passarLideranca)) ('Passar a liderança', PassarLideranca(m.id), '${m.nome} é o novo líder.', true),
      if (a.pode(.expulsar) && nivel[a.cargo]! > nivel[m.cargo]!)
        ('Expulsar ${m.nome}', ExpulsarMembro(m.id), '${m.nome} foi expulso.', true),
    ];
  }

  Future<void> _folhaMembro(BuildContext context, MinhaAlianca a, MembroAlianca m, LimitesAlianca l) async {
    final escolha = await showModalBottomSheet<(String, PedidoAlianca, String, bool)>(
      context: context,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
      builder: (contexto) => SafeArea(
        child: Padding(
          padding: const .fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            children: [
              TituloTela(m.nome.toUpperCase()),
              const SizedBox(height: 6),
              ListaLinhas([
                ('Cargo', m.cargo.rotulo),
                ('Províncias', inteiro(m.provincias)),
                ('Prestígio', inteiro(m.prestigio)),
                ('Na aliança desde', dataHora(m.entrouEm)),
              ]),
              const SizedBox(height: 12),
              for (final x in _acoesSobre(a, m))
                Padding(
                  padding: const .only(bottom: 8),
                  child: BotaoAcao(titulo: x.$1, aoTocar: () => Navigator.pop(contexto, x)),
                ),
            ],
          ),
        ),
      ),
    );
    if (escolha == null || !context.mounted) return;
    final (titulo, pedido, feito, perguntar) = escolha;
    final explicacao = switch (pedido) {
      PassarLideranca() => 'Você vira conselheiro e ${m.nome} passa a decidir tudo na aliança.',
      ExpulsarMembro() => '${m.nome} sai da aliança e espera ${l.esperaHorasAoSair.round()} h para entrar em outra.',
      _ => '',
    };
    if (perguntar && !await _confirmar(context, '$titulo?', explicacao, titulo)) return;
    await _executar(pedido, feito);
  }

  Future<bool> _confirmar(BuildContext context, String titulo, String texto, String verbo) async =>
      await showDialog<bool>(
        context: context,
        builder: (contexto) => AlertDialog(
          backgroundColor: Cores.fundo,
          title: Text(titulo, style: estiloTitulo.copyWith(fontSize: 18)),
          content: texto.isEmpty ? null : Text(texto, style: const TextStyle(fontSize: 14, height: 1.35)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(contexto, false), child: const Text('Voltar')),
            FilledButton(
              key: const Key('confirmar'),
              onPressed: () => Navigator.pop(contexto, true),
              child: Text(verbo),
            ),
          ],
        ),
      ) ??
      false;

  Future<bool> _escrever(String texto) => _executar(EscreverNoMural(texto), 'recado no mural.');

  Future<void> _convidar(BuildContext context, MinhaAlianca a) async {
    final escolhido = await showModalBottomSheet<ImperioSemAlianca>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
      builder: (_) => _FolhaConvidar(
        imperios: [
          for (final i in a.semAlianca)
            if (!a.convites.any((c) => c.imperioId == i.id)) i,
        ],
      ),
    );
    if (escolhido != null) await _executar(ConvidarImperio(escolhido.id), 'convite enviado para ${escolhido.nome}.');
  }

  Future<void> _marcarInimiga(BuildContext context, PainelAlianca p, MinhaAlianca a) async {
    final ja = {a.id, for (final i in a.inimigos) i.id};
    final opcoes = [
      for (final x in p.aliancas)
        if (!ja.contains(x.id)) x,
    ];
    final escolhida = await showModalBottomSheet<AliancaPublica>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
      builder: (contexto) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const .fromLTRB(20, 16, 20, 20),
          children: [
            const TituloTela('MARCAR INIMIGO'),
            const SizedBox(height: 6),
            Text(
              'Todos da aliança ganham ${percentual(p.limites.prestigioExtraContraInimigo)} a mais de prestígio ao '
              'vencer um império dela, e as batalhas aparecem em destaque nas notícias.',
              style: estiloNota,
            ),
            const SizedBox(height: 12),
            if (opcoes.isEmpty) const Text('Não há outras alianças no round.', style: estiloNota),
            for (final x in opcoes)
              Padding(
                padding: const .only(bottom: 8),
                child: BotaoAcao(
                  key: Key('inimiga_${x.id}'),
                  titulo: '[${x.sigla}] ${x.nome}',
                  detalhe: '${x.membros} membros',
                  aoTocar: () => Navigator.pop(contexto, x),
                ),
              ),
          ],
        ),
      ),
    );
    if (escolhida != null) {
      await _executar(MarcarInimiga(escolhida.id, inimiga: true), '${escolhida.nome} agora é inimigo.');
    }
  }

  Future<void> _editarDescricao(BuildContext context, MinhaAlianca a, LimitesAlianca l) async {
    final texto = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
      builder: (_) =>
          _FolhaTexto(titulo: 'DESCRIÇÃO', inicial: a.descricao, limite: l.textoMax, botao: 'Salvar descrição'),
    );
    if (texto != null) await _executar(MudarDescricao(texto), 'descrição salva.');
  }

  /// Decisão 50: quem tem Domínio abaixo do mínimo não pode pedir para entrar.
  Future<void> _editarMinimo(BuildContext context, MinhaAlianca a) async {
    final texto = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Cores.fundo,
      shape: const RoundedRectangleBorder(borderRadius: .vertical(top: .circular(16))),
      builder: (_) => _FolhaTexto(
        titulo: 'DOMÍNIO MÍNIMO',
        inicial: a.dominioMinimo == 0 ? '' : '${a.dominioMinimo}',
        limite: 9,
        botao: 'Salvar mínimo',
        numero: true,
        nota: 'Quem tem Domínio menor não pode pedir para entrar. Deixe vazio para aceitar pedidos de todos.',
      ),
    );
    if (texto == null) return;
    final n = int.tryParse(texto) ?? 0;
    await _executar(
      MudarMinimo(n),
      n == 0
          ? 'qualquer império pode pedir para entrar.'
          : 'só pede para entrar quem tem Domínio ${inteiro(n)} ou mais.',
    );
  }
}

// ------------------------------------------------------------------ peças

class _Cartao extends StatelessWidget {
  const _Cartao({required this.titulo, this.detalhe, this.acoes = const []});

  final String titulo;
  final String? detalhe;
  final List<Widget> acoes;

  @override
  Widget build(BuildContext context) => Container(
    margin: const .only(bottom: 8),
    padding: const .fromLTRB(12, 10, 12, 6),
    decoration: BoxDecoration(
      color: Cores.cartao,
      border: Border.all(color: Cores.borda),
      borderRadius: .circular(8),
    ),
    child: Column(
      crossAxisAlignment: .stretch,
      children: [
        Text(titulo, style: const TextStyle(fontWeight: .w600, fontSize: 15)),
        if (detalhe case final d?) Text(d, style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
        if (acoes.isNotEmpty)
          Wrap(alignment: .end, crossAxisAlignment: .center, spacing: 8, children: acoes)
        else
          const SizedBox(height: 4),
      ],
    ),
  );
}

class _LinhaMembro extends StatelessWidget {
  const _LinhaMembro({required this.membro, required this.aoTocar});

  final MembroAlianca membro;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final m = membro;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('membro_${m.id}'),
        onTap: aoTocar,
        child: Padding(
          padding: const .symmetric(vertical: 8),
          child: Row(
            children: [
              Brasao(civilizacao: m.civilizacao, largura: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      m.eu ? '${m.nome} (você)' : m.nome,
                      style: TextStyle(fontWeight: m.eu ? .w700 : .w500, fontSize: 14),
                    ),
                    Text(
                      '${inteiro(m.provincias)} províncias · ${inteiro(m.prestigio)} prestígio',
                      style: const TextStyle(fontSize: 12, color: Cores.textoSuave),
                    ),
                  ],
                ),
              ),
              _Etiqueta(m.cargo),
              if (aoTocar != null) const Icon(Icons.chevron_right, color: Cores.textoSuave),
            ],
          ),
        ),
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.cargo);

  final Cargo cargo;

  @override
  Widget build(BuildContext context) {
    final (fundo, cor) = switch (cargo) {
      Cargo.lider => (Cores.ouroVelho, Cores.texto),
      Cargo.conselheiro => (Cores.selecionado, Cores.carmim),
      Cargo.membro => (Colors.transparent, Cores.textoSuave),
    };
    return Container(
      padding: const .symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: .circular(10),
        border: cargo == Cargo.membro ? Border.all(color: Cores.borda) : null,
      ),
      child: Text(
        cargo.rotulo.toUpperCase(),
        style: TextStyle(fontSize: 10, fontWeight: .w700, color: cor, letterSpacing: 0.5),
      ),
    );
  }
}

class _Recado extends StatelessWidget {
  const _Recado({required this.recado, required this.agora});

  final RecadoMural recado;
  final DateTime agora;

  @override
  Widget build(BuildContext context) => Container(
    margin: const .only(bottom: 8),
    padding: const .only(left: 10),
    decoration: const BoxDecoration(
      border: Border(left: BorderSide(color: Cores.ouroVelho, width: 3)),
    ),
    child: Column(
      crossAxisAlignment: .start,
      children: [
        Text(recado.texto, style: const TextStyle(fontSize: 14)),
        Text(
          '${recado.autor} · ${haQuanto(recado.em, agora)}',
          style: const TextStyle(fontSize: 11, color: Cores.textoSuave),
        ),
      ],
    ),
  );
}

class _Mural extends StatefulWidget {
  const _Mural({required this.limite, required this.ocupado, required this.escrever});

  final int limite;
  final bool ocupado;
  final Future<bool> Function(String) escrever;

  @override
  State<_Mural> createState() => _MuralState();
}

class _MuralState extends State<_Mural> {
  final _texto = TextEditingController();

  @override
  void initState() {
    super.initState();
    _texto.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vazio = _texto.text.trim().isEmpty;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        TextField(
          key: const Key('texto_mural'),
          controller: _texto,
          maxLength: widget.limite,
          minLines: 1,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'Recado para a aliança', border: OutlineInputBorder()),
        ),
        Align(
          alignment: .centerRight,
          child: FilledButton(
            key: const Key('escrever_mural'),
            onPressed: vazio || widget.ocupado
                ? null
                : () async {
                    if (await widget.escrever(_texto.text.trim())) _texto.clear();
                  },
            child: const Text('Escrever no mural'),
          ),
        ),
      ],
    );
  }
}

class _FolhaTexto extends StatefulWidget {
  const _FolhaTexto({
    required this.titulo,
    required this.inicial,
    required this.limite,
    required this.botao,
    this.numero = false,
    this.nota,
  });

  final String titulo;
  final String inicial;
  final int limite;
  final String botao;

  /// Só números (o Domínio mínimo).
  final bool numero;
  final String? nota;

  @override
  State<_FolhaTexto> createState() => _FolhaTextoState();
}

class _FolhaTextoState extends State<_FolhaTexto> {
  late final _texto = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: .only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      child: Padding(
        padding: const .fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            TituloTela(widget.titulo),
            if (widget.nota case final nota?) ...[const SizedBox(height: 6), Text(nota, style: estiloNota)],
            const SizedBox(height: 10),
            TextField(
              key: const Key('texto_folha'),
              controller: _texto,
              maxLength: widget.limite,
              minLines: widget.numero ? 1 : 2,
              maxLines: widget.numero ? 1 : 5,
              keyboardType: widget.numero ? TextInputType.number : null,
              inputFormatters: widget.numero ? [FilteringTextInputFormatter.digitsOnly] : null,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('salvar_texto'),
              onPressed: () => Navigator.pop(context, _texto.text.trim()),
              child: Text(widget.botao),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Folha "Fundar uma aliança": nome, sigla e descrição; o servidor confere tudo na prévia.
class _FolhaFundar extends StatefulWidget {
  const _FolhaFundar({required this.api, required this.limites});

  final JogoApi api;
  final LimitesAlianca limites;

  @override
  State<_FolhaFundar> createState() => _FolhaFundarState();
}

class _FolhaFundarState extends State<_FolhaFundar> {
  final _nome = TextEditingController();
  final _sigla = TextEditingController();
  final _descricao = TextEditingController();
  String? _recusa;
  bool _conferindo = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_nome, _sigla]) {
      c.addListener(() => setState(() => _recusa = null));
    }
  }

  @override
  void dispose() {
    _nome.dispose();
    _sigla.dispose();
    _descricao.dispose();
    super.dispose();
  }

  CriarAlianca get _pedido =>
      CriarAlianca(nome: _nome.text.trim(), sigla: _sigla.text.trim(), descricao: _descricao.text.trim());

  Future<void> _fundar() async {
    setState(() => _conferindo = true);
    try {
      final r = await widget.api.previaAlianca(_pedido);
      if (!mounted) return;
      if (r.ok) {
        Navigator.pop(context, _pedido);
      } else {
        setState(() => _recusa = 'Falta: ${r.mensagem ?? 'não deu certo'}.');
      }
    } on ErroJogo catch (e) {
      if (mounted) setState(() => _recusa = e.mensagem);
    } finally {
      if (mounted) setState(() => _conferindo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.limites;
    final nome = _nome.text.trim(), sigla = _sigla.text.trim();
    final pronto = nome.length >= l.nomeMin && sigla.length >= l.siglaMin;
    return Padding(
      padding: .only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const .fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            children: [
              const TituloTela('FUNDAR ALIANÇA'),
              const SizedBox(height: 6),
              Text(
                'Você vira o líder: convida, aceita pedidos, marca inimigos e escolhe conselheiros. '
                'Não custa nada.',
                style: estiloNota,
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('nome_alianca'),
                controller: _nome,
                maxLength: l.nomeMax,
                decoration: InputDecoration(
                  labelText: 'Nome (de ${l.nomeMin} a ${l.nomeMax} letras)',
                  border: const OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const Key('sigla_alianca'),
                controller: _sigla,
                maxLength: l.siglaMax,
                textCapitalization: .characters,
                decoration: InputDecoration(
                  labelText:
                      'Sigla (de ${l.siglaMin} a ${l.siglaMax} letras, aparece como [${sigla.isEmpty ? 'LEG' : sigla.toUpperCase()}])',
                  border: const OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const Key('descricao_alianca'),
                controller: _descricao,
                maxLength: l.textoMax,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Descrição (opcional)', border: OutlineInputBorder()),
              ),
              if (_recusa case final r?) ...[const SizedBox(height: 6), Mensagem(.falta, r)],
              const SizedBox(height: 10),
              FilledButton(
                key: const Key('confirmar_fundar'),
                onPressed: pronto && !_conferindo ? _fundar : null,
                child: Text(nome.isEmpty ? 'Criar aliança' : 'Criar $nome'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Folha "Convidar império": todos os impérios do round sem aliança, com busca pelo nome (decisão 50).
class _FolhaConvidar extends StatefulWidget {
  const _FolhaConvidar({required this.imperios});

  final List<ImperioSemAlianca> imperios;

  @override
  State<_FolhaConvidar> createState() => _FolhaConvidarState();
}

class _FolhaConvidarState extends State<_FolhaConvidar> {
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    final busca = _busca.trim().toLowerCase();
    final lista = [
      for (final i in widget.imperios)
        if (busca.isEmpty || i.nome.toLowerCase().contains(busca)) i,
    ];
    return Padding(
      padding: .only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const .fromLTRB(20, 16, 20, 20),
          children: [
            const TituloTela('CONVIDAR IMPÉRIO'),
            const SizedBox(height: 6),
            const Text('Impérios do round que ainda não estão em uma aliança.', style: estiloNota),
            const SizedBox(height: 10),
            TextField(
              key: const Key('busca_convidar'),
              onChanged: (v) => setState(() => _busca = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar pelo nome',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            if (widget.imperios.isEmpty)
              const Text('Todos os impérios do round já estão em alianças.', style: estiloNota)
            else if (lista.isEmpty)
              const Text('Nenhum império sem aliança com esse nome.', style: estiloNota),
            for (final i in lista)
              Padding(
                padding: const .only(bottom: 8),
                child: BotaoAcao(
                  key: Key('convidar_${i.id}'),
                  titulo: 'Convidar ${i.nome}',
                  detalhe: '${civilizacaoExibida(i.civilizacao)} · ${i.provincias} províncias',
                  aoTocar: () => Navigator.pop(context, i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Subtítulo dentro de uma seção ("Recebidos", "Enviados").
class _Subtitulo extends StatelessWidget {
  const _Subtitulo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .only(bottom: 6),
    child: Text(
      texto,
      style: const TextStyle(fontSize: 13, fontWeight: .w700, color: Cores.textoMedio),
    ),
  );
}
