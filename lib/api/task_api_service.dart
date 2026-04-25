import 'package:dio/dio.dart';
import 'package:either_dart/either.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Обеспечивает всё взаимодействие с REST API KPI Drive.
///
/// Эндпоинт сохранения принимает ровно одну пару field_name / field_value
/// за запрос, поэтому обновление нескольких полей требует нескольких вызовов.
/// Bloc координирует их в двух фазах (сначала parent_id, затем order),
/// чтобы избежать конфликтов ограничений на сервере.
class TaskApiService {
  static const String _baseUrl = 'https://api.dev.kpi-drive.ru/_api';
  static String get _token => dotenv.env['BEARER_TOKEN'] ?? (throw Exception('API_TOKEN not set in .env'));

  final Dio _dio;

  TaskApiService({Dio? dio})
    : _dio = dio ?? 
      Dio(
        BaseOptions(
          baseUrl: _baseUrl,
          headers: {
            'Authorization': 'Bearer $_token'
          }
        )
      );
  
  Future<Either<String, List<Map<String, dynamic>>>> fetchTasks({
    String periodStart = '2026-04-01',
    String periodEnd = '2026-04-30',
    String periodKey = 'month',
    int requestedMoId = 42,
    String behaviourKey = 'task,kpi_task',
    int authUserId = 40 }) async {
    try {
      final formData = FormData.fromMap({
        'period_start': periodStart,
        'period_end': periodEnd,
        'period_key': periodKey,
        'requested_mo_id': requestedMoId,
        'behaviour_key': behaviourKey,
        'with_result': 'false',
        'response_fields':'name,indicator_to_mo_id,parent_id,order',
        'auth_user_id': authUserId,
      });

      final response = await _dio.post(
        '/indicators/get_mo_indicators',
        data: formData
      );

      return _parseResponse(response);
    } on DioException catch (e) {
      return Left(_handleDioError(e));
    } catch (e) {
      return Left('Unexpected error: $e');
    }
  }   

  Either<String, List<Map<String, dynamic>>> _parseResponse(Response response) {
    final body = response.data;
    if (body == null) return const Left('Empty response body');

    final status = body['STATUS'];
    if (status != 'OK') {
      final errors = body['MESSAGES']?['error'];
      final message = (errors is List && errors.isNotEmpty)
          ? errors.join(', ')
          : 'Unknown API error';
      return Left('API error [$status]: $message');
    }

    final rows = body['DATA']?['rows'];
    if (rows == null || rows is! List) {
      return const Left('No rows in response');
    }

    return Right(rows.whereType<Map<String, dynamic>>().toList());
  }


  /// Сохраняет одно поле для одной задачи.
  /// Порядок вызовов — ответственность вызывающего: parent_id должен быть
  /// записан раньше order, иначе сервер применит order в контексте неправильной папки.
  Future<Either<String, void>> saveTaskField({
    required int indicatorToMoId,
    required String fieldName,
    required String fieldValue,
    int authUserId = 40,
  }) async {
    try {
      final formData = FormData()
        ..fields.addAll([
          const MapEntry('period_start', '2026-04-01'),
          const MapEntry('period_end', '2026-04-30'),
          const MapEntry('period_key', 'month'),
          MapEntry('indicator_to_mo_id', indicatorToMoId.toString()),
          MapEntry('field_name', fieldName),
          MapEntry('field_value', fieldValue),
          MapEntry('auth_user_id', authUserId.toString()),
        ]);

      final response = await _dio.post(
        '/indicators/save_indicator_instance_field',
        data: formData,
      );

      final body = response.data;
      if (body == null) return const Left('Empty response body');
      final status = body['STATUS'];
      if (status != 'OK') {
        final errors = body['MESSAGES']?['error'];
        final message = (errors is List && errors.isNotEmpty)
            ? errors.join(', ')
            : 'Unknown API error';
        return Left('API error [$status]: $message');
      }
      return const Right(null);
    } on DioException catch (e) {
      return Left(_handleDioError(e));
    } catch (e) {
      return Left('Unexpected error: $e');
    }
  }

  String _handleDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Request timed out';
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode;
        final msg = e.response?.data?['MESSAGES']?['error'];
        return 'Server error $code: $msg';
      case DioExceptionType.connectionError:
        // В браузере ошибки CORS проявляются как ошибки соединения
        return 'Connection failed. On web this is likely a CORS issue — the API server must allow cross-origin requests.';
      default:
        return 'Network error: ${e.message}';
    }
  }
}