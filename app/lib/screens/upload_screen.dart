import 'package:material_ui/material_ui.dart';

import '../models/parsed_draft.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../utils/category_style.dart';
import '../utils/date_time_utils.dart';
import 'home_shell.dart';

/// 主动上传页：粘贴通知原文 → 智能识别 → 人工确认 → 入库。
///
/// 对应文档中的两个接口：
/// - `POST /api/parse` 只返回解析建议，不保存；
/// - `POST /api/notices` 入库，source 为 `upload`，status 为 `published`。
class UploadScreen extends StatefulWidget {
  const UploadScreen({super.key});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  final _formKey = GlobalKey<FormState>();
  final _contentController = TextEditingController();
  final _publisherController = TextEditingController();
  final _titleController = TextEditingController();
  final _timeController = TextEditingController();
  final _locationController = TextEditingController();

  String _category = CategoryStyle.all.first;
  DateTime? _startTime;
  DateTime? _endTime;
  ParsedDraft? _draft;
  bool _parsing = false;
  bool _saving = false;
  bool _nonNotice = false;

  @override
  void dispose() {
    _contentController.dispose();
    _publisherController.dispose();
    _titleController.dispose();
    _timeController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _recognize() async {
    final text = _contentController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先粘贴通知原文')));
      return;
    }
    final state = AppScope.read(context);
    setState(() {
      _parsing = true;
      _nonNotice = false;
    });
    final draft = await state.parseText(text, publisher: _publisherController.text.trim());
    if (!mounted) return;
    if (state.error != null) {
      setState(() => _parsing = false);
      showStateError(context, state);
      return;
    }
    setState(() {
      _parsing = false;
      _draft = draft;
      _nonNotice = draft == null;
      if (draft != null) {
        if (draft.category.isNotEmpty) _category = draft.category;
        if (draft.title.isNotEmpty) _titleController.text = draft.title;
        if (draft.timeText.isNotEmpty) _timeController.text = draft.timeText;
        if (draft.location.isNotEmpty) _locationController.text = draft.location;
        _startTime = parseNoticeTime(draft.startTime);
        _endTime = parseNoticeTime(draft.endTime);
      }
    });
    if (draft == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('后端判定这不是一条通知，可手动填写后直接入库')),
      );
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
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

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final state = AppScope.read(context);
    final confidence = (_draft?.confidence ?? '').isEmpty ? 'high' : _draft!.confidence;
    final payload = <String, dynamic>{
      'category': _category,
      'title': _titleController.text.trim(),
      'publisher': _publisherController.text.trim(),
      'content': _contentController.text.trim(),
      'time_text': _timeController.text.trim(),
      'start_time': _startTime == null ? '' : formatIsoMinute(_startTime!),
      'end_time': _endTime == null ? '' : formatIsoMinute(_endTime!),
      'location': _locationController.text.trim(),
      'source': 'upload',
      'confidence': confidence,
      'status': 'published',
    };
    setState(() => _saving = true);
    final result = await state.createNotice(payload);
    if (!mounted) return;
    setState(() => _saving = false);
    if (result == null) {
      showStateError(context, state);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.duplicated ? '已存在相同通知（标题 + 日期去重），未重复入库' : '已入库，可在「通知」中查看'),
      ),
    );
    _reset();
  }

  void _reset() {
    setState(() {
      _contentController.clear();
      _publisherController.clear();
      _titleController.clear();
      _timeController.clear();
      _locationController.clear();
      _category = CategoryStyle.all.first;
      _startTime = null;
      _endTime = null;
      _draft = null;
      _nonNotice = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('主动上传'),
        actions: <Widget>[
          TextButton(
            onPressed: _saving ? null : _reset,
            child: const Text('清空'),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: <Widget>[
            Text('粘贴通知原文', style: titleStyleOf(context)),
            const SizedBox(height: 4),
            Text('支持从 QQ 群直接复制的消息，AI 优先解析、规则兜底。', style: captionStyleOf(context)),
            const SizedBox(height: 10),
            TextFormField(
              controller: _contentController,
              minLines: 5,
              maxLines: 10,
              decoration: const InputDecoration(
                hintText: '例如：【讲座通知】11月8日 08:30，星湖楼305报告厅……',
                alignLabelWithHint: true,
              ),
              validator: (value) {
                if ((value ?? '').trim().isEmpty) return '请粘贴通知原文';
                return null;
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextFormField(
                    controller: _publisherController,
                    decoration: const InputDecoration(labelText: '发布人（可选）'),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  height: 48,
                  child: FilledButton.tonalIcon(
                    onPressed: _parsing ? null : _recognize,
                    icon: _parsing
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome, size: 18),
                    label: const Text('智能识别'),
                  ),
                ),
              ],
            ),
            if (_draft != null) _RecognitionBanner(draft: _draft!),
            if (_nonNotice) _nonNoticeBanner(theme),
            const SizedBox(height: 20),
            Text('识别结果（可修改）', style: titleStyleOf(context)),
            const SizedBox(height: 10),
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
            TextFormField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: '主题'),
              validator: (value) {
                if ((value ?? '').trim().isEmpty) return '请填写主题';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _timeController,
              decoration: const InputDecoration(labelText: '时间文本（可选）', hintText: '11月8日 08:30-12:00'),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(isStart: true),
                    icon: const Icon(Icons.schedule, size: 18),
                    label: Text(_startTime == null ? '开始时间' : formatMonthDayTime(_startTime!)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(isStart: false),
                    icon: const Icon(Icons.timelapse, size: 18),
                    label: Text(_endTime == null ? '结束时间' : formatMonthDayTime(_endTime!)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _locationController,
              decoration: const InputDecoration(labelText: '地点（可选）'),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check),
              label: const Text('确认入库'),
            ),
            const SizedBox(height: 8),
            Text(
              '入库后状态为「已发布」，来源标记为「主动上传」。',
              textAlign: TextAlign.center,
              style: captionStyleOf(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _nonNoticeBanner(ThemeData theme) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFF5D9A8)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.info_outline, size: 18, color: Color(0xFFB26A00)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '后端判定为「非通知」，请手动补全字段后入库，或检查原文是否完整。',
              style: theme.textTheme.bodySmall?.copyWith(color: const Color(0xFF8A5300), height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecognitionBanner extends StatelessWidget {
  const _RecognitionBanner({required this.draft});

  final ParsedDraft draft;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.check_circle_outline, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '识别完成：${draft.confidenceLabel}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
