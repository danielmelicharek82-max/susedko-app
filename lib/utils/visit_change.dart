// lib/utils/visit_change.dart
// zz28: zmena potvrdeného termínu obhliadky dohodou - texty (8 jazykov) a výber termínov.
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:intl/intl.dart';

class VisitChange {
  static const Map<String, Map<String, String>> _t = {
    'sk': {
      'btn': "Zmeniť termín",
      'title': "Navrhnúť nový termín",
      'add': "Pridať termín",
      'send': "Odoslať návrh",
      'sent': "Návrh na zmenu termínu bol odoslaný. Platí pôvodný termín, kým ho druhá strana nepotvrdí.",
      'pending_mine': "Čaká sa na odpoveď druhej strany. Platí pôvodný termín. Navrhnuté:",
      'asked_by_craftsman': "Remeselník navrhuje zmenu termínu. Vyber nový termín alebo ponechaj pôvodný.",
      'asked_by_customer': "Zákazník navrhuje zmenu termínu. Vyber nový termín alebo ponechaj pôvodný.",
      'keep_original': "Ponechať pôvodný termín",
      'accepted': "Termín bol zmenený.",
      'declined': "Pôvodný termín zostáva.",
      'limit': "Termín sa dá zmeniť najviac 2-krát.",
      'too_late': "Do termínu je menej ako 12 hodín, termín sa už nedá zmeniť.",
    },
    'cs': {
      'btn': "Změnit termín",
      'title': "Navrhnout nový termín",
      'add': "Přidat termín",
      'send': "Odeslat návrh",
      'sent': "Návrh na změnu termínu byl odeslán. Platí původní termín, dokud ho druhá strana nepotvrdí.",
      'pending_mine': "Čeká se na odpověď druhé strany. Platí původní termín. Navrženo:",
      'asked_by_craftsman': "Řemeslník navrhuje změnu termínu. Vyberte nový termín nebo ponechte původní.",
      'asked_by_customer': "Zákazník navrhuje změnu termínu. Vyberte nový termín nebo ponechte původní.",
      'keep_original': "Ponechat původní termín",
      'accepted': "Termín byl změněn.",
      'declined': "Původní termín zůstává.",
      'limit': "Termín lze změnit nejvýše 2krát.",
      'too_late': "Do termínu zbývá méně než 12 hodin, termín už nelze změnit.",
    },
    'en': {
      'btn': "Change date",
      'title': "Propose a new date",
      'add': "Add date",
      'send': "Send proposal",
      'sent': "Your change proposal was sent. The original date stays until the other side confirms.",
      'pending_mine': "Waiting for the other side. The original date stays. Proposed:",
      'asked_by_craftsman': "The craftsman proposes a new date. Pick one or keep the original.",
      'asked_by_customer': "The customer proposes a new date. Pick one or keep the original.",
      'keep_original': "Keep original date",
      'accepted': "The date was changed.",
      'declined': "The original date stays.",
      'limit': "The date can be changed at most 2 times.",
      'too_late': "Less than 12 hours remain, the date can no longer be changed.",
    },
    'de': {
      'btn': "Termin ändern",
      'title': "Neuen Termin vorschlagen",
      'add': "Termin hinzufügen",
      'send': "Vorschlag senden",
      'sent': "Dein Änderungsvorschlag wurde gesendet. Der bisherige Termin gilt, bis die andere Seite bestätigt.",
      'pending_mine': "Warten auf die andere Seite. Der bisherige Termin gilt. Vorgeschlagen:",
      'asked_by_craftsman': "Der Handwerker schlägt einen neuen Termin vor. Wähle einen oder behalte den bisherigen.",
      'asked_by_customer': "Der Kunde schlägt einen neuen Termin vor. Wähle einen oder behalte den bisherigen.",
      'keep_original': "Bisherigen Termin behalten",
      'accepted': "Der Termin wurde geändert.",
      'declined': "Der bisherige Termin bleibt.",
      'limit': "Der Termin kann höchstens 2-mal geändert werden.",
      'too_late': "Bis zum Termin bleiben weniger als 12 Stunden, er kann nicht mehr geändert werden.",
    },
    'pl': {
      'btn': "Zmień termin",
      'title': "Zaproponuj nowy termin",
      'add': "Dodaj termin",
      'send': "Wyślij propozycję",
      'sent': "Propozycja zmiany została wysłana. Dotychczasowy termin obowiązuje do potwierdzenia przez drugą stronę.",
      'pending_mine': "Czekamy na odpowiedź drugiej strony. Obowiązuje dotychczasowy termin. Zaproponowano:",
      'asked_by_craftsman': "Fachowiec proponuje zmianę terminu. Wybierz nowy lub zostaw dotychczasowy.",
      'asked_by_customer': "Klient proponuje zmianę terminu. Wybierz nowy lub zostaw dotychczasowy.",
      'keep_original': "Zostaw dotychczasowy termin",
      'accepted': "Termin został zmieniony.",
      'declined': "Dotychczasowy termin zostaje.",
      'limit': "Termin można zmienić najwyżej 2 razy.",
      'too_late': "Do terminu zostało mniej niż 12 godzin, nie można go już zmienić.",
    },
    'hu': {
      'btn': "Időpont módosítása",
      'title': "Új időpont javaslata",
      'add': "Időpont hozzáadása",
      'send': "Javaslat küldése",
      'sent': "A módosítási javaslat elküldve. A korábbi időpont érvényes, amíg a másik fél meg nem erősíti.",
      'pending_mine': "Várakozás a másik fél válaszára. A korábbi időpont érvényes. Javasolt:",
      'asked_by_craftsman': "A szakember új időpontot javasol. Válassz egyet, vagy tartsd meg a korábbit.",
      'asked_by_customer': "Az ügyfél új időpontot javasol. Válassz egyet, vagy tartsd meg a korábbit.",
      'keep_original': "Korábbi időpont megtartása",
      'accepted': "Az időpont megváltozott.",
      'declined': "A korábbi időpont marad.",
      'limit': "Az időpont legfeljebb 2-szer módosítható.",
      'too_late': "Az időpontig kevesebb mint 12 óra van hátra, már nem módosítható.",
    },
    'es': {
      'btn': "Cambiar fecha",
      'title': "Proponer una nueva fecha",
      'add': "Añadir fecha",
      'send': "Enviar propuesta",
      'sent': "Propuesta enviada. La fecha original sigue vigente hasta que la otra parte confirme.",
      'pending_mine': "Esperando a la otra parte. Sigue la fecha original. Propuesto:",
      'asked_by_craftsman': "El profesional propone una nueva fecha. Elige una o mantén la original.",
      'asked_by_customer': "El cliente propone una nueva fecha. Elige una o mantén la original.",
      'keep_original': "Mantener la fecha original",
      'accepted': "La fecha se ha cambiado.",
      'declined': "Se mantiene la fecha original.",
      'limit': "La fecha puede cambiarse como máximo 2 veces.",
      'too_late': "Faltan menos de 12 horas, ya no se puede cambiar la fecha.",
    },
    'fr': {
      'btn': "Changer la date",
      'title': "Proposer une nouvelle date",
      'add': "Ajouter une date",
      'send': "Envoyer la proposition",
      'sent': "Proposition envoyée. La date initiale reste valable jusqu'à confirmation de l'autre partie.",
      'pending_mine': "En attente de l'autre partie. La date initiale reste valable. Proposé :",
      'asked_by_craftsman': "L'artisan propose une nouvelle date. Choisissez-en une ou gardez la date initiale.",
      'asked_by_customer': "Le client propose une nouvelle date. Choisissez-en une ou gardez la date initiale.",
      'keep_original': "Garder la date initiale",
      'accepted': "La date a été modifiée.",
      'declined': "La date initiale est conservée.",
      'limit': "La date peut être modifiée 2 fois au maximum.",
      'too_late': "Il reste moins de 12 heures, la date ne peut plus être modifiée.",
    },
  };

  static String t(BuildContext context, String key) {
    final m = _t[context.locale.languageCode] ?? _t['en']!;
    return m[key] ?? _t['sk']![key] ?? key;
  }

  /// Dialóg na výber 1 až 3 nových termínov. Vráti null pri zrušení.
  static Future<List<DateTime>?> pickSlots(BuildContext context) async {
    final slots = <DateTime>[];
    final fmt = DateFormat('EEE d.M.y HH:mm');
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
              Future<void> add() async {
                final now = DateTime.now();
                final d = await showDatePicker(
                    context: ctx,
                    initialDate: now.add(const Duration(days: 1)),
                    firstDate: now,
                    lastDate: now.add(const Duration(days: 60)));
                if (d == null) return;
                final tm = await showTimePicker(
                    context: ctx, initialTime: const TimeOfDay(hour: 10, minute: 0));
                if (tm == null) return;
                final dt = DateTime(d.year, d.month, d.day, tm.hour, tm.minute);
                if (dt.isBefore(DateTime.now()) || slots.contains(dt)) return;
                setS(() {
                  slots.add(dt);
                  slots.sort();
                });
              }

              return AlertDialog(
                title: Text(t(ctx, 'title')),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final s in slots)
                    ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event, size: 18),
                        title: Text(fmt.format(s)),
                        trailing: IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setS(() => slots.remove(s)))),
                  if (slots.length < 3)
                    OutlinedButton.icon(
                        onPressed: add,
                        icon: const Icon(Icons.add, size: 16),
                        label: Text(t(ctx, 'add'))),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text('cancel'.tr())),
                  TextButton(
                      onPressed: slots.isEmpty ? null : () => Navigator.pop(ctx, true),
                      child: Text(t(ctx, 'send'))),
                ],
              );
            }));
    if (ok != true || slots.isEmpty) return null;
    return slots;
  }
}
