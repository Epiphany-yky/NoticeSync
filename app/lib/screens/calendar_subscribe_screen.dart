import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/calendar_subscription.dart';
import '../services/calendar_service.dart';
import '../services/ics_builder.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';

/// 订阅日历：从 `GET /api/calendar/subscribe` 取带私有 token 的订阅链接，
/// 用户复制到系统日历的「从链接订阅」，后端新增通知后日历自动更新。
class CalendarSubscribeScreen extends StatefulWidget {
  const CalendarSubscribeScreen({super.key});

  @override
  State<CalendarSubscribeScreen> createState() => _CalendarSubscribeScreenState();
}

class _CalendarSubscribeScreenState extends State<CalendarSubscribeScreen> {
  bool _loading = true;
  bool _exporting = false;
  String? _error;
  CalendarSubscription? _subscription;

  static const List<String> _defaultSteps = <String>[
    '复制下面的订阅链接',
    '打开系统日历 → 添加日历 → 从链接订阅',
    '粘贴链接并保存，之后新的通知会自动出现在日历里',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final state = AppScope.read(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    final subscription = await state.loadCalendarSubscription();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _subscription = subscription;
      _error = subscription == null ? (state.error ?? '获取订阅链接失败') : null;
    });
    state.clearError();
  }

  Future<void> _copyLink() async {
    final url = _subscription?.url ?? '';
    if (url.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('订阅链接已复制')));
  }

  Future<void> _exportLocalIcs() async {
    final state = AppScope.read(context);
    final notices = state.notices.where((notice) => notice.startAt != null).toList(growable: false);
    if (notices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('暂无可导出的通知（需要结构化时间）')));
      return;
    }
    setState(() => _exporting = true);
    try {
      final content = IcsBuilder.buildCalendar(notices);
      final path = await CalendarService.writeCalendarFile(content, IcsBuilder.suggestFileName(DateTime.now()));
      if (!mounted) return;
      setState(() => _exporting = false);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('已导出本地 ICS'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('共 ${notices.length} 条通知，文件路径：', style: captionStyleOf(context)),
              const SizedBox(height: 6),
              SelectableText(path, style: const TextStyle(fontSize: 12.5)),
              const SizedBox(height: 12),
              Text(
                '本地导出是一次性快照，不会自动更新；需要自动同步请用上面的订阅链接。',
                style: captionStyleOf(context).copyWith(height: 1.6),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(ClipboardData(text: content));
                messenger.showSnackBar(const SnackBar(content: Text('ICS 内容已复制')));
              },
              child: const Text('复制内容'),
            ),
            FilledButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('知道了')),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('订阅日历'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final subscription = _subscription;
    if (subscription == null) {
      return ListView(
        padding: const EdgeInsets.only(top: 32),
        children: <Widget>[
          EmptyState(
            icon: Icons.link_off,
            title: '暂时拿不到订阅链接',
            message: _error ?? '请稍后重试',
            actionLabel: '重试',
            onAction: _load,
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: _exporting ? null : _exportLocalIcs,
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('高级：导出本地 .ics 文件'),
            ),
          ),
        ],
      );
    }
    final steps = subscription.instructions.isEmpty ? _defaultSteps : subscription.instructions;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFEDEFF5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.event_repeat_outlined, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 6),
                  Text('我的订阅链接', style: titleStyleOf(context)),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F6FA),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  subscription.url,
                  style: const TextStyle(fontSize: 12.5, height: 1.5, fontFamily: 'monospace'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _copyLink,
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                  label: const Text('复制链接'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('怎么添加到系统日历', style: titleStyleOf(context)),
        const SizedBox(height: 8),
        for (var index = 0; index < steps.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 20,
                  height: 20,
                  margin: const EdgeInsets.only(top: 1),
                  decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(fontSize: 11, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(steps[index], style: const TextStyle(fontSize: 13.5, height: 1.6)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7E6),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFF5D9A8)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(Icons.lock_outline, size: 18, color: Color(0xFFB26A00)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '链接里包含你的私有 token，拿到链接的人就能看到你的通知，请不要分享给他人。'
                  '如果链接泄露，在网页端重新生成即可让旧链接失效。',
                  style: theme.textTheme.bodySmall?.copyWith(color: const Color(0xFF8A5300), height: 1.6),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Center(
          child: TextButton.icon(
            onPressed: _exporting ? null : _exportLocalIcs,
            icon: _exporting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_outlined, size: 18),
            label: const Text('高级：导出本地 .ics 文件'),
          ),
        ),
      ],
    );
  }
}
