// lib/utils/billing_validators.dart
//
// Validácie fakturačných údajov.
//  • Pre Slovensko (countryCode == 'SK') platia prísne formáty.
//  • Pre ostatné krajiny stačí neprázdna hodnota — formáty identifikátorov
//    sa v EÚ líšia (NIP, adószám, ...), preto ich tu neodhadujeme.
//
// bool metódy (isValid...) používa model BillingProfile.isComplete,
// String? metódy sa dajú priamo použiť ako validator vo formulári.

import 'package:easy_localization/easy_localization.dart';

class BillingValidators {
  BillingValidators._();

  static String _digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');
  static String _compact(String s) =>
      s.replaceAll(RegExp(r'\s+'), '').toUpperCase();

  // ── bool kontroly ─────────────────────────────────────────────────────────
  static bool isValidPhone(String s) {
    final v = s.trim();
    if (!RegExp(r'^\+?[0-9 ()/\-]+$').hasMatch(v)) return false;
    final d = _digits(v);
    return d.length >= 9 && d.length <= 15;
  }

  /// Krajiny bez IBAN (platba na bankový účet inak) – IBAN sa nevyžaduje.
  static const noIbanCountries = {'US', 'CA'};
  static bool needsIban(String countryCode) => !noIbanCountries.contains(countryCode);

  /// v137: český neplatiteľ DPH nemusí mať / poznať DIČ.
  static bool dicOptional(String countryCode, bool vatPayer) => countryCode == 'CZ' && !vatPayer;

  /// v137: české IČO bez úvodných núl (napr. 123456) doplní na 8 číslic.
  static String normIco(String s, String countryCode) {
    final c = _compact(s);
    if (countryCode == 'CZ' && RegExp(r'^[0-9]{1,7}$').hasMatch(c)) return c.padLeft(8, '0');
    return s.trim();
  }

  static bool isValidZip(String s, String countryCode) {
    final v = s.trim();
    if (countryCode == 'US') return RegExp(r'^[0-9]{5}(-[0-9]{4})?$').hasMatch(v);
    if (countryCode == 'CA') return RegExp(r'^[A-Za-z][0-9][A-Za-z] ?[0-9][A-Za-z][0-9]$').hasMatch(v);
    if (countryCode == 'DE' || countryCode == 'ES') return RegExp(r'^[0-9]{5}$').hasMatch(v);
    if (countryCode == 'AT') return RegExp(r'^[0-9]{4}$').hasMatch(v);
    if (countryCode == 'FR') return RegExp(r'^[0-9]{5}$').hasMatch(v); // v195zf
    if (countryCode == 'CH') return RegExp(r'^[0-9]{4}$').hasMatch(v); // v195zf
    if (countryCode == 'PL') return RegExp(r'^[0-9]{2}-[0-9]{3}$').hasMatch(v);
    if (countryCode == 'HU') return RegExp(r'^[0-9]{4}$').hasMatch(v);
    if (countryCode == 'GB') return RegExp(r'^[A-Za-z]{1,2}[0-9][A-Za-z0-9]? ?[0-9][A-Za-z]{2}$').hasMatch(v); // v195ze
    if (countryCode == 'SK' || countryCode == 'CZ') {
      return _digits(v).length == 5 && RegExp(r'^[0-9 ]+$').hasMatch(v);
    }
    return v.length >= 3;
  }

  static bool isValidIco(String s, String countryCode) {
    final v = _compact(s);
    if (countryCode == 'SK') return RegExp(r'^[0-9]{8}$').hasMatch(v);
    if (countryCode == 'CZ') return isValidCzIco(v);
    if (countryCode == 'US') return RegExp(r'^[0-9]{2}-?[0-9]{7}$').hasMatch(v); // EIN
    // v195ze: GB – číslo firmy (Companies House: 8 číslic alebo 2 písmená + 6 číslic) alebo UTR (10 číslic); živnostník ho nemusí mať
    if (countryCode == 'GB') return v.isEmpty || RegExp(r'^([0-9]{8}|[A-Z]{2}[0-9]{6}|[0-9]{10})$').hasMatch(v);
    // v195zf: FR – SIREN (9 číslic) alebo SIRET (14); CH – UID (CHE-123.456.789, voliteľne s MWST/TVA/IVA)
    if (countryCode == 'FR') return RegExp(r'^[0-9]{9}([0-9]{5})?$').hasMatch(v);
    if (countryCode == 'CH') return RegExp(r'^(CHE)?[0-9]{9}(MWST|TVA|IVA)?$').hasMatch(v.replaceAll(RegExp(r'[.\-]'), ''));
    return v.length >= 4;
  }

  static bool isValidDic(String s, String countryCode) {
    final v = _compact(s);
    if (countryCode == 'SK') return RegExp(r'^[0-9]{10}$').hasMatch(v);
    if (countryCode == 'CZ') return RegExp(r'^(CZ)?[0-9]{8,10}$').hasMatch(v);
    if (countryCode == 'US' || countryCode == 'CA') return true; // DIČ sa v USA/Kanade nepoužíva
    if (countryCode == 'GB') return v.isEmpty || RegExp(r'^([0-9]{10}|GB[0-9]{9}|GB[0-9]{12})$').hasMatch(v); // v195ze: UTR alebo VAT
    if (countryCode == 'FR' || countryCode == 'CH') return v.isEmpty || v.length >= 4; // v195zf: samostatné DIČ sa nevyžaduje
    return v.length >= 4;
  }

  static bool isValidIcDph(String s, String countryCode) {
    // v170b: rovnaké formáty ako server (functions/markets.js VAT_ID_RE), medzery/bodky/pomlčky sa ignorujú.
    final v = _compact(s).replaceAll(RegExp(r'[.\-/]'), '');
    if (countryCode == 'SK') return RegExp(r'^SK[0-9]{10}$').hasMatch(v);
    if (countryCode == 'CZ') return RegExp(r'^CZ[0-9]{8,10}$').hasMatch(v);
    if (countryCode == 'DE') return RegExp(r'^DE[0-9]{9}$').hasMatch(v);
    if (countryCode == 'AT') return RegExp(r'^ATU[0-9]{8}$').hasMatch(v);
    if (countryCode == 'PL') return RegExp(r'^PL[0-9]{10}$').hasMatch(v);
    if (countryCode == 'HU') return RegExp(r'^HU[0-9]{8}$').hasMatch(v);
    if (countryCode == 'ES') return RegExp(r'^ES[A-Z0-9][0-9]{7}[A-Z0-9]$').hasMatch(v);
    if (countryCode == 'GB') return RegExp(r'^GB([0-9]{9}|[0-9]{12}|GD[0-9]{3}|HA[0-9]{3})$').hasMatch(v); // v195ze
    if (countryCode == 'FR') return RegExp(r'^FR[A-Z0-9]{2}[0-9]{9}$').hasMatch(v); // v195zf
    if (countryCode == 'CH') return RegExp(r'^CHE[0-9]{9}(MWST|TVA|IVA)?$').hasMatch(v); // v195zf
    return v.length >= 4;
  }

  /// České IČO: 8 číslic s kontrolnou číslicou (mod 11).
  static bool isValidCzIco(String s) {
    final v = normIco(s, 'CZ');
    if (!RegExp(r'^[0-9]{8}$').hasMatch(v)) return false;
    var sum = 0;
    for (var i = 0; i < 7; i++) {
      sum += int.parse(v[i]) * (8 - i);
    }
    final r = sum % 11;
    final check = r == 0 ? 1 : (r == 1 ? 0 : 11 - r);
    return check == int.parse(v[7]);
  }

  /// IBAN s kontrolným súčtom (mod 97).
  static bool isValidIban(String s) {
    final iban = _compact(s);
    if (!RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$').hasMatch(iban)) {
      return false;
    }
    final rearranged = iban.substring(4) + iban.substring(0, 4);
    var remainder = 0;
    for (final ch in rearranged.split('')) {
      final code = ch.codeUnitAt(0);
      final value = (code >= 65 && code <= 90) ? (code - 55).toString() : ch;
      for (final d in value.split('')) {
        remainder = (remainder * 10 + int.parse(d)) % 97;
      }
    }
    return remainder == 1;
  }

  // ── validátory pre formulár (String? = text chyby, null = v poriadku) ─────
  static String? notEmpty(String? v) =>
      (v == null || v.trim().isEmpty) ? 'billing_err_required'.tr() : null;

  static String? phone(String? v) {
    final e = notEmpty(v);
    if (e != null) return e;
    return isValidPhone(v!) ? null : 'billing_err_phone'.tr();
  }

  static String? zip(String? v, {required String countryCode}) {
    final e = notEmpty(v);
    if (e != null) return e;
    return isValidZip(v!, countryCode) ? null : 'billing_err_zip'.tr();
  }

  /// v170: USA/Kanada – IČO/DIČ/IČ DPH nie sú povinné (prázdne = v poriadku).
  static bool _naOptional(String? v, String countryCode) =>
      (countryCode == 'US' || countryCode == 'CA') && (v == null || v.trim().isEmpty);

  static String? ico(String? v, {required String countryCode}) {
    if (_naOptional(v, countryCode)) return null;
    if (countryCode == 'GB' && (v == null || v.trim().isEmpty)) return null; // v195ze
    final e = notEmpty(v);
    if (e != null) return e;
    return isValidIco(v!, countryCode) ? null : 'billing_err_ico'.tr();
  }

  static String? dic(String? v, {required String countryCode, bool vatPayer = true}) {
    if (_naOptional(v, countryCode)) return null;
    if (countryCode == 'GB' && (v == null || v.trim().isEmpty)) return null; // v195ze
    if ((countryCode == 'FR' || countryCode == 'CH') && (v == null || v.trim().isEmpty)) return null; // v195zf
    if (dicOptional(countryCode, vatPayer) && (v == null || v.trim().isEmpty)) return null;
    final e = notEmpty(v);
    if (e != null) return e;
    return isValidDic(v!, countryCode) ? null : 'billing_err_dic'.tr();
  }

  static String? icDph(String? v, {required String countryCode}) {
    if (_naOptional(v, countryCode)) return null;
    final e = notEmpty(v);
    if (e != null) return e;
    return isValidIcDph(v!, countryCode) ? null : 'billing_err_ic_dph'.tr();
  }

  static String? iban(String? v) {
    final e = notEmpty(v);
    if (e != null) return e;
    return isValidIban(v!) ? null : 'billing_err_iban'.tr();
  }
}
