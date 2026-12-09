// lib/services/app_review_service.dart  (v61)
//
// Hodnotenie aplikacie v Google Play / App Store.
//  • maybeAsk(): po 3. spusteni appky (s navstevou profilu) sa raz opyta
//    "Paci sa vam Susedko?". Ano -> systemove okno obchodu, Nie -> ponuka
//    napisat spatnu vazbu e-mailom. Najviac 3x, nie castejsie ako raz za 90 dni.
//  • openStore(): trvale tlacidlo "Ohodnotte Susedko" (otvori stranku apky).

import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class AppReviewService {
  AppReviewService._();

  /// ID aplikacie z App Store Connect (cislo, napr. '6451234567').
  /// Kym je prazdne, na iOS sa tlacidlo ani okno nezobrazia.
  static const String appStoreId = '6766783974';

  /// Kam ma prist spatna vazba od nespokojnych pouzivatelov.
  static const String feedbackEmail = 'reviziakotlov@gmail.com';

  static bool _sessionCounted = false;
  static bool _askedThisSession = false;

  static bool get storeAvailable => !(Platform.isIOS && appStoreId.isEmpty);

  static const _tr = <String, Map<String, String>>{
    'q_title': {
      'sk': 'Páči sa vám Susedko?', 'cs': 'Líbí se vám Susedko?',
      'en': 'Do you like Susedko?', 'de': 'Gefällt Ihnen Susedko?',
      'pl': 'Podoba Ci się Susedko?', 'hu': 'Tetszik a Susedko?',
      'es': '¿Te gusta Susedko?',
    },
    'q_yes': {
      'sk': 'Áno', 'cs': 'Ano', 'en': 'Yes', 'de': 'Ja', 'pl': 'Tak',
      'hu': 'Igen', 'es': 'Sí',
    },
    'q_no': {
      'sk': 'Nie', 'cs': 'Ne', 'en': 'No', 'de': 'Nein', 'pl': 'Nie',
      'hu': 'Nem', 'es': 'No',
    },
    'fb_title': {
      'sk': 'Ďakujeme za úprimnosť', 'cs': 'Děkujeme za upřímnost',
      'en': 'Thanks for being honest', 'de': 'Danke für Ihre Ehrlichkeit',
      'pl': 'Dziękujemy za szczerość', 'hu': 'Köszönjük az őszinteséget',
      'es': 'Gracias por tu sinceridad',
    },
    'fb_body': {
      'sk': 'Napíšte nám, čo by sme mali zlepšiť. Prečítame si to.',
      'cs': 'Napište nám, co bychom měli zlepšit. Přečteme si to.',
      'en': 'Tell us what we should improve. We will read it.',
      'de': 'Schreiben Sie uns, was wir verbessern sollen. Wir lesen es.',
      'pl': 'Napisz, co powinniśmy poprawić. Przeczytamy to.',
      'hu': 'Írja meg, mit javítsunk. El fogjuk olvasni.',
      'es': 'Cuéntanos qué deberíamos mejorar. Lo leeremos.',
    },
    'fb_send': {
      'sk': 'Napísať', 'cs': 'Napsat', 'en': 'Write', 'de': 'Schreiben',
      'pl': 'Napisz', 'hu': 'Írok', 'es': 'Escribir',
    },
    'fb_cancel': {
      'sk': 'Nie, ďakujem', 'cs': 'Ne, děkuji', 'en': 'No, thanks',
      'de': 'Nein, danke', 'pl': 'Nie, dziękuję', 'hu': 'Köszönöm, nem',
      'es': 'No, gracias',
    },
    'tile_title': {
      'sk': 'Ohodnoťte Susedko', 'cs': 'Ohodnoťte Susedko',
      'en': 'Rate Susedko', 'de': 'Susedko bewerten',
      'pl': 'Oceń Susedko', 'hu': 'Értékelje a Susedkót',
      'es': 'Valora Susedko',
    },
    'tile_sub': {
      'sk': 'Pomôžete nám, aby nás našlo viac ľudí',
      'cs': 'Pomůžete nám, aby nás našlo víc lidí',
      'en': 'Help more people find us',
      'de': 'Helfen Sie, dass uns mehr Menschen finden',
      'pl': 'Pomóż, aby więcej osób nas znalazło',
      'hu': 'Segítsen, hogy többen ránk találjanak',
      'es': 'Ayúdanos a llegar a más personas',
    },
  };

  static String t(BuildContext context, String key) {
    final l = Localizations.localeOf(context).languageCode;
    final m = _tr[key]!;
    return m[l] ?? m['en']!;
  }

  /// Otvori stranku aplikacie v obchode (Google Play / App Store).
  static Future<void> openStore() async {
    if (!storeAvailable) return;
    try {
      await InAppReview.instance.openStoreListing(
          appStoreId: appStoreId.isEmpty ? null : appStoreId);
    } catch (e) {
      debugPrint('AppReviewService.openStore: $e');
    }
  }

  static Future<void> maybeAsk(BuildContext context) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!_sessionCounted) {
        _sessionCounted = true;
        await p.setInt('rv_sessions', (p.getInt('rv_sessions') ?? 0) + 1);
      }
      if (_askedThisSession || !storeAvailable) return;
      final sessions = p.getInt('rv_sessions') ?? 0;
      final asked = p.getInt('rv_asked') ?? 0;
      final last = p.getInt('rv_last') ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (sessions < 3 || asked >= 3) return;
      if (last > 0 && now - last < 90 * 24 * 3600 * 1000) return;

      await Future.delayed(const Duration(seconds: 2));
      if (!context.mounted) return;
      _askedThisSession = true;
      await p.setInt('rv_asked', asked + 1);
      await p.setInt('rv_last', now);

      final liked = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t(ctx, 'q_title')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t(ctx, 'q_no'))),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t(ctx, 'q_yes'))),
          ],
        ),
      );
      if (liked == true) {
        final r = InAppReview.instance;
        if (await r.isAvailable()) {
          await r.requestReview();
        } else {
          await openStore();
        }
      } else if (liked == false) {
        if (!context.mounted) return;
        final send = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t(ctx, 'fb_title')),
            content: Text(t(ctx, 'fb_body')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(t(ctx, 'fb_cancel'))),
              ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(t(ctx, 'fb_send'))),
            ],
          ),
        );
        if (send == true) {
          await launchUrl(
              Uri.parse('mailto:$feedbackEmail?subject=Susedko%20feedback'));
        }
      }
    } catch (e) {
      debugPrint('AppReviewService.maybeAsk: $e');
    }
  }
}
