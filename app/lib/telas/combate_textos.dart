/// Textos das telas de combate, montados com os números que o servidor mandou.
library;

import '../formatos.dart';
import '../modelos.dart';

/// "invasao" → "Invasão".
String nomeTipoAtaque(String tipo) => switch (tipo) {
  'invasao' => 'Invasão',
  'saque' => 'Saque',
  'cerco' => 'Cerco',
  _ => rotuloRecurso(tipo),
};

/// "muralha_de_escudos" → "Muralha de escudos"; null → "Nenhuma".
String nomeFormacao(String? id) => id == null ? 'Nenhuma' : rotuloRecurso(id);

String percentual(double fracao) => '${inteiro((fracao * 100).round())}%';

/// Efeitos de uma formação, com os números do config: "defesa +20% · ataque −15%".
String descreverEfeitos(Map<String, double> efeitos) => [
  for (final MapEntry(key: chave, value: v) in efeitos.entries)
    switch (chave) {
      'revelada_se_chance_espionagem_acima' => 'espiões a veem com chance acima de ${percentual(v)}',
      'destroi_cerco_inimigo' => 'destrói ${percentual(v)} do cerco inimigo',
      // multiplicador como porcentagem: 1,2 → "defesa +20%", 0,85 → "ataque −15%"
      _ => '${rotulo(chave)} ${v >= 1 ? '+' : '−'}${inteiro(((v - 1).abs() * 100).round())}%',
    },
].join(' · ');

/// Linha da formação: efeitos e custo por soldado, se houver.
String detalheFormacao(Formacao f) => [
  descreverEfeitos(f.efeitos),
  if (textoRequisitos(f) case final r when r.isNotEmpty) r,
  if (f.custoOuroPorSoldado > 0) '${qtd(f.custoOuroPorSoldado)} ouro por 100 soldados',
  if (f.civilizacao != null) 'exclusiva',
].join(' · ');

/// "pede 60% de infantaria" (vazio se a formação não pede nada).
/// Quanto falta para a formação [f] dar o bônus com estas tropas (decisão 48): "1.500 de cavalaria (30%)",
/// "800 de infantaria ou lanceiros". Null se as tropas já atendem.
String? faltaParaFormacao(Formacao f, Map<String, int> tropas) {
  final faltas = f.falta(tropas);
  if (faltas.isEmpty) return null;
  // a parte que a formação pede daquela tropa, entre parênteses (checklist do reteste): "1.500 de cavalaria (30%)"
  final pede = {for (final (tipos, p) in f.condicoes) tipos.join('_'): p};
  return [
    for (final MapEntry(:key, :value) in faltas.entries)
      '${qtd(value)} de ${key.split('_').map(rotulo).join(' ou ')}'
          '${pede[key] == null ? '' : ' (${percentual(pede[key]!)})'}',
  ].join(' e ');
}

/// O aviso completo: "Atenção: inclua mais 1.500 de cavalaria para ter o bônus da Retirada fingida."
String? avisoFormacao(Formacao f, Map<String, int> tropas) => switch (faltaParaFormacao(f, tropas)) {
  null => null,
  final falta => 'Atenção: inclua mais $falta para ter o bônus da ${nomeFormacao(f.id)}.',
};

String textoRequisitos(Formacao f) => f.requisitos.isEmpty
    ? ''
    : 'pede ${[for (final MapEntry(:key, :value) in f.requisitos.entries) '${percentual(value)} de ${rotulo(key)}'].join(' e ')}';

/// "Infantaria 40%, arqueiros 25%, …" (do maior para o menor, sem os zerados).
String descreverComposicao(Map<String, double> composicao) {
  final itens = composicao.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
  final texto = [for (final e in itens) '${rotulo(e.key)} ${percentual(e.value)}'].join(', ');
  return texto.isEmpty ? 'nenhum soldado' : texto[0].toUpperCase() + texto.substring(1);
}

/// "20 infantaria · 10 arqueiros" (só os tipos com tropas, do maior para o menor).
String descreverTropas(Map<String, int> tropas) {
  final itens = tropas.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
  return itens.isEmpty ? 'nenhuma tropa' : [for (final e in itens) '${qtd(e.value)} ${rotulo(e.key)}'].join(' · ');
}

/// O que um relatório de espionagem diz, em uma ou duas frases.
String descreverEspionagem(RelatorioEspionagem r) {
  if (!r.sucesso) {
    final perdidos = r.espioesPerdidos > 0 ? ' Espiões perdidos: ${qtd(r.espioesPerdidos)}.' : '';
    return 'A espionagem falhou (a chance era ${percentual(r.chance)}).$perdidos';
  }
  final forca = r.forcaDefesaEstimada == null ? '?' : inteiro(r.forcaDefesaEstimada!.round());
  final margem = r.margemErro == null ? '' : ' (margem ±${percentual(r.margemErro!)})';
  final fora = (r.emMarcha ?? 0) > 0 ? ' ${percentual(r.emMarcha!)} do exército está fora, em marcha.' : '';
  return 'Força de defesa estimada: $forca$margem. ${descreverComposicao(r.composicao)}. '
      'Formação: ${nomeFormacao(r.formacaoDefesa)}.$fora';
}

String descreverSabotagem(RelatorioSabotagem r) {
  if (!r.sucesso) {
    final perdidos = r.espioesPerdidos > 0 ? ' Espiões perdidos: ${qtd(r.espioesPerdidos)}.' : '';
    return 'A sabotagem falhou e o alvo ficou sabendo (a chance era ${percentual(r.chance)}).$perdidos';
  }
  final corte = r.corteProducao == null ? '' : ' −${percentual(r.corteProducao!)}';
  final ate = r.sabotadaAte == null ? '' : ' até ${dataHora(r.sabotadaAte!)}';
  return 'Produção do alvo cortada$corte$ate (a chance era ${percentual(r.chance)}).';
}

/// O relatório de espionagem em linhas "rótulo … valor", uma informação por linha.
List<(String, String)> linhasEspionagem(RelatorioEspionagem r) {
  if (!r.sucesso) {
    return [('Resultado', 'Falhou'), ('Chance', percentual(r.chance)), ('Espiões perdidos', qtd(r.espioesPerdidos))];
  }
  final itens = r.composicao.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
  return [
    (
      'Força de defesa',
      '${r.forcaDefesaEstimada == null ? '?' : inteiro(r.forcaDefesaEstimada!.round())}'
          '${r.margemErro == null ? '' : ' (±${percentual(r.margemErro!)})'}',
    ),
    // decisão 50: do aliado vem só o resumo
    if (r.resumo) ('Tropas', 'só com os seus espiões'),
    if (!r.resumo && itens.isEmpty) ('Soldados', 'nenhum'),
    for (final e in itens) (rotuloRecurso(e.key), percentual(e.value)),
    if (!r.resumo) ('Formação', nomeFormacao(r.formacaoDefesa)),
    if ((r.emMarcha ?? 0) > 0) ('Fora, em marcha', percentual(r.emMarcha!)),
    ('Chance', percentual(r.chance)),
  ];
}

/// O resultado da sabotagem em linhas "rótulo … valor".
List<(String, String)> linhasSabotagem(RelatorioSabotagem r) => [
  ('Resultado', r.sucesso ? 'Produção cortada' : 'Falhou; o alvo sabe quem foi'),
  if (r.sucesso && r.corteProducao != null) ('Corte', '−${percentual(r.corteProducao!)}'),
  if (r.sucesso && r.sabotadaAte != null) ('Até', dataHora(r.sabotadaAte!)),
  ('Chance', percentual(r.chance)),
  if (r.espioesPerdidos > 0) ('Espiões perdidos', qtd(r.espioesPerdidos)),
];

/// "agora", "há 25 min", "há 3 h", ou a data.
String haQuanto(DateTime em, DateTime agora) {
  final d = agora.difference(em);
  if (d.inMinutes < 1) return 'agora';
  if (d.inHours < 1) return 'há ${d.inMinutes} min';
  if (d.inHours < 24) return 'há ${d.inHours} h';
  return dataHora(em);
}

/// As três linhas do topo do relatório (Pacote B): o que aconteceu, por quê (o fator que mais pesou) e o que fazer
/// agora, do ponto de vista de quem lê ([ataque] true: quem atacou).
({String aconteceu, String porque, String fazer}) resumoBatalha(RelatorioBatalha r, {required bool ataque}) {
  final venceu = ataque == r.atacanteVenceu;
  int soma(Map<String, int> m) => m.entries.where((e) => e.key != 'espioes').fold(0, (s, e) => s + e.value);
  final perdi = soma(ataque ? r.perdasAtacante : r.perdasDefensor);
  final matei = soma(ataque ? r.perdasDefensor : r.perdasAtacante);
  final presos = soma(r.prisioneiros);
  final provincias = r.ganhos.provincias;
  final soldados = '${qtd(perdi)} ${perdi == 1 ? 'soldado' : 'soldados'}';

  final aconteceu = switch ((ataque, venceu)) {
    (true, true) when provincias > 0 => 'Você tomou $provincias ${_prov(provincias)} e perdeu $soldados.',
    (true, true) => 'Você venceu o saque e perdeu $soldados.',
    (true, false) =>
      'Você perdeu $soldados${presos > 0 ? ' e ${qtd(presos)} viraram prisioneiros' : ''}, sem tomar nada.',
    (false, false) when provincias > 0 => 'Você perdeu $provincias ${_prov(provincias)} e $soldados.',
    (false, false) => 'Você foi saqueado e perdeu $soldados.',
    (false, true) =>
      'Você resistiu, matou ${qtd(matei)} inimigos${presos > 0 ? ' e fez ${qtd(presos)} prisioneiros' : ''}.',
  };

  final muralha = r.muralha;
  final porque = r.enganoFuncionou
      ? (ataque
            ? 'Por quê: informação falsa. O defensor parecia fraco para o seu espião, e não era.'
            : 'Por quê: a sua contraespionagem enganou o espião dele.')
      : (r.razao >= 0.9 && r.razao <= 1.1)
      ? 'Por quê: as forças estavam parecidas, e a sorte decidiu.'
      : (!r.atacanteVenceu && muralha != null && muralha.antes > 0 && r.razao > 0.75)
      ? 'Por quê: a muralha nível ${muralha.antes} segurou o ataque.'
      : (!r.atacanteVenceu && r.formacaoDefesa != null)
      ? 'Por quê: a formação ${nomeFormacao(r.formacaoDefesa)} reforçou a defesa.'
      : r.atacanteVenceu
      ? 'Por quê: o ataque foi ${decimal(r.razao, casas: 1)} vezes mais forte que a defesa.'
      : 'Por quê: a defesa foi ${decimal(1 / r.razao, casas: 1)} vezes mais forte que o ataque.';

  final fazer = switch ((ataque, venceu)) {
    (true, true) when provincias > 0 => 'Agora: construa nas províncias novas.',
    (true, true) => 'Agora: use o saque para construir ou treinar.',
    (true, false) => 'Agora: espione de novo e mande mais tropas, ou escolha um alvo mais fraco.',
    (false, false) => 'Agora: treine tropas, reforce a muralha ou peça trégua.',
    (false, true) =>
      presos > 0
          ? 'Agora: os prisioneiros já lutam por você. Mantenha a defesa.'
          : 'Agora: mantenha a defesa e espione quem atacou.',
  };
  return (aconteceu: aconteceu, porque: porque, fazer: fazer);
}

String _prov(int n) => n == 1 ? 'província' : 'províncias';
