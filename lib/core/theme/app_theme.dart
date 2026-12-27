import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  // 纸质档案感（Editorial Paper & Ink）配色方案：克制、自然、去 AI 模板感与婴儿蓝
  static const Color bgPage = Color(0xFFF6F6F3); // 温润纸感浅灰白底色
  static const Color scaffoldBg = bgPage; // 页面底色别名
  static const Color cardWhite = Color(0xFFFFFFFF); // 纯白卡片
  static const Color primaryBlue = Color(0xFF18181B); // 主视觉锚点：深邃墨炭黑（零蓝调，沉稳克制）
  static const Color softBlue = Color(0xFFF1F1EE); // 柔和暖石浅灰背景（彻底告别婴儿蓝）
  static const Color softBlueBorder = Color(0xFFE4E4E0); // 极细暖灰描边
  static const Color accentSky = Color(0xFF27272A); // 局部强调色：深石墨灰
  static const Color starAmber = Color(0xFFD97706); // 沉稳暖金评分色
  static const Color textPrimary = Color(0xFF111318); // 炭黑主文字
  static const Color textSecondary = Color(0xFF6B7280); // 中性灰次要文字
  static const Color dividerColor = Color(0xFFE8E8E4); // 极柔和纸张分割线

  // 兼容旧引用别名
  static const Color stageBlack = bgPage;
  static const Color cardDark = cardWhite;
  static const Color surfaceElevated = softBlue;
  static const Color neonPurple = primaryBlue;
  static const Color neonPurpleLight = primaryBlue;
  static const Color stageOrange = primaryBlue;
  static const Color stageAmber = starAmber;

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.light(
      primary: primaryBlue,
      onPrimary: Colors.white,
      primaryContainer: softBlue,
      onPrimaryContainer: textPrimary,
      secondary: accentSky,
      onSecondary: Colors.white,
      secondaryContainer: softBlue,
      onSecondaryContainer: textPrimary,
      surface: cardWhite,
      onSurface: textPrimary,
      surfaceContainerHighest: const Color(0xFFF2F2EF),
      onSurfaceVariant: textSecondary,
      outline: dividerColor,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: bgPage,
      colorScheme: colorScheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: bgPage,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 48,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: textPrimary, size: 20),
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: cardWhite,
        surfaceTintColor: Colors.transparent,
        width: 280,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardWhite,
        surfaceTintColor: Colors.transparent,
        indicatorColor: softBlue,
        height: 58,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            );
          }
          return const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: textPrimary, size: 21);
          }
          return const IconThemeData(color: textSecondary, size: 21);
        }),
      ),
      cardTheme: CardThemeData(
        color: cardWhite,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: dividerColor, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFFAFAFA),
        hintStyle: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 14),
        labelStyle: const TextStyle(color: textSecondary, fontSize: 13.5),
        prefixIconColor: textSecondary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: dividerColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: dividerColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: primaryBlue, width: 1.3),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      dividerTheme: const DividerThemeData(
        color: dividerColor,
        thickness: 0.8,
      ),
    );
  }

  static ThemeData get darkStageTheme => lightTheme;
}
