/// Matches `Ticket`, `Dispute`, `Evidence`, `Message` (`tickets.ts`)
/// and `RespondentCase` (`respondent-cases.ts`).
class SupportDispute {
  const SupportDispute({
    required this.claimedAmount,
    required this.reason,
    this.awardedAmount,
    this.decisionNote,
    this.response,
    this.settlementRecordedAt,
  });

  final double claimedAmount;
  final String reason;
  final double? awardedAmount;
  final String? decisionNote;
  final String? response;
  final String? settlementRecordedAt;

  factory SupportDispute.fromJson(Map<String, dynamic> json) => SupportDispute(
        claimedAmount: (json['claimedAmount'] as num?)?.toDouble() ?? 0,
        reason: (json['reason'] ?? '').toString(),
        awardedAmount: (json['awardedAmount'] as num?)?.toDouble(),
        decisionNote: json['decisionNote'] as String?,
        response: json['response'] as String?,
        settlementRecordedAt: json['settlementRecordedAt'] as String?,
      );
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.subject,
    required this.category,
    required this.status,
    this.bookingId,
    required this.assigned,
    required this.assignedToCaller,
    this.dispute,
  });

  final String id;
  final String subject;
  final String category; // 'General' | 'Booking' | 'Dispute' | 'Payment'
  final String status;   // 'Open' | 'Resolved'
  final String? bookingId;
  final bool assigned;
  final bool assignedToCaller;
  final SupportDispute? dispute;

  factory SupportTicket.fromJson(Map<String, dynamic> json) => SupportTicket(
        id: (json['id'] ?? '').toString(),
        subject: (json['subject'] ?? '').toString(),
        category: (json['category'] ?? 'General').toString(),
        status: (json['status'] ?? 'Open').toString(),
        bookingId: json['bookingId'] as String?,
        assigned: json['assigned'] == true,
        assignedToCaller: json['assignedToCaller'] == true,
        dispute: json['dispute'] is Map<String, dynamic>
            ? SupportDispute.fromJson(json['dispute'] as Map<String, dynamic>)
            : null,
      );
}

class TicketEvidence {
  const TicketEvidence({required this.id, required this.fileName});
  final String id;
  final String fileName;

  factory TicketEvidence.fromJson(Map<String, dynamic> json) => TicketEvidence(
        id: (json['id'] ?? '').toString(),
        fileName: (json['fileName'] ?? '').toString(),
      );
}

class TicketMessage {
  const TicketMessage({
    required this.id,
    required this.text,
    required this.kind,
    required this.staff,
    required this.mine,
    required this.sentAt,
  });

  final int id;
  final String text;
  final String kind;
  final bool staff;
  final bool mine;
  final String sentAt;

  factory TicketMessage.fromJson(Map<String, dynamic> json) => TicketMessage(
        id: (json['id'] as num).toInt(),
        text: (json['text'] ?? '').toString(),
        kind: (json['kind'] ?? '').toString(),
        staff: json['staff'] == true,
        mine: json['mine'] == true,
        sentAt: (json['sentAt'] ?? '').toString(),
      );
}

class RespondentCase {
  const RespondentCase({
    required this.id,
    required this.bookingId,
    required this.dispute,
  });

  final String id;
  final String bookingId;
  final SupportDispute dispute;

  factory RespondentCase.fromJson(Map<String, dynamic> json) => RespondentCase(
        id: (json['id'] ?? '').toString(),
        bookingId: (json['bookingId'] ?? '').toString(),
        dispute: SupportDispute.fromJson(json['dispute'] as Map<String, dynamic>),
      );
}
