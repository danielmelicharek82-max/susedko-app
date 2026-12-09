// lib/widgets/goods_photo.dart
//
// Miniatúra fotky tovaru (z cenovej ponuky predajcu); po ťuknutí sa otvorí celá.

import 'package:flutter/material.dart';

class GoodsPhoto extends StatelessWidget {
  final String url;
  final double height;
  const GoodsPhoto({super.key, required this.url, this.height = 110});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => Dialog(
            insetPadding: const EdgeInsets.all(12),
            child: Stack(children: [
              InteractiveViewer(
                  child: Image.network(url, fit: BoxFit.contain)),
              Positioned(
                  right: 4,
                  top: 4,
                  child: IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx))),
            ]),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(url,
              height: height,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink()),
        ),
      );
}
