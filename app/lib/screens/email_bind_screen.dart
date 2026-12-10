import 'package:material_ui/material_ui.dart';

import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../utils/validators.dart';

/// 绑定邮箱：QQ 邮箱地址 + 授权码，对接 `POST /api/email/bind` / `DELETE /api/email/unbind`。
///
/// 后端每 30～60 秒自动增量收件，解析后的邮件通知进入「待确认」。
class EmailBindScreen extends StatefulWidget {
  const EmailBindScreen({super.key});

  @override
  State<EmailBindScreen> createState() => _EmailBindScreenState();
}

class _EmailBindScreenState extends State<EmailBindScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _authCodeController = TextEditingController();
  bool _submitting = false;
  bool _showGuide = false;

  @override
  void dispose() {
    _emailController.dispose();
    _authCodeController.dispose();
    super.dispose();
  }

  Future<void> _bind() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final state = AppScope.read(context);
    setState(() => _submitting = true);
    final ok = await state.bindEmail(
      email: _emailController.text.trim(),
      authCode: _authCodeController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (!ok) {
      final message = state.error ?? '绑定失败，请稍后重试';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      state.clearError();
      return;
    }
    _authCodeController.clear();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('邮箱绑定成功，之后会自动收取通知邮件')));
  }

  Future<void> _unbind() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('解绑邮箱？'),
        content: const Text('解绑后不再自动收取该邮箱的通知，已入库的通知不受影响。'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('解绑')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final state = AppScope.read(context);
    setState(() => _submitting = true);
    final ok = await state.unbindEmail();
    if (!mounted) return;
    setState(() => _submitting = false);
    if (!ok) {
      final message = state.error ?? '解绑失败，请稍后重试';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      state.clearError();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已解绑邮箱')));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final boundEmail = state.boundEmail;
    return Scaffold(
      appBar: AppBar(title: const Text('绑定邮箱')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F5FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD6E4FF)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.mark_email_unread_outlined, size: 20, color: Color(0xFF2F6BFF)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '绑定后，服务器会定时收取该邮箱里的校园通知邮件，解析后进入「待确认」或「通知」列表。'
                      '授权码只用于收件，不会用于发信。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.6),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (boundEmail != null) ...<Widget>[
              Text('已绑定的邮箱', style: titleStyleOf(context)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFEDEFF5)),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.alternate_email, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(boundEmail, style: const TextStyle(fontSize: 14.5)),
                    ),
                    TextButton(
                      onPressed: _submitting ? null : _unbind,
                      child: const Text('解绑'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('更换邮箱', style: titleStyleOf(context)),
              const SizedBox(height: 8),
            ] else
              Text('填写邮箱信息', style: titleStyleOf(context)),
            const SizedBox(height: 10),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'QQ 邮箱地址',
                hintText: '例如 123456789@qq.com',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: (value) => validateEmail(value),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _authCodeController,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _bind(),
              decoration: const InputDecoration(
                labelText: '邮箱授权码',
                hintText: 'QQ 邮箱设置里生成的 16 位授权码',
                prefixIcon: Icon(Icons.key_outlined),
              ),
              validator: (value) => validateAuthCode(value),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _submitting ? null : _bind,
              icon: _submitting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.link),
              label: Text(boundEmail == null ? '绑定邮箱' : '绑定新的邮箱'),
            ),
            const SizedBox(height: 22),
            InkWell(
              onTap: () => setState(() => _showGuide = !_showGuide),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: <Widget>[
                    Icon(_showGuide ? Icons.expand_less : Icons.expand_more, size: 18),
                    const SizedBox(width: 4),
                    Text('如何生成授权码', style: titleStyleOf(context)),
                  ],
                ),
              ),
            ),
            if (_showGuide) const _AuthCodeGuide(),
          ],
        ),
      ),
    );
  }
}

class _AuthCodeGuide extends StatelessWidget {
  const _AuthCodeGuide();

  static const List<String> _steps = <String>[
    '电脑浏览器打开 mail.qq.com，登录要绑定的 QQ 邮箱',
    '右上角「设置」→「账号」→ 找到「POP3/IMAP/SMTP 服务」',
    '开启「IMAP/SMTP 服务」，按提示用手机发送短信验证',
    '验证通过后页面会显示一串授权码（16 位字母），复制它',
    '回到本页粘贴授权码，点「绑定邮箱」即可',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE7E9F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (var index = 0; index < _steps.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${index + 1}.',
                    style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(_steps[index], style: theme.textTheme.bodySmall?.copyWith(height: 1.6)),
                  ),
                ],
              ),
            ),
          Text(
            '注意：授权码不是 QQ 密码，泄露后请在邮箱设置里「删除授权码」重新生成。',
            style: theme.textTheme.bodySmall?.copyWith(color: const Color(0xFFB26A00), height: 1.6),
          ),
        ],
      ),
    );
  }
}
