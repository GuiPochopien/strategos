/// Formatação de números no padrão brasileiro (1.234,5), sem depender de pacote extra.
library;

String inteiro(num v) {
  final n = v.truncate();
  final digitos = n.abs().toString();
  final partes = <String>[];
  for (var fim = digitos.length; fim > 0; fim -= 3) {
    partes.insert(0, digitos.substring(fim - 3 < 0 ? 0 : fim - 3, fim));
  }
  return '${n < 0 ? '-' : ''}${partes.join('.')}';
}

String decimal(num v, {int casas = 1}) {
  if (casas <= 0) return inteiro(v.round());
  final texto = v.abs().toStringAsFixed(casas);
  final [inteiros, frac] = texto.split('.');
  return '${v < 0 ? '-' : ''}${inteiro(int.parse(inteiros))},$frac';
}

/// Variação com sinal: +24,4 / -3,0.
/// "+40", "−3": inteiro arredondado para baixo (o jogo não mostra frações; 40,23 → +40). Com [casas], decimal.
String variacao(num v, {int casas = 0}) =>
    casas <= 0 ? '${v >= 0 ? '+' : ''}${inteiro(v.floor())}' : '${v >= 0 ? '+' : ''}${decimal(v, casas: casas)}';

String duracao(Duration d) {
  if (d.inHours >= 1) return '${d.inHours}h${(d.inMinutes % 60).toString().padLeft(2, '0')}';
  if (d.inMinutes >= 1) return '${d.inMinutes} min ${(d.inSeconds % 60).toString().padLeft(2, '0')} s';
  return '${d.inSeconds} s';
}

/// Tempo curto até um instante: "12 min", "1h05", "menos de 1 min".
String faltaPara(DateTime quando, DateTime agora) {
  final d = quando.difference(agora);
  if (d.inMinutes < 1) return 'menos de 1 min';
  if (d.inHours >= 1) return '${d.inHours}h${(d.inMinutes % 60).toString().padLeft(2, '0')}';
  return '${d.inMinutes} min';
}

/// Minutos como texto: "20 min", "7,5 min", "1h10".
String minutos(double m) {
  if (m >= 60) return '${m ~/ 60}h${(m % 60).round().toString().padLeft(2, '0')}';
  return '${numeroCurto(m)} min';
}

/// "ouro_mercados" → "ouro mercados", "espioes" → "espiões".
String rotulo(String chave) => [for (final p in chave.split('_')) _comAcento[p] ?? p].join(' ');

/// Palavras das chaves do config sem acento (elas são identificadores) e como exibir.
const _comAcento = {
  'espioes': 'espiões',
  'mercenarios': 'mercenários',
  'planicie': 'planície',
  'nao': 'não',
  'invasao': 'invasão',
  'construcoes': 'construções',
  'producao': 'produção',
  'populacao': 'população',
};

/// "ouro" → "Ouro", "ouro_mercados" → "Ouro mercados", "espioes" → "Espiões".
String rotuloRecurso(String chave) {
  final r = rotulo(chave);
  return r.isEmpty ? r : r[0].toUpperCase() + r.substring(1);
}

/// Número curto: sem casas se for inteiro (tolerando ponto flutuante), senão uma casa ("49,5").
String numeroCurto(num v) => (v - v.round()).abs() < 0.005 ? inteiro(v.round()) : decimal(v);

/// "33 ouro · 5 ferro" (omite recursos zerados); numa frase, com [separador] ', '.
String listaCusto(Map<String, double> custo, {String separador = ' · '}) => [
  for (final r in const ['ouro', 'comida', 'pedra', 'ferro'])
    if ((custo[r] ?? 0).floor() > 0) '${inteiro(custo[r]!.floor())} $r',
].join(separador);

/// "05/12 às 18:00" no horário local.
String dataHora(DateTime d) {
  final l = d.toLocal();
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(l.day)}/${dois(l.month)} às ${dois(l.hour)}:${dois(l.minute)}';
}

/// Nome de civilização como aparece nas telas: em maiúsculas (ROMA, CHINA HAN).
String civilizacaoExibida(String nome) => nome.toUpperCase();
