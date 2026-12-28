// lib/services/service_request_service.dart
// ♻️  RECYCLE z tattoo_request_service.dart
// Rozšírené o broadcast požiadavky

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/service_request.dart';
import '../models/quote.dart';
import 'package:async/async.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../utils/provider_policy.dart';

class ServiceRequestService {
  static final _db = FirebaseFirestore.instance;
  static const _col = 'service_requests';

  // ── Direct request (konkrétny remeselník) ─────────────────────────────────
  static Future<void> submitRequest(ServiceRequest request, {Map<String, dynamic>? extra}) async { // v195t
    await _db.collection(_col).add({...request.toMap(), if (extra != null) ...extra});
  }

  // ── Broadcast request (všetci v kategórii) ────────────────────────────────
  static Future<void> submitBroadcastRequest(ServiceRequest request,
      {bool allowPrivate = false, String? fulfillment, String? parentOrderId,
      String? targetCraftsmanId, String? targetCraftsmanName, Map<String, dynamic>? extra}) async { // v195t
    await _db.collection(_col).add({
      ...request.toMap(),
      if (extra != null) ...extra, // v195t
      'market': request.market, // v45-market: trh zvolený zákazníkom
      'allowPrivate': allowPrivate, // smie odpovedať aj súkromná osoba
      if (fulfillment != null) 'fulfillment': fulfillment, // tovar: pickup | shipping | both
      if (parentOrderId != null) 'parentOrderId': parentOrderId, // v159: montaz k objednavke tovaru
      if (targetCraftsmanId != null) 'targetCraftsmanId': targetCraftsmanId, // v174: cielený dopyt
      if (targetCraftsmanId != null && targetCraftsmanName != null) 'targetCraftsmanName': targetCraftsmanName,
      'type':   'broadcast',
      'status': 'open',
      'craftsmanId':   null,
      'craftsmanName': null,
      'interestedCraftsmanIds': [],
    });
  }

  // ── NOVÉ METÓDY ──────────────────────────────────────────────────────────

  // Editácia broadcast požiadavky
  static Future<void> updateBroadcastRequest({
    required String requestId,
    required List<String> professions,
    required String category,
    required String description,
    String? address,
    GeoPoint? location,
    double? budget,
    required List<String> photoUrls,
    required String timeframe,
    bool quoteRequired = false,
    DateTime? quoteDeadline,
    String quoteBasis = 'documents',
    List<Map<String, String>> documentUrls = const [],
    String? estimatedScope,
    bool? allowPrivate,
    String? fulfillment,
    Map<String, dynamic>? extra, // v195t
  }) async {
    assert(professions.isNotEmpty && professions.length <= 3,
        'professions must contain between 1 and 3 items');
    await _db.collection(_col).doc(requestId).update({
      // 'profession' (singulár) sa udržuje kvôli starým queries/UI, ktoré
      // ešte filtrujú na jednu profesiu — vždy prvá zo zoznamu.
      'profession':  professions.first,
      'professions': professions,
      'category':    category,
      'description': description,
      'address':     address,
      'location':    location,
      'budget':      budget,
      'photoUrls':   photoUrls,
      'timeframe':   timeframe,
      'quoteRequired': quoteRequired,
      'quoteDeadline': quoteDeadline != null
          ? Timestamp.fromDate(quoteDeadline) : null,
      'quoteBasis': quoteRequired ? quoteBasis : null,
      'documentUrls': documentUrls,
      'estimatedScope': quoteRequired ? null : estimatedScope,
      if (allowPrivate != null) 'allowPrivate': allowPrivate,
      'fulfillment': fulfillment,
      if (extra != null) ...extra, // v195t
    });
  }

  // Zmazanie broadcast požiadavky
  static Future<void> deleteBroadcastRequest(String requestId) async {
    await _db.collection(_col).doc(requestId).delete();
  }

  // Remeselník prejaví záujem o broadcast požiadavku
  static Future<void> expressInterest({
    required String requestId,
    required String craftsmanId,
    required String craftsmanName,
    String? message,
  }) async {
    await _db.collection(_col).doc(requestId).update({
      'interestedCraftsmanIds': FieldValue.arrayUnion([craftsmanId]),
      'interest_$craftsmanId': {
        'craftsmanId':   craftsmanId,
        'craftsmanName': craftsmanName,
        'message':       message,
        'timestamp':     FieldValue.serverTimestamp(),
      },
    });
  }

  /// Remeselník sa odhlási z prejaveného záujmu (dopyt bez cenovej ponuky).
  /// Odstráni ho zo záujemcov a zmaže jeho záznam (vrátane odpovede zákazníka).
  static Future<void> withdrawInterest({
    required String requestId,
    required String craftsmanId,
  }) async {
    await _db.collection(_col).doc(requestId).update({
      'interestedCraftsmanIds': FieldValue.arrayRemove([craftsmanId]),
      'interest_$craftsmanId': FieldValue.delete(),
    });
  }

  // ── Cenové ponuky ─────────────────────────────────────────────────────────
  // service_requests/{requestId}/quotes/{craftsmanId}  (jedna na remeselníka)

  /// Odošle alebo upraví ponuku. Zároveň remeselníka zapíše medzi záujemcov,
  /// takže funguje ako "prejavenie záujmu" (a zákazník ho vidí v zozname).
  /// Dotované cesty (interest_<uid>.pole) sa MERGUJÚ — neprepíšu customerReply.
  static Future<void> submitQuote({
    required String requestId,
    required Quote quote,
  }) async {
    final id = quote.craftsmanId;
    final reqRef = _db.collection(_col).doc(requestId);
    final qRef = reqRef.collection('quotes').doc(id);
    final existing = await qRef.get();
    final isNew = !existing.exists;

    final batch = _db.batch();
    batch.set(qRef, {
      ...quote.toMap(),
      'createdAt': isNew
          ? FieldValue.serverTimestamp()
          : (existing.data()?['createdAt'] ?? FieldValue.serverTimestamp()),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.update(reqRef, {
      'interestedCraftsmanIds': FieldValue.arrayUnion([id]),
      'interest_$id.craftsmanId':   id,
      'interest_$id.craftsmanName': quote.craftsmanName,
      'interest_$id.message':       quote.note,
      'interest_$id.hasQuote':      true,
      if (isNew) 'interest_$id.timestamp': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Stiahne ponuku (remeselník sa tým vráti do stavu "bez záujmu").
  static Future<void> withdrawQuote({
    required String requestId,
    required String craftsmanId,
  }) async {
    final reqRef = _db.collection(_col).doc(requestId);
    final batch = _db.batch();
    batch.delete(reqRef.collection('quotes').doc(craftsmanId));
    batch.update(reqRef, {
      'interestedCraftsmanIds': FieldValue.arrayRemove([craftsmanId]),
      'interest_$craftsmanId': FieldValue.delete(),
    });
    await batch.commit();
  }

  /// Zákazník odmietne jednu ponuku (dopyt ostáva otvorený pre ďalšie ponuky).
  /// Ide cez server (callable declineQuote) — zákazník nemá právo zapisovať do quotes.
  static Future<void> declineQuote({
    required String requestId,
    required String craftsmanId,
  }) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('declineQuote')
          .call({'requestId': requestId, 'craftsmanId': craftsmanId});
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'Ponuku sa nepodarilo odmietnuť.');
    }
  }

  /// Zákazník: všetky ponuky k svojmu dopytu.
  static Stream<List<Quote>> watchQuotes(String requestId) {
    return _db
        .collection(_col)
        .doc(requestId)
        .collection('quotes')
        .snapshots()
        .map((s) => s.docs.map((d) => Quote.fromMap(d.id, d.data())).toList());
  }

  /// Remeselník: jeho vlastná ponuka (null, ak ešte neposlal).
  static Stream<Quote?> watchMyQuote(String requestId, String craftsmanId) {
    return _db
        .collection(_col)
        .doc(requestId)
        .collection('quotes')
        .doc(craftsmanId)
        .snapshots()
        .map((d) => d.exists ? Quote.fromMap(d.id, d.data()!) : null);
  }

  // v195zh: zmena dopytu po tom, čo remeselník prejavil záujem / poslal ponuku.
  // 0 = bez zmeny, 1 = drobná zmena (text, fotky), 2 = podstatná zmena (treba potvrdiť).
  static int offerEditLevel(Map<String, dynamic> raw, String uid, {Quote? quote}) {
    DateTime? ts(dynamic v) => v is Timestamp ? v.toDate() : null;
    final mat = ts(raw['materialEditAt']);
    final edt = ts(raw['lastEditedAt']);
    if (mat == null && edt == null) return 0;
    DateTime? base;
    void take(DateTime? d) {
      if (d != null && (base == null || d.isAfter(base!))) base = d;
    }
    final i = raw['interest_$uid'];
    if (i is Map) {
      take(ts(i['timestamp']));
      take(ts(i['confirmedAt']));
    }
    if (quote != null) {
      take(quote.createdAt);
      take(quote.updatedAt);
    }
    final b = base;
    if (b == null) return 0;
    if (mat != null && mat.isAfter(b)) return 2;
    if (edt != null && edt.isAfter(b)) return 1;
    return 0;
  }

  /// v195zh: remeselník potvrdí svoj záujem / ponuku po zmene dopytu (zapíše server).
  static Future<void> reconfirmOffer(String requestId) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('reconfirmOffer')
          .call({'requestId': requestId});
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'Potvrdenie sa nepodarilo.');
    }
  }

  static Future<void> declineTargeted(String requestId, {String? reason}) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('declineTargetedRequest')
          .call({'requestId': requestId,
                 if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()});
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'Dopyt sa nepodarilo odmietnuť.');
    }
  }

  /// v195za: zákazník pošle odmietnutý cielený dopyt ďalším remeselníkom (z dopytu sa stane hromadný).
  static Future<void> reopenDeclinedTargeted(String requestId) async {
    await _db.collection(_col).doc(requestId).update({
      'status': 'open',
      'targetCraftsmanId': FieldValue.delete(),
      'targetCraftsmanName': FieldValue.delete(),
      'declinedBy': FieldValue.delete(),
      'declinedAt': FieldValue.delete(),
      'declineReason': FieldValue.delete(),
      'reopenedAt': FieldValue.serverTimestamp(),
    });
  }

  // Zákazník vyberie remeselníka z broadcast požiadavky
  static Future<void> selectCraftsman({
    required String requestId,
    required String craftsmanId,
    required String craftsmanName,
  }) async {
    await _db.collection(_col).doc(requestId).update({
      'craftsmanId':   craftsmanId,
      'craftsmanName': craftsmanName,
      'status':        'pending',
      'type':          'direct',
      'fromBroadcast': true, // zákazník ho ďalej vidí vo svojich dopytoch
    });
  }

  // ── Helper: rozdeľ list na chunky po N ────────────────────────────────────
  static List<List<T>> _chunks<T>(List<T> list, int size) {
    final chunks = <List<T>>[];
    for (var i = 0; i < list.length; i += size) {
      chunks.add(list.sublist(i, i + size > list.length ? list.length : i + size));
    }
    return chunks;
  }

  // ── Streams ───────────────────────────────────────────────────────────────

  // Remeselník — jeho direct požiadavky
  static Stream<List<ServiceRequest>> watchCraftsmanRequests(String craftsmanId) {
    return _db
        .collection(_col)
        .where('craftsmanId', isEqualTo: craftsmanId)
        .where('type', isEqualTo: 'direct')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(ServiceRequest.fromFirestore).toList());
  }

  // Remeselník — otvorené broadcast požiadavky pre jeho profesie
  // ✅ FIX: whereIn / arrayContainsAny majú limit 10 — chunkujeme a zlúčime streamy.
  // Dopyty vytvorené pred zavedením viacnásobných profesií majú len singulárne
  // pole 'profession' (bez 'professions'), preto bežia OBIDVE query varianty
  // súčasne a výsledky sa zlúčia a deduplikujú podľa id.
  static bool? _privateProviderCache;
  static String? _privateProviderUid;
  static String _privMarket = 'SK'; // v195zd: krajina prihláseného remeselníka
  static PrivateConfig _privCfg = const PrivateConfig(); // v195zd

  /// Je prihlásený remeselník súkromná osoba? (craftsmen/{uid}.providerType)
  static Future<bool> _isPrivateProvider() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;
    if (_privateProviderUid == uid && _privateProviderCache != null) {
      return _privateProviderCache!;
    }
    var priv = false;
    try {
      final d = await _db.collection('craftsmen').doc(uid).get();
      priv = d.data()?['providerType'] == 'private';
      _privMarket = (d.data()?['market'] ?? d.data()?['countryCode'] ?? 'SK').toString().toUpperCase(); // v195zd
      if (priv) _privCfg = await PrivateConfig.load();
    } catch (_) {}
    _privateProviderUid = uid;
    _privateProviderCache = priv;
    return priv;
  }

  /// Súkromná osoba vidí len dopyty, kde zákazník dovolil súkromné osoby
  /// a všetky profesie dopytu sú povolené (skupiny B/C).
  // v195z: mode 0 = len hromadné (bez adresáta), 1 = len cielené pre mňa, 2 = obe (na počítadlo)
  static List<QueryDocumentSnapshot<Map<String, dynamic>>> _filterDocs(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, bool priv, {int mode = 0}) {
    // v174: cielený dopyt vidí len určený predajca
    final _me = FirebaseAuth.instance.currentUser?.uid;
    docs = docs.where((d) {
      final dec = d.data()['declinedCraftsmanIds']; // v195za: remeselník, ktorý dopyt odmietol, ho už nevidí
      if (dec is List && _me != null && dec.contains(_me)) return false;
      final t = d.data()['targetCraftsmanId'];
      final has = t != null && t.toString().isNotEmpty;
      if (mode == 2) return !has || t == _me;
      if (mode == 1) return has && t == _me;
      return !has;
    }).toList();
    if (!priv) return docs;
    if (!_privCfg.allowsMarket(_privMarket)) return <QueryDocumentSnapshot<Map<String, dynamic>>>[]; // v195zd: súkromné osoby nie sú v tejto krajine povolené
    return docs.where((d) {
      final m = d.data();
      if (m['allowPrivate'] != true) return false;
      final list = (m['professions'] is List && (m['professions'] as List).isNotEmpty)
          ? (m['professions'] as List).map((e) => e.toString()).toList()
          : [(m['profession'] ?? '').toString()];
      return _privCfg.professionsOk(_privMarket, list); // v195zd
    }).toList();
  }

  static Stream<List<ServiceRequest>> watchOpenRequests(
      List<String> professions, {int mode = 0}) async* { // v195z
    if (professions.isEmpty) return;
    final priv = await _isPrivateProvider();
    yield* _watchOpenRequestsRaw(professions, priv, mode);
  }

  /// v195z: cielené dopyty (zákazník ich poslal priamo mne a čakajú na cenovú ponuku)
  static Stream<List<ServiceRequest>> watchTargetedRequests(
      List<String> professions) => watchOpenRequests(professions, mode: 1);

  static Stream<List<ServiceRequest>> _watchOpenRequestsRaw(
      List<String> professions, bool priv, [int mode = 0]) {

    final chunks = _chunks(professions, 10);

    final legacyStreams = chunks.map((chunk) => _db
        .collection(_col)
        .where('status', isEqualTo: 'open')
        .where('type', isEqualTo: 'broadcast')
        .where('profession', whereIn: chunk)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => _filterDocs(s.docs, priv, mode: mode).map(ServiceRequest.fromFirestore).toList()));

    final multiStreams = chunks.map((chunk) => _db
        .collection(_col)
        .where('status', isEqualTo: 'open')
        .where('type', isEqualTo: 'broadcast')
        .where('professions', arrayContainsAny: chunk)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => _filterDocs(s.docs, priv, mode: mode).map(ServiceRequest.fromFirestore).toList()));

    // Zlúčime všetky streamy (legacy + nové) do jedného
    return StreamZip([...legacyStreams, ...multiStreams]).map((lists) {
      final all = lists.expand((l) => l).toList();
      // Deduplikácia podľa id
      final seen = <String>{};
      final unique = all.where((r) => seen.add(r.id)).toList();
      // Zoradenie podľa createdAt desc
      unique.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return unique;
    });
  }

  // Zákazník — jeho broadcast požiadavky (kde vidí záujemcov)
  static Stream<List<ServiceRequest>> watchCustomerBroadcasts(String customerId) {
    return _db
        .collection(_col)
        .where('customerId', isEqualTo: customerId)
        .where('type', isEqualTo: 'broadcast')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(ServiceRequest.fromFirestore).toList());
  }

  // Zákazník — prehľad dopytov: hromadné vrátane tých, z ktorých sa po výbere
  // remeselníka stal priamy dopyt (inak by zo zoznamu zmizli). Skryté sa nezobrazujú.
  // Bez orderBy → netreba zložený index; triedime v appke.
  static Stream<List<ServiceRequest>> watchCustomerOverview(String customerId) {
    return _db
        .collection(_col)
        .where('customerId', isEqualTo: customerId)
        .snapshots()
        .map((s) {
      final list = s.docs
          .map(ServiceRequest.fromFirestore)
          .where((r) => r.cameFromBroadcast && !r.hiddenByCustomer)
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// Zrušenie otvoreného dopytu cez server: dopyt dostane stav "cancelled"
  /// (nezmaže sa) a záujemcovia dostanú upozornenie.
  static Future<void> cancelRequest(String requestId) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('cancelServiceRequest')
          .call({'requestId': requestId});
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'Dopyt sa nepodarilo zrušiť.');
    }
  }

  /// Skryje dopyt z prehľadu zákazníka (remeselníkovi ostáva).
  static Future<void> hideRequestForCustomer(String requestId) async {
    await _db.collection(_col).doc(requestId).update({'hiddenByCustomer': true});
  }

  /// Zmena výberu: dopyt „Čaká“ (po výbere remeselníka, bez objednávky) sa vráti
  /// medzi hromadné (open) aj so záujemcami. Robí to server.
  static Future<void> reopenRequest(String requestId) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('reopenServiceRequest')
          .call({'requestId': requestId});
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'Výber sa nepodarilo zmeniť.');
    }
  }

  // Zákazník — jeho direct požiadavky
  static Stream<List<ServiceRequest>> watchCustomerRequests(String customerId) {
    return _db
        .collection(_col)
        .where('customerId', isEqualTo: customerId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(ServiceRequest.fromFirestore).toList());
  }

  // ── Ostatné ───────────────────────────────────────────────────────────────

  static Future<void> updateStatus(
    String requestId,
    ServiceRequestStatus status, {
    String? reply,
  }) async {
    await _db.collection(_col).doc(requestId).update({
      'status': status.name,
      if (reply != null) 'craftsmanReply': reply,
    });
  }

  static Future<bool> hasPendingRequest(
      String customerId, String craftsmanId) async {
    final q = await _db
        .collection(_col)
        .where('customerId', isEqualTo: customerId)
        .where('craftsmanId', isEqualTo: craftsmanId)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();
    return q.docs.isNotEmpty;
  }

  static Stream<int> watchPendingCount(String craftsmanId) {
    return _db
        .collection(_col)
        .where('craftsmanId', isEqualTo: craftsmanId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((s) => s.docs.length);
  }

  // Počet otvorených broadcast požiadaviek pre remeselníka
  // ✅ Postavené nad watchOpenRequests(), ktorý už rieši dedup naprieč
  // legacy 'profession' aj novým 'professions' poľom — sčítanie surových
  // počtov z oboch query variant by dvojnásobne počítalo dopyty, ktoré
  // zodpovedajú obom (napr. staré dopyty migrované do 'professions').
  static Stream<int> watchOpenRequestsCount(List<String> professions) {
    if (professions.isEmpty) return Stream.value(0);
    return watchOpenRequests(professions, mode: 2).map((list) => list.length); // v195z: hromadné aj cielené
  }
}