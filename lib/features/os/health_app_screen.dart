import 'package:flutter/material.dart';

/// Sağlık uygulaması yer tutucu ekranı; ileride oyuncu yaşam/sağlık takibiyle geliştirilecek.
class HealthAppScreen extends StatelessWidget {
  const HealthAppScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF120E16),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFD64569), Color(0xFFFF8CA8)]),
                  borderRadius: BorderRadius.circular(26),
                ),
                child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 44),
              ),
              const SizedBox(height: 18),
              const Text('Sağlık', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
              const SizedBox(height: 8),
              const Text(
                'Sağlık uygulaması ileride oyuncunun enerjisi, uykusu, beslenmesi ve yaşam alışkanlıklarını takip edecek şekilde geliştirilecek.',
                style: TextStyle(fontSize: 12.5, height: 1.45, color: Color(0xFFB8B0C2)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(99)),
                child: const Text('Yakında', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFFF9BB3))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
