/// Visual do protótipo "Protótipo das telas do jogo": pergaminho, carmim e ouro velho,
/// títulos em Cinzel e números em Inter com algarismos tabulares.
///
/// Só aparência: nenhum número de regra mora aqui.
library;

import 'package:material_ui/material_ui.dart';

abstract final class Cores {
  static const fundo = Color(0xFFF3EEE4);
  static const cartao = Color(0xFFFBF8F2);
  static const borda = Color(0xFFDDD3C2);
  static const texto = Color(0xFF1E1A15);
  static const textoSuave = Color(0xFF6B6256);
  static const textoMedio = Color(0xFF4A4238);
  static const carmim = Color(0xFF8C2F23);
  static const carmimEscuro = Color(0xFF5E1D15);
  static const ouroVelho = Color(0xFFC9A24B);
  static const avisoFundo = Color(0xFFFBF5E6);
  static const verde = Color(0xFF2F6B3F);

  /// Fundo da opção escolhida (formações no protótipo).
  static const selecionado = Color(0xFFF6E7E2);

  /// Texto claro sobre a faixa colorida da página do oponente.
  static const textoClaro = Color(0xFFF5EEDC);
}

/// "Casca" de cada civilização: cores do brasão. Puramente visual.
class Casca {
  const Casca(this.escudo, this.emblema);

  final Color escudo;
  final Color emblema;

  static const _porCivilizacao = {
    'roma': Casca(Cores.carmim, Cores.fundo),
    'cartago': Casca(Cores.ouroVelho, Color(0xFF3E2350)),
    'egito': Casca(Color(0xFF1F5F7A), Color(0xFFE2C66B)),
    'china_han': Casca(Color(0xFFA3271F), Color(0xFFE9C46A)),
    'bizancio': Casca(Color(0xFF4B2C6B), Cores.ouroVelho),
    'macedonia': Casca(Color(0xFF2B4C7E), Color(0xFFE8D9A8)),
    'esparta': Casca(Color(0xFF7A1F1F), Color(0xFFD9B26A)),
    'persia': Casca(Color(0xFF1E6B5C), Color(0xFFE8C872)),
    'mongois': Casca(Color(0xFF3B4A5A), Color(0xFFD7C5A0)),
  };

  /// A mais escura das duas cores: fundo da faixa da página do oponente.
  Color get faixa => escudo.computeLuminance() < emblema.computeLuminance() ? escudo : emblema;

  /// Civilização sem casca definida usa a de Roma (carmim).
  static Casca de(String civilizacao) => _porCivilizacao[civilizacao] ?? _porCivilizacao['roma']!;
}

const _tabular = [FontFeature.tabularFigures()];

/// Estilo de título das seções (Cinzel), como "Ações" e "Notícias" no protótipo.
const estiloTitulo = TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, fontSize: 14, color: Cores.texto);

/// Rótulo pequeno acima dos números (ex.: "Ouro").
const estiloRotulo = TextStyle(fontSize: 11, color: Cores.textoSuave);

/// Número em destaque nos cartões.
const estiloNumero = TextStyle(fontWeight: .w700, fontSize: 16, color: Cores.texto, fontFeatures: _tabular);

ThemeData temaStrategos() {
  final esquema = ColorScheme.fromSeed(
    seedColor: Cores.carmim,
    primary: Cores.carmim,
    onPrimary: Colors.white,
    surface: Cores.fundo,
    onSurface: Cores.texto,
    surfaceContainerLowest: Cores.cartao,
    surfaceContainerLow: Cores.cartao,
    surfaceContainer: Cores.cartao,
    outline: Cores.borda,
    outlineVariant: Cores.borda,
    error: const Color(0xFFB3261E),
  );
  final base = ThemeData(colorScheme: esquema, fontFamily: 'Inter', visualDensity: .compact);
  final forma = RoundedRectangleBorder(borderRadius: .circular(8));
  return base.copyWith(
    scaffoldBackgroundColor: Cores.fundo,
    textTheme: base.textTheme
        .apply(bodyColor: Cores.texto, displayColor: Cores.texto)
        .copyWith(
          headlineMedium: const TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, color: Cores.texto),
          titleLarge: const TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, fontSize: 18, color: Cores.texto),
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Cores.cartao,
      foregroundColor: Cores.texto,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: Cores.borda)),
      titleTextStyle: TextStyle(fontFamily: 'Cinzel', fontWeight: .w700, fontSize: 18, color: Cores.texto),
    ),
    cardTheme: CardThemeData(
      color: Cores.cartao,
      elevation: 0,
      margin: .zero,
      shape: forma.copyWith(side: const BorderSide(color: Cores.borda)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Cores.carmim,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(48),
        shape: forma,
        textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: .w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Cores.texto,
        backgroundColor: Cores.cartao,
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: Cores.borda),
        shape: forma,
        textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: .w600, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Cores.carmim)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Cores.cartao,
      border: OutlineInputBorder(
        borderRadius: .circular(8),
        borderSide: const BorderSide(color: Cores.borda),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: .circular(8),
        borderSide: const BorderSide(color: Cores.borda),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: .circular(8),
        borderSide: const BorderSide(color: Cores.carmim, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Cores.cartao,
      selectedColor: Cores.carmim,
      side: const BorderSide(color: Cores.borda),
      shape: forma,
      labelStyle: const TextStyle(fontFamily: 'Inter', color: Cores.texto, fontWeight: .w500),
      secondaryLabelStyle: const TextStyle(fontFamily: 'Inter', color: Colors.white, fontWeight: .w600),
      checkmarkColor: Colors.white,
    ),
    dividerTheme: const DividerThemeData(color: Cores.borda, space: 1),
    snackBarTheme: const SnackBarThemeData(backgroundColor: Cores.texto, behavior: .floating),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Cores.carmim : Cores.textoSuave,
      ),
    ),
  );
}

/// Brasão em forma de escudo, desenhado como no protótipo (escudo + losango).
class Brasao extends StatelessWidget {
  const Brasao({super.key, required this.casca, this.largura = 40});

  final Casca casca;
  final double largura;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size(largura, largura * 46 / 40), painter: _PintorBrasao(casca));
  }
}

class _PintorBrasao extends CustomPainter {
  _PintorBrasao(this.casca);

  final Casca casca;

  @override
  void paint(Canvas canvas, Size size) {
    // Coordenadas do SVG do protótipo (viewBox 40 × 46).
    canvas.scale(size.width / 40, size.height / 46);
    final escudo = Path()
      ..moveTo(20, 2)
      ..lineTo(37, 8)
      ..lineTo(37, 22)
      ..cubicTo(37, 33, 29, 41, 20, 44)
      ..cubicTo(11, 41, 3, 33, 3, 22)
      ..lineTo(3, 8)
      ..close();
    final losango = Path()
      ..moveTo(20, 10)
      ..lineTo(24, 20)
      ..lineTo(20, 30)
      ..lineTo(16, 20)
      ..close();
    canvas.drawPath(escudo, Paint()..color = casca.escudo);
    canvas.drawPath(losango, Paint()..color = casca.emblema);
  }

  @override
  bool shouldRepaint(_PintorBrasao antigo) => antigo.casca != casca;
}
