// lib/models/service_request.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/markets.dart';

enum ServiceRequestStatus { pending, accepted, declined, expired, open, cancelled }
enum ServiceRequestType { direct, broadcast }

// ── Stav dopytu podľa cenových ponúk (odvodený z počítadiel, ktoré drží server) ──
//   noOffer          → "Zatiaľ bez ponuky" (žiadna ponuka ani záujemca)
//   awaitingCustomer → "Čaká sa na reakciu zákazníka" (aspoň jedna aktívna ponuka)
//   customerDeclined → "Zákazník zrušil ponuku" (ponuky boli, všetky odmietnuté)
//   none             → stav sa nezobrazuje (napr. záujemca bez ponuky, uzavretý dopyt)
enum QuoteState { none, noOffer, awaitingCustomer, customerDeclined }

int _rawInt(Map<String, dynamic> raw, String key) {
  final v = raw[key];
  return v is num ? v.toInt() : 0;
}

int quotesSentFromRaw(Map<String, dynamic> raw) => _rawInt(raw, 'quotesCount');
int quotesDeclinedFromRaw(Map<String, dynamic> raw) => _rawInt(raw, 'quotesDeclinedCount');
int quotesActiveFromRaw(Map<String, dynamic> raw) => raw['quotesActiveCount'] is num
    ? _rawInt(raw, 'quotesActiveCount')
    : (quotesSentFromRaw(raw) - quotesDeclinedFromRaw(raw)).clamp(0, 1 << 30);
DateTime? firstQuoteAtFromRaw(Map<String, dynamic> raw) =>
    raw['firstQuoteAt'] is Timestamp ? (raw['firstQuoteAt'] as Timestamp).toDate() : null;

QuoteState quoteStateFromRaw(Map<String, dynamic> raw) {
  if ((raw['type'] ?? '').toString() != 'broadcast') return QuoteState.none;
  if ((raw['status'] ?? '').toString() != 'open') return QuoteState.none;
  if ((raw['targetCraftsmanId'] ?? '').toString().isNotEmpty) return QuoteState.none;
  final sent = quotesSentFromRaw(raw);
  final active = quotesActiveFromRaw(raw);
  if (active > 0) return QuoteState.awaitingCustomer;
  if (sent > 0) return QuoteState.customerDeclined;
  // Záujem bez cenovej ponuky (napr. hodinový dopyt) = tiež čaká sa na zákazníka.
  return interestCountFromRaw(raw) > 0 ? QuoteState.awaitingCustomer : QuoteState.noOffer;
}

int interestCountFromRaw(Map<String, dynamic> raw) {
  final interested = raw['interestedCraftsmanIds'];
  return interested is List ? interested.length : 0;
}

/// Najstarší čas prejavenia záujmu (interest_<uid>.timestamp), ak existuje.
DateTime? firstInterestAtFromRaw(Map<String, dynamic> raw) {
  DateTime? first;
  raw.forEach((k, v) {
    if (!k.startsWith('interest_') || v is! Map) return;
    final ts = v['timestamp'];
    if (ts is! Timestamp) return;
    final d = ts.toDate();
    if (first == null || d.isBefore(first!)) first = d;
  });
  return first;
}

class ServiceRequest {
  final String id;
  final String customerId;
  final String? craftsmanId;
  final String? craftsmanName;
  final String customerName;
  final String customerEmail;

  final String profession;
  // ── Viacero profesií pre broadcast dopyt (max 3) ───────────────────────
  // `profession` (vyššie) zostáva vyplnené prvou profesiou zo zoznamu kvôli
  // spätnej kompatibilite so starými dopytmi a queries, ktoré ešte filtrujú
  // len na singulárne pole. Nové queries/UI by mali používať `professions`.
  final List<String> professions;
  final String category;
  final String description;
  final String? estimatedDuration;
  final List<String> photoUrls;
  final double? budget;
  final String? note;
  final String timeframe;
  final String? address;
  final GeoPoint? location;

  final ServiceRequestStatus status;
  final ServiceRequestType type;
  final List<String> interestedCraftsmanIds;
  final DateTime createdAt;
  final String? craftsmanReply;

  // ── Cenové ponuky (len broadcast) ───────────────────────────────────────
  // quoteRequired = remeselník sa môže zapojiť len s cenovou ponukou
  // (práca + materiál). Ponuky sú v subkolekcii quotes (viď Quote).
  final bool quoteRequired;
  final DateTime? quoteDeadline;
  // Podklad pre ponuku: 'documents' = zákazník priložil podklady (fotky, PDF,
  // výkaz výmer), 'inspection' = platená obhliadka (viď inspection.dart).
  // Staršie dopyty bez poľa sa berú ako 'documents'.
  final String quoteBasis;
  // Priložené dokumenty (PDF/Excel/...): [{url, name}]. Fotky ostávajú
  // v photoUrls.
  final List<Map<String, String>> documentUrls;
  // Odhad rozsahu pri platbe podľa hodín: under2h | half_day | full_day |
  // multi_day | unknown (null = nezadané).
  final String? estimatedScope;

  // ── Raw Firestore document data ────────────────────────────────────────
  // toMap()/fromFirestore() only know about the fixed fields above. Dynamic
  // per-craftsman fields written by the web app (e.g. `interest_<uid>` maps
  // containing `customerReply`) aren't part of that fixed schema, so they
  // must be read from here instead of from toMap(). See open_requests_screen.
  final Map<String, dynamic> rawData;

  // Trh dopytu ('SK' | 'CZ'); nastavuje server pri vzniku dopytu.
  final String market;

  // ── Admin-only transient fields (not stored in Firestore) ─────────────────
  final String? adminCustomerEmail;
  final String? adminCustomerPhone;
  final String? adminCraftsmanEmail;
  final String? adminCraftsmanPhone;

  ServiceRequest({
    required this.id,
    required this.customerId,
    this.craftsmanId,
    this.craftsmanName,
    required this.customerName,
    required this.customerEmail,
    required this.profession,
    List<String>? professions,
    required this.category,
    required this.description,
    this.estimatedDuration,
    this.photoUrls = const [],
    this.budget,
    this.note,
    required this.timeframe,
    this.address,
    this.location,
    required this.status,
    this.type = ServiceRequestType.direct,
    this.interestedCraftsmanIds = const [],
    required this.createdAt,
    this.craftsmanReply,
    this.quoteRequired = false,
    this.quoteDeadline,
    this.quoteBasis = 'documents',
    this.documentUrls = const [],
    this.estimatedScope,
    this.rawData = const {},
    this.market = 'SK',
    this.adminCustomerEmail,
    this.adminCustomerPhone,
    this.adminCraftsmanEmail,
    this.adminCraftsmanPhone,
  }) : professions = (professions == null || professions.isEmpty)
            ? [profession]
            : professions;

  bool get isBroadcast => type == ServiceRequestType.broadcast;

  /// Dopyt je zrušený (zákazníkom alebo automaticky po vypršaní).
  bool get isCancelled => status == ServiceRequestStatus.cancelled;

  /// 'customer' | 'auto_expired' | null
  String? get cancelReason => rawData['cancelReason']?.toString();

  /// Zákazník si dopyt skryl z prehľadu (nič sa nemaže, remeselník ho vidí ďalej).
  bool get hiddenByCustomer => rawData['hiddenByCustomer'] == true;

  /// Dopyt vznikol ako hromadný — aj keď sa po výbere remeselníka zmenil na priamy.
  bool get cameFromBroadcast =>
      isBroadcast || rawData['fromBroadcast'] == true || interestedCraftsmanIds.isNotEmpty;

  /// Symbol meny dopytu (€ / Kč).
  String get currencySymbol => Markets.of(market).symbol;

  /// Cenová ponuka sa robí po platenej obhliadke.
  bool get quoteByInspection => quoteRequired && quoteBasis == 'inspection';

  /// Stav dopytu podľa cenových ponúk (viď QuoteState).
  QuoteState get quoteState => quoteStateFromRaw(rawData);
  int get quotesCount => quotesSentFromRaw(rawData);
  int get quotesDeclinedCount => quotesDeclinedFromRaw(rawData);
  int get quotesActiveCount => quotesActiveFromRaw(rawData);
  DateTime? get firstQuoteAt => firstQuoteAtFromRaw(rawData);

  /// Termín na ponuky uplynul (platí do konca zvoleného dňa).
  bool get quoteExpired {
    final d = quoteDeadline;
    if (d == null) return false;
    return DateTime.now()
        .isAfter(DateTime(d.year, d.month, d.day, 23, 59, 59));
  }

  Map<String, dynamic> toMap() => {
    'customerId':             customerId,
    'craftsmanId':            craftsmanId,
    'craftsmanName':          craftsmanName,
    'customerName':           customerName,
    'customerEmail':          customerEmail,
    'profession':             profession,
    'professions':            professions,
    'category':               category,
    'description':            description,
    'estimatedDuration':      estimatedDuration,
    'photoUrls':              photoUrls,
    'budget':                 budget,
    'note':                   note,
    'timeframe':              timeframe,
    'address':                address,
    'location':               location,
    'status':                 status.name,
    'type':                   type.name,
    'interestedCraftsmanIds': interestedCraftsmanIds,
    'createdAt':              Timestamp.fromDate(createdAt),
    'craftsmanReply':         craftsmanReply,
    'quoteRequired':          quoteRequired,
    'quoteDeadline':          quoteDeadline != null
        ? Timestamp.fromDate(quoteDeadline!) : null,
    'quoteBasis':             quoteRequired ? quoteBasis : null,
    'documentUrls':           documentUrls,
    'estimatedScope':         quoteRequired ? null : estimatedScope,
    // adminContacts sú transient — neukladáme ich do Firestore
  };

  factory ServiceRequest.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>;
    return ServiceRequest(
      id:            doc.id,
      customerId:    map['customerId'] ?? '',
      craftsmanId:   map['craftsmanId'],
      craftsmanName: map['craftsmanName'],
      customerName:  map['customerName'] ?? '',
      customerEmail: map['customerEmail'] ?? '',
      profession:    map['profession'] ?? '',
      professions:   map['professions'] != null
          ? List<String>.from(map['professions'])
          : (map['profession'] != null && (map['profession'] as String).isNotEmpty
              ? [map['profession']]
              : []),
      category:      map['category'] ?? '',
      description:   map['description'] ?? '',
      estimatedDuration: map['estimatedDuration'],
      photoUrls:     List<String>.from(map['photoUrls'] ?? []),
      budget:        map['budget'] != null ? (map['budget'] as num).toDouble() : null,
      note:          map['note'],
      timeframe:     map['timeframe'] ?? 'flexible',
      address:       map['address'],
      location:      map['location'] as GeoPoint?,
      status: ServiceRequestStatus.values.firstWhere(
        (e) => e.name == map['status'],
        orElse: () => ServiceRequestStatus.pending),
      type: ServiceRequestType.values.firstWhere(
        (e) => e.name == (map['type'] ?? 'direct'),
        orElse: () => ServiceRequestType.direct),
      interestedCraftsmanIds:
          List<String>.from(map['interestedCraftsmanIds'] ?? []),
      createdAt:     (map['createdAt'] as Timestamp).toDate(),
      craftsmanReply: map['craftsmanReply'],
      quoteRequired: map['quoteRequired'] == true,
      quoteDeadline: map['quoteDeadline'] is Timestamp
          ? (map['quoteDeadline'] as Timestamp).toDate() : null,
      quoteBasis: map['quoteBasis'] == 'inspection' ? 'inspection' : 'documents',
      documentUrls: (map['documentUrls'] is List)
          ? (map['documentUrls'] as List)
              .whereType<Map>()
              .map((m) => {
                    'url': (m['url'] ?? '').toString(),
                    'name': (m['name'] ?? '').toString(),
                  })
              .toList()
          : const [],
      estimatedScope: map['estimatedScope']?.toString(),
      rawData:       map,
      market:        Markets.of(map['market'] as String?).code,
    );
  }

  ServiceRequest copyWith({
    String? profession,
    List<String>? professions,
    String? category,
    String? description,
    String? estimatedDuration,
    List<String>? photoUrls,
    double? budget,
    String? note,
    String? timeframe,
    String? address,
    GeoPoint? location,
    ServiceRequestStatus? status,
    String? craftsmanReply,
    List<String>? interestedCraftsmanIds,
  }) {
    return ServiceRequest(
      id:            id,
      customerId:    customerId,
      craftsmanId:   craftsmanId,
      craftsmanName: craftsmanName,
      customerName:  customerName,
      customerEmail: customerEmail,
      profession:    profession ?? this.profession,
      professions:   professions ?? this.professions,
      category:      category ?? this.category,
      description:   description ?? this.description,
      estimatedDuration: estimatedDuration ?? this.estimatedDuration,
      photoUrls:     photoUrls ?? this.photoUrls,
      budget:        budget ?? this.budget,
      note:          note ?? this.note,
      timeframe:     timeframe ?? this.timeframe,
      address:       address ?? this.address,
      location:      location ?? this.location,
      status:        status ?? this.status,
      type:          type,
      interestedCraftsmanIds:
          interestedCraftsmanIds ?? this.interestedCraftsmanIds,
      createdAt:     createdAt,
      craftsmanReply: craftsmanReply ?? this.craftsmanReply,
      quoteRequired: quoteRequired,
      quoteDeadline: quoteDeadline,
      quoteBasis:    quoteBasis,
      documentUrls:  documentUrls,
      estimatedScope: estimatedScope,
      rawData:       rawData,
      market:        market,
      // zachovaj admin kontakty
      adminCustomerEmail:  adminCustomerEmail,
      adminCustomerPhone:  adminCustomerPhone,
      adminCraftsmanEmail: adminCraftsmanEmail,
      adminCraftsmanPhone: adminCraftsmanPhone,
    );
  }

  // ── Admin helper: obohať o kontaktné info bez uloženia do Firestore ────────
  ServiceRequest copyWithAdminContacts({
    String? customerEmail,
    String? customerPhone,
    String? craftsmanEmail,
    String? craftsmanPhone,
  }) {
    return ServiceRequest(
      id:            id,
      customerId:    customerId,
      craftsmanId:   craftsmanId,
      craftsmanName: craftsmanName,
      customerName:  customerName,
      customerEmail: this.customerEmail,
      profession:    profession,
      professions:   professions,
      category:      category,
      description:   description,
      estimatedDuration: estimatedDuration,
      photoUrls:     photoUrls,
      budget:        budget,
      note:          note,
      timeframe:     timeframe,
      address:       address,
      location:      location,
      status:        status,
      type:          type,
      interestedCraftsmanIds: interestedCraftsmanIds,
      createdAt:     createdAt,
      craftsmanReply: craftsmanReply,
      quoteRequired: quoteRequired,
      quoteDeadline: quoteDeadline,
      quoteBasis:    quoteBasis,
      documentUrls:  documentUrls,
      estimatedScope: estimatedScope,
      rawData:       rawData,
      market:        market,
      adminCustomerEmail:  customerEmail ?? adminCustomerEmail,
      adminCustomerPhone:  customerPhone ?? adminCustomerPhone,
      adminCraftsmanEmail: craftsmanEmail ?? adminCraftsmanEmail,
      adminCraftsmanPhone: craftsmanPhone ?? adminCraftsmanPhone,
    );
  }
}