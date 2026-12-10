import 'package:material_ui/material_ui.dart';

import '../models/notice.dart';
import '../theme/app_theme.dart';
import '../utils/category_style.dart';

/// 通知列表卡片：分类、状态、标题、时间、地点、来源。
///
/// 字段展示严格对应文档「单条通知显示标题/时间/地点/来源/状态」的要求。
class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.notice, this.onTap, this.trailing});

  final Notice notice;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final style = CategoryStyle.of(notice.category);
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFEDEFF5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  _CategoryPill(label: CategoryStyle.label(notice.category), style: style),
                  const SizedBox(width: 8),
                  StatusBadge(status: notice.status),
                  const Spacer(),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 10),
              Text(
                notice.title.isEmpty ? '（无标题通知）' : notice.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              _MetaRow(
                icon: Icons.schedule_outlined,
                text: notice.timeLabel,
                emphasize: notice.startAt != null,
              ),
              if (notice.location.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                _MetaRow(icon: Icons.place_outlined, text: notice.location),
              ],
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Icon(Icons.hub_outlined, size: 14, color: theme.colorScheme.outline),
                  const SizedBox(width: 4),
                  Text(notice.sourceLabel, style: captionStyleOf(context)),
                  if (notice.publisher.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(width: 10),
                    Icon(Icons.person_outline, size: 14, color: theme.colorScheme.outline),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        notice.publisher,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: captionStyleOf(context),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({required this.label, required this.style});

  final String label;
  final CategoryStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(style.icon, size: 13, color: style.color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, color: style.color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// 状态徽标：待确认 / 已发布 / 已忽略。
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (Color color, String label) = switch (status) {
      Notice.statusPublished => (const Color(0xFF2E7D32), '已发布'),
      Notice.statusPending => (const Color(0xFFB26A00), '待确认'),
      Notice.statusDiscarded => (const Color(0xFF757575), '已忽略'),
      _ => (const Color(0xFF607D8B), status),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w500)),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.icon, required this.text, this.emphasize = false});

  final IconData icon;
  final String text;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Icon(icon, size: 15, color: emphasize ? theme.colorScheme.primary : theme.colorScheme.outline),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: emphasize ? theme.colorScheme.primary : const Color(0xFF4B5563),
              fontWeight: emphasize ? FontWeight.w500 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}
