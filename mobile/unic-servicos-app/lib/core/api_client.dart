import 'package:dio/dio.dart';
import 'app_config.dart';
import 'token_storage.dart';

/// Exceção padronizada, equivalente ao tratamento de erro do api.js
/// (front-end web sempre lê `erro` do corpo JSON de resposta).
class ApiException implements Exception {
  final String mensagem;
  final int? statusCode;
  /// Corpo JSON de erro devolvido pelo backend (equivalente a `err.dados`
  /// no front-end web), usado por exemplo para checar
  /// `dados['conta_nao_encontrada'] == true` no login com Google.
  final Map<String, dynamic>? dados;
  ApiException(this.mensagem, {this.statusCode, this.dados});
  @override
  String toString() => mensagem;
}

/// Cliente HTTP único por módulo. Anexa automaticamente o header
/// `Authorization: Bearer <token>` em toda requisição autenticada,
/// reproduzindo o comportamento do public/js/api.js e frontend/app.js.
class ApiClient {
  final AppModule module;
  late final Dio dio;

  ApiClient(this.module) {
    final baseUrl = module == AppModule.cheque
        ? AppConfig.chequeBaseUrl
        : AppConfig.financeiroBaseUrl;

    dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      headers: {'Content-Type': 'application/json'},
    ));

    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        // Token único, compartilhado pelos dois módulos (ver TokenStorage).
        final token = await TokenStorage.getToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (DioException e, handler) {
        handler.next(e);
      },
    ));
  }

  Map<String, dynamic>? _extrairDados(DioException e) {
    final data = e.response?.data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  String _extrairErro(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['erro'] != null) return data['erro'].toString();
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'Tempo de conexão esgotado. Verifique sua internet.';
    }
    if (e.response?.statusCode == 401 || e.response?.statusCode == 403) {
      return 'Sessão inválida ou expirada. Faça login novamente.';
    }
    return 'Erro de conexão com o servidor.';
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    try {
      final r = await dio.get(path, queryParameters: query);
      return r.data;
    } on DioException catch (e) {
      throw ApiException(_extrairErro(e),
          statusCode: e.response?.statusCode, dados: _extrairDados(e));
    }
  }

  Future<dynamic> post(String path, {Map<String, dynamic>? data}) async {
    try {
      final r = await dio.post(path, data: data);
      return r.data;
    } on DioException catch (e) {
      throw ApiException(_extrairErro(e),
          statusCode: e.response?.statusCode, dados: _extrairDados(e));
    }
  }

  Future<dynamic> put(String path, {Map<String, dynamic>? data}) async {
    try {
      final r = await dio.put(path, data: data);
      return r.data;
    } on DioException catch (e) {
      throw ApiException(_extrairErro(e),
          statusCode: e.response?.statusCode, dados: _extrairDados(e));
    }
  }

  Future<dynamic> patch(String path, {Map<String, dynamic>? data}) async {
    try {
      final r = await dio.patch(path, data: data);
      return r.data;
    } on DioException catch (e) {
      throw ApiException(_extrairErro(e),
          statusCode: e.response?.statusCode, dados: _extrairDados(e));
    }
  }

  Future<dynamic> delete(String path) async {
    try {
      final r = await dio.delete(path);
      return r.data;
    } on DioException catch (e) {
      throw ApiException(_extrairErro(e),
          statusCode: e.response?.statusCode, dados: _extrairDados(e));
    }
  }
}
