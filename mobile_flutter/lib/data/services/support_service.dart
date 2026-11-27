import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/support_models.dart';

/// Matches user support endpoints in `tickets.ts` (`/support/tickets`)
/// and `respondent-cases.ts` (`/support/disputes`).
class SupportService {
  SupportService(this._dio);
  final Dio _dio;

  Future<List<SupportTicket>> listTickets({int offset = 0, String status = ''}) async {
    final response = await _dio.get<List<dynamic>>(
      '/support/tickets',
      queryParameters: {
        'offset': offset,
        if (status.isNotEmpty) 'status': status,
      },
    );
    return (response.data ?? const [])
        .map((e) => SupportTicket.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<SupportTicket> createTicket({
    required String subject,
    required String category,
    String? bookingId,
    required String message,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/support/tickets',
      data: {
        'subject': subject.trim(),
        'category': category,
        'bookingId': (bookingId != null && bookingId.trim().isNotEmpty)
            ? bookingId.trim()
            : null,
        'message': message.trim(),
      },
    );
    return SupportTicket.fromJson(response.data!);
  }

  Future<SupportTicket> getTicket(String ticketId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/support/tickets/${Uri.encodeComponent(ticketId)}',
    );
    return SupportTicket.fromJson(response.data!);
  }

  Future<List<TicketMessage>> getMessages(String ticketId, {int? before}) async {
    final response = await _dio.get<List<dynamic>>(
      '/support/tickets/${Uri.encodeComponent(ticketId)}/messages',
      queryParameters: before == null ? null : {'before': before},
    );
    return (response.data ?? const [])
        .map((e) => TicketMessage.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> reply(String ticketId, String text) async {
    await _dio.post<void>(
      '/support/tickets/${Uri.encodeComponent(ticketId)}/messages',
      data: {'text': text.trim()},
    );
  }

  Future<SupportTicket> fileDispute({
    required String ticketId,
    required double amount,
    required String reason,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/support/tickets/${Uri.encodeComponent(ticketId)}/dispute',
      data: {'amount': amount, 'reason': reason.trim()},
    );
    return SupportTicket.fromJson(response.data!);
  }

  Future<List<TicketEvidence>> listAttachments(String ticketId) async {
    final response = await _dio.get<List<dynamic>>(
      '/support/tickets/${Uri.encodeComponent(ticketId)}/attachments',
    );
    return (response.data ?? const [])
        .map((e) => TicketEvidence.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> uploadAttachment(String ticketId, File file) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(file.path),
    });
    await _dio.post<void>(
      '/support/tickets/${Uri.encodeComponent(ticketId)}/attachments',
      data: formData,
    );
  }

  Future<Uint8List> downloadAttachment(String ticketId, String fileId) async {
    final response = await _dio.get<List<int>>(
      '/support/tickets/${Uri.encodeComponent(ticketId)}/attachments/${Uri.encodeComponent(fileId)}',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const []);
  }

  Future<List<RespondentCase>> listRespondentDisputes({int offset = 0}) async {
    final response = await _dio.get<List<dynamic>>(
      '/support/disputes',
      queryParameters: {'offset': offset},
    );
    return (response.data ?? const [])
        .map((e) => RespondentCase.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<RespondentCase> replyToRespondentDispute(String caseId, String text) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/support/disputes/${Uri.encodeComponent(caseId)}/reply',
      data: {'text': text.trim()},
    );
    return RespondentCase.fromJson(response.data!);
  }
}

final supportServiceProvider = Provider<SupportService>((ref) {
  return SupportService(ref.watch(dioProvider));
});
