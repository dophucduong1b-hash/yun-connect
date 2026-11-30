import 'package:flutter/material.dart';
import 'package:localsend_app/gen/assets.gen.dart';

class LocalSendLogo extends StatelessWidget {
  final bool withText;

  const LocalSendLogo({required this.withText, super.key});

  @override
  Widget build(BuildContext context) {
    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(42),
      child: Assets.img.logo512.image(
        width: 168,
        height: 168,
        fit: BoxFit.cover,
      ),
    );

    if (withText) {
      return Column(
        children: [
          logo,
          const SizedBox(height: 12),
          const Text(
            'YunConnect',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
        ],
      );
    } else {
      return logo;
    }
  }
}
