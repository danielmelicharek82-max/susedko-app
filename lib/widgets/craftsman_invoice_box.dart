// lib/widgets/craftsman_invoice_box.dart  (v57, v58: USA/Kanada)
//
// Karta v detaile zaplatenej zákazky (pohľad remeselníka): vystavenie dokladu
// (faktúry) zákazníkovi. Doklad vystavuje remeselník ako dodávateľ; Susedko
// len pripraví údaje a PDF. Po vystavení sa zobrazí tlačidlo na stiahnutie.

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/work_order.dart';
import '../models/issued_invoice.dart';
import '../services/issued_invoice_service.dart';
import '../services/billing_profile_service.dart';

const _tr = <String, Map<String, String>>{
  'title': {
    'sk': 'Doklad pre zákazníka', 'cs': 'Doklad pro zákazníka',
    'en': 'Invoice for the customer', 'de': 'Rechnung für den Kunden',
    'pl': 'Faktura dla klienta', 'hu': 'Számla az ügyfélnek',
    'es': 'Factura para el cliente',
  },
  'desc': {
    'sk': 'Faktúru za prácu vystavujete vy ako dodávateľ. Susedko vám pripraví údaje a PDF zo zákazky.',
    'cs': 'Fakturu za práci vystavujete vy jako dodavatel. Susedko vám připraví údaje a PDF ze zakázky.',
    'en': 'You issue the invoice for the work as the supplier. Susedko prepares the data and PDF from the job.',
    'de': 'Die Rechnung für die Arbeit stellen Sie als Lieferant aus. Susedko bereitet Daten und PDF aus dem Auftrag vor.',
    'pl': 'Fakturę za pracę wystawiasz Ty jako dostawca. Susedko przygotowuje dane i PDF ze zlecenia.',
    'hu': 'A munkáról a számlát Ön állítja ki szállítóként. A Susedko előkészíti az adatokat és a PDF-et a megbízásból.',
    'es': 'Tú emites la factura del trabajo como proveedor. Susedko prepara los datos y el PDF a partir del pedido.',
  },
  'issue': {
    'sk': 'Vystaviť doklad zákazníkovi', 'cs': 'Vystavit doklad zákazníkovi',
    'en': 'Issue invoice to customer', 'de': 'Rechnung an Kunden ausstellen',
    'pl': 'Wystaw fakturę klientowi', 'hu': 'Számla kiállítása az ügyfélnek',
    'es': 'Emitir factura al cliente',
  },
  'issued': {
    'sk': 'Doklad vystavený', 'cs': 'Doklad vystaven', 'en': 'Invoice issued',
    'de': 'Rechnung ausgestellt', 'pl': 'Faktura wystawiona',
    'hu': 'Számla kiállítva', 'es': 'Factura emitida',
  },
  'download': {
    'sk': 'Stiahnuť PDF', 'cs': 'Stáhnout PDF', 'en': 'Download PDF',
    'de': 'PDF herunterladen', 'pl': 'Pobierz PDF', 'hu': 'PDF letöltése',
    'es': 'Descargar PDF',
  },
  'confirmTitle': {
    'sk': 'Vystaviť doklad?', 'cs': 'Vystavit doklad?', 'en': 'Issue the invoice?',
    'de': 'Rechnung ausstellen?', 'pl': 'Wystawić fakturę?',
    'hu': 'Kiállítja a számlát?', 'es': '¿Emitir la factura?',
  },
  'confirmBody': {
    'sk': 'Doklad sa vystaví z údajov zákazky a vášho fakturačného profilu. Po vystavení ho už nemožno zmeniť a zákazník ho uvidí vo svojich dokladoch.',
    'cs': 'Doklad se vystaví z údajů zakázky a vašeho fakturačního profilu. Po vystavení jej nelze změnit a zákazník jej uvidí ve svých dokladech.',
    'en': 'The invoice is created from the job data and your billing profile. Once issued it cannot be changed, and the customer will see it in their documents.',
    'de': 'Die Rechnung wird aus den Auftragsdaten und Ihrem Rechnungsprofil erstellt. Nach der Ausstellung kann sie nicht mehr geändert werden; der Kunde sieht sie in seinen Belegen.',
    'pl': 'Faktura powstaje z danych zlecenia i Twojego profilu rozliczeniowego. Po wystawieniu nie można jej zmienić, a klient zobaczy ją w swoich dokumentach.',
    'hu': 'A számla a megbízás adataiból és a számlázási profiljából készül. Kiállítás után nem módosítható, az ügyfél látni fogja a dokumentumai között.',
    'es': 'La factura se crea con los datos del pedido y tu perfil de facturación. Una vez emitida no se puede cambiar y el cliente la verá en sus documentos.',
  },
  'vatTitle': {
    'sk': 'Cena a DPH', 'cs': 'Cena a DPH', 'en': 'Price and VAT',
    'de': 'Preis und MwSt.', 'pl': 'Cena i VAT', 'hu': 'Ár és ÁFA',
    'es': 'Precio e IVA',
  },
  'vatBody': {
    'sk': 'Ste platiteľ DPH. Dohodnutá cena v zákazke je:',
    'cs': 'Jste plátce DPH. Dohodnutá cena v zakázce je:',
    'en': 'You are VAT-registered. The agreed price in the job is:',
    'de': 'Sie sind umsatzsteuerpflichtig. Der vereinbarte Preis im Auftrag ist:',
    'pl': 'Jesteś płatnikiem VAT. Uzgodniona cena w zleceniu to:',
    'hu': 'Ön ÁFA-alany. A megbízásban megállapodott ár:',
    'es': 'Estás registrado en el IVA. El precio acordado en el pedido es:',
  },
  'vatIncl': {
    'sk': 'Cena S DPH (DPH sa z nej vyberie)', 'cs': 'Cena S DPH (DPH se z ní vybere)',
    'en': 'Price INCLUDING VAT', 'de': 'Preis INKL. MwSt.',
    'pl': 'Cena Z VAT', 'hu': 'Ár ÁFÁVAL', 'es': 'Precio CON IVA',
  },
  'vatExcl': {
    'sk': 'Cena BEZ DPH (DPH sa pripočíta)', 'cs': 'Cena BEZ DPH (DPH se připočte)',
    'en': 'Price EXCLUDING VAT (VAT is added)', 'de': 'Preis OHNE MwSt. (MwSt. wird addiert)',
    'pl': 'Cena BEZ VAT (VAT jest doliczany)', 'hu': 'Ár ÁFA NÉLKÜL (az ÁFA hozzáadódik)',
    'es': 'Precio SIN IVA (se añade el IVA)',
  },
  'cancel': {
    'sk': 'Zrušiť', 'cs': 'Zrušit', 'en': 'Cancel', 'de': 'Abbrechen',
    'pl': 'Anuluj', 'hu': 'Mégse', 'es': 'Cancelar',
  },
  'ok': {
    'sk': 'Vystaviť', 'cs': 'Vystavit', 'en': 'Issue', 'de': 'Ausstellen',
    'pl': 'Wystaw', 'hu': 'Kiállítás', 'es': 'Emitir',
  },
  'naTitle': {
    'sk': 'Sales tax (USA/Kanada)', 'en': 'Sales tax',
  },
  'naBody': {
    'sk': 'Zadajte sadzbu dane z predaja (%), ktorú máte uviesť na doklade. Ak sa neúčtuje, nechajte 0.',
    'en': 'Enter the sales tax rate (%) to show on the invoice. Leave 0 if none is charged.',
  },
  'naRate': {'sk': 'Sadzba (%)', 'en': 'Rate (%)'},
  'naIncl': {
    'sk': 'Cena v zákazke už daň obsahuje', 'en': 'The job price already includes the tax',
  },
  'done': {
    'sk': 'Doklad bol vystavený.', 'cs': 'Doklad byl vystaven.',
    'en': 'The invoice was issued.', 'de': 'Die Rechnung wurde ausgestellt.',
    'pl': 'Faktura została wystawiona.', 'hu': 'A számla kiállítva.',
    'es': 'La factura fue emitida.',
  },
};

class CraftsmanInvoiceBox extends StatefulWidget {
  final WorkOrder order;
  const CraftsmanInvoiceBox({super.key, required this.order});

  @override
  State<CraftsmanInvoiceBox> createState() => _CraftsmanInvoiceBoxState();
}

class _CraftsmanInvoiceBoxState extends State<CraftsmanInvoiceBox> {
  bool _busy = false;

  String _t(String k) {
    final l = Localizations.localeOf(context).languageCode;
    final m = _tr[k]!;
    return m[l] ?? m['en']!;
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red : Colors.green));
  }

  Future<bool?> _confirm() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('confirmTitle')),
        content: Text(_t('confirmBody')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_t('cancel'))),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_t('ok'))),
        ],
      ),
    );
  }

  /// true = cena S DPH, false = cena BEZ DPH, null = zrušené
  Future<bool?> _askVat() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('vatTitle')),
        content: Text(_t('vatBody')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_t('cancel'))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_t('vatExcl'))),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_t('vatIncl'))),
        ],
      ),
    );
  }

  /// USA/Kanada: sadzba dane z predaja + ci ju cena uz obsahuje.
  Future<Map<String, dynamic>?> _askTax() {
    final ctrl = TextEditingController(text: '0');
    var incl = false;
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(_t('naTitle')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_t('naBody')),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: _t('naRate')),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_t('naIncl'), style: const TextStyle(fontSize: 13)),
              value: incl,
              onChanged: (v) => setSt(() => incl = v),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(_t('cancel'))),
            ElevatedButton(
              onPressed: () {
                final r =
                    double.tryParse(ctrl.text.trim().replaceAll(',', '.')) ?? 0;
                Navigator.pop(ctx, {'rate': r, 'incl': incl});
              },
              child: Text(_t('ok')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _issue() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    bool? includeVat;
    double? taxRate;
    final mk = widget.order.market;
    if (mk == 'US' || mk == 'CA') {
      final r = await _askTax();
      if (r == null) return;
      taxRate = (r['rate'] as num).toDouble();
      includeVat = r['incl'] == true;
    } else {
      var vatPayer = false;
      try {
        final bp = await BillingProfileService.load(uid);
        vatPayer = bp != null && bp.vatPayer;
      } catch (_) {}
      if (!mounted) return;
      if (vatPayer) {
        includeVat = await _askVat();
        if (includeVat == null) return;
      }
    }
    final ok = await _confirm();
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await IssuedInvoiceService.issueCraftsmanInvoice(widget.order.id,
          pricesIncludeVat: includeVat == true, taxRatePercent: taxRate);
      _snack(_t('done'));
    } on FirebaseFunctionsException catch (e) {
      _snack(e.message ?? e.code, error: true);
    } catch (e) {
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download(IssuedInvoice inv) async {
    setState(() => _busy = true);
    try {
      final url = await IssuedInvoiceService.downloadUrl(inv.id);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return StreamBuilder<IssuedInvoice?>(
      stream: IssuedInvoiceService.watchForOrder(uid, widget.order.id),
      builder: (context, snap) {
        final inv = snap.data;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.blue.shade100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.description_outlined,
                    color: Colors.blue.shade700, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_t('title'),
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: Colors.blue.shade800)),
                ),
              ]),
              const SizedBox(height: 6),
              if (inv == null) ...[
                Text(_t('desc'),
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey.shade700, height: 1.4)),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : _issue,
                    icon: _busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.receipt_long_outlined, size: 18),
                    label: Text(_t('issue')),
                  ),
                ),
              ] else ...[
                Text(
                    '${_t('issued')}: ${inv.number} · '
                    '${inv.gross.toStringAsFixed(2)} ${inv.currencySymbol}',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.green.shade800,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _download(inv),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: Text(_t('download')),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
