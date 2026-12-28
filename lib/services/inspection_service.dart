// lib/services/inspection_service.dart
// Platená obhliadka pri hromadnom dopyte s cenovou ponukou.
// Všetky zápisy robí server (functions/inspections.js) — appka len volá
// callable funkcie a číta kolekciu `inspections`.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../models/inspection.dart';
import '../utils/markets.dart';

/// zz26: nastavenia modelu "záloha cez Susedko" z config/pricing (zrkadlia server).
class DepositConfig {
  final bool enabled;
  final double susedkoFee;
  final double earlyCancelFee;
  final double lateCraftsmanAmount;
  const DepositConfig(this.enabled, this.susedkoFee, this.earlyCancelFee, this.lateCraftsmanAmount);
  static const off = DepositConfig(false, 5, 3, 20);
}

class InspectionService {
  static final _db = FirebaseFirestore.instance;
  static final _fn = FirebaseFunctions.instanceFor(region: 'europe-west1');

  static const double defaultFee = 40;

  /// Cena obhliadky z config/pricing.inspectionFee (zmeníš ju bez novej verzie
  /// appky). Pri chybe/absencii 40 €.
  static const double defaultFeeCzk = 990;
  static const double defaultFeeUsd = 45;

  /// Východzia cena podľa trhu ('SK' = 40 €, 'CZ' = 990 Kč).
  static double defaultFeeFor(String market) =>
      Markets.of(market).defaultFee;

  /// Trh remeselníka ('SK' | 'CZ') z craftsmen/{id}.
  static Future<String> marketOf(String craftsmanId) async {
    try {
      final d = (await _db.collection('craftsmen').doc(craftsmanId).get()).data() ?? {};
      return Markets.of((d['market'] ?? d['countryCode']) as String?).code;
    } catch (_) {}
    return 'SK';
  }

  /// V texte preložených hlášok vymení € za menu trhu (texty majú „{fee} €“).
  static String localize(String text, String market) =>
      market == 'SK' ? text : text.replaceAll('€', Markets.of(market).symbol);

  static Future<double> fee({String market = 'SK'}) async {
    try {
      final s = await _db.collection('config').doc('pricing').get();
      final f = (s.data() ?? {})[Markets.of(market).feeKey];
      if (f is num && f > 0) return f.toDouble();
    } catch (_) {}
    return defaultFeeFor(market);
  }

  /// Nový model: poplatok za obhliadku sa platí priamo remeselníkovi.
  static Future<bool> isDirect() async {
    try {
      final s = await _db.collection('config').doc('pricing').get();
      return (s.data() ?? {})['commissionModelEnabled'] == true;
    } catch (_) {}
    return false;
  }

  /// zz26: záloha za obhliadku cez Susedko (len EUR trhy zo zoznamu inspectionDepositMarkets, predvolene SK).
  static Future<DepositConfig> depositConfig(String? market) async {
    try {
      final m = Markets.of(market);
      final s = await _db.collection('config').doc('pricing').get();
      final d = s.data() ?? {};
      final list = d['inspectionDepositMarkets'];
      final mk = list is List ? list.map((e) => e.toString()).toList() : <String>['SK'];
      double n(dynamic v, double def) => v is num && v >= 0 ? v.toDouble() : def;
      // zz32: EUR, CZK a PLN; sumy v config/pricing: inspectionSusedkoFee{CUR}, ... (EUR bez pripony)
      const defs = {'EUR': [5.0, 3.0, 20.0], 'CZK': [125.0, 75.0, 500.0], 'PLN': [21.0, 13.0, 85.0], 'HUF': [1900.0, 1100.0, 7500.0], 'GBP': [4.5, 2.7, 17.5], 'CHF': [5.0, 3.0, 25.0], 'USD': [5.5, 3.5, 22.0], 'CAD': [7.5, 4.5, 30.0]};
      final df = defs[m.currency];
      final sfx = m.currency == 'EUR' ? '' : m.currency;
      final on = d['inspectionDepositEnabled'] == true && df != null && mk.contains(m.code);
      if (!on) return DepositConfig.off;
      return DepositConfig(true, n(d['inspectionSusedkoFee$sfx'], df[0]),
          n(d['inspectionEarlyCancelFee$sfx'], df[1]), n(d['inspectionLateCraftsmanAmount$sfx'], df[2]));
    } catch (_) {}
    return DepositConfig.off;
  }

  /// zz26: zákazník nahlási, že remeselník neprišiel (najskôr 1 h po termíne).
  static Future<void> reportCraftsmanNoShow(String inspectionId) =>
      _fn.httpsCallable('reportCraftsmanNoShow').call({'inspectionId': inspectionId});

  /// Remeselník potvrdí, že poplatok za obhliadku prijal.
  // v49-cash: method = 'transfer' | 'cash'
  static Future<void> confirmCashReceived(String inspectionId, {String method = 'cash'}) =>
      _fn.httpsCallable('confirmInspectionCashReceived')
          .call({'inspectionId': inspectionId, 'method': method});

  static String idOf(String requestId, String craftsmanId) =>
      '${requestId}_$craftsmanId';

  // ── Záujem remeselníka o obhliadku (bez ceny) ──────────────────────────
  static Future<void> expressInspectionInterest({
    required String requestId,
    required String craftsmanId,
    required String craftsmanName,
    String? proposedDates,
  }) async {
    final ref = _db.collection('service_requests').doc(requestId);
    await ref.collection('inspection_offers').doc(craftsmanId).set({
      'craftsmanId': craftsmanId,
      'craftsmanName': craftsmanName,
      'proposedDates': (proposedDates ?? '').trim().isEmpty
          ? null : proposedDates!.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> withdrawInspectionInterest(
      String requestId, String craftsmanId) async {
    await _db.collection('service_requests').doc(requestId)
        .collection('inspection_offers').doc(craftsmanId).delete();
  }

  static Stream<InspectionOffer?> watchMyOffer(
      String requestId, String craftsmanId) {
    return _db.collection('service_requests').doc(requestId)
        .collection('inspection_offers').doc(craftsmanId)
        .snapshots()
        .map((s) => s.exists ? InspectionOffer.fromMap(s.data()!) : null);
  }

  /// Zákazník: všetci remeselníci, ktorí chcú obhliadku.
  static Stream<List<InspectionOffer>> watchOffers(String requestId) {
    return _db.collection('service_requests').doc(requestId)
        .collection('inspection_offers')
        .snapshots()
        .map((q) => q.docs.map((d) => InspectionOffer.fromMap(d.data())).toList());
  }

  // ── Obhliadky (iba čítanie) ────────────────────────────────────────────
  static Stream<Inspection?> watch(String inspectionId) {
    return _db.collection('inspections').doc(inspectionId).snapshots()
        .map((s) => s.exists ? Inspection.fromFirestore(s) : null);
  }

  static Stream<List<Inspection>> watchForRequest(
      String requestId, String customerId) {
    return _db.collection('inspections')
        .where('customerId', isEqualTo: customerId)
        .where('requestId', isEqualTo: requestId)
        .snapshots()
        .map((q) => q.docs.map(Inspection.fromFirestore).toList());
  }

  static Stream<List<Inspection>> watchForCraftsman(String craftsmanId) {
    return _db.collection('inspections')
        .where('craftsmanId', isEqualTo: craftsmanId)
        .snapshots()
        .map((q) => q.docs.map(Inspection.fromFirestore).toList());
  }

  // ── Callable funkcie ───────────────────────────────────────────────────
  /// Zákazník vyberie remeselníka → server vytvorí obhliadku a PaymentIntent.
  /// Vracia {inspectionId, clientSecret}.
  static Future<Map<String, dynamic>> createPayment({
    required String requestId,
    required String craftsmanId,
  }) async {
    final r = await _fn.httpsCallable('createInspectionPayment').call({
      'requestId': requestId,
      'craftsmanId': craftsmanId,
      'currency': 'eur',
    });
    return Map<String, dynamic>.from(r.data as Map);
  }

  /// Po úspešnej platbe v PaymentSheet — overí stav u Stripe.
  static Future<String> syncPayment(String inspectionId) async {
    final r = await _fn.httpsCallable('syncInspectionPayment')
        .call({'inspectionId': inspectionId});
    return (r.data as Map)['status']?.toString() ?? '';
  }

  static Future<void> schedule(String inspectionId, DateTime visitAt) =>
      _fn.httpsCallable('scheduleInspection').call({
        'inspectionId': inspectionId,
        'visitAt': visitAt.toUtc().toIso8601String(),
      });

  // zz7: navrh 1-3 terminov, potvrdenie / odmietnutie zakaznikom, dopisanie kontaktov
  static Future<void> proposeSlots(String inspectionId, List<DateTime> slots) =>
      _fn.httpsCallable('proposeInspectionSlots').call({
        'inspectionId': inspectionId,
        'slots': slots.map((s) => s.toUtc().toIso8601String()).toList(),
      });

  static Future<void> confirmSlot(String inspectionId, int index) =>
      _fn.httpsCallable('confirmInspectionSlot')
          .call({'inspectionId': inspectionId, 'index': index});

  /// zz29: remeselník potvrdí príchod / nahlási, že zákazník nie je doma; zákazník namieta
  static Future<void> markArrived(String inspectionId) =>
      _fn.httpsCallable('markCraftsmanArrived').call({'inspectionId': inspectionId});

  static Future<void> reportNotHome(String inspectionId) =>
      _fn.httpsCallable('reportCustomerNotHome').call({'inspectionId': inspectionId});

  static Future<void> disputeNotHome(String inspectionId, String note) =>
      _fn.httpsCallable('disputeNotHome').call({'inspectionId': inspectionId, 'note': note});

  /// zz28: zmena potvrdeného termínu dohodou
  static Future<void> requestVisitChange(String inspectionId, List<DateTime> slots) =>
      _fn.httpsCallable('requestVisitChange').call({
        'inspectionId': inspectionId,
        'slots': slots.map((d) => d.toUtc().toIso8601String()).toList(),
      });

  static Future<void> respondVisitChange(String inspectionId, {int? index, bool decline = false}) =>
      _fn.httpsCallable('respondVisitChange')
          .call({'inspectionId': inspectionId, 'index': index, 'decline': decline});

  static Future<void> rejectSlots(String inspectionId, String note) =>
      _fn.httpsCallable('rejectInspectionSlots')
          .call({'inspectionId': inspectionId, 'note': note});

  static Future<void> refreshContacts(String inspectionId) =>
      _fn.httpsCallable('refreshInspectionContacts')
          .call({'inspectionId': inspectionId});

  static Future<void> markDone(String inspectionId) =>
      _fn.httpsCallable('markInspectionDone').call({'inspectionId': inspectionId});

  static Future<void> confirmDone(String inspectionId) =>
      _fn.httpsCallable('confirmInspectionDone').call({'inspectionId': inspectionId});

  /// Vracia true, ak sa platba vrátila zákazníkovi.
  static Future<bool> cancel(String inspectionId) async {
    final r = await _fn.httpsCallable('cancelInspection')
        .call({'inspectionId': inspectionId});
    return (r.data as Map)['refunded'] == true;
  }
}
