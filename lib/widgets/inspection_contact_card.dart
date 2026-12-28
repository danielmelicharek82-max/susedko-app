// zz7: karta s kontaktom na druhu stranu obhliadky (telefon + volanie + navigacia)
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:easy_localization/easy_localization.dart';

class InspectionContactCard extends StatelessWidget {
  final String title;
  final String? name;
  final String? phone;
  final String? address;
  final bool cityOnlyHint;
  const InspectionContactCard({
    super.key,
    required this.title,
    this.name,
    this.phone,
    this.address,
    this.cityOnlyHint = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasPhone = (phone ?? '').trim().isNotEmpty;
    final hasAddr = (address ?? '').trim().isNotEmpty;
    if (!hasPhone && !hasAddr && (name ?? '').trim().isEmpty) {
      return const SizedBox.shrink();
    }
    const c = Color(0xFF2563EB);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.withOpacity(0.25))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(
            fontWeight: FontWeight.bold, fontSize: 13, color: c)),
        if ((name ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(name!.trim(), style: const TextStyle(
              fontWeight: FontWeight.w600, fontSize: 14)),
        ],
        if (hasPhone) ...[
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Icons.phone_outlined, size: 16, color: c),
            const SizedBox(width: 6),
            Expanded(child: SelectableText(phone!.trim(),
                style: const TextStyle(fontSize: 14))),
            TextButton.icon(
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone!.trim())),
              icon: const Icon(Icons.call, size: 16),
              label: Text('insp_contact_call'.tr())),
          ]),
        ],
        if (hasAddr) ...[
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.location_on_outlined, size: 16, color: c),
            const SizedBox(width: 6),
            Expanded(child: Text(address!.trim(),
                style: const TextStyle(fontSize: 13))),
            TextButton.icon(
              onPressed: () => launchUrl(
                  Uri.https('www.google.com', '/maps/search/',
                      {'api': '1', 'query': address!.trim()}),
                  mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.navigation_outlined, size: 16),
              label: Text('insp_contact_navigate'.tr())),
          ]),
          if (cityOnlyHint)
            Text('insp_contact_city_only'.tr(), style: TextStyle(
                fontSize: 12, color: Colors.grey.shade600, height: 1.3)),
        ],
      ]),
    );
  }
}
