// lib/utils/request_hide.dart
// zz37: skrytie otvoreného dopytu zo zoznamu remeselníka (uložené na serveri, platí v appke aj na webe).
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:cloud_functions/cloud_functions.dart';

class RequestHide {
  static const Map<String, Map<String, String>> _t = {
    'sk': {
      'hide': "Skryť",
      'restore': "Obnoviť",
      'hidden_link': "Skryté dopyty ({n})",
      'back': "Späť na dopyty",
      'undo': "Vrátiť späť",
      'hidden_ok': "Dopyt je skrytý. Zobrazí sa znova, ak ho zákazník podstatne zmení.",
      'restored': "Dopyt je znova v zozname.",
      'none': "Žiadne skryté dopyty.",
      'err': "Skrytie sa nepodarilo.",
    },
    'cs': {
      'hide': "Skrýt",
      'restore': "Obnovit",
      'hidden_link': "Skryté poptávky ({n})",
      'back': "Zpět na poptávky",
      'undo': "Vrátit zpět",
      'hidden_ok': "Poptávka je skrytá. Zobrazí se znovu, pokud ji zákazník podstatně změní.",
      'restored': "Poptávka je znovu v seznamu.",
      'none': "Žádné skryté poptávky.",
      'err': "Skrytí se nepodařilo.",
    },
    'en': {
      'hide': "Hide",
      'restore': "Restore",
      'hidden_link': "Hidden requests ({n})",
      'back': "Back to requests",
      'undo': "Undo",
      'hidden_ok': "The request is hidden. It will reappear if the customer changes it significantly.",
      'restored': "The request is back in your list.",
      'none': "No hidden requests.",
      'err': "Could not hide the request.",
    },
    'de': {
      'hide': "Ausblenden",
      'restore': "Wiederherstellen",
      'hidden_link': "Ausgeblendete Anfragen ({n})",
      'back': "Zurück zu den Anfragen",
      'undo': "Rückgängig",
      'hidden_ok': "Die Anfrage ist ausgeblendet. Sie erscheint wieder, wenn der Kunde sie wesentlich ändert.",
      'restored': "Die Anfrage ist wieder in der Liste.",
      'none': "Keine ausgeblendeten Anfragen.",
      'err': "Ausblenden fehlgeschlagen.",
    },
    'pl': {
      'hide': "Ukryj",
      'restore': "Przywróć",
      'hidden_link': "Ukryte zapytania ({n})",
      'back': "Wróć do zapytań",
      'undo': "Cofnij",
      'hidden_ok': "Zapytanie jest ukryte. Pojawi się ponownie, jeśli klient istotnie je zmieni.",
      'restored': "Zapytanie wróciło na listę.",
      'none': "Brak ukrytych zapytań.",
      'err': "Nie udało się ukryć zapytania.",
    },
    'hu': {
      'hide': "Elrejtés",
      'restore': "Visszaállítás",
      'hidden_link': "Elrejtett igények ({n})",
      'back': "Vissza az igényekhez",
      'undo': "Visszavonás",
      'hidden_ok': "Az igény el van rejtve. Újra megjelenik, ha az ügyfél jelentősen módosítja.",
      'restored': "Az igény újra a listában van.",
      'none': "Nincs elrejtett igény.",
      'err': "Az elrejtés nem sikerült.",
    },
    'es': {
      'hide': "Ocultar",
      'restore': "Restaurar",
      'hidden_link': "Solicitudes ocultas ({n})",
      'back': "Volver a las solicitudes",
      'undo': "Deshacer",
      'hidden_ok': "La solicitud está oculta. Volverá a aparecer si el cliente la cambia de forma importante.",
      'restored': "La solicitud vuelve a estar en la lista.",
      'none': "No hay solicitudes ocultas.",
      'err': "No se pudo ocultar la solicitud.",
    },
    'fr': {
      'hide': "Masquer",
      'restore': "Rétablir",
      'hidden_link': "Demandes masquées ({n})",
      'back': "Retour aux demandes",
      'undo': "Annuler",
      'hidden_ok': "La demande est masquée. Elle réapparaîtra si le client la modifie de façon importante.",
      'restored': "La demande est de nouveau dans la liste.",
      'none': "Aucune demande masquée.",
      'err': "Impossible de masquer la demande.",
    },
  };

  static String t(BuildContext context, String key, [Map<String, String>? args]) {
    final l = context.locale.languageCode;
    var s = (_t[l] ?? _t['sk']!)[key] ?? _t['sk']![key] ?? key;
    args?.forEach((k, v) => s = s.replaceAll('{$k}', v));
    return s;
  }

  static FirebaseFunctions get _fn => FirebaseFunctions.instanceFor(region: 'europe-west1');

  /// requestId -> čas skrytia (ms)
  static Future<Map<String, int>> load() async {
    try {
      final r = await _fn.httpsCallable('listHiddenRequests').call();
      final ids = (r.data is Map ? (r.data as Map)['ids'] : null);
      if (ids is! Map) return {};
      return ids.map((k, v) => MapEntry(k.toString(), (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  /// Vráti čas skrytia (ms) alebo null pri odkrytí. Pri chybe vyhodí výnimku.
  static Future<int?> set(String requestId, bool hidden) async {
    final r = await _fn.httpsCallable('setRequestHidden').call({'requestId': requestId, 'hidden': hidden});
    final at = r.data is Map ? (r.data as Map)['at'] : null;
    return at is num ? at.toInt() : null;
  }
}
