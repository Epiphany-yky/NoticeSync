/// 表单校验工具（纯函数，便于单元测试）。
library;

final RegExp _emailPattern = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');

/// 邮箱地址校验，返回 null 表示通过。
String? validateEmail(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return '请填写邮箱地址';
  if (!_emailPattern.hasMatch(text)) return '邮箱格式不正确';
  return null;
}

/// 邮箱授权码校验：QQ 邮箱授权码通常 16 位，这里只做长度与空值检查，
/// 具体是否有效由后端校验并返回「授权码无效」。
String? validateAuthCode(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return '请填写授权码';
  if (text.replaceAll(' ', '').length < 6) return '授权码不完整，请重新复制';
  return null;
}

/// 手机号校验（与 `server/core/auth.js` 的规则保持一致）。
String? validatePhone(String? value) {
  final text = (value ?? '').trim();
  if (!RegExp(r'^1\d{10,14}$').hasMatch(text)) return '请输入正确的手机号';
  return null;
}

/// 密码校验。
String? validatePassword(String? value) {
  if (value == null || value.length < 6) return '密码至少 6 位';
  return null;
}
