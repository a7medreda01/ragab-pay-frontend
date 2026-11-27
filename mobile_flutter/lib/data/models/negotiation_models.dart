/// Matches `Offer`, `OfferMessage`, and `OfferSetting` from `negotiation-api.ts`.
class Offer {
  const Offer({
    required this.id,
    required this.listingId,
    required this.checkIn,
    required this.checkOut,
    required this.guests,
    required this.subtotal,
    required this.state,
    required this.expiresAt,
    required this.isHost,
    required this.version,
    this.bookingId,
    this.heldTotal,
  });

  final String id;
  final String listingId;
  final String checkIn;
  final String checkOut;
  final int guests;
  final double subtotal;
  final String state;
  final String expiresAt;
  final bool isHost;
  final int version;
  final String? bookingId;
  final double? heldTotal;

  factory Offer.fromJson(Map<String, dynamic> json) => Offer(
        id: (json['id'] ?? '').toString(),
        listingId: (json['listingId'] ?? '').toString(),
        checkIn: (json['checkIn'] ?? '').toString(),
        checkOut: (json['checkOut'] ?? '').toString(),
        guests: (json['guests'] as num?)?.toInt() ?? 1,
        subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0,
        state: (json['state'] ?? '').toString(),
        expiresAt: (json['expiresAt'] ?? '').toString(),
        isHost: json['isHost'] == true,
        version: (json['version'] as num?)?.toInt() ?? 0,
        bookingId: json['bookingId'] as String?,
        heldTotal: (json['heldTotal'] as num?)?.toDouble(),
      );
}

class OfferMessage {
  const OfferMessage({
    required this.id,
    required this.text,
    required this.mine,
    required this.sentAt,
  });

  final int id;
  final String text;
  final bool mine;
  final String sentAt;

  factory OfferMessage.fromJson(Map<String, dynamic> json) => OfferMessage(
        id: (json['id'] as num).toInt(),
        text: (json['text'] ?? '').toString(),
        mine: json['mine'] == true,
        sentAt: (json['sentAt'] ?? '').toString(),
      );
}

class OfferSetting {
  const OfferSetting({
    required this.enabled,
    required this.minimumSubtotal,
    this.minWeeklySubtotal,
    this.minMonthlySubtotal,
    this.minYearlySubtotal,
  });

  final bool enabled;
  final double minimumSubtotal;
  final double? minWeeklySubtotal;
  final double? minMonthlySubtotal;
  final double? minYearlySubtotal;

  factory OfferSetting.fromJson(Map<String, dynamic> json) => OfferSetting(
        enabled: json['enabled'] == true,
        minimumSubtotal: (json['minimumSubtotal'] as num?)?.toDouble() ?? 0,
        minWeeklySubtotal: (json['minWeeklySubtotal'] as num?)?.toDouble(),
        minMonthlySubtotal: (json['minMonthlySubtotal'] as num?)?.toDouble(),
        minYearlySubtotal: (json['minYearlySubtotal'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'minimumSubtotal': minimumSubtotal,
        if (minWeeklySubtotal != null) 'minWeeklySubtotal': minWeeklySubtotal,
        if (minMonthlySubtotal != null) 'minMonthlySubtotal': minMonthlySubtotal,
        if (minYearlySubtotal != null) 'minYearlySubtotal': minYearlySubtotal,
      };
}
