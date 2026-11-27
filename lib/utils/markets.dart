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

  static const all = <String, Market>{
    'SK': sk, 'CZ': cz, 'US': us, 'DE': de, 'AT': at, 'ES': es, 'CA': ca, 'PL': pl, 'HU': hu,
  };

  // Symbol podľa kódu meny (pre zákazky, ktoré nesú `currency`).
  static const _symbols = <String, String>{
    'EUR': '€', 'CZK': 'Kč', 'USD': 'USD', 'CAD': 'CAD', 'PLN': 'zł', 'HUF': 'Ft',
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
