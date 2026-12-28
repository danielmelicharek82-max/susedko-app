// lib/models/inspection.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class InspectionOffer {
  final String craftsmanId;
  final String craftsmanName;
  final String? proposedDates;
  InspectionOffer({
    required this.craftsmanId,
    required this.craftsmanName,
    this.proposedDates,
  });
  factory InspectionOffer.fromMap(Map<String, dynamic> m) => InspectionOffer(
        craftsmanId: (m['craftsmanId'] ?? '').toString(),
        craftsmanName: (m['craftsmanName'] ?? '').toString(),
        proposedDates: m['proposedDates']?.toString(),
      );
}

/// Stavy: awaiting_payment, paid, visited, confirmed, quote_accepted,
/// refunded. (Neskoré zrušenie zákazníkom = confirmed + lateCancelled.)
class Inspection {
  final String id;
  final String requestId;
  final String customerId;
  final String craftsmanId;
  final String status;
  final double fee;
  final double craftsmanPayout;
  final DateTime? visitAt;
  final DateTime? autoConfirmAt;
  final DateTime? quoteDueAt;
  final bool lateCancelled;
  final String? refundReason;
  final String model;            // 'commission' = poplatok priamo remeselníkovi
  final DateTime? cashReceivedAt;
  final List<DateTime> proposedSlots;      // zz7: terminy navrhnute remeselnikom
  final DateTime? slotsRejectedAt;
  final String? customerSlotNote;
  final Map<String, dynamic>? contacts;    // zz7: {customer:{name,phone}, craftsman:{name,phone}}
  // zz26: model 'deposit' (záloha za obhliadku cez Susedko)
  final String market;
  final double? refundAmount;
  final double? susedkoRetained;
  final double susedkoFee;
  final double earlyCancelFee;
  final double lateCraftsmanAmount;
  final DateTime? noShowReportedAt;
  // zz28: zmena potvrdeného termínu dohodou
  final int rescheduleCount;
  final String? changeBy;                // 'customer' | 'craftsman'
  final List<DateTime> changeSlots;
  // zz29: "Som na mieste" a "zákazník nebol doma"
  final DateTime? arrivedAt;
  final bool notHome;
  final DateTime? notHomeAt;
  final DateTime? notHomeDisputedAt;

  Inspection({
    required this.id,
    required this.requestId,
    required this.customerId,
    required this.craftsmanId,
    required this.status,
    required this.fee,
    required this.craftsmanPayout,
    this.visitAt,
    this.autoConfirmAt,
    this.quoteDueAt,
    this.lateCancelled = false,
    this.refundReason,
    this.model = 'legacy',
    this.cashReceivedAt,
    this.proposedSlots = const [],
    this.slotsRejectedAt,
    this.customerSlotNote,
    this.contacts,
    this.market = 'SK',
    this.refundAmount,
    this.susedkoRetained,
    this.susedkoFee = 5,
    this.earlyCancelFee = 3,
    this.lateCraftsmanAmount = 20,
    this.noShowReportedAt,
    this.rescheduleCount = 0,
    this.changeBy,
    this.changeSlots = const [],
    this.arrivedAt,
    this.notHome = false,
    this.notHomeAt,
    this.notHomeDisputedAt,
  });

  bool get isDirect => model == 'commission';
  bool get isDeposit => model == 'deposit';
  /// zz28: termín sa dá meniť najviac 2-krát a najneskôr 12 hodín pred ním.
  static const int maxReschedules = 2;
  bool get canChangeVisit => status == 'paid' && visitAt != null &&
      rescheduleCount < maxReschedules &&
      visitAt!.difference(DateTime.now()) >= const Duration(hours: 12);
  /// Čaká návrh na zmenu termínu (platí len kým je do termínu aspoň 12 hodín).
  /// zz29: remeselník môže potvrdiť príchod od 30 min pred termínom do 3 h po ňom.
  bool get canMarkArrived => isDeposit && status == 'paid' && visitAt != null && arrivedAt == null &&
      DateTime.now().isAfter(visitAt!.subtract(const Duration(minutes: 30))) &&
      DateTime.now().isBefore(visitAt!.add(const Duration(hours: 3)));
  /// Po príchode môže po 30 minútach nahlásiť, že zákazník nie je doma.
  bool get canReportNotHome => isDeposit && status == 'paid' && arrivedAt != null &&
      DateTime.now().isAfter(arrivedAt!.add(const Duration(minutes: 30)));
  /// Zákazník môže do 24 hodín namietať, že nebol doma.
  bool get canDisputeNotHome => notHome && status == 'confirmed' && notHomeDisputedAt == null &&
      notHomeAt != null && DateTime.now().isBefore(notHomeAt!.add(const Duration(hours: 24)));
  bool get hasOpenChange => changeBy != null && changeSlots.isNotEmpty && canChangeVisit;
  /// zz26: zákazník môže nahlásiť neprítomnosť remeselníka (najskôr 1 h po termíne, len raz).
  bool get canReportNoShow => isDeposit && status == 'paid' && visitAt != null &&
      noShowReportedAt == null &&
      DateTime.now().isAfter(visitAt!.add(const Duration(hours: 1)));
  Map<String, dynamic>? get customerContact => _contact('customer');
  Map<String, dynamic>? get craftsmanContact => _contact('craftsman');
  Map<String, dynamic>? _contact(String k) {
    final v = contacts?[k];
    return v is Map ? Map<String, dynamic>.from(v) : null;
  }
  bool get isPaid => const ['paid', 'visited', 'confirmed', 'quote_accepted']
      .contains(status);
  bool get canCancel => status == 'paid';
  bool get awaitingVisit => status == 'paid';
  bool get awaitingConfirm => status == 'visited';
  /// Remeselník môže poslať ponuku (potvrdená, nie neskoro zrušená).
  bool get canSendQuote => status == 'confirmed' && !lateCancelled;

  static DateTime? _d(dynamic v) => v is Timestamp ? v.toDate() : null;

  factory Inspection.fromFirestore(DocumentSnapshot doc) {
    final m = doc.data() as Map<String, dynamic>;
    return Inspection(
      id: doc.id,
      requestId: (m['requestId'] ?? '').toString(),
      customerId: (m['customerId'] ?? '').toString(),
      craftsmanId: (m['craftsmanId'] ?? '').toString(),
      status: (m['status'] ?? '').toString(),
      fee: (m['fee'] as num?)?.toDouble() ?? 0,
      craftsmanPayout: (m['craftsmanPayout'] as num?)?.toDouble() ?? 0,
      visitAt: _d(m['visitAt']),
      autoConfirmAt: _d(m['autoConfirmAt']),
      quoteDueAt: _d(m['quoteDueAt']),
      lateCancelled: m['lateCancelled'] == true,
      refundReason: m['refundReason']?.toString(),
      model: m['model'] == 'commission' ? 'commission' : (m['model'] == 'deposit' ? 'deposit' : 'legacy'),
      cashReceivedAt: _d(m['cashReceivedAt']),
      proposedSlots: ((m['proposedSlots'] as List?) ?? const [])
          .whereType<Timestamp>()
          .map((t) => t.toDate())
          .toList(),
      slotsRejectedAt: _d(m['slotsRejectedAt']),
      customerSlotNote: m['customerSlotNote']?.toString(),
      contacts: m['contacts'] is Map
          ? Map<String, dynamic>.from(m['contacts'] as Map)
          : null,
      market: (m['market'] ?? 'SK').toString(),
      refundAmount: (m['refundAmount'] as num?)?.toDouble(),
      susedkoRetained: (m['susedkoRetained'] as num?)?.toDouble(),
      susedkoFee: (m['susedkoFee'] as num?)?.toDouble() ?? 5,
      earlyCancelFee: (m['earlyCancelFee'] as num?)?.toDouble() ?? 3,
      lateCraftsmanAmount: (m['lateCraftsmanAmount'] as num?)?.toDouble() ?? 20,
      noShowReportedAt: _d(m['noShowReportedAt']),
      rescheduleCount: (m['rescheduleCount'] as num?)?.toInt() ?? 0,
      changeBy: m['changeRequest'] is Map ? (m['changeRequest'] as Map)['by']?.toString() : null,
      changeSlots: m['changeRequest'] is Map
          ? (((m['changeRequest'] as Map)['slots'] as List?) ?? const [])
              .whereType<Timestamp>().map((t) => t.toDate()).toList()
          : const [],
      arrivedAt: _d(m['arrivedAt']),
      notHome: m['notHome'] == true,
      notHomeAt: _d(m['notHomeAt']),
      notHomeDisputedAt: _d(m['notHomeDisputedAt']),
    );
  }
}
