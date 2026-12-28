// lib/utils/request_info.dart
// zz36: "Požiadať o doplnenie" - remeselník vyberie zo zoznamu, čo v dopyte chýba; zákazník dostane pruh a dopyt doplní.
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

class RequestInfo {
  static const List<String> reasons = ['photos', 'description', 'dimensions', 'address', 'timeframe', 'budget'];

  static const Map<String, Map<String, String>> _t = {
    'sk': {
      'btn': "Požiadať o doplnenie",
      'title': "Čo treba doplniť?",
      'hint': "Zákazník dostane upozornenie a dopyt doplní. Žiadosť môžeš poslať raz, kým zákazník dopyt neupraví.",
      'r_photos': "Viac fotiek",
      'r_description': "Jasnejší popis práce",
      'r_dimensions': "Rozmery alebo množstvo",
      'r_address': "Presnejšie miesto alebo adresa",
      'r_timeframe': "Termín alebo časový rámec",
      'r_budget': "Rozpočet",
      'send': "Odoslať žiadosť",
      'cancel': "Zrušiť",
      'sent': "Žiadosť bola odoslaná zákazníkovi.",
      'need_one': "Vyber aspoň jeden dôvod.",
      'err_open': "Žiadosť si už poslal. Počkaj, kým zákazník dopyt doplní.",
      'err_limit': "Na tento dopyt už nemožno poslať ďalšiu žiadosť.",
      'err_other': "Žiadosť sa nepodarilo odoslať.",
      'banner_title': "Remeselník má záujem, ale potrebuje doplniť:",
      'banner_hint': "Po úprave dopytu to remeselníci uvidia a dostanú upozornenie.",
      'banner_btn': "Doplniť dopyt",
    },
    'cs': {
      'btn': "Požádat o doplnění",
      'title': "Co je třeba doplnit?",
      'hint': "Zákazník dostane upozornění a poptávku doplní. Žádost můžeš poslat jednou, dokud zákazník poptávku neupraví.",
      'r_photos': "Více fotek",
      'r_description': "Jasnější popis práce",
      'r_dimensions': "Rozměry nebo množství",
      'r_address': "Přesnější místo nebo adresa",
      'r_timeframe': "Termín nebo časový rámec",
      'r_budget': "Rozpočet",
      'send': "Odeslat žádost",
      'cancel': "Zrušit",
      'sent': "Žádost byla odeslána zákazníkovi.",
      'need_one': "Vyber alespoň jeden důvod.",
      'err_open': "Žádost jsi už poslal. Počkej, až zákazník poptávku doplní.",
      'err_limit': "Na tuto poptávku už nelze poslat další žádost.",
      'err_other': "Žádost se nepodařilo odeslat.",
      'banner_title': "Řemeslník má zájem, ale potřebuje doplnit:",
      'banner_hint': "Po úpravě poptávky to řemeslníci uvidí a dostanou upozornění.",
      'banner_btn': "Doplnit poptávku",
    },
    'en': {
      'btn': "Ask for more details",
      'title': "What is missing?",
      'hint': "The customer gets a notification and can update the request. You can send one request until the customer edits it.",
      'r_photos': "More photos",
      'r_description': "A clearer description of the work",
      'r_dimensions': "Dimensions or quantity",
      'r_address': "A more precise place or address",
      'r_timeframe': "Date or timeframe",
      'r_budget': "Budget",
      'send': "Send request",
      'cancel': "Cancel",
      'sent': "Your request was sent to the customer.",
      'need_one': "Select at least one reason.",
      'err_open': "You already sent a request. Wait until the customer updates the request.",
      'err_limit': "No more requests can be sent for this job.",
      'err_other': "The request could not be sent.",
      'banner_title': "A craftsman is interested but needs more details:",
      'banner_hint': "Craftsmen will see your update and get a notification.",
      'banner_btn': "Update request",
    },
    'de': {
      'btn': "Um Ergänzung bitten",
      'title': "Was fehlt?",
      'hint': "Der Kunde erhält eine Benachrichtigung und kann die Anfrage ergänzen. Du kannst eine Bitte senden, bis der Kunde die Anfrage ändert.",
      'r_photos': "Mehr Fotos",
      'r_description': "Eine klarere Beschreibung der Arbeit",
      'r_dimensions': "Maße oder Menge",
      'r_address': "Genauerer Ort oder Adresse",
      'r_timeframe': "Termin oder Zeitrahmen",
      'r_budget': "Budget",
      'send': "Bitte senden",
      'cancel': "Abbrechen",
      'sent': "Deine Bitte wurde an den Kunden gesendet.",
      'need_one': "Wähle mindestens einen Grund.",
      'err_open': "Du hast bereits eine Bitte gesendet. Warte, bis der Kunde die Anfrage ergänzt.",
      'err_limit': "Für diese Anfrage können keine weiteren Bitten gesendet werden.",
      'err_other': "Die Bitte konnte nicht gesendet werden.",
      'banner_title': "Ein Handwerker hat Interesse, braucht aber mehr Angaben:",
      'banner_hint': "Handwerker sehen die Änderung und werden benachrichtigt.",
      'banner_btn': "Anfrage ergänzen",
    },
    'pl': {
      'btn': "Poproś o uzupełnienie",
      'title': "Czego brakuje?",
      'hint': "Klient otrzyma powiadomienie i uzupełni zapytanie. Możesz wysłać jedną prośbę, dopóki klient nie zmieni zapytania.",
      'r_photos': "Więcej zdjęć",
      'r_description': "Jaśniejszy opis pracy",
      'r_dimensions': "Wymiary lub ilość",
      'r_address': "Dokładniejsze miejsce lub adres",
      'r_timeframe': "Termin lub ramy czasowe",
      'r_budget': "Budżet",
      'send': "Wyślij prośbę",
      'cancel': "Anuluj",
      'sent': "Prośba została wysłana do klienta.",
      'need_one': "Wybierz co najmniej jeden powód.",
      'err_open': "Prośba została już wysłana. Poczekaj, aż klient uzupełni zapytanie.",
      'err_limit': "Do tego zapytania nie można już wysłać kolejnej prośby.",
      'err_other': "Nie udało się wysłać prośby.",
      'banner_title': "Fachowiec jest zainteresowany, ale potrzebuje uzupełnienia:",
      'banner_hint': "Fachowcy zobaczą zmianę i otrzymają powiadomienie.",
      'banner_btn': "Uzupełnij zapytanie",
    },
    'hu': {
      'btn': "Kiegészítés kérése",
      'title': "Mi hiányzik?",
      'hint': "Az ügyfél értesítést kap, és kiegészítheti a kérést. Egy kérést küldhetsz, amíg az ügyfél nem módosítja az igényt.",
      'r_photos': "Több fotó",
      'r_description': "Világosabb munkaleírás",
      'r_dimensions': "Méretek vagy mennyiség",
      'r_address': "Pontosabb hely vagy cím",
      'r_timeframe': "Időpont vagy időkeret",
      'r_budget': "Költségkeret",
      'send': "Kérés elküldése",
      'cancel': "Mégse",
      'sent': "A kérést elküldtük az ügyfélnek.",
      'need_one': "Válassz legalább egy okot.",
      'err_open': "Már küldtél kérést. Várd meg, amíg az ügyfél kiegészíti az igényt.",
      'err_limit': "Ehhez az igényhez már nem küldhető további kérés.",
      'err_other': "A kérést nem sikerült elküldeni.",
      'banner_title': "Egy szakember érdeklődik, de további adatokra van szüksége:",
      'banner_hint': "A szakemberek látják a módosítást, és értesítést kapnak.",
      'banner_btn': "Igény kiegészítése",
    },
    'es': {
      'btn': "Pedir más detalles",
      'title': "¿Qué falta?",
      'hint': "El cliente recibe una notificación y puede completar la solicitud. Puedes enviar una petición hasta que el cliente edite la solicitud.",
      'r_photos': "Más fotos",
      'r_description': "Una descripción más clara del trabajo",
      'r_dimensions': "Medidas o cantidad",
      'r_address': "Lugar o dirección más precisos",
      'r_timeframe': "Fecha o plazo",
      'r_budget': "Presupuesto",
      'send': "Enviar petición",
      'cancel': "Cancelar",
      'sent': "La petición se envió al cliente.",
      'need_one': "Elige al menos un motivo.",
      'err_open': "Ya enviaste una petición. Espera a que el cliente complete la solicitud.",
      'err_limit': "No se pueden enviar más peticiones para esta solicitud.",
      'err_other': "No se pudo enviar la petición.",
      'banner_title': "Un profesional está interesado, pero necesita más datos:",
      'banner_hint': "Los profesionales verán el cambio y recibirán una notificación.",
      'banner_btn': "Completar solicitud",
    },
    'fr': {
      'btn': "Demander des précisions",
      'title': "Que manque-t-il ?",
      'hint': "Le client reçoit une notification et peut compléter la demande. Tu peux envoyer une demande tant que le client n'a pas modifié la sienne.",
      'r_photos': "Plus de photos",
      'r_description': "Une description plus claire des travaux",
      'r_dimensions': "Dimensions ou quantité",
      'r_address': "Lieu ou adresse plus précis",
      'r_timeframe': "Date ou délai",
      'r_budget': "Budget",
      'send': "Envoyer la demande",
      'cancel': "Annuler",
      'sent': "Ta demande a été envoyée au client.",
      'need_one': "Choisis au moins un motif.",
      'err_open': "Tu as déjà envoyé une demande. Attends que le client complète la sienne.",
      'err_limit': "Aucune autre demande ne peut être envoyée pour cette annonce.",
      'err_other': "La demande n'a pas pu être envoyée.",
      'banner_title': "Un artisan est intéressé mais a besoin de précisions :",
      'banner_hint': "Les artisans verront la modification et recevront une notification.",
      'banner_btn': "Compléter la demande",
    },
  };

  static String t(BuildContext context, String key) {
    final l = context.locale.languageCode;
    return (_t[l] ?? _t['sk']!)[key] ?? _t['sk']![key] ?? key;
  }
}

/// Tlačidlo pre remeselníka na karte otvoreného dopytu.
class RequestInfoAsk extends StatefulWidget {
  final String requestId;
  final bool hourly; // zz37: pri dopyte s hodinami sa rozpocet nepyta
  const RequestInfoAsk({super.key, required this.requestId, this.hourly = false});
  @override
  State<RequestInfoAsk> createState() => _RequestInfoAskState();
}

class _RequestInfoAskState extends State<RequestInfoAsk> {
  bool _sent = false;

  Future<void> _open() async {
    final picked = <String>{};
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(RequestInfo.t(ctx, 'title')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(RequestInfo.t(ctx, 'hint'), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              const SizedBox(height: 6),
              for (final k in RequestInfo.reasons.where((x) => !(widget.hourly && x == 'budget')))
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: picked.contains(k),
                  title: Text(RequestInfo.t(ctx, 'r_$k')),
                  onChanged: (v) => setS(() { v == true ? picked.add(k) : picked.remove(k); }),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(RequestInfo.t(ctx, 'cancel'))),
            ElevatedButton(
              onPressed: () {
                if (picked.isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(RequestInfo.t(ctx, 'need_one'))));
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(RequestInfo.t(ctx, 'send')),
            ),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    final msg = ScaffoldMessenger.of(context);
    final ctxRef = context;
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('requestMoreInfo')
          .call({'requestId': widget.requestId, 'reasons': picked.toList()});
      if (!mounted) return;
      setState(() => _sent = true);
      msg.showSnackBar(SnackBar(content: Text(RequestInfo.t(ctxRef, 'sent'))));
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      final m = e.message ?? '';
      final key = m == 'already_open' ? 'err_open' : (m == 'limit' ? 'err_limit' : 'err_other');
      msg.showSnackBar(SnackBar(content: Text(RequestInfo.t(ctxRef, key))));
    } catch (_) {
      if (!mounted) return;
      msg.showSnackBar(SnackBar(content: Text(RequestInfo.t(ctxRef, 'err_other'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(onPressed: _open, child: Text(RequestInfo.t(context, 'btn'))),
      ),
    );
  }
}

/// Pruh pre zákazníka: remeselník žiada doplnenie. Tlačidlo otvorí existujúcu úpravu dopytu.
class RequestInfoBanner extends StatelessWidget {
  final String requestId;
  final VoidCallback onEdit;
  const RequestInfoBanner({super.key, required this.requestId, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('service_requests').doc(requestId).snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data();
        final n = d == null ? null : d['infoNeeded'];
        if (d == null || d['status'] != 'open' || n is! Map) return const SizedBox.shrink();
        final rs = ((n['reasons'] as List?) ?? const []).map((e) => e.toString()).where(RequestInfo.reasons.contains).toList();
        if (rs.isEmpty) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange.shade300),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(RequestInfo.t(context, 'banner_title'),
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.orange.shade900)),
            const SizedBox(height: 4),
            for (final k in rs) Text('•  ${RequestInfo.t(context, 'r_$k')}', style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 4),
            Text(RequestInfo.t(context, 'banner_hint'), style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: ElevatedButton(onPressed: onEdit, child: Text(RequestInfo.t(context, 'banner_btn')))),
          ]),
        );
      },
    );
  }
}
