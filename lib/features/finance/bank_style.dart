import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/finance/bank_math.dart';

Color bankColor(String hex, {Color fallback = AppColors.primary}) {
  var value = hex.replaceAll('#', '').trim();
  if (value.length == 6) value = 'FF$value';
  final parsed = int.tryParse(value, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

/// Oyun içi özgün banka amblemleri: her bankanın şekli, simgesi ve renkleri farklıdır.
class BankLogo extends StatelessWidget {
  const BankLogo({super.key, required this.bank, this.size = 44, this.onDark = false});

  final BankDef bank;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final primary = bankColor(bank.primaryColorHex);
    final secondary = bankColor(bank.secondaryColorHex, fallback: AppColors.primarySoft);
    final iconSize = size * 0.5;

    Widget mark;
    switch (bank.logoKey) {
      case 'tarim':
        // Yeşil-altın halka içinde buğday başağı.
        mark = Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary,
            shape: BoxShape.circle,
            border: Border.all(color: secondary, width: size * 0.07),
          ),
          child: Icon(Icons.eco_rounded, size: iconSize, color: secondary),
        );
      case 'netpara':
        // Mavi-turkuaz elmas içinde geometrik "N".
        mark = Transform.rotate(
          angle: 0.785398,
          child: Container(
            width: size * 0.82,
            height: size * 0.82,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [primary, secondary]),
              borderRadius: BorderRadius.circular(size * 0.2),
            ),
            child: Transform.rotate(
              angle: -0.785398,
              child: Text(
                'N',
                style: TextStyle(fontSize: size * 0.44, fontWeight: FontWeight.w900, color: Colors.white, height: 1.0),
              ),
            ),
          ),
        );
      case 'emek':
        // Bordo kalkan içinde gümüş sütun.
        mark = Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(size * 0.2),
              topRight: Radius.circular(size * 0.2),
              bottomLeft: Radius.circular(size * 0.48),
              bottomRight: Radius.circular(size * 0.48),
            ),
            border: Border.all(color: secondary, width: size * 0.055),
          ),
          child: Icon(Icons.account_balance_rounded, size: iconSize, color: secondary),
        );
      default:
        mark = Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: primary, shape: BoxShape.circle),
          child: Icon(Icons.account_balance_rounded, size: iconSize, color: Colors.white),
        );
    }
    final logoPath = bank.logoAsset;
    if (logoPath == null || logoPath.isEmpty) {
      return SizedBox(width: size, height: size, child: Center(child: mark));
    }
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        child: Image.asset(
          'assets/images/$logoPath',
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
          errorBuilder: (_, _, _) => Center(child: mark),
        ),
      ),
    );
  }
}

/// Banka kartı görünümü: bankanın rengi, amblemi, vadesiz bakiyesi ve ilişki seviyesi.
class BankCardVisual extends StatelessWidget {
  const BankCardVisual({
    super.key,
    required this.bank,
    required this.hasAccount,
    required this.balanceKurus,
    required this.relationshipText,
    required this.posActive,
    required this.onTap,
  });

  final BankDef bank;
  final bool hasAccount;
  final int balanceKurus;
  final String relationshipText;
  final bool posActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = bankColor(bank.primaryColorHex);
    final secondary = bankColor(bank.secondaryColorHex, fallback: primary);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: primary.withValues(alpha: 0.28), blurRadius: 22, offset: const Offset(0, 10))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [primary, Color.lerp(primary, secondary, 0.55) ?? primary],
              ),
              borderRadius: BorderRadius.circular(26),
            ),
            child: Stack(
              children: [
                Positioned(right: -36, top: -44, child: Container(width: 150, height: 150, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), shape: BoxShape.circle))),
                Positioned(right: 56, bottom: -64, child: Container(width: 130, height: 130, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), shape: BoxShape.circle))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          BankLogo(bank: bank, size: 40, onDark: true),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(bank.name, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, height: 1.1)),
                                const SizedBox(height: 2),
                                Text(relationshipText, style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 11.5, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          if (posActive)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(99)),
                              child: const Text('POS', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                            ),
                          const SizedBox(width: 4),
                          Icon(Icons.chevron_right_rounded, color: Colors.white.withValues(alpha: 0.85), size: 22),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(hasAccount ? 'Vadesiz hesap' : 'Vadesiz hesap açılmadı', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11.5, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 2),
                                if (hasAccount)
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(formatMoney(balanceKurus, whole: true), style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800, height: 1.1)),
                                  )
                                else
                                  const Text('Detay için dokun', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700, height: 1.3)),
                              ],
                            ),
                          ),
                          Text('•••• ${bank.shortName.toUpperCase()}', style: TextStyle(color: Colors.white.withValues(alpha: 0.62), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Banka detay kartlarında kullanılan küçük bilgi satırı.
class BankFactRow extends StatelessWidget {
  const BankFactRow({super.key, required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.meta)),
          const SizedBox(width: 10),
          Text(value, style: AppText.bodyStrong.copyWith(color: valueColor ?? AppColors.text, fontSize: 14)),
        ],
      ),
    );
  }
}

/// Kredi notu için kısa açıklama etiketi.
String creditRatingLabel(int score) => BankMath.creditRatingLabel(score);
