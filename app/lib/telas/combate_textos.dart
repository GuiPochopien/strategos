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
  if (f.custoOuroPorSoldado > 0) '${inteiro(f.custoOuroPorSoldado.floor())} ouro por soldado',
  if (f.civilizacao != null) 'exclusiva',
].join(' · ');

/// "pede 60% de infantaria" (vazio se a formação não pede nada).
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
  return itens.isEmpty ? 'nenhuma tropa' : [for (final e in itens) '${inteiro(e.value)} ${rotulo(e.key)}'].join(' · ');
}

/// O que um relatório de espionagem diz, em uma ou duas frases.
String descreverEspionagem(RelatorioEspionagem r) {
  if (!r.sucesso) {
    final perdidos = r.espioesPerdidos > 0 ? ' Espiões perdidos: ${inteiro(r.espioesPerdidos)}.' : '';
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
    final perdidos = r.espioesPerdidos > 0 ? ' Espiões perdidos: ${inteiro(r.espioesPerdidos)}.' : '';
    return 'A sabotagem falhou e o alvo ficou sabendo (a chance era ${percentual(r.chance)}).$perdidos';
  }
  final corte = r.corteProducao == null ? '' : ' −${percentual(r.corteProducao!)}';
  final ate = r.sabotadaAte == null ? '' : ' até ${dataHora(r.sabotadaAte!)}';
  return 'Produção do alvo cortada$corte$ate (a chance era ${percentual(r.chance)}).';
}

/// "agora", "há 25 min", "há 3 h", ou a data.
String haQuanto(DateTime em, DateTime agora) {
  final d = agora.difference(em);
  if (d.inMinutes < 1) return 'agora';
  if (d.inHours < 1) return 'há ${d.inMinutes} min';
  if (d.inHours < 24) return 'há ${d.inHours} h';
  return dataHora(em);
}
