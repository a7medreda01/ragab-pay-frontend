import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/account_models.dart';
import 'auth_service.dart';

/// Matches `account-profile.ts`, `notifications.ts`, `verification.ts`, and `corporate.ts`.
class AccountService {
  AccountService(this._dio);
  final Dio _dio;

  Future<String> getPhone() async {
    final response = await _dio.get<Map<String, dynamic>>('/account/phone');
    return (response.data?['phone'] ?? '').toString();
  }

  Future<String> savePhone(String phone) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/account/phone',
      data: jsonEncode(phone),
      options: Options(contentType: Headers.jsonContentType),
    );
    return (response.data?['phone'] ?? '').toString();
  }

  Future<String> uploadProfileImage(File imageFile) async {
    final formData = FormData.fromMap({
      'image': await MultipartFile.fromFile(imageFile.path),
    });
    final response = await _dio.post<Map<String, dynamic>>(
      '/account/phone/profile-image',
      data: formData,
    );
    return (response.data?['profileImageUrl'] ?? '').toString();
  }

  Future<int> getUnreadNotificationCount() async {
    final response = await _dio.get<dynamic>('/notifications/unread');
    final data = response.data;
    if (data is num) return data.toInt();
    if (data is Map<String, dynamic>) {
      return (data['unread'] as num? ?? data['count'] as num? ?? 0).toInt();
    }
    return 0;
  }

  Future<NotificationInbox> getNotifications({int? before}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/notifications',
      queryParameters: before == null ? null : {'before': before},
    );
    return NotificationInbox.fromJson(response.data ?? const {});
  }

  Future<void> markNotificationRead({int? id}) async {
    await _dio.post<void>(
      '/notifications/read',
      queryParameters: id == null ? null : {'id': id},
    );
  }

  Future<VerificationStatus?> getMyVerification() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/kyc/me');
      if (response.data == null) return null;
      return VerificationStatus.fromJson(response.data!);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<VerificationStatus> submitKyc({
    required String documentType,
    required File frontFile,
    File? backFile,
  }) async {
    final formData = FormData.fromMap({
      'documentType': documentType,
      'front': await MultipartFile.fromFile(frontFile.path),
      if (backFile != null) 'back': await MultipartFile.fromFile(backFile.path),
    });
    final response = await _dio.post<Map<String, dynamic>>('/kyc', data: formData);
    return VerificationStatus.fromJson(response.data!);
  }

  Future<void> activateHostAccount() async {
    await _dio.post<void>('/host/account/activate', data: const {});
  }

  Future<List<CorporateContract>> listCorporateContracts({int offset = 0}) async {
    final response = await _dio.get<List<dynamic>>(
      '/corporate/contracts',
      queryParameters: {'offset': offset},
    );
    return (response.data ?? const [])
        .map((e) => CorporateContract.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<CorporateContract> getCorporateContract(String contractId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/corporate/contracts/${Uri.encodeComponent(contractId)}',
    );
    return CorporateContract.fromJson(response.data!);
  }
}

final accountServiceProvider = Provider<AccountService>((ref) {
  return AccountService(ref.watch(dioProvider));
});

/// Polls `GET /api/v1/notifications/unread` every 30s while authenticated (mirrors `app.ts`).
class UnreadNotificationsNotifier extends Notifier<int> {
  Timer? _timer;

  @override
  int build() {
    final isAuthenticated = ref.watch(authProvider.select((s) => s.isAuthenticated));
    _timer?.cancel();
    _timer = null;

    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });

    if (!isAuthenticated) return 0;

    Future.microtask(refresh);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
    return 0;
  }

  Future<void> refresh() async {
    if (!ref.read(authProvider).isAuthenticated) {
      state = 0;
      return;
    }
    try {
      final count = await ref.read(accountServiceProvider).getUnreadNotificationCount();
      state = count < 0 ? 0 : count;
    } catch (_) {
      // Keep last known unread badge silently on transient failure.
    }
  }

  void setCount(int count) {
    state = count < 0 ? 0 : count;
  }
}

final unreadNotificationsProvider =
    NotifierProvider<UnreadNotificationsNotifier, int>(UnreadNotificationsNotifier.new);
