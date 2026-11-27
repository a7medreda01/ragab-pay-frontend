/// Matches `Verification` (`verification.ts`), `Notice` & `Inbox` (`notifications.ts`),
/// and `Invoice` & `Contract` (`corporate.ts`).
class VerificationStatus {
  const VerificationStatus({
    required this.id,
    required this.documentType,
    required this.status,
    this.reviewNote,
  });

  final String id;
  final String documentType;
  final String status; // 'Pending' | 'Approved' | 'Rejected'
  final String? reviewNote;

  bool get isApproved => status == 'Approved';

  factory VerificationStatus.fromJson(Map<String, dynamic> json) =>
      VerificationStatus(
        id: (json['id'] ?? '').toString(),
        documentType: (json['documentType'] ?? '').toString(),
        status: (json['status'] ?? '').toString(),
        reviewNote: json['reviewNote'] as String?,
      );
}

class NotificationNotice {
  const NotificationNotice({
    required this.id,
    required this.kind,
    required this.reference,
    required this.createdAt,
    this.readAt,
  });

  final int id;
  final String kind;
  final String reference;
  final String createdAt;
  final String? readAt;

  bool get isUnread => readAt == null || readAt!.isEmpty;

  factory NotificationNotice.fromJson(Map<String, dynamic> json) =>
      NotificationNotice(
        id: (json['id'] as num).toInt(),
        kind: (json['kind'] ?? '').toString(),
        reference: (json['reference'] ?? '').toString(),
        createdAt: (json['createdAt'] ?? '').toString(),
        readAt: json['readAt'] as String?,
      );
}

class NotificationInbox {
  const NotificationInbox({
    required this.items,
    required this.more,
    required this.unread,
  });

  final List<NotificationNotice> items;
  final bool more;
  final int unread;

  factory NotificationInbox.fromJson(Map<String, dynamic> json) => NotificationInbox(
        items: (json['items'] as List<dynamic>? ?? const [])
            .map((e) => NotificationNotice.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        more: json['more'] == true,
        unread: (json['unread'] as num?)?.toInt() ?? 0,
      );
}

class CorporateInvoice {
  const CorporateInvoice({
    required this.id,
    required this.billingMonth,
    required this.from,
    required this.throughExclusive,
    required this.net,
    required this.tax,
    this.paidAt,
    this.paymentReference,
  });

  final String id;
  final String billingMonth;
  final String from;
  final String throughExclusive;
  final double net;
  final double tax;
  final String? paidAt;
  final String? paymentReference;

  double get total => net + tax;
  bool get isPaid => paidAt != null && paidAt!.isNotEmpty;

  factory CorporateInvoice.fromJson(Map<String, dynamic> json) => CorporateInvoice(
        id: (json['id'] ?? '').toString(),
        billingMonth: (json['billingMonth'] ?? '').toString(),
        from: (json['from'] ?? '').toString(),
        throughExclusive: (json['throughExclusive'] ?? '').toString(),
        net: (json['net'] as num?)?.toDouble() ?? 0,
        tax: (json['tax'] as num?)?.toDouble() ?? 0,
        paidAt: json['paidAt'] as String?,
        paymentReference: json['paymentReference'] as String?,
      );
}

class CorporateContract {
  const CorporateContract({
    required this.id,
    required this.companyName,
    required this.listingId,
    required this.start,
    required this.end,
    required this.workers,
    required this.monthlyRate,
    required this.monthlyTax,
    required this.invoices,
  });

  final String id;
  final String companyName;
  final String listingId;
  final String start;
  final String end;
  final int workers;
  final double monthlyRate;
  final double monthlyTax;
  final List<CorporateInvoice> invoices;

  factory CorporateContract.fromJson(Map<String, dynamic> json) => CorporateContract(
        id: (json['id'] ?? '').toString(),
        companyName: (json['companyName'] ?? '').toString(),
        listingId: (json['listingId'] ?? '').toString(),
        start: (json['start'] ?? '').toString(),
        end: (json['end'] ?? '').toString(),
        workers: (json['workers'] as num?)?.toInt() ?? 0,
        monthlyRate: (json['monthlyRate'] as num?)?.toDouble() ?? 0,
        monthlyTax: (json['monthlyTax'] as num?)?.toDouble() ?? 0,
        invoices: (json['invoices'] as List<dynamic>? ?? const [])
            .map((e) => CorporateInvoice.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}
