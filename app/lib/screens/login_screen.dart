import 'package:material_ui/material_ui.dart';

import '../app_config.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../utils/validators.dart';
import 'register_screen.dart';

/// 登录页：手机号 + 密码（文档「不登录 QQ」）。
///
/// 首次使用可在「服务器设置」里填写后端地址，默认值见 [AppConfig.defaultApiBaseUrl]。
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _baseUrlController = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  bool _showServerConfig = false;
  bool _baseUrlInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_baseUrlInitialized) {
      _baseUrlInitialized = true;
      _baseUrlController.text = AppScope.read(context).baseUrl;
    }
    // 401 被动退出登录时只提示一次（见 AppState.consumeSessionExpired）。
    final state = AppScope.read(context);
    if (!state.sessionExpired) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!state.consumeSessionExpired()) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('登录已过期，请重新登录')),
      );
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final state = AppScope.read(context);
    setState(() => _submitting = true);
    if (_baseUrlController.text.trim().isNotEmpty && _baseUrlController.text.trim() != state.baseUrl) {
      await state.updateBaseUrl(_baseUrlController.text.trim());
    }
    final ok = await state.login(_phoneController.text.trim(), _passwordController.text);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (!ok) {
      final message = state.error ?? '登录失败，请稍后重试';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      state.clearError();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _buildBrand(theme),
                    const SizedBox(height: 32),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: '手机号',
                        hintText: '11 位手机号',
                        prefixIcon: Icon(Icons.phone_iphone),
                      ),
                      validator: _validatePhone,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: '密码',
                        hintText: '至少 6 位',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _obscure ? '显示密码' : '隐藏密码',
                          icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.length < 6) return '密码至少 6 位';
                        return null;
                      },
                    ),
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('登录'),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) => const RegisterScreen()),
                            ),
                      child: const Text('还没有账号？注册'),
                    ),
                    const SizedBox(height: 8),
                    _buildServerSection(theme),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrand(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.notifications_active_outlined, color: Colors.white, size: 30),
        ),
        const SizedBox(height: 16),
        Text(
          AppConfig.appName,
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(AppConfig.appSlogan, style: captionStyleOf(context).copyWith(height: 1.5)),
      ],
    );
  }

  Widget _buildServerSection(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextButton.icon(
          onPressed: () => setState(() => _showServerConfig = !_showServerConfig),
          icon: Icon(_showServerConfig ? Icons.expand_less : Icons.expand_more, size: 18),
          label: Text(_showServerConfig ? '收起高级设置' : '高级设置'),
        ),
        if (_showServerConfig)
          TextFormField(
            controller: _baseUrlController,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: '服务器地址',
              hintText: AppConfig.defaultApiBaseUrl,
              helperText: '一般不用改，默认已指向部署好的服务器',
              prefixIcon: const Icon(Icons.dns_outlined),
            ),
          ),
      ],
    );
  }

  String? _validatePhone(String? value) => validatePhone(value);
}
