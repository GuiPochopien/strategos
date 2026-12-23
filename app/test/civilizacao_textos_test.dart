import 'package:flutter_test/flutter_test.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/civilizacao_textos.dart';

void main() {
  const padroes = Padroes(muralhaNivelMaximo: 20, turnosAtaque: 3);
  String t(String chave, Object valor) => descreverEfeitoCivilizacao(chave, valor, padroes);

  test('bônus e penalidades em português claro', () {
    expect(t('ouro_mercados', 1.12), '+12% ouro dos mercados');
    expect(t('custo_construcoes', 0.9), 'construções 10% mais baratas');
    expect(t('custo_tropas', 1.1), 'tropas 10% mais caras');
    expect(t('ataque', 0.85), '−15% de ataque');
    expect(t('moral', 15), '+15 de moral');
    expect(t('muralha_nivel_maximo', 25), 'muralha até o nível 25 (normal: 20)');
    expect(t('turnos_ataque', 2), 'ataque gasta 2 turnos (normal: 3)');
    expect(t('duracao_sabotagem', 1.5), 'sabotagem dura 50% mais');
    expect(t('efeito_muralha', 0.7), 'muralhas inimigas valem 30% menos');
    expect(t('producao_inicial', {'fator': 0.9, 'horas': 72}), '−10% de produção nas primeiras 72 h');
  });

  test('chave nova do config ainda aparece, com o rótulo genérico', () {
    expect(t('ferro_minas', 1.2), 'ferro minas +20%');
  });

  test('bônus primeiro, depois penalidades', () {
    const c = Civilizacao(id: 'egito', nome: 'Egito', bonus: {'custo_construcoes': 0.85}, penalidade: {'ataque': 0.9});
    expect(efeitosCivilizacao(c, padroes), [
      (texto: 'construções 15% mais baratas', bonus: true),
      (texto: '−10% de ataque', bonus: false),
    ]);
  });
}
