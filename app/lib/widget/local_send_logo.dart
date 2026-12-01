import 'package:flutter/material.dart';
import 'package:localsend_app/gen/assets.gen.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';

typedef YunConnectLogo = LocalSendLogo;

class LocalSendLogo extends StatelessWidget {
  final bool withText;
  final bool showAuthor;

  const LocalSendLogo({
    required this.withText,
    this.showAuthor = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(36),
      child: Assets.img.logo512.image(
        width: 128,
        height: 128,
        fit: BoxFit.cover,
      ),
    );

    if (withText) {
      return Column(
        children: [
          logo,
          const SizedBox(height: 14),
          Text(
            'YunConnect',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: YunColors.textOf(context),
            ),
            textAlign: TextAlign.center,
          ),
          if (showAuthor) ...[
            const SizedBox(height: 4),
            Text(
              'by Yunzy',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: YunColors.textMutedOf(context),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      );
    } else {
      return logo;
    }
  }
}
