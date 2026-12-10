import 'package:material_ui/material_ui.dart';

import '../models/notice.dart';
import '../services/calendar_service.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../utils/category_style.dart';
import '../utils/date_time_utils.dart';
import '../widgets/notice_card.dart';
import 'home_shell.dart';

/// 打开通知详情页。
void openNoticeDetail(BuildContext context, Notice notice) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => NoticeDetailScreen(notice: notice)),
  );
}

/// 通知详情：标题、时间、地点、来源、状态、原文，以及复制 / 加日历 / 忽略等动作。
class NoticeDetailScreen extends StatefulWidget {
  const NoticeDetailScreen({super.key, required this.notice});

  final Notice notice;

  @override
  State<NoticeDetailScreen> createState() => _NoticeDetailScreenState();
}

class _NoticeDetailScreenState extends State<NoticeDetailScreen> {
  late Notice _notice = widget.notice;
  String _rawText = '';
  bool _loadingRaw = true;
  bool _busy = false;
  bool _rawLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_rawLoaded) {
      _rawLoaded = true;
      _loadRaw();
    }
  }

  Future<void> _loadRaw() async {
    final state = AppScope.read(context);
    final text = await state.loadRawText(widget.notice);
    if (!mounted) return;
    setState(() {
      _rawText = text;
      _loadingRaw = false;
    });
  }

  Future<void> _copy() async {
    final buffer = StringBuffer()
      ..writeln(_notice.title.isEmpty ? '校园通知' : _notice.title);
    if (_notice.timeLabel.isNotEmpty) buffer.writeln('时间：${_notice.timeLabel}');
    if (_notice.location.trim().isNotEmpty) buffer.writeln('地点：${_notice.location}');
    if (_notice.publisher.trim().isNotEmpty) buffer.writeln('发布人：${_notice.publisher}');
    if (_rawText.trim().isNotEmpty) {
      buffer
        ..writeln()
        ..writeln(_rawText.trim());
    }
    await CalendarService.copyText(buffer.toString());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已复制到剪贴板')));
  }

  Future<void> _addToCalendar() async {
    final ok = await CalendarService.addToCalendar(_notice);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '已打开系统日历' : '该通知没有可用的结构化时间，无法加入日历')),
    );
  }

  Future<void> _changeStatus(String status, String successMessage) async {
    final state = AppScope.read(context);
    setState(() => _busy = true);
    final ok = await state.setStatus(_notice, status);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      showStateError(context, state);
      return;
    }
    setState(() => _notice = _notice.copyWith(status: status));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(successMessage)));
    if (status == Notice.statusDiscarded || status == Notice.statusPublished) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final state = AppScope.read(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这条通知？'),
        content: const Text('删除后无法恢复，如需保留请使用「忽略」。'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await state.deleteNotice(_notice.id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      showStateError(context, state);
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = CategoryStyle.of(_notice.category);
    return Scaffold(
      appBar: AppBar(
        title: const Text('通知详情'),
        actions: <Widget>[
          IconButton(tooltip: '复制', onPressed: _busy ? null : _copy, icon: const Icon(Icons.copy_all_outlined)),
          IconButton(
            tooltip: '加入日历',
            onPressed: _busy ? null : _addToCalendar,
            icon: const Icon(Icons.event_available_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: '更多',
            onSelected: (value) {
              if (value == 'delete') _delete();
            },
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(value: 'delete', child: Text('删除通知')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: style.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(style.icon, size: 14, color: style.color),
                    const SizedBox(width: 5),
                    Text(
                      CategoryStyle.label(_notice.category),
                      style: TextStyle(color: style.color, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: _notice.status),
              const Spacer(),
              Text(_notice.confidenceLabel, style: captionStyleOf(context)),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            _notice.title.isEmpty ? '（无标题通知）' : _notice.title,
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.35),
          ),
          const SizedBox(height: 16),
          _InfoPanel(notice: _notice),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              const Icon(Icons.article_outlined, size: 16),
              const SizedBox(width: 6),
              Text('通知原文', style: titleStyleOf(context)),
              const Spacer(),
              Text(_notice.sourceLabel, style: captionStyleOf(context)),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFEDEFF5)),
            ),
            child: _loadingRaw
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : SelectableText(
                    _rawText.trim().isEmpty ? '（无原文内容）' : _rawText.trim(),
                    style: const TextStyle(fontSize: 14, height: 1.7),
                  ),
          ),
          const SizedBox(height: 22),
          _buildActions(theme),
        ],
      ),
    );
  }

  Widget _buildActions(ThemeData theme) {
    if (_notice.isPending) {
      return Row(
        children: <Widget>[
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _changeStatus(Notice.statusDiscarded, '已忽略该通知'),
              icon: const Icon(Icons.visibility_off_outlined, size: 18),
              label: const Text('忽略'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _changeStatus(Notice.statusPublished, '已确认发布'),
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('确认发布'),
            ),
          ),
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _changeStatus(Notice.statusDiscarded, '已忽略该通知'),
            icon: const Icon(Icons.visibility_off_outlined, size: 18),
            label: const Text('忽略'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy ? null : _addToCalendar,
            icon: const Icon(Icons.calendar_month_outlined, size: 18),
            label: const Text('加入日历'),
          ),
        ),
      ],
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.notice});

  final Notice notice;

  @override
  Widget build(BuildContext context) {
    final rows = <(IconData, String, String)>[
      (Icons.schedule_outlined, '时间', notice.timeLabel),
      if (notice.startAt != null) (Icons.timelapse_outlined, '倒计时', formatRemaining(notice.startAt!)),
      (Icons.place_outlined, '地点', notice.location.trim().isEmpty ? '未填写' : notice.location),
      (Icons.person_outline, '发布人', notice.publisher.trim().isEmpty ? '未填写' : notice.publisher),
      (Icons.hub_outlined, '来源', notice.sourceLabel),
      if (notice.createdAtAt != null)
        (Icons.inbox_outlined, '入库时间', formatMonthDayTime(notice.createdAtAt!)),
    ];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEDEFF5)),
      ),
      child: Column(
        children: <Widget>[
          for (var index = 0; index < rows.length; index++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(rows[index].$1, size: 16, color: const Color(0xFF8B93A7)),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 62,
                    child: Text(
                      rows[index].$2,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF8B93A7)),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      rows[index].$3,
                      style: const TextStyle(fontSize: 13.5, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
