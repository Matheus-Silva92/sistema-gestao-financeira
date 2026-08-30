import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guarda o token JWT e os dados do usuário logado.
///
/// No site web existe uma única sessão (localStorage `tc_token` /
/// `tc_usuario`, gerenciada por frontend/auth.js) reaproveitada pelos dois
/// módulos. O app Flutter reproduz exatamente isso: um único token,
/// guardado uma vez, usado nas chamadas para os dois backends.
class TokenStorage {
  TokenStorage._();
  static const _storage = FlutterSecureStorage();

  static const _tokenKey = 'auth_token';
  static const _userKey = 'auth_usuario';

  static Future<void> saveToken(String token) =>
      _storage.write(key: _tokenKey, value: token);

  static Future<String?> getToken() => _storage.read(key: _tokenKey);

  static Future<void> saveUserJson(String json) =>
      _storage.write(key: _userKey, value: json);

  static Future<String?> getUserJson() => _storage.read(key: _userKey);

  static Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
  }
}
