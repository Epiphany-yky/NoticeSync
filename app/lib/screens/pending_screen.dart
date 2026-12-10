import 'package:material_ui/material_ui.dart';

import '../models/notice.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../utils/category_style.dart';
import '../utils/date_time_utils.dart';
import '../widgets/empty_state.dart';
import '../widgets/notice_card.dart';
import 'home_shell.dart';
import 'notice_detail_screen.dart';

/// 待确认区：AI 解析置信度不高的通知在这里人工闭环
/// （pending → published / discarded，见 `项目计划.md`「状态流转」）。
class PendingScreen extends StatefulWidget {
  const PendingScreen({super.key});

  @override
  State<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends State<PendingScreen> {
  bool _busy = false;

  Future<void> _refresh() async {
    final state = AppScope.read(context);
    await state.refreshPending();
    if (!mounted) return;
    showStateError(context, state);
  }

  Future<void> _setStatus(Notice notice, String status, String message) async {
    final state = AppScope.read(context);
    setState(() => _busy = true);
    final ok = await state.setStatus(notice, status);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      showStateError(context, state);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit(Notice notice) async {
    final patch = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => _EditNoticeDialog(notice: notice),
    );
    if (patch == null || !mounted) return;
    final state = AppScope.read(context);
    setState(() => _busy = true);
    final ok = await state.patchNotice(notice, patch);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      showStateError(context, state);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已保存修改')));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final items = state.pending;
    return Scaffold(
      appBar: AppBar(
        title: Text(items.isEmpty ? '待确认' : '待确认 · ${items.length}'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            onPressed: state.loadingPending ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: state.loadingPending && items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const <Widget>[
                  Padding(padding: EdgeInsets.only(top: 120), child: Center(child: CircularProgressIndicator())),
                ],
              )
            : items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const <Widget>[
                  Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: EmptyState(
                      icon: Icons.task_alt_outlined,
                      title: '没有待确认的通知',
                      message: '解析置信度为 medium / low 的通知会进入这里，\n确认后才会出现在通知列表中。',
                    ),
                  ),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 6, bottom: 28),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final notice = items[index];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      NoticeCard(
                        notice: notice,
                        onTap: () => openNoticeDetail(context, notice),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _busy ? null : () => _edit(notice),
                                child: const Text('修改'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _busy
                                    ? null
                                    : () => _setStatus(notice, Notice.statusDiscarded, '已丢弃该通知'),
                                child: const Text('丢弃'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: _busy
                                    ? null
                                    : () => _setStatus(notice, Notice.statusPublished, '已确认发布'),
                                child: const Text('确认'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

/// 人工修改通知字段，返回需要提交给 `PUT /api/notices/{id}` 的 patch。
class _EditNoticeDialog extends StatefulWidget {
  const _EditNoticeDialog({required this.notice});

  final Notice notice;

  @override
  State<_EditNoticeDialog> createState() => _EditNoticeDialogState();
}

class _EditNoticeDialogState extends State<_EditNoticeDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _timeController;
  late final TextEditingController _locationController;
  late final TextEditingController _contentController;
  late String _category;
  DateTime? _startTime;
  DateTime? _endTime;

  @override
  void initState() {
    super.initState();
    final notice = widget.notice;
    _titleController = TextEditingController(text: notice.title);
    _timeController = TextEditingController(text: notice.timeText);
    _locationController = TextEditingController(text: notice.location);
    _contentController = TextEditingController(text: notice.content);
    _category = notice.category;
    _startTime = notice.startAt;
    _endTime = notice.endAt;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _timeController.dispose();
    _locationController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime({required bool isStart}) async {
    final initial = (isStart ? _startTime : _endTime) ?? DateTime.now().add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final combined = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (isStart) {
        _startTime = combined;
      } else {
        _endTime = combined;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('修改通知'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(labelText: '主题'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _timeController,
                decoration: const InputDecoration(labelText: '时间文本', hintText: '11月8日 08:30-12:00'),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDateTime(isStart: true),
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text(_startTime == null ? '选择开始时间' : formatMonthDayTime(_startTime!)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDateTime(isStart: false),
                      icon: const Icon(Icons.timelapse, size: 18),
                      label: Text(_endTime == null ? '选择结束时间' : formatMonthDayTime(_endTime!)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _locationController,
                decoration: const InputDecoration(labelText: '地点'),
              ),
              const SizedBox(height: 16),
              Text('分类', style: captionStyleOf(context)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: <Widget>[
                  for (final category in CategoryStyle.all)
                    ChoiceChip(
                      label: Text(category, style: const TextStyle(fontSize: 12)),
                      selected: _category == category,
                      onSelected: (_) => setState(() => _category = category),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _contentController,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(labelText: '原文 / 内容'),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(
          onPressed: () {
            final patch = <String, dynamic>{
              'category': _category,
              'title': _titleController.text.trim(),
              'time_text': _timeController.text.trim(),
              'location': _locationController.text.trim(),
              'content': _contentController.text.trim(),
              'start_time': _startTime == null ? '' : formatIsoMinute(_startTime!),
              'end_time': _endTime == null ? '' : formatIsoMinute(_endTime!),
            };
            Navigator.of(context).pop(patch);
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
