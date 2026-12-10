import 'package:material_ui/material_ui.dart';

import '../models/keyword_prefs.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// 收集设置：管理收集关键词（白名单）与过滤关键词。
///
/// - 收集关键词：配置后只收集命中至少一个关键词的消息（邮箱渠道生效）
/// - 过滤关键词：命中任一即丢弃
class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({super.key});

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  bool _loading = true;
  bool _saving = false;
  List<String> _collect = const <String>[];
  List<String> _filter = const <String>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    setState(() => _loading = true);
    final prefs = await state.loadPreferences();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _collect = prefs?.collect ?? const <String>[];
      _filter = prefs?.filter ?? const <String>[];
    });
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    setState(() => _saving = true);
    final ok = await state.savePreferences(KeywordPrefs(collect: _collect, filter: _filter));
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '已保存，邮箱收集将按新关键词生效' : (state.error ?? '保存失败，请重试'))),
    );
    if (!ok) state.clearError();
  }

  Future<void> _add(List<String> list, String Function() read, void Function(List<String>) write) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('添加关键词'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '输入关键词后回车或点添加'),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    controller.dispose();
    final word = value?.trim() ?? '';
    if (word.isEmpty || !mounted) return;
    if (list.contains(word)) return;
    setState(() => write(<String>[...list, word]));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('收集设置'),
        actions: <Widget>[
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else
            TextButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? '保存中…' : '保存'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: <Widget>[
                Text(
                  '邮箱收集会按下面的关键词过滤；QQ 群使用团队统一配置的关键词。',
                  style: captionStyleOf(context).copyWith(height: 1.6),
                ),
                const SizedBox(height: 18),
                _KeywordSection(
                  title: '收集关键词（白名单）',
                  subtitle: '配置后，只收集命中至少一个关键词的邮件；留空表示全部收集',
                  keywords: _collect,
                  onAdd: () => _add(_collect, () => '', (value) => _collect = value),
                  onRemove: (word) => setState(() => _collect = _collect.where((w) => w != word).toList()),
                ),
                const SizedBox(height: 18),
                _KeywordSection(
                  title: '过滤关键词（黑名单）',
                  subtitle: '命中任一关键词的邮件直接丢弃（优先于收集关键词）',
                  keywords: _filter,
                  onAdd: () => _add(_filter, () => '', (value) => _filter = value),
                  onRemove: (word) => setState(() => _filter = _filter.where((w) => w != word).toList()),
                ),
              ],
            ),
    );
  }
}

class _KeywordSection extends StatelessWidget {
  const _KeywordSection({
    required this.title,
    required this.subtitle,
    required this.keywords,
    required this.onAdd,
    required this.onRemove,
  });

  final String title;
  final String subtitle;
  final List<String> keywords;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEDEFF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(title, style: titleStyleOf(context))),
              IconButton(
                tooltip: '添加关键词',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: onAdd,
              ),
            ],
          ),
          Text(subtitle, style: captionStyleOf(context)),
          const SizedBox(height: 10),
          if (keywords.isEmpty)
            Text('暂无关键词', style: captionStyleOf(context).copyWith(color: theme.hintColor))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final word in keywords)
                  InputChip(
                    label: Text(word),
                    onDeleted: () => onRemove(word),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
