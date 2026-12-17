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
String variacao(num v, {int casas = 1}) => '${v >= 0 ? '+' : ''}${decimal(v, casas: casas)}';

String duracao(Duration d) {
  if (d.inHours >= 1) return '${d.inHours}h${(d.inMinutes % 60).toString().padLeft(2, '0')}';
  if (d.inMinutes >= 1) return '${d.inMinutes} min ${(d.inSeconds % 60).toString().padLeft(2, '0')} s';
  return '${d.inSeconds} s';
}

/// "ouro_mercados" → "ouro mercados".
String rotulo(String chave) => chave.replaceAll('_', ' ');

/// "ouro" → "Ouro", "ouro_mercados" → "Ouro mercados".
String rotuloRecurso(String chave) {
  final r = rotulo(chave);
  return r.isEmpty ? r : r[0].toUpperCase() + r.substring(1);
}

/// "05/12 às 18:00" no horário local.
String dataHora(DateTime d) {
  final l = d.toLocal();
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(l.day)}/${dois(l.month)} às ${dois(l.hour)}:${dois(l.minute)}';
}
