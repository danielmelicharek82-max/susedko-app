// lib/models/craftsman_extras.dart
//
// Doplnkové údaje o remeselníkovi: vybavenie/technika, podmienky služieb
// a certifikáty. Ukladajú sa ako ploché polia priamo v dokumente
// craftsmen/{uid} (rovnako ako ostatné polia profilu).

class CraftsmanCertificate {
  final String type;          // licence | professional | manufacturer | safety | insurance | other
  final String name;
  final String issuer;
  final int? year;            // rok vydania
  final int? validUntilYear;  // platné do (rok), null = bez obmedzenia

  const CraftsmanCertificate({
    required this.type,
    required this.name,
    this.issuer = '',
    this.year,
    this.validUntilYear,
  });

  factory CraftsmanCertificate.fromMap(Map<String, dynamic> m) =>
      CraftsmanCertificate(
        type: (m['type'] ?? 'other').toString(),
        name: (m['name'] ?? '').toString(),
        issuer: (m['issuer'] ?? '').toString(),
        year: (m['year'] as num?)?.toInt(),
        validUntilYear: (m['validUntilYear'] as num?)?.toInt(),
      );

  Map<String, dynamic> toMap() => {
        'type': type,
        'name': name,
        'issuer': issuer,
        'year': year,
        'validUntilYear': validUntilYear,
      };
}

class CraftsmanExtras {
  List<String> equipment;
  bool ownVehicle;
  bool ownTools;
  bool ownMaterial;
  bool customerMaterial;
  bool emergency;
  bool weekend;
  bool freeInspection;
  bool freeTravel;
  bool insured;
  int? teamSize;
  int? serviceRadiusKm;
  int? yearsExperience;
  int? warrantyMonths;
  List<String> languages;
  List<CraftsmanCertificate> certificates;

  CraftsmanExtras({
    List<String>? equipment,
    this.ownVehicle = false,
    this.ownTools = false,
    this.ownMaterial = false,
    this.customerMaterial = false,
    this.emergency = false,
    this.weekend = false,
    this.freeInspection = false,
    this.freeTravel = false,
    this.insured = false,
    this.teamSize,
    this.serviceRadiusKm,
    this.yearsExperience,
    this.warrantyMonths,
    List<String>? languages,
    List<CraftsmanCertificate>? certificates,
  })  : equipment = equipment ?? <String>[],
        languages = languages ?? <String>[],
        certificates = certificates ?? <CraftsmanCertificate>[];

  factory CraftsmanExtras.fromMap(Map<String, dynamic> m) {
    bool b(String k) => m[k] == true;
    int? n(String k) => (m[k] as num?)?.toInt();
    return CraftsmanExtras(
      equipment: List<String>.from((m['equipment'] as List?) ?? const []),
      ownVehicle: b('ownVehicle'),
      ownTools: b('ownTools'),
      ownMaterial: b('ownMaterial'),
      customerMaterial: b('customerMaterial'),
      emergency: b('emergency'),
      weekend: b('weekend'),
      freeInspection: b('freeInspection'),
      freeTravel: b('freeTravel'),
      insured: b('insured'),
      teamSize: n('teamSize'),
      serviceRadiusKm: n('serviceRadiusKm'),
      yearsExperience: n('yearsExperience'),
      warrantyMonths: n('warrantyMonths'),
      languages: List<String>.from((m['languages'] as List?) ?? const []),
      certificates: ((m['certificates'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) =>
              CraftsmanCertificate.fromMap(Map<String, dynamic>.from(e)))
          .where((c) => c.name.trim().isNotEmpty)
          .toList(),
    );
  }

  Map<String, dynamic> toMap() => {
        'equipment': equipment,
        'ownVehicle': ownVehicle,
        'ownTools': ownTools,
        'ownMaterial': ownMaterial,
        'customerMaterial': customerMaterial,
        'emergency': emergency,
        'weekend': weekend,
        'freeInspection': freeInspection,
        'freeTravel': freeTravel,
        'insured': insured,
        'teamSize': teamSize,
        'serviceRadiusKm': serviceRadiusKm,
        'yearsExperience': yearsExperience,
        'warrantyMonths': warrantyMonths,
        'languages': languages,
        'certificates': certificates.map((c) => c.toMap()).toList(),
      };

  CraftsmanExtras clone() => CraftsmanExtras.fromMap(toMap());

  bool get hasFlags =>
      ownVehicle || ownTools || ownMaterial || customerMaterial ||
      emergency || weekend || freeInspection || freeTravel ||
      insured;

  bool get hasNumbers =>
      teamSize != null || serviceRadiusKm != null ||
      yearsExperience != null || warrantyMonths != null;

  bool get isEmpty =>
      equipment.isEmpty && !hasFlags && !hasNumbers &&
      languages.isEmpty && certificates.isEmpty;
}
