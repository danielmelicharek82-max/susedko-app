// lib/models/craftsman.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'craftsman_extras.dart';
import '../utils/pricing.dart';
import '../utils/markets.dart';

class Craftsman {
  final String id;
  final String name;
  final String? bio;
  final String? profileImage;
  final String? email;

  final String profession;
  final String category;
  final List<String> skills;
  final String? cityName;
  final String? streetAddress;
  final GeoPoint? geoPoint;

  final double? hourlyRate;         // sadzba remeselníka (interná)
  final double? hourlyRateCustomer; // sadzba pre zákazníka (+10%)

  final double depositPercent;
  final bool isVerified;
  final double rating;
  final int reviewCount;
  final bool isActive;
  final CraftsmanExtras extras;
  final DateTime? createdAt;
  final String market; // 'SK' | 'CZ' (podľa krajiny remeselníka)
  final bool vatPayer; // platiteľ DPH (server kopíruje z fakturačných údajov)
  final String providerType; // 'company' | 'sole_trader' | 'private' (server kopíruje z fakturačných údajov)

  Craftsman({
    required this.id,
    required this.name,
    this.bio,
    this.profileImage,
    this.email,
    this.profession = '',
    this.category = '',
    this.skills = const [],
    this.cityName,
    this.streetAddress,
    this.geoPoint,
    this.hourlyRate,
    this.hourlyRateCustomer,
    this.depositPercent = 30.0,
    this.isVerified = false,
    this.rating = 0.0,
    this.reviewCount = 0,
    this.isActive = true,
    this.createdAt,
    this.market = 'SK',
    this.vatPayer = false,
    this.providerType = 'company',
    CraftsmanExtras? extras,
  }) : extras = extras ?? CraftsmanExtras();

  /// Súkromná osoba (bez živnosti) — zobrazuje sa s odznakom.
  bool get isPrivate => providerType == 'private';

  /// Symbol meny trhu remeselníka (€ / Kč).
  String get currencySymbol => Markets.of(market).symbol;

  /// Cena ktorú vidí zákazník — ak nie je uložená, vypočíta sa +10%
  double? get displayRate {
    // Nový model: zákazník vidí sadzbu remeselníka (uložená hodnota môže byť
    // ešte stará, s prirážkou, kým ju server nedorovná).
    if (Pricing.commissionModelEnabled) return hourlyRate;
    if (hourlyRateCustomer != null) return hourlyRateCustomer;
    if (hourlyRate != null) return Pricing.customerNetRate(hourlyRate!);
    return null;
  }

  /// Cena za hodinu pre zákazníka S DPH. Použi ju na zobrazenie, keď sa
  /// zákazníkom ukazujú ceny s DPH (pozri Pricing.vatPercent).
  double? get displayRateGross {
    final net = displayRate;
    return net == null ? null : Pricing.withVat(net);
  }

  /// Sadzba, ktorú vidí zákazník: s DPH, ak sú zapnuté ceny s DPH
  /// (config/pricing.vatEnabled), inak bez DPH ako doteraz.
  double? get displayRateForCustomer {
    // v37-vat-payer: nový model – platiteľ DPH má sadzbu zobrazenú s DPH.
    if (Pricing.commissionModelEnabled) {
      final r = hourlyRate;
      if (r == null) return null;
      return _commissionVat ? Pricing.withVat(r, vat: Pricing.workVatFor(market)) : r;
    }
    return Pricing.vatEnabled ? displayRateGross : displayRate;
  }

  bool get _commissionVat =>
      Pricing.commissionModelEnabled && vatPayer && Pricing.workVatFor(market) > 0;

  /// v160: sadzba DPH, ktorú platiteľ DPH pripočíta k cene (0 = nie je platiteľ / model vypnutý).
  double get commissionVatPercent => _commissionVat ? Pricing.workVatFor(market) : 0.0;

  /// Má sa pri sadzbe zobraziť „s DPH“?
  bool get showsVatTag =>
      Pricing.commissionModelEnabled ? _commissionVat : Pricing.vatEnabled;

  String? get fullAddress {
    if (streetAddress != null && cityName != null) return '$streetAddress, $cityName';
    if (streetAddress != null) return streetAddress;
    if (cityName != null) return cityName;
    return null;
  }

  Map<String, dynamic> toMap() => {
    ...extras.toMap(),
    'name':               name,
    'bio':                bio,
    'profileImage':       profileImage,
    'email':              email,
    'profession':         profession,
    'category':           category,
    'skills':             skills,
    'cityName':           cityName,
    'streetAddress':      streetAddress,
    'geoPoint':           geoPoint,
    'hourlyRate':         hourlyRate,
    'hourlyRateCustomer': hourlyRateCustomer,
    'depositPercent':     depositPercent,
    'isVerified':         isVerified,
    'rating':             rating,
    'reviewCount':        reviewCount,
    'isActive':           isActive,
    'createdAt':          createdAt != null
        ? Timestamp.fromDate(createdAt!)
        : FieldValue.serverTimestamp(),
  };

  factory Craftsman.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>;
    return Craftsman(
      extras: CraftsmanExtras.fromMap((doc.data() as Map<String, dynamic>?) ?? <String, dynamic>{}),
      id:               doc.id,
      name:             map['name'] ?? '',
      bio:              map['bio'],
      profileImage:     map['profileImage'],
      email:            map['email'],
      profession:       map['profession'] ?? '',
      category:         map['category'] ?? '',
      skills:           List<String>.from(map['skills'] ?? []),
      cityName:         map['cityName'],
      streetAddress:    map['streetAddress'],
      geoPoint:         map['geoPoint'] as GeoPoint?,
      hourlyRate:       map['hourlyRate'] != null
          ? (map['hourlyRate'] as num).toDouble() : null,
      hourlyRateCustomer: map['hourlyRateCustomer'] != null
          ? (map['hourlyRateCustomer'] as num).toDouble() : null,
      depositPercent:   (map['depositPercent'] as num?)?.toDouble() ?? 30.0,
      isVerified:       map['isVerified'] ?? false,
      rating:           (map['rating'] as num?)?.toDouble() ?? 0.0,
      reviewCount:      map['reviewCount'] ?? 0,
      isActive:         map['isActive'] ?? true,
      createdAt:        map['createdAt'] is Timestamp
          ? (map['createdAt'] as Timestamp).toDate() : null,
      market:           Markets.of((map['market'] ?? map['countryCode']) as String?).code,
      vatPayer:         map['vatPayer'] == true,
      providerType:     (map['providerType'] as String?) ?? 'company',
    );
  }

  Craftsman copyWith({
    CraftsmanExtras? extras,
    String? name, String? bio, String? profileImage, String? email,
    String? profession, String? category, List<String>? skills,
    String? cityName, String? streetAddress, GeoPoint? geoPoint,
    double? hourlyRate, double? hourlyRateCustomer,
    double? depositPercent, bool? isVerified,
    double? rating, int? reviewCount, bool? isActive,
  }) {
    return Craftsman(
      extras: extras ?? this.extras,
      id: id,
      name: name ?? this.name,
      bio: bio ?? this.bio,
      profileImage: profileImage ?? this.profileImage,
      email: email ?? this.email,
      profession: profession ?? this.profession,
      category: category ?? this.category,
      skills: skills ?? this.skills,
      cityName: cityName ?? this.cityName,
      streetAddress: streetAddress ?? this.streetAddress,
      geoPoint: geoPoint ?? this.geoPoint,
      hourlyRate: hourlyRate ?? this.hourlyRate,
      hourlyRateCustomer: hourlyRateCustomer ?? this.hourlyRateCustomer,
      depositPercent: depositPercent ?? this.depositPercent,
      isVerified: isVerified ?? this.isVerified,
      rating: rating ?? this.rating,
      reviewCount: reviewCount ?? this.reviewCount,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      market: market,
      vatPayer: vatPayer,
      providerType: providerType,
    );
  }
}