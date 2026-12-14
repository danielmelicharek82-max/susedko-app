// lib/widgets/request_facts.dart  (v195y)
// Prehľadné zobrazenie popisu dopytu pre remeselníka: údaje z formulára (termín, rozsah, kam, osoby, plocha, materiál …)
// sa zobrazia ako riadky „názov – hodnota“ v pevnom poradí a pod nimi text od zákazníka.
// Dopyt bez týchto údajov vyzerá ako doteraz.

import 'package:flutter/material.dart';

class RequestFacts extends StatelessWidget {
  final String description;
  final int maxLines;
  /// true = nezobrazí nič, ak popis neobsahuje žiadne údaje z formulára
  final bool onlyIfFacts;
  final EdgeInsetsGeometry margin;

  const RequestFacts({
    super.key,
    required this.description,
    this.maxLines = 3,
    this.onlyIfFacts = false,
    this.margin = EdgeInsets.zero,
  });

  // poradie skupín: 0 rozsah práce, 1 doprava, 2 materiál a plocha, 3 služba/zvieratá, 4 doplňujúce
  static const List<List<String>> _prefixes = [
    ['Rozsah práce:', 'Rozsah prací:', 'Scope of work:', 'Leistungsumfang:', 'Zakres prac:', 'A munka terjedelme:', 'Alcance del trabajo:'],
    ['Údaje k doprave:', 'Údaje k dopravě:', 'Transport details:', 'Angaben zum Transport:', 'Szczegóły transportu:', 'Szállítási adatok:', 'Datos del transporte:'],
    ['Materiál a plocha:', 'Material and area:', 'Material und Fläche:', 'Materiał i powierzchnia:', 'Anyag és terület:', 'Material y superficie:'],
    ['Údaje k službe:', 'Údaje ke službě:', 'Service details:', 'Angaben zur Leistung:', 'Szczegóły usługi:', 'Szolgáltatási adatok:', 'Datos del servicio:'],
    ['Doplňujúce údaje:', 'Doplňující údaje:', 'Additional details:', 'Zusatzangaben:', 'Dodatkowe informacje:', 'További adatok:', 'Datos adicionales:'],
  ];

  static _Parsed _parse(String d) {
    final dated = <MapEntry<String, String>>[];
    final groups = List.generate(_prefixes.length, (_) => <MapEntry<String, String>>[]);
    final rest = <String>[];
    for (final raw in d.split('\n')) {
      final l = raw.trimRight();
      if (l.startsWith('📅') || l.startsWith('🔑')) {
        final sp = l.indexOf(' ');
        final s = (sp < 0 ? '' : l.substring(sp + 1)).trim();
        final i = s.indexOf(': ');
        if (i > 0) {
          dated.add(MapEntry(s.substring(0, i), s.substring(i + 2).trim()));
        } else if (s.isNotEmpty) {
          dated.add(MapEntry('', s));
        }
        continue;
      }
      var matched = false;
      for (var g = 0; g < _prefixes.length && !matched; g++) {
        for (final p in _prefixes[g]) {
          if (!l.startsWith(p)) continue;
          matched = true;
          final body = l.substring(p.length).trim();
          if (g == 0) {
            groups[0].add(MapEntry(p.replaceAll(':', '').trim(), body.replaceAll('; ', ', ')));
          } else {
            for (final seg in body.split('; ')) {
              final i = seg.indexOf(': ');
              if (i > 0) {
                groups[g].add(MapEntry(seg.substring(0, i).trim(), seg.substring(i + 2).trim()));
              } else if (seg.trim().isNotEmpty) {
                if (groups[g].isNotEmpty) {
                  final last = groups[g].removeLast();
                  groups[g].add(MapEntry(last.key, '${last.value}; ${seg.trim()}'));
                } else {
                  groups[g].add(MapEntry('', seg.trim()));
                }
              }
            }
          }
          break;
        }
      }
      if (!matched) rest.add(l);
    }
    return _Parsed([...dated, for (final g in groups) ...g], rest.join('\n').trim());
  }

  @override
  Widget build(BuildContext context) {
    final p = _parse(description);
    if (p.facts.isEmpty) {
      if (onlyIfFacts) return const SizedBox.shrink();
      return Container(
        width: double.infinity,
        margin: margin,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200)),
        child: Text(description,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.4),
            maxLines: maxLines, overflow: TextOverflow.ellipsis));
    }
    return Container(
      width: double.infinity,
      margin: margin,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final f in p.facts)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: f.key.isEmpty
                ? Text(f.value,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF1E293B), fontWeight: FontWeight.w600, height: 1.3))
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: 104,
                      child: Text(f.key,
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade500, fontWeight: FontWeight.w500, height: 1.35))),
                    Expanded(
                      child: Text(f.value,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF1E293B), fontWeight: FontWeight.w600, height: 1.3))),
                  ])),
        if (p.text.isNotEmpty) ...[
          const SizedBox(height: 3),
          Divider(height: 1, color: Colors.grey.shade200),
          const SizedBox(height: 8),
          Text(p.text,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.4),
              maxLines: maxLines, overflow: TextOverflow.ellipsis),
        ] else
          const SizedBox(height: 0),
      ]));
  }
}

class _Parsed {
  final List<MapEntry<String, String>> facts;
  final String text;
  _Parsed(this.facts, this.text);
}
