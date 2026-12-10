import 'package:material_ui/material_ui.dart';

import '../app_config.dart';

/// 七类通知的视觉标识（颜色 + 图标），保证列表、详情、筛选条一致。
class CategoryStyle {
  const CategoryStyle({required this.color, required this.icon});

  final Color color;
  final IconData icon;

  static const CategoryStyle _fallback = CategoryStyle(
    color: Color(0xFF607D8B),
    icon: Icons.notifications_none_outlined,
  );

  static const Map<String, CategoryStyle> _styles = <String, CategoryStyle>{
    '学业考试类': CategoryStyle(color: Color(0xFF2F6BFF), icon: Icons.menu_book_outlined),
    '学科竞赛类': CategoryStyle(color: Color(0xFF7C4DFF), icon: Icons.emoji_events_outlined),
    '文体活动类': CategoryStyle(color: Color(0xFFF57C00), icon: Icons.music_note_outlined),
    '奖助评定类': CategoryStyle(color: Color(0xFF2E7D32), icon: Icons.volunteer_activism_outlined),
    '管理公示类': CategoryStyle(color: Color(0xFF546E7A), icon: Icons.campaign_outlined),
    '征集招新类': CategoryStyle(color: Color(0xFF00897B), icon: Icons.groups_outlined),
    '讲座宣讲类': CategoryStyle(color: Color(0xFF3949AB), icon: Icons.record_voice_over_outlined),
  };

  /// 支持按分类名取样式，未知分类走兜底样式（后端可能写入「其他」）。
  static CategoryStyle of(String category) => _styles[category] ?? _fallback;

  /// 供筛选条使用的完整分类列表。
  static List<String> get all => AppConfig.categories;

  /// 分类名兜底：空字符串显示「未分类」。
  static String label(String category) {
    final value = category.trim();
    return value.isEmpty ? '未分类' : value;
  }
}
