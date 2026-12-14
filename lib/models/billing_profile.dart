// lib/models/billing_profile.dart
//
// Fakturačné údaje používateľa (zákazník aj remeselník).
// Ukladajú sa do súkromnej kolekcie billing_profiles/{uid} — NIE do
// verejného dokumentu craftsmen/{uid}, aby IBAN a IČO nevideli ostatní.

import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/billing_validators.dart';

class BillingProfile {
  /// Verzia znenia súhlasu so samofakturáciou. Pri zmene textu súhlasu zvýš —
  /// uloží sa spolu s časom súhlasu ako dôkaz, s čím remeselník súhlasil.
  static const String consentVersion = 'v1';

  final String role; // 'customer' | 'craftsman'
  final String phone;
  final String legalName; // zákazník: meno alebo obchodné meno; remeselník: obchodné meno
  final String street;
  final String city;
  final String zip;
  final String state; // v60: stat/provincia (USA, Kanada)
  final String country;
  final String countryCode;
  final bool isCompany; // zákazník nakupuje ako firma; remeselník je vždy true
  /// Typ poskytovateľa: 'company' | 'sole_trader' | 'private'. Predvolene
  /// 'company' (existujúci remeselníci). 'private' = súkromná osoba (etapa 2).
  final String providerType;
  final String ico;
  final String dic;
  final bool vatPayer;
  final String icDph;
  final String iban; // len remeselník
  // v185: USA/Kanada - ako chce remeselník dostať platbu (namiesto IBANu)
  final String payMethod; // '' | zelle | interac | ach | check | cash
  final String payHandle; // Zelle / Interac e-mail alebo telefón
  final String payRouting; // ACH routing (US) / transit+institution (CA)
  final String payAccount; // ACH číslo účtu
  final bool selfBillingConsent; // len remeselník
  final DateTime? selfBillingConsentAt;
  final String? selfBillingConsentVersion;
  // v195zd: súkromná osoba v CZ / PL – daňové ID, dátum narodenia (rrrr-mm-dd) a čestné vyhlásenia (DAC7)
  final String taxId;
  final String birthDate;
  final bool privateDeclaration;
  final bool privateNoBusiness60m; // PL: v posledných 60 mesiacoch bez podnikania
  final DateTime? privateDeclarationAt;

  const BillingProfile({
    required this.role,
    this.phone = '',
    this.legalName = '',
    this.street = '',
    this.city = '',
    this.zip = '',
    this.state = '',
    this.country = '',
    this.countryCode = 'SK',
    this.isCompany = false,
    this.providerType = 'company',
    this.ico = '',
    this.dic = '',
    this.vatPayer = false,
    this.icDph = '',
    this.iban = '',
    this.payMethod = '',
    this.payHandle = '',
    this.payRouting = '',
    this.payAccount = '',
    this.selfBillingConsent = false,
    this.selfBillingConsentAt,
    this.selfBillingConsentVersion,
    this.taxId = '',
    this.birthDate = '',
    this.privateDeclaration = false,
    this.privateNoBusiness60m = false,
    this.privateDeclarationAt,
  });

  static bool _ok(String s) => s.trim().isNotEmpty;

  /// v195zd: verzia znenia čestného vyhlásenia súkromnej osoby (uloží sa ako dôkaz).
  static const String privateDeclVersion = 'v1';

  /// Krajiny, kde súkromná osoba dáva daňové ID, dátum narodenia a čestné vyhlásenia.
  static bool privateDeclarationRequired(String countryCode) => countryCode == 'CZ' || countryCode == 'PL';

  /// 'dd.mm.rrrr' alebo 'rrrr-mm-dd' → 'rrrr-mm-dd'; null, ak je neplatný dátum alebo osoba nie je plnoletá.
  static String? parseBirthDate(String s) {
    final t = s.trim();
    final m1 = RegExp(r'^(\d{1,2})\.\s*(\d{1,2})\.\s*(\d{4})$').firstMatch(t);
    final m2 = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
    final int y, mo, d;
    if (m1 != null) {
      d = int.parse(m1.group(1)!);
      mo = int.parse(m1.group(2)!);
      y = int.parse(m1.group(3)!);
    } else if (m2 != null) {
      y = int.parse(m2.group(1)!);
      mo = int.parse(m2.group(2)!);
      d = int.parse(m2.group(3)!);
    } else {
      return null;
    }
    final dt = DateTime(y, mo, d);
    if (dt.year != y || dt.month != mo || dt.day != d) return null;
    final now = DateTime.now();
    var age = now.year - y;
    if (now.month < mo || (now.month == mo && now.day < d)) age--;
    if (age < 18 || age > 110) return null;
    return '${y.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
  }

  /// 'rrrr-mm-dd' → 'dd.mm.rrrr' (pre zobrazenie vo formulári).
  static String birthDateForDisplay(String iso) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso.trim());
    if (m == null) return iso;
    return '${m.group(3)}.${m.group(2)}.${m.group(1)}';
  }

  /// Sú údaje kompletné pre danú rolu? ([forRole] je rola, v ktorej ich
  /// práve potrebujeme — remeselník v zákazníckom režime sa posudzuje ako
  /// zákazník.)
  bool isCompleteFor(String forRole) {
    if (!BillingValidators.isValidPhone(phone)) return false;
    if (!_ok(legalName) || !_ok(street) || !_ok(city) || !_ok(country)) {
      return false;
    }
    if (!BillingValidators.isValidZip(zip, countryCode)) return false;

    // v58: USA/Kanada - bez EU poziadaviek (IČO/DIČ/IBAN/samofakturacia)
    final northAmerica = countryCode == 'US' || countryCode == 'CA';
    final needsCompanyData =
        ((forRole == 'craftsman' && providerType != 'private') || isCompany) &&
            !northAmerica;
    if (needsCompanyData) {
      if (!BillingValidators.isValidIco(ico, countryCode)) return false;
      if (!(BillingValidators.dicOptional(countryCode, vatPayer) && dic.trim().isEmpty) &&
          !BillingValidators.isValidDic(dic, countryCode)) {
        return false;
      }
      if (vatPayer && !BillingValidators.isValidIcDph(icDph, countryCode)) {
        return false;
      }
    }
    if (forRole == 'craftsman') {
      // USA: IBAN sa nepoužíva (zákazník platí remeselníkovi priamo mimo appky)
      if (!northAmerica) {
        if (BillingValidators.needsIban(countryCode) &&
            !BillingValidators.isValidIban(iban)) {
          return false;
        }
        // Súkromná osoba nedostáva samofakturované doklady → súhlas nepotrebuje.
        if (providerType != 'private' && !selfBillingConsent) return false;
      }
    }
    // v195zd: súkromná osoba v CZ / PL – daňové ID, dátum narodenia a čestné vyhlásenia (DAC7)
    if (forRole == 'craftsman' && providerType == 'private' && privateDeclarationRequired(countryCode)) {
      if (taxId.trim().length < 5) return false;
      if (parseBirthDate(birthDate) == null) return false;
      if (!privateDeclaration) return false;
      if (countryCode == 'PL' && !privateNoBusiness60m) return false;
    }
    return true;
  }

  /// Mapa pre Firestore. Čas súhlasu a updatedAt dopĺňa služba.
  Map<String, dynamic> toMap() => {
        'role': role,
        'phone': phone,
        'legalName': legalName,
        'street': street,
        'city': city,
        'zip': zip,
        'state': state,
        'country': country,
        'countryCode': countryCode,
        'isCompany': isCompany,
        'providerType': providerType,
        'ico': ico,
        'dic': dic,
        'vatPayer': vatPayer,
        'icDph': icDph,
        'iban': iban,
        'payMethod': payMethod,
        'payHandle': payHandle,
        'payRouting': payRouting,
        'payAccount': payAccount,
        'selfBillingConsent': selfBillingConsent,
        // v195zd: len pri súkromnej osobe (inak sa polia neposielajú)
        if (providerType == 'private') ...{
          'taxId': taxId,
          'birthDate': birthDate,
          'privateDeclaration': privateDeclaration,
          'privateNoBusiness60m': privateNoBusiness60m,
          'privateDeclarationVersion': privateDeclaration ? privateDeclVersion : '',
          'privateDeclarationAt': privateDeclaration
              ? (privateDeclarationAt != null
                  ? Timestamp.fromDate(privateDeclarationAt!)
                  : FieldValue.serverTimestamp())
              : null,
        },
      };

  static String _s(Object? v) => (v ?? '').toString();

  factory BillingProfile.fromMap(Map<String, dynamic> m) {
    return BillingProfile(
      role: _s(m['role']).isEmpty ? 'customer' : _s(m['role']),
      phone: _s(m['phone']),
      legalName: _s(m['legalName']),
      street: _s(m['street']),
      city: _s(m['city']),
      zip: _s(m['zip']),
      state: _s(m['state']),
      country: _s(m['country']),
      countryCode: _s(m['countryCode']).isEmpty ? 'SK' : _s(m['countryCode']),
      isCompany: m['isCompany'] == true,
      providerType: _s(m['providerType']).isEmpty ? 'company' : _s(m['providerType']),
      ico: _s(m['ico']),
      dic: _s(m['dic']),
      vatPayer: m['vatPayer'] == true,
      icDph: _s(m['icDph']),
      iban: _s(m['iban']),
      payMethod: _s(m['payMethod']),
      payHandle: _s(m['payHandle']),
      payRouting: _s(m['payRouting']),
      payAccount: _s(m['payAccount']),
      selfBillingConsent: m['selfBillingConsent'] == true,
      selfBillingConsentAt: m['selfBillingConsentAt'] is Timestamp
          ? (m['selfBillingConsentAt'] as Timestamp).toDate()
          : null,
      selfBillingConsentVersion: m['selfBillingConsentVersion'] as String?,
      taxId: _s(m['taxId']),
      birthDate: _s(m['birthDate']),
      privateDeclaration: m['privateDeclaration'] == true,
      privateNoBusiness60m: m['privateNoBusiness60m'] == true,
      privateDeclarationAt: m['privateDeclarationAt'] is Timestamp
          ? (m['privateDeclarationAt'] as Timestamp).toDate()
          : null,
    );
  }
}
