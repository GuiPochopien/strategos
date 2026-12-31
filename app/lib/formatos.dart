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

/// Contagem de relógio, curta para caber numa linha: "3:07", "12:40", "1:05:00".
String relogio(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  final mm = ((s ~/ 60) % 60).toString();
  final ss = (s % 60).toString().padLeft(2, '0');
  if (s >= 3600) return '${s ~/ 3600}:${mm.padLeft(2, '0')}:$ss';
  return '$mm:$ss';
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
    if ((custo[r] ?? 0).floor() > 0) '${qtd(custo[r]!)} $r',
].join(separador);

/// "05/12 às 18:00" no horário local.
String dataHora(DateTime d) {
  final l = d.toLocal();
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(l.day)}/${dois(l.month)} às ${dois(l.hour)}:${dois(l.minute)}';
}

/// Nome de civilização como aparece nas telas: em maiúsculas (ROMA, CHINA HAN).
String civilizacaoExibida(String nome) => nome.toUpperCase();

/// Números maiores (Pacote B): recursos, população, tropas, custos e mortes aparecem multiplicados por este fator, só
/// na exibição (o servidor e o equilíbrio testado não mudam). Províncias, obras, níveis, moral, energia e percentuais
/// ficam como estão.
const fatorExibicao = 100;

/// Quantidade para exibir (×[fatorExibicao], arredondada para baixo): 40,23 de ouro → "4.023".
/// (a folga de 1e-6 evita que 40,23 × 100 = 4022,9999… caia para 4.022)
String qtd(num v) => inteiro((v * fatorExibicao + 1e-6).floor());

/// Variação de quantidade com sinal (×[fatorExibicao]): "+4.023", "-300".
String variacaoQtd(num v) => '${v >= 0 ? '+' : ''}${qtd(v)}';

/// Campo de quantidade de tropas: o jogador digita o número da tela (100 em 100) e o pedido leva as unidades do
/// servidor (dividido por [fatorExibicao], para baixo). "250" → 2.
int unidadesDoCampo(String texto) =>
    ((int.tryParse(texto.replaceAll('.', '')) ?? 0) ~/ fatorExibicao).clamp(0, 1 << 30);

/// Se o número digitado não cabe no passo de 100 ("98", "101"): o pedido iria com menos do que o jogador quer.
bool foraDoPasso(String texto) => (int.tryParse(texto.replaceAll('.', '')) ?? 0) % fatorExibicao != 0;

/// A nota enquanto o jogador digita um número fora do passo de 100 (decisão 49: ao terminar, o campo arredonda).
const avisoPasso = 'As tropas vão de 100 em 100: ao terminar de digitar, o número vai para a centena mais próxima.';

/// Decisão 49: quando o jogador termina de digitar, o campo vai para a centena mais próxima (98 → 100, 149 → 100,
/// 150 → 200), sem passar de [maximo] unidades do servidor (aí arredonda para baixo). Devolve o texto novo do campo e
/// o aviso, ou null se o número já estava no passo.
({String texto, String aviso})? arredondado(String texto, {int? maximo}) {
  final digitado = int.tryParse(texto.replaceAll('.', ''));
  if (digitado == null || digitado % fatorExibicao == 0) return null;
  var n = (digitado / fatorExibicao).round();
  if (maximo != null && n > maximo) n = maximo;
  return (
    texto: campoDeUnidades(n),
    aviso: 'Atenção: ${inteiro(digitado)} virou ${inteiro(n * fatorExibicao)}. As tropas vão de 100 em 100.',
  );
}

/// O texto do campo para [n] unidades do servidor: 2 → "200".
String campoDeUnidades(int n) => '${n * fatorExibicao}';
