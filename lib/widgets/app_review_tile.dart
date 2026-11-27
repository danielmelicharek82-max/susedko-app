// lib/widgets/app_review_tile.dart  (v61)
// Trvale tlacidlo "Ohodnotte Susedko" do profilovych obrazoviek.

import 'package:flutter/material.dart';
import '../services/app_review_service.dart';

class AppReviewTile extends StatelessWidget {
  const AppReviewTile({super.key});

  @override
  Widget build(BuildContext context) {
    if (!AppReviewService.storeAvailable) return const SizedBox.shrink();
    return GestureDetector(
      onTap: AppReviewService.openStore,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.amber.withOpacity(0.35)),
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.star_rate_rounded,
                size: 20, color: Colors.amber),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppReviewService.t(context, 'tile_title'),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 2),
                Text(AppReviewService.t(context, 'tile_sub'),
                    style:
                        TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: Colors.grey.shade400),
        ]),
      ),
    );
  }
}
