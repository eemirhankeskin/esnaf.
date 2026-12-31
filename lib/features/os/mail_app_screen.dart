import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/finance/mail_payment.dart';
import '../finance/bank_style.dart';
import '../shared/soft_widgets.dart';
import 'os_router.dart';

/// iOS Mail benzeri uygulama: gelen kutusu (bildirimler). Ödenebilir bildirimlerde
/// "Öde" düğmesiyle banka seçilir ve banka uygulaması hazır transferle açılır.
/// Raporlar Şirketim uygulamasının Modüller bölümündedir.
class MailAppScreen extends ConsumerWidget {
  const MailAppScreen({super.key, required this.session, required this.onOpenTarget});

  final GameSession session;
  final ValueChanged<String> onOpenTarget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = session.state;
    final clock = session.clock;
    final unread = s.inbox.where((m) => !m.read).length;

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              const Icon(Icons.inbox_rounded, size: 20, color: Color(0xFF2F6FED)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Gelen Kutusu', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.text)),
              ),
              if (unread > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFF2F6FED), borderRadius: BorderRadius.circular(99)),
                  child: Text('$unread yeni', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE6ECF5)),
        Expanded(
          child: s.inbox.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Text('Mail kutun boş. Yeni gelişmelerde bildirimler buraya düşecek.', style: AppText.meta, textAlign: TextAlign.center),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 28),
                  itemCount: s.inbox.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, indent: 74, color: AppColors.divider),
                  itemBuilder: (context, index) {
                    final m = s.inbox[index];
                    final warn = m.severity == 'warning' || m.severity == 'danger';
                    final accent = warn ? AppColors.warning : (m.severity == 'success' ? AppColors.success : AppColors.primary);
                    final payment = mailPaymentFor(message: m, state: s, content: session.content);
                    return Material(
                      color: m.read ? Colors.white : const Color(0xFFEEF5FF),
                      child: InkWell(
                        key: Key('mail_item_${m.id}'),
                        onTap: () async {
                          if (!m.read) {
                            await ref.read(gameSessionProvider.notifier).markRead(m.id);
                          }
                          if (!context.mounted) return;
                          await showSoftSheet<void>(
                            context: context,
                            builder: (_) => _MailDetailSheet(messageId: m.id, onOpenTarget: onOpenTarget),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), shape: BoxShape.circle),
                                child: Icon(_iconFor(m.category), size: 20, color: accent),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (!m.read) ...[
                                          Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle)),
                                          const SizedBox(width: 6),
                                        ],
                                        Expanded(
                                          child: Text(
                                            _labelFor(m.category),
                                            style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: accent),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Text(clock.shortDateForDayNumber(m.day == 0 ? 1 : m.day), style: AppText.small.copyWith(color: AppColors.textMuted)),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(m.title, style: AppText.bodyStrong.copyWith(fontWeight: m.read ? FontWeight.w600 : FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    const SizedBox(height: 2),
                                    Text(m.body, style: AppText.small.copyWith(height: 1.35), maxLines: 2, overflow: TextOverflow.ellipsis),
                                    if (payment != null) ...[
                                      const SizedBox(height: 8),
                                      SoftButton(
                                        key: Key('mail_pay_${m.id}'),
                                        label: 'Öde · ${formatMoney(payment.amountKurus, whole: true)}',
                                        icon: Icons.payments_outlined,
                                        dense: true,
                                        onPressed: () => showMailBankPicker(context, payment: payment),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  static IconData _iconFor(String category) {
    switch (category) {
      case 'tedarik':
        return Icons.local_shipping_outlined;
      case 'finans':
        return Icons.account_balance_outlined;
      case 'ekonomi':
        return Icons.public_rounded;
      case 'müşteri':
        return Icons.sentiment_dissatisfied_outlined;
      case 'personel':
        return Icons.badge_outlined;
      case 'rapor':
        return Icons.insert_chart_outlined_rounded;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  static String _labelFor(String category) {
    const labels = {
      'tedarik': 'Tedarik',
      'finans': 'Finans',
      'ekonomi': 'Ekonomi',
      'müşteri': 'Müşteri',
      'personel': 'Personel',
      'rapor': 'Rapor',
      'genel': 'Genel',
    };
    return labels[category] ?? category;
  }
}

/// Mail'i uygulama içinde okuma ve ödeme/ilgili sayfa aksiyonları için alt kart.
class _MailDetailSheet extends ConsumerWidget {
  const _MailDetailSheet({required this.messageId, required this.onOpenTarget});

  final String messageId;
  final ValueChanged<String> onOpenTarget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final message = session.state.inbox.where((m) => m.id == messageId).firstOrNull;
    if (message == null) {
      return SoftSheetBody(
        title: 'Mail bulunamadı',
        child: SoftButton(label: 'Kapat', variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(context).pop(), expand: true),
      );
    }
    final payment = mailPaymentFor(message: message, state: session.state, content: session.content);
    MapOpenTarget? mapTarget;
    if (message.target == 'contracts') {
      final property = session.content.propertiesById[session.state.store.propertyId];
      if (property != null) {
        final location = session.content.location(property.locationId);
        mapTarget = MapOpenTarget(
          id: 'property_${property.id}',
          name: property.name,
          lat: location.lat,
          lon: location.lon,
        );
      }
    } else if (message.target == 'network' && session.state.career.employedJobId != null) {
      final job = session.content.jobsById[session.state.career.employedJobId];
      if (job != null) {
        mapTarget = MapOpenTarget(
          id: 'workplace_${job.id}',
          name: job.workplaceName,
          lat: job.workplaceLat,
          lon: job.workplaceLon,
        );
      }
    }
    return SoftSheetBody(
      title: message.title,
      subtitle: '${MailAppScreen._labelFor(message.category)} · ${session.clock.shortDateForDayNumber(message.day == 0 ? 1 : message.day)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message.body, style: AppText.meta.copyWith(height: 1.5, color: AppColors.text)),
          if (payment != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: AppColors.warningSoft, borderRadius: BorderRadius.circular(16)),
              child: Row(
                children: [
                  const Icon(Icons.receipt_long_rounded, size: 19, color: AppColors.warning),
                  const SizedBox(width: 8),
                  Expanded(child: Text(payment.label, style: AppText.bodyStrong.copyWith(fontSize: 13))),
                  Text(formatMoney(payment.amountKurus, whole: true), style: AppText.bodyStrong.copyWith(color: AppColors.warning)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SoftButton(
              key: const Key('mail_detail_pay'),
              label: 'Öde',
              icon: Icons.payments_outlined,
              onPressed: () => showMailBankPicker(context, payment: payment),
              expand: true,
            ),
          ],
          if (mapTarget != null) ...[
            const SizedBox(height: 8),
            SoftButton(
              key: const Key('mail_detail_map'),
              label: 'Haritada Gör · ${mapTarget.name}',
              icon: Icons.map_rounded,
              variant: SoftButtonVariant.secondary,
              dense: true,
              onPressed: () {
                Navigator.of(context).pop();
                OsRouter.openMap(mapTarget!);
              },
              expand: true,
            ),
          ],
          if (message.target != 'none') ...[
            const SizedBox(height: 8),
            SoftButton(
              key: const Key('mail_detail_open_target'),
              label: 'İlgili sayfaya git',
              icon: Icons.arrow_forward_rounded,
              variant: SoftButtonVariant.secondary,
              dense: true,
              onPressed: () {
                Navigator.of(context).pop();
                onOpenTarget(message.target);
              },
              expand: true,
            ),
          ],
          const SizedBox(height: 8),
          SoftButton(
            label: 'Kapat',
            variant: SoftButtonVariant.ghost,
            dense: true,
            onPressed: () => Navigator.of(context).pop(),
            expand: true,
          ),
        ],
      ),
    );
  }
}

/// Ödenecek mail için banka seçimi. Seçilen banka uygulaması hazır transferle açılır.
Future<void> showMailBankPicker(BuildContext context, {required MailPayment payment}) {
  return showSoftSheet<void>(context: context, builder: (_) => _MailBankPickerSheet(payment: payment));
}

class _MailBankPickerSheet extends ConsumerWidget {
  const _MailBankPickerSheet({required this.payment});

  final MailPayment payment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final state = session.state;
    return SoftSheetBody(
      title: 'Bankayı Seç',
      subtitle: '${payment.label} · ${formatMoney(payment.amountKurus, whole: true)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final bank in session.content.banks) ...[
            Builder(builder: (context) {
              final hasAccount = state.banking.hasAccount(bank.id);
              final balance = state.banking.demandOf(bank.id);
              final enough = hasAccount && balance >= payment.amountKurus;
              final status = !hasAccount
                  ? 'Vadesiz hesap yok'
                  : (enough ? 'Vadesiz bakiye: ${formatMoney(balance, whole: true)}' : 'Bakiye yetersiz: ${formatMoney(balance, whole: true)}');
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Opacity(
                  opacity: enough ? 1 : 0.55,
                  child: GestureDetector(
                    key: Key('mail_pay_bank_${bank.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: enough
                        ? () {
                            OsRouter.openBankTransfer(payment.forBank(bank.id));
                          }
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(18)),
                      child: Row(
                        children: [
                          BankLogo(bank: bank, size: 36),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(bank.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 2),
                                Text(status, style: AppText.small.copyWith(color: enough ? AppColors.textSecondary : AppColors.danger)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, size: 20, color: enough ? AppColors.textSecondary : AppColors.textMuted),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 4),
          SoftButton(
            label: 'Vazgeç',
            variant: SoftButtonVariant.ghost,
            dense: true,
            onPressed: () => Navigator.of(context).pop(),
            expand: true,
          ),
        ],
      ),
    );
  }
}
