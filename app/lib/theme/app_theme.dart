import 'package:material_ui/material_ui.dart';

import '../app_config.dart';

/// 全局主题：浅色底 + 蓝色主色，卡片圆角，输入框统一描边。
ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF2F6BFF),
    brightness: Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF5F6FA),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: Colors.white,
      foregroundColor: Color(0xFF1F2430),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E5EE)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E5EE)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.primary, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerTheme: const DividerThemeData(space: 1, thickness: 1, color: Color(0xFFEDEFF5)),
  );
}

/// 统一页面标题样式。
TextStyle titleStyleOf(BuildContext context) {
  return Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600);
}

/// 次要说明文字样式。
TextStyle captionStyleOf(BuildContext context) {
  return Theme.of(context).textTheme.bodySmall!.copyWith(color: const Color(0xFF6B7280));
}

/// 页面统一最大宽度，避免平板/桌面端内容过宽。
const double kContentMaxWidth = 720;

/// App 名称常量导出，供组件使用。
const String kAppName = AppConfig.appName;
