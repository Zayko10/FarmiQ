import 'package:flutter/material.dart';

/// Paleta de la guía de estilos de FarmiQ (sección 3.0.4.1 del informe):
/// verde oscuro #176B5D como color primario, naranja #F28C50 para la acción "Reservar",
/// fondo gris claro #F4F4F4 y tarjetas blancas.
class AppColors {
  AppColors._();

  // Marca
  static const Color primario = Color(0xFF176B5D);
  static const Color primarioOscuro = Color(0xFF0F4F44);
  static const Color primarioSuave = Color(0xFFE4F1EE);
  static const Color acento = Color(0xFFF28C50);
  static const Color acentoSuave = Color(0xFFFEEFE5);

  // Estados: verde claro = disponible o pagado; naranja = temporizador; rojo suave = error o rechazo
  static const Color verde = Color(0xFF1E9E6A);
  static const Color verdeSuave = Color(0xFFE3F5EC);
  static const Color naranja = Color(0xFFD9722F);
  static const Color naranjaSuave = Color(0xFFFDEEE3);
  static const Color naranjaOscuro = Color(0xFF8A4413);
  static const Color alerta = Color(0xFFD64545);
  static const Color alertaSuave = Color(0xFFFBEAEA);

  // Neutros
  static const Color fondo = Color(0xFFF4F4F4);
  static const Color texto = Color(0xFF1C2B2A);
  static const Color textoSuave = Color(0xFF5C6B6A);
  static const Color borde = Color(0xFFE2E6E5);
}

/// Medidas comunes de la interfaz.
class Medidas {
  Medidas._();

  static const double radio = 20;
  static const double radioChico = 14;

  /// Ancho máximo del contenido en pantallas grandes (escritorio).
  static const double anchoMaximo = 1180;

  /// A partir de este ancho se usa la barra lateral en lugar de la barra inferior.
  static const double anchoEscritorio = 900;
}

/// Sombra suave para tarjetas.
const List<BoxShadow> sombraSuave = [BoxShadow(color: Color(0x0F1E2A3A), blurRadius: 18, offset: Offset(0, 6))];

/// Borde redondeado de los campos de texto.
OutlineInputBorder bordeRedondeado({Color color = AppColors.borde, double ancho = 1}) {
  return OutlineInputBorder(
    borderRadius: BorderRadius.circular(Medidas.radioChico),
    borderSide: BorderSide(color: color, width: ancho),
  );
}

// Inter (guía de estilos): títulos en peso medio o negrita y texto general en regular.
// La fuente va incluida en assets/fonts, así se ve igual sin conexión.
const String fuenteApp = 'Inter';

/// Colores de la interfaz del personal de botica (distinta a la del cliente, también clara).
class ColoresPersonal {
  ColoresPersonal._();

  static const Color primario = AppColors.primario;
  static const Color acento = AppColors.acento;
  static const Color fondo = Color(0xFFF1F4F3);
}

ThemeData construirTema() {
  final esquema = ColorScheme.fromSeed(seedColor: AppColors.primario, brightness: Brightness.light).copyWith(
    primary: AppColors.primario,
    onPrimary: Colors.white,
    primaryContainer: AppColors.primarioSuave,
    onPrimaryContainer: AppColors.primarioOscuro,
    secondary: AppColors.acento,
    onSecondary: Colors.white,
    secondaryContainer: AppColors.acentoSuave,
    surface: Colors.white,
    error: AppColors.alerta,
  );
  return _armarTema(esquema, fondo: AppColors.fondo);
}

/// Tema del personal de botica: misma paleta de la marca, con un fondo algo más frío.
ThemeData construirTemaPersonal() {
  final esquema = ColorScheme.fromSeed(seedColor: ColoresPersonal.primario, brightness: Brightness.light).copyWith(
    primary: ColoresPersonal.primario,
    onPrimary: Colors.white,
    primaryContainer: AppColors.primarioSuave,
    secondary: ColoresPersonal.acento,
    onSecondary: Colors.white,
    surface: Colors.white,
    error: AppColors.alerta,
  );
  return _armarTema(esquema, fondo: ColoresPersonal.fondo);
}

ThemeData _armarTema(ColorScheme esquema, {required Color fondo}) {
  final base = ThemeData(useMaterial3: true, colorScheme: esquema, brightness: Brightness.light, fontFamily: fuenteApp);
  // Se combinan los tamaños de Material 3 con la fuente, para que los estilos derivados (barra superior,
  // botones) tengan siempre un tamaño definido.
  final textos = Typography.material2021()
      .englishLike
      .merge(base.textTheme)
      .apply(bodyColor: AppColors.texto, displayColor: AppColors.texto, fontFamily: fuenteApp);
  final redondeado = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Medidas.radioChico));

  return base.copyWith(
    scaffoldBackgroundColor: fondo,
    textTheme: textos,
    appBarTheme: AppBarTheme(
      backgroundColor: fondo,
      foregroundColor: AppColors.texto,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: textos.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.texto,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Medidas.radio),
        side: const BorderSide(color: AppColors.borde),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shadowColor: const Color(0x221E2A3A),
      indicatorColor: esquema.primary.withValues(alpha: 0.12),
      labelTextStyle: WidgetStatePropertyAll(textos.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: esquema.primary.withValues(alpha: 0.12),
      selectedIconTheme: IconThemeData(color: esquema.primary),
      selectedLabelTextStyle: textos.labelLarge?.copyWith(color: esquema.primary, fontWeight: FontWeight.w700),
      unselectedLabelTextStyle: textos.labelLarge?.copyWith(color: AppColors.textoSuave, fontWeight: FontWeight.w600),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: esquema.primary.withValues(alpha: 0.12),
      checkmarkColor: esquema.primary,
      side: const BorderSide(color: AppColors.borde),
      shape: const StadiumBorder(),
      labelStyle: textos.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: bordeRedondeado(),
      enabledBorder: bordeRedondeado(),
      focusedBorder: bordeRedondeado(color: esquema.primary, ancho: 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: esquema.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 50),
        textStyle: textos.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        shape: redondeado,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        foregroundColor: esquema.primary,
        side: BorderSide(color: esquema.primary.withValues(alpha: 0.4)),
        textStyle: textos.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        shape: redondeado,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: textos.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Medidas.radioChico)),
      width: null,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      constraints: BoxConstraints(maxWidth: 640),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Medidas.radio)),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.borde, space: 1),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.textoSuave),
  );
}

/// Botón naranja reservado para la acción "Reservar" (guía de estilos).
final ButtonStyle estiloReservar = FilledButton.styleFrom(
  backgroundColor: AppColors.acento,
  foregroundColor: Colors.white,
  disabledBackgroundColor: AppColors.acento.withValues(alpha: 0.4),
);
