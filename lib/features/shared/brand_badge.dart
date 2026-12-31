import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';

/// Marka renk kodunu (RRGGBB) Flutter rengine çevirir; geçersizse ana rengi döner.
Color brandColor(BrandDef brand) {
  final hex = brand.colorHex;
  final value = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
  return value == null ? AppColors.primary : Color(value);
}

String brandTierLabel(String tier) {
  switch (tier) {
    case 'ekonomi':
      return 'Ekonomi';
    case 'premium':
      return 'Premium';
    default:
      return 'Standart';
  }
}

/// Ürün ve araç kartlarında marka adını renkli küçük etiket olarak gösterir.
class BrandBadge extends StatelessWidget {
  const BrandBadge({super.key, required this.brand});

  final BrandDef brand;

  @override
  Widget build(BuildContext context) {
    final color = brandColor(brand);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        brand.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}
