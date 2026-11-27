/// Matches `booking-api.ts`, `refund-api.ts`, `access-pass-api.ts`,
/// `payout-api.ts`, `host/bookings/bookings.ts`, and `host/earnings/earnings.ts`.
class StayRequest {
  const StayRequest({
    required this.listingId,
    required this.checkIn,
    required this.checkOut,
    required this.guests,
    this.couponCode,
    this.pricePeriod,
  });

  final String listingId;
  final String checkIn;
  final String checkOut;
  final int guests;
  final String? couponCode;
  final String? pricePeriod; // 'Night' | 'Week' | 'Month' | 'Year'

  Map<String, dynamic> toJson() => {
        'listingId': listingId,
        'checkIn': checkIn,
        'checkOut': checkOut,
        'guests': guests,
        if (couponCode != null && couponCode!.trim().isNotEmpty)
          'couponCode': couponCode!.trim(),
        if (pricePeriod != null && pricePeriod!.isNotEmpty) 'pricePeriod': pricePeriod,
      };

  String get fingerprint =>
      '$listingId|$checkIn|$checkOut|$guests|${couponCode ?? ''}|${pricePeriod ?? ''}';
}

class NightRate {
  const NightRate({required this.date, required this.rate});
  final String date;
  final double rate;

  factory NightRate.fromJson(Map<String, dynamic> json) => NightRate(
        date: (json['date'] ?? '').toString(),
        rate: (json['rate'] as num?)?.toDouble() ?? 0,
      );
}

class BookingQuote {
  const BookingQuote({
    required this.currency,
    required this.nights,
    required this.subtotal,
    required this.serviceFee,
    required this.total,
    required this.available,
    required this.discount,
  });

  final String currency;
  final List<NightRate> nights;
  final double subtotal;
  final double serviceFee;
  final double total;
  final bool available;
  final double discount;

  factory BookingQuote.fromJson(Map<String, dynamic> json) {
    return BookingQuote(
      currency: (json['currency'] ?? 'EGP').toString(),
      nights: (json['nights'] as List<dynamic>? ?? const [])
          .map((e) => NightRate.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0,
      serviceFee: (json['serviceFee'] as num?)?.toDouble() ?? 0,
      total: (json['total'] as num?)?.toDouble() ?? 0,
      available: json['available'] == true,
      discount: (json['discount'] as num?)?.toDouble() ?? 0,
    );
  }
}

class Refund {
  const Refund({
    required this.bookingId,
    required this.amount,
    required this.state,
    required this.assignedToCaller,
    this.originalTransactionId,
  });

  final String bookingId;
  final double amount;
  final String state; // 'Quote' | 'Pending' | 'Processing' | 'Recorded' | 'Simulated' | 'NoRefund'
  final bool assignedToCaller;
  final int? originalTransactionId;

  factory Refund.fromJson(Map<String, dynamic> json) {
    return Refund(
      bookingId: (json['bookingId'] ?? '').toString(),
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      state: (json['state'] ?? '').toString(),
      assignedToCaller: json['assignedToCaller'] == true,
      originalTransactionId: (json['originalTransactionId'] as num?)?.toInt(),
    );
  }
}

class BookingReceipt {
  const BookingReceipt({
    required this.id,
    required this.listingId,
    required this.checkIn,
    required this.checkOut,
    required this.guests,
    this.couponCode,
    required this.total,
    required this.status,
    required this.createdAt,
    this.holdExpiresAt,
    this.quote,
    this.canCancelPaid,
    this.refund,
    this.reviewEligible,
  });

  final String id;
  final String listingId;
  final String checkIn;
  final String checkOut;
  final int guests;
  final String? couponCode;
  final double total;
  final String status;
  final String createdAt;
  final String? holdExpiresAt;
  final BookingQuote? quote;
  final bool? canCancelPaid;
  final Refund? refund;
  final bool? reviewEligible;

  bool get isConfirmed => status == 'Confirmed';
  bool get isPendingPayment => status == 'PendingPayment' || status == 'Held' || status == 'Pending';

  factory BookingReceipt.fromJson(Map<String, dynamic> json) {
    return BookingReceipt(
      id: (json['id'] ?? '').toString(),
      listingId: (json['listingId'] ?? '').toString(),
      checkIn: (json['checkIn'] ?? '').toString(),
      checkOut: (json['checkOut'] ?? '').toString(),
      guests: (json['guests'] as num?)?.toInt() ?? 1,
      couponCode: json['couponCode'] as String?,
      total: (json['total'] as num?)?.toDouble() ?? 0,
      status: (json['status'] ?? '').toString(),
      createdAt: (json['createdAt'] ?? '').toString(),
      holdExpiresAt: json['holdExpiresAt'] as String?,
      quote: json['quote'] is Map<String, dynamic>
          ? BookingQuote.fromJson(json['quote'] as Map<String, dynamic>)
          : null,
      canCancelPaid: json['canCancelPaid'] as bool?,
      refund: json['refund'] is Map<String, dynamic>
          ? Refund.fromJson(json['refund'] as Map<String, dynamic>)
          : null,
      reviewEligible: json['reviewEligible'] as bool?,
    );
  }
}

class AccessPass {
  const AccessPass({
    required this.token,
    required this.validFrom,
    required this.expiresAt,
  });

  final String token;
  final String validFrom;
  final String expiresAt;

  factory AccessPass.fromJson(Map<String, dynamic> json) => AccessPass(
        token: (json['token'] ?? '').toString(),
        validFrom: (json['validFrom'] ?? '').toString(),
        expiresAt: (json['expiresAt'] ?? '').toString(),
      );
}

class CheckIn {
  const CheckIn({required this.bookingId, required this.checkedInAt});
  final String bookingId;
  final String checkedInAt;

  factory CheckIn.fromJson(Map<String, dynamic> json) => CheckIn(
        bookingId: (json['bookingId'] ?? '').toString(),
        checkedInAt: (json['checkedInAt'] ?? '').toString(),
      );
}

class HostBooking {
  const HostBooking({
    required this.id,
    required this.listingId,
    required this.listingName,
    required this.checkIn,
    required this.checkOut,
    required this.guests,
    required this.status,
    required this.checkedInAt,
    required this.passRevoked,
    required this.canRevoke,
    this.acceptedByOwner = false,
    this.canAccept = false,
  });

  final String id;
  final String listingId;
  final String listingName;
  final String checkIn;
  final String checkOut;
  final int guests;
  final String status;
  final String? checkedInAt;
  final bool passRevoked;
  final bool canRevoke;
  final bool acceptedByOwner;
  final bool canAccept;

  factory HostBooking.fromJson(Map<String, dynamic> json) => HostBooking(
        id: (json['id'] ?? '').toString(),
        listingId: (json['listingId'] ?? '').toString(),
        listingName: (json['listingName'] ?? '').toString(),
        checkIn: (json['checkIn'] ?? '').toString(),
        checkOut: (json['checkOut'] ?? '').toString(),
        guests: (json['guests'] as num?)?.toInt() ?? 1,
        status: (json['status'] ?? '').toString(),
        checkedInAt: json['checkedInAt'] as String?,
        passRevoked: json['passRevoked'] == true,
        canRevoke: json['canRevoke'] == true,
        acceptedByOwner: json['acceptedByOwner'] == true,
        canAccept: json['canAccept'] == true,
      );

  HostBooking copyWith({
    bool? passRevoked,
    bool? canRevoke,
    bool? acceptedByOwner,
    bool? canAccept,
  }) =>
      HostBooking(
        id: id,
        listingId: listingId,
        listingName: listingName,
        checkIn: checkIn,
        checkOut: checkOut,
        guests: guests,
        status: status,
        checkedInAt: checkedInAt,
        passRevoked: passRevoked ?? this.passRevoked,
        canRevoke: canRevoke ?? this.canRevoke,
        acceptedByOwner: acceptedByOwner ?? this.acceptedByOwner,
        canAccept: canAccept ?? this.canAccept,
      );
}

class HostBalance {
  const HostBalance({
    required this.simulation,
    required this.held,
    required this.released,
    this.pendingPayout = 0,
    required this.currency,
  });

  final bool simulation;
  final double held;
  final double released;
  final double pendingPayout;
  final String currency;

  factory HostBalance.fromJson(Map<String, dynamic> json) => HostBalance(
        simulation: json['simulation'] == true,
        held: (json['held'] as num?)?.toDouble() ?? 0,
        released: (json['released'] as num?)?.toDouble() ?? 0,
        pendingPayout: (json['pendingPayout'] as num?)?.toDouble() ?? 0,
        currency: (json['currency'] ?? 'EGP').toString(),
      );
}

class EarningLedgerItem {
  const EarningLedgerItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.amount,
    required this.simulation,
    required this.status,
    required this.recordedAt,
    this.releasedAt,
    required this.checkInDate,
    required this.bookingStatus,
  });

  final String id;
  final String kind; // 'Stay' | 'Service'
  final String title;
  final double amount;
  final bool simulation;
  final String status; // 'Held' | 'Released' | 'PendingPayout' | 'PaidOut'
  final String recordedAt;
  final String? releasedAt;
  final String checkInDate;
  final String bookingStatus;

  factory EarningLedgerItem.fromJson(Map<String, dynamic> json) => EarningLedgerItem(
        id: (json['id'] ?? '').toString(),
        kind: (json['kind'] ?? 'Stay').toString(),
        title: (json['title'] ?? '').toString(),
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        simulation: json['simulation'] == true,
        status: (json['status'] ?? 'Held').toString(),
        recordedAt: (json['recordedAt'] ?? '').toString(),
        releasedAt: json['releasedAt'] as String?,
        checkInDate: (json['checkInDate'] ?? '').toString(),
        bookingStatus: (json['bookingStatus'] ?? '').toString(),
      );
}

class Payout {
  const Payout({
    required this.id,
    required this.hostId,
    this.hostName = '',
    required this.amount,
    required this.simulation,
    required this.requestedAt,
    required this.state,
    required this.assignedToCaller,
    this.providerReference,
    this.payoutMethod = '',
    this.payoutDestination = '',
    this.adminNote,
    this.reviewedAt,
  });

  final String id;
  final String hostId;
  final String hostName;
  final double amount;
  final bool simulation;
  final String requestedAt;
  final String state; // 'Pending' | 'Processing' | 'Simulated' | 'Recorded' | 'Rejected'
  final bool assignedToCaller;
  final String? providerReference;
  final String payoutMethod; // 'vodafone' | 'instapay' | 'bank'
  final String payoutDestination;
  final String? adminNote;
  final String? reviewedAt;

  factory Payout.fromJson(Map<String, dynamic> json) => Payout(
        id: (json['id'] ?? '').toString(),
        hostId: (json['hostId'] ?? '').toString(),
        hostName: (json['hostName'] ?? '').toString(),
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        simulation: json['simulation'] == true,
        requestedAt: (json['requestedAt'] ?? '').toString(),
        state: (json['state'] ?? '').toString(),
        assignedToCaller: json['assignedToCaller'] == true,
        providerReference: json['providerReference'] as String?,
        payoutMethod: (json['payoutMethod'] ?? '').toString(),
        payoutDestination: (json['payoutDestination'] ?? '').toString(),
        adminNote: json['adminNote'] as String?,
        reviewedAt: json['reviewedAt'] as String?,
      );
}
