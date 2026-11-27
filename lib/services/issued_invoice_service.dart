// lib/services/issued_invoice_service.dart

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../models/issued_invoice.dart';

class IssuedInvoiceService {
  IssuedInvoiceService._();

  /// Doklady, ktorých príjemcom je [uid] (zákazník = jeho faktúry,
  /// remeselník = jeho samofaktúry). Zoradené od najnovšieho. Zoradenie sa robí
  /// v pamäti, aby dotaz nevyžadoval zložený index vo Firestore.
  static Stream<List<IssuedInvoice>> watchMine(String uid) {
    // v57: doklady, ktorych je [uid] prijemcom, aj doklady, ktore [uid] vystavil
    // (remeselnik: faktury pre zakaznikov). Dva dotazy sa spoja v pamati.
    final col = FirebaseFirestore.instance.collection('invoices');
    late StreamController<List<IssuedInvoice>> ctrl;
    StreamSubscription? s1;
    StreamSubscription? s2;
    var a = <IssuedInvoice>[];
    var b = <IssuedInvoice>[];
    void emit() {
      final byId = <String, IssuedInvoice>{};
      for (final i in [...a, ...b]) {
        byId[i.id] = i;
      }
      final list = byId.values.toList();
      list.sort((x, y) => (y.createdAt ?? DateTime(2000))
          .compareTo(x.createdAt ?? DateTime(2000)));
      if (!ctrl.isClosed) ctrl.add(list);
    }

    ctrl = StreamController<List<IssuedInvoice>>(
      onListen: () {
        s1 = col.where('recipientId', isEqualTo: uid).snapshots().listen((s) {
          a = s.docs.map(IssuedInvoice.fromFirestore).toList();
          emit();
        }, onError: (Object e, StackTrace st) {
          if (!ctrl.isClosed) ctrl.addError(e, st);
        });
        s2 = col.where('issuerId', isEqualTo: uid).snapshots().listen((s) {
          b = s.docs.map(IssuedInvoice.fromFirestore).toList();
          emit();
        }, onError: (Object e, StackTrace st) {});
      },
      onCancel: () async {
        await s1?.cancel();
        await s2?.cancel();
      },
    );
    return ctrl.stream;
  }

  /// v57: doklad, ktory remeselnik [uid] vystavil k zakazke [orderId] (alebo null).
  static Stream<IssuedInvoice?> watchForOrder(String uid, String orderId) {
    return FirebaseFirestore.instance
        .collection('invoices')
        .where('issuerId', isEqualTo: uid)
        .where('sourceId', isEqualTo: orderId)
        .snapshots()
        .map((s) {
      final list = s.docs
          .map(IssuedInvoice.fromFirestore)
          .where((i) => i.isCraftsmanInvoice)
          .toList();
      return list.isEmpty ? null : list.first;
    });
  }

  /// v57: remeselnik vystavi doklad zakaznikovi (server vypocita sumy zo zakazky).
  static Future<void> issueCraftsmanInvoice(String orderId,
      {bool? pricesIncludeVat, double? taxRatePercent}) async {
    final callable = FirebaseFunctions.instanceFor(region: 'europe-west1')
        .httpsCallable('issueCraftsmanInvoice');
    await callable.call({
      'orderId': orderId,
      if (pricesIncludeVat != null) 'pricesIncludeVat': pricesIncludeVat,
      if (taxRatePercent != null) 'taxRatePercent': taxRatePercent,
    });
  }

  /// Krátkodobý odkaz na PDF alebo XML dokladu (server overí, že doklad patrí
  /// prihlásenému používateľovi).
  static Future<String> downloadUrl(String invoiceId, {bool xml = false}) async {
    final callable = FirebaseFunctions.instanceFor(region: 'europe-west1')
        .httpsCallable('getInvoiceDownloadUrl');
    final res = await callable.call({
      'invoiceId': invoiceId,
      'kind': xml ? 'xml' : 'pdf',
    });
    return (res.data['url'] as String);
  }
}
