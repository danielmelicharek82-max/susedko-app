// lib/utils/markets.dart
//
// Trhy (SK, CZ, US, DE, AT, ES, CA, PL, HU): mena, formátovanie súm a jazyk. Zdroj pravdy
// pre sumy a DPH je server (functions/markets.js); tu je len zobrazenie v appke.
//
// Trh sa určuje poľom `market` na dokumente (remeselník, dopyt, zákazka);
// chýbajúce pole = 'SK' (EUR).
//
// NOVÝ TRH: pridaj riadok do `Markets.all` (a do functions/markets.js).
// Ak má novú menu, doplň ju aj do `_symbols` a `_fmtSymbols`.

import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // v195ze

class Market {
  final String code;      // 'SK' | 'CZ' | 'US' | 'DE' | 'AT' | 'ES' | 'CA' | 'PL' | 'HU'
  final String currency;  // 'EUR' | 'CZK' | 'USD' | 'CAD' | 'PLN' | 'HUF'
  final String symbol;    // '€' | 'Kč' | 'USD' | 'CAD' | 'zł' | 'Ft'
  final String locale;    // locale pre formátovanie čísel
  final String feeKey;    // kľúč v config/pricing pre cenu obhliadky
  final double defaultFee; // predvolená cena obhliadky (ak config chýba)
  const Market(this.code, this.currency, this.symbol, this.locale,
      {this.feeKey = 'inspectionFee', this.defaultFee = 40});
}

class Markets {
  Markets._();

  static const sk = Market('SK', 'EUR', '€', 'sk_SK');
  static const cz = Market('CZ', 'CZK', 'Kč', 'cs_CZ',
      feeKey: 'inspectionFeeCZK', defaultFee: 990);
  // Symbol 'USD'/'CAD' sa píše za sumou (ako € a Kč).
  static const us = Market('US', 'USD', 'USD', 'en_US',
      feeKey: 'inspectionFeeUSD', defaultFee: 45);
  static const de = Market('DE', 'EUR', '€', 'de_DE');
  static const at = Market('AT', 'EUR', '€', 'de_AT');
  static const es = Market('ES', 'EUR', '€', 'es_ES');
  static const ca = Market('CA', 'CAD', 'CAD', 'en_CA',
      feeKey: 'inspectionFeeCAD', defaultFee: 60);
  static const pl = Market('PL', 'PLN', 'zł', 'pl_PL',
      feeKey: 'inspectionFeePLN', defaultFee: 170);
  static const hu = Market('HU', 'HUF', 'Ft', 'hu_HU',
      feeKey: 'inspectionFeeHUF', defaultFee: 15000);
  // v195ze: Spojené kráľovstvo – otvorené len ak je v config/pricing.enabledMarkets
  static const gb = Market('GB', 'GBP', '£', 'en_GB',
      feeKey: 'inspectionFeeGBP', defaultFee: 35);

  // v195zf: Francúzsko (EUR) a Švajčiarsko (CHF) – otvoria sa len cez config/pricing.enabledMarkets
  static const fr = Market('FR', 'EUR', '€', 'fr_FR');
  static const ch = Market('CH', 'CHF', 'CHF', 'de_CH',
      feeKey: 'inspectionFeeCHF', defaultFee: 50);

  // Trhy otvorené vždy.
  static const _base = <String, Market>{
    'SK': sk, 'CZ': cz, 'US': us, 'DE': de, 'AT': at, 'ES': es, 'CA': ca, 'PL': pl, 'HU': hu,
  };
  // v195ze: trhy, ktoré sa otvoria až vypínačom config/pricing.enabledMarkets (pole kódov, napr. ["GB"]).
  static const _extra = <String, Market>{'GB': gb, 'FR': fr, 'CH': ch}; // v195zf
  static Set<String> _enabled = <String>{};
  static DateTime? _cfgAt;

  /// Všetky aktuálne otvorené trhy (základné + zapnuté v config/pricing.enabledMarkets).
  static Map<String, Market> get all => _enabled.isEmpty
      ? _base
      : <String, Market>{..._base, for (final c in _enabled) if (_extra.containsKey(c)) c: _extra[c]!};

  /// Načíta config/pricing.enabledMarkets (cache 5 minút). Pri chybe ostáva posledná známa hodnota.
  static Future<void> loadConfig({bool force = false}) async {
    final at = _cfgAt;
    if (!force && at != null && DateTime.now().difference(at).inMinutes < 5) return;
    try {
      final d = await FirebaseFirestore.instance.collection('config').doc('pricing').get();
      final v = d.data()?['enabledMarkets'];
      _enabled = v is List
          ? v.map((e) => e.toString().trim().toUpperCase()).where((c) => _extra.containsKey(c)).toSet()
          : <String>{};
      _cfgAt = DateTime.now();
    } catch (_) {}
  }

  // Symbol podľa kódu meny (pre zákazky, ktoré nesú `currency`).
  static const _symbols = <String, String>{
    'EUR': '€', 'CZK': 'Kč', 'USD': 'USD', 'CAD': 'CAD', 'PLN': 'zł', 'HUF': 'Ft', 'GBP': '£', 'CHF': 'CHF', // v195zf
  };
  // Symbol pri formátovaní sumy pred číslom (NumberFormat.currency).
  static const _fmtSymbols = <String, String>{'USD': '\$', 'CAD': 'CA\$'};

  /// Trh podľa kódu. Neznámy alebo chýbajúci kód = SK.
  static Market of(String? code) => all[(code ?? '').toUpperCase()] ?? sk;

  /// Trh z poľa `market` v mape dokumentu.
  static Market fromMap(Map<String, dynamic>? map) =>
      of(map == null ? null : map['market'] as String?);

  /// Platná mena alebo 'EUR' (neznáma / chýbajúca).
  static String currencyOrEur(String? currency) {
    final c = (currency ?? '').toUpperCase();
    return _symbols.containsKey(c) ? c : 'EUR';
  }

  /// Symbol meny: 'EUR' → '€', 'CZK' → 'Kč', 'USD' → 'USD', 'CAD' → 'CAD'.
  static String symbolOfCurrency(String? currency) =>
      _symbols[currencyOrEur(currency)]!;

  /// v195zh: v preloženom texte vymení € za symbol meny (EUR ostáva nezmenené).
  static String cur(String s, [String? currency]) {
    final sym = symbolOfCurrency(currency);
    return sym == '€' ? s : s.replaceAll('€', sym);
  }

  /// v195zh: suma so symbolom meny, napr. "12.50 CHF".
  static String money(double? amount, [String? currency, int digits = 2]) =>
      '${amount?.toStringAsFixed(digits) ?? '?'} ${symbolOfCurrency(currency)}';

  /// Suma s menou trhu: "1 234,50 €" / "25 000 Kč".
  /// CZK sa zobrazuje bez haliérov, ak je suma celé číslo.
  static String format(double amount, {String? currency, String? marketCode}) {
    final m = currency != null
        ? all.values.firstWhere((x) => x.currency == currency, orElse: () => sk)
        : of(marketCode);
    final isWhole = amount == amount.roundToDouble();
    final digits = (m.currency == 'HUF' || (m.currency == 'CZK' && isWhole)) ? 0 : 2;
    final f = NumberFormat.currency(
        locale: m.locale,
        symbol: _fmtSymbols[m.currency] ?? m.symbol,
        decimalDigits: digits);
    return f.format(amount);
  }
}
