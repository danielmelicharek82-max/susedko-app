// v55-outcome: karta "Ako dopadla obhliadka?" (provizny model)
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:easy_localization/easy_localization.dart';

const _txt = <String, Map<String, String>>{
  'sk': {'q': 'Ako obhliadka dopadla?', 'app': 'Zákazka cez Susedko', 'direct': 'Dohodli sme sa mimo', 'none': 'Nedohodli sme sa', 'done': 'Výsledok zaznamenaný.', 'warn': 'Zákazka mimo Susedka: strácate ochranu aj záruku. Platí doložka v obchodných podmienkach. Pokračovať?', 'ok': 'Pokračovať', 'cancel': 'Zrušiť'},
  'cs': {'q': 'Jak prohlídka dopadla?', 'app': 'Zakázka přes Susedko', 'direct': 'Domluvili jsme se mimo', 'none': 'Nedohodli jsme se', 'done': 'Výsledek zaznamenán.', 'warn': 'Zakázka mimo Susedko: ztrácíte ochranu a záruku. Platí doložka v obchodních podmínkách. Pokračovat?', 'ok': 'Pokračovat', 'cancel': 'Zrušit'},
  'en': {'q': 'How did the site visit go?', 'app': 'Job via Susedko', 'direct': 'We agreed outside', 'none': 'No agreement', 'done': 'Outcome recorded.', 'warn': 'Working outside Susedko means no protection or guarantee. The terms clause applies. Continue?', 'ok': 'Continue', 'cancel': 'Cancel'},
  'de': {'q': 'Wie lief die Besichtigung?', 'app': 'Auftrag über Susedko', 'direct': 'Außerhalb vereinbart', 'none': 'Keine Einigung', 'done': 'Ergebnis gespeichert.', 'warn': 'Außerhalb von Susedko gibt es keinen Schutz und keine Garantie. Die AGB-Klausel gilt. Fortfahren?', 'ok': 'Fortfahren', 'cancel': 'Abbrechen'},
  'pl': {'q': 'Jak poszły oględziny?', 'app': 'Zlecenie przez Susedko', 'direct': 'Umówiliśmy się poza', 'none': 'Brak porozumienia', 'done': 'Wynik zapisany.', 'warn': 'Poza Susedko nie ma ochrony ani gwarancji. Obowiązuje klauzula regulaminu. Kontynuować?', 'ok': 'Kontynuuj', 'cancel': 'Anuluj'},
  'hu': {'q': 'Hogy sikerült a felmérés?', 'app': 'Megbízás a Susedkón át', 'direct': 'Máshol egyeztünk meg', 'none': 'Nem egyeztünk meg', 'done': 'Eredmény rögzítve.', 'warn': 'A Susedkón kívül nincs védelem és garancia. Az ÁSZF kikötése érvényes. Folytatod?', 'ok': 'Folytatás', 'cancel': 'Mégse'},
  'es': {'q': '¿Cómo fue la visita?', 'app': 'Trabajo vía Susedko', 'direct': 'Acordamos fuera', 'none': 'Sin acuerdo', 'done': 'Resultado registrado.', 'warn': 'Fuera de Susedko no hay protección ni garantía. Se aplica la cláusula de los términos. ¿Continuar?', 'ok': 'Continuar', 'cancel': 'Cancelar'},
};

class InspectionOutcomeCard extends StatelessWidget {
  final String inspectionId;
  final String role; // 'customer' | 'craftsman'
  const InspectionOutcomeCard({super.key, required this.inspectionId, required this.role});

  @override
  Widget build(BuildContext context) {
    final lang = context.locale.languageCode;
    final T = _txt[lang] ?? _txt['sk']!;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('inspections').doc(inspectionId).snapshots(),
      builder: (ctx, snap) {
        final m = snap.data?.data();
        if (m == null || m['model'] != 'commission' || m['lateCancelled'] == true) return const SizedBox.shrink();
        final mine = role == 'craftsman' ? m['outcomeCraftsman'] : m['outcomeCustomer'];
        if (mine != null) return const SizedBox.shrink();
        Future<void> send(String o) async {
          if (o == 'direct') {
            final ok = await showDialog<bool>(
              context: ctx,
              builder: (d) => AlertDialog(
                content: Text(T['warn']!),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(d, false), child: Text(T['cancel']!)),
                  TextButton(onPressed: () => Navigator.pop(d, true), child: Text(T['ok']!)),
                ],
              ),
            );
            if (ok != true) return;
          }
          try {
            await FirebaseFunctions.instanceFor(region: 'europe-west1')
                .httpsCallable('reportInspectionOutcome')
                .call({'inspectionId': inspectionId, 'outcome': o});
            if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(T['done']!)));
          } catch (e) {
            if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e')));
          }
        }
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(T['q']!, style: const TextStyle(fontSize: 12)),
            OutlinedButton(onPressed: () => send('app'), child: Text(T['app']!)),
            OutlinedButton(onPressed: () => send('direct'), child: Text(T['direct']!)),
            OutlinedButton(onPressed: () => send('none'), child: Text(T['none']!)),
          ]),
        );
      },
    );
  }
}
