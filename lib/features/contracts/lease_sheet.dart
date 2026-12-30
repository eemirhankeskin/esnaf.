import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/finance/ledger.dart';
import '../../domain/realestate/contract_math.dart';
import '../../domain/realestate/property_market.dart';
import '../shared/soft_widgets.dart';

Future<void> showLeaseSheet(BuildContext context, String propertyId) {
  return showSoftSheet<void>(context: context, builder: (_) => _LeaseSheet(propertyId: propertyId));
}

class _LeaseSheet extends ConsumerStatefulWidget {
  const _LeaseSheet({required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<_LeaseSheet> createState() => _LeaseSheetState();
}

class _LeaseSheetState extends ConsumerState<_LeaseSheet> {
  int _discountPct = 0;
  int _termMonths = 12;
  int _increaseBps = 2000;
  int? _depositMonths;
  String _maintenance = 'kiraci';
  int _penaltyMonths = 2;
  bool _busy = false;

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    final session = ref.read(gameSessionProvider).valueOrNull;
    if (session == null) return;
    final property = session.content.propertiesById[widget.propertyId]!;
    final askingRent = session.state.contracts.negotiatedRents[property.id] ?? PropertyMarket.currentRent(session.state, property);
    final offeredRent = askingRent * (100 - _discountPct) ~/ 100;
    final result = await ref.read(gameSessionProvider.notifier).signLease(
          propertyId: widget.propertyId,
          offeredRentKurus: offeredRent,
          termMonths: _termMonths,
          annualIncreaseBps: _increaseBps,
          depositMonths: _depositMonths ?? property.depositMonths,
          maintenanceResponsible: _maintenance,
          earlyTerminationPenaltyMonths: _penaltyMonths,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'Sözleşme imzalanamadı', body: result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final state = session.state;
    final property = content.propertiesById[widget.propertyId];
    if (property == null) return const SizedBox.shrink();
    final location = content.location(property.locationId);
    final negotiated = state.contracts.negotiatedRents[property.id];
    final marketRent = PropertyMarket.currentRent(state, property);
    final asking = negotiated ?? marketRent;
    final offered = asking * (100 - _discountPct) ~/ 100;
    final depositMonths = _depositMonths ?? property.depositMonths.clamp(1, 3);
    final assessment = ContractMath.assessLease(
      property: property,
      offeredRentKurus: offered,
      termMonths: _termMonths,
      annualIncreaseBps: _increaseBps,
      depositMonths: depositMonths,
      maintenanceResponsible: _maintenance,
      earlyTerminationPenaltyMonths: _penaltyMonths,
      askingRentKurus: asking,
    );
    final oldLease = state.contracts.activeLease;
    final oldPenalty = oldLease == null
        ? 0
        : ContractMath.terminationPenaltyKurus(
            monthlyRentKurus: oldLease.monthlyRentKurus,
            cpiIndexMicros: state.economy.cpiIndexMicros,
            penaltyMonths: oldLease.earlyTerminationPenaltyMonths,
          );
    final oldRefund = oldLease?.depositKurus ?? 0;
    final neededNow = math.max(0, assessment.depositKurus + oldPenalty - oldRefund);
    final available = LedgerMath.cash(state);
    final insufficient = neededNow > available;

    return SoftSheetBody(
      title: 'Kira Sözleşmesi · ${property.name}',
      subtitle: '${location.name} · ${property.sizeM2} m² · ${property.capacityUnits} birim kapasite · '
          'Yaya trafiği ${location.baseTraffic}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(property.description, style: AppText.small.copyWith(height: 1.4)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      negotiated != null
                          ? 'Pazarlıkla anlaşılan kira ${formatMoney(asking, whole: true)} (ilan ${formatMoney(marketRent, whole: true)})'
                          : 'İstenen kira ${formatMoney(asking, whole: true)}',
                      style: AppText.small,
                    ),
                    const SizedBox(height: 2),
                    Text(formatMoney(offered, whole: true), style: AppText.numberHero),
                    Text('Teklifin: %$_discountPct indirim', style: AppText.small),
                  ],
                ),
              ),
            ],
          ),
          Slider(
            key: const Key('lease_rent_slider'),
            value: _discountPct.toDouble(),
            min: 0,
            max: 20,
            divisions: 20,
            label: '%$_discountPct',
            onChanged: (v) => setState(() => _discountPct = v.round()),
          ),
          const SizedBox(height: 4),
          Text('Pazarlıkla elde edilen azami indirim: %${(assessment.concessionBps.clamp(0, 2000) / 100).toStringAsFixed(0)}',
              style: AppText.small),
          const SizedBox(height: 14),
          const Text('Sözleşme süresi', style: AppText.label),
          const SizedBox(height: 6),
          SegmentedPills(
            labels: [for (final t in ContractMath.leaseTermsMonths) '$t ay'],
            selectedIndex: ContractMath.leaseTermsMonths.indexOf(_termMonths),
            onChanged: (i) => setState(() => _termMonths = ContractMath.leaseTermsMonths[i]),
          ),
          const SizedBox(height: 12),
          const Text('Yıllık kira artışı', style: AppText.label),
          const SizedBox(height: 6),
          SegmentedPills(
            labels: [for (final r in ContractMath.increaseOptionsBps) '%${r ~/ 100}'],
            selectedIndex: ContractMath.increaseOptionsBps.indexOf(_increaseBps),
            onChanged: (i) => setState(() => _increaseBps = ContractMath.increaseOptionsBps[i]),
          ),
          const SizedBox(height: 12),
          const Text('Depozito', style: AppText.label),
          const SizedBox(height: 6),
          SegmentedPills(
            labels: [for (final m in ContractMath.depositOptionsMonths) '$m ay'],
            selectedIndex: ContractMath.depositOptionsMonths.indexOf(depositMonths),
            onChanged: (i) => setState(() => _depositMonths = ContractMath.depositOptionsMonths[i]),
          ),
          const SizedBox(height: 12),
          const Text('Bakım ve tadilat', style: AppText.label),
          const SizedBox(height: 6),
          SegmentedPills(
            labels: const ['Kiracı', 'Mülk sahibi'],
            selectedIndex: ContractMath.maintenanceOptions.indexOf(_maintenance),
            onChanged: (i) => setState(() => _maintenance = ContractMath.maintenanceOptions[i]),
          ),
          const SizedBox(height: 12),
          const Text('Erken fesih tazminatı', style: AppText.label),
          const SizedBox(height: 6),
          SegmentedPills(
            labels: [for (final m in ContractMath.penaltyOptionsMonths) m == 0 ? 'Yok' : '$m ay'],
            selectedIndex: ContractMath.penaltyOptionsMonths.indexOf(_penaltyMonths),
            onChanged: (i) => setState(() => _penaltyMonths = ContractMath.penaltyOptionsMonths[i]),
          ),
          const SizedBox(height: 14),
          if (assessment.approved)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: AppColors.successSoft, borderRadius: BorderRadius.circular(18)),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded, color: AppColors.success, size: 19),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${property.landlordName} teklifi kabul ediyor. Kabul sınırı en az ${formatMoney(assessment.minAcceptableRentKurus, whole: true)}.',
                      style: AppText.small.copyWith(color: AppColors.success, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(18)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, color: AppColors.danger, size: 19),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      assessment.reason ?? 'Teklif reddedildi.',
                      style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              children: [
                ValueRow(label: 'Güncel aylık kira (endeksli)', value: formatMoney(ContractMath.effectiveMonthlyRent(offered, state.economy.cpiIndexMicros), whole: true), bold: true),
                ValueRow(label: 'Depozito ($depositMonths ay)', value: formatMoney(assessment.depositKurus, whole: true)),
                if (ContractMath.monthlyMaintenanceKurus(monthlyRentKurus: offered, cpiIndexMicros: state.economy.cpiIndexMicros, maintenanceResponsible: _maintenance) > 0)
                  ValueRow(
                    label: 'Aylık bakım gideri (kiracıya ait)',
                    value: '≈ ${formatMoney(ContractMath.monthlyMaintenanceKurus(monthlyRentKurus: offered, cpiIndexMicros: state.economy.cpiIndexMicros, maintenanceResponsible: _maintenance), whole: true)}',
                  ),
                if (oldLease != null) ...[
                  const SoftRowDivider(vertical: 6),
                  ValueRow(label: 'Eski sözleşme fesih tazminatı', value: formatMoney(oldPenalty, whole: true)),
                  if (oldRefund > 0) ValueRow(label: 'Eski depozito iadesi', value: '−${formatMoney(oldRefund, whole: true)}'),
                ],
                const SoftRowDivider(vertical: 6),
                ValueRow(label: 'Şimdi ödenecek net tutar', value: formatMoney(neededNow, whole: true), bold: true),
                ValueRow(label: 'Kullanılabilir nakit', value: formatMoney(available, whole: true), valueColor: insufficient ? AppColors.danger : null),
              ],
            ),
          ),
          if (insufficient) ...[
            const SizedBox(height: 8),
            Text(
              'Depozito ve fesih tazminatı için ${formatMoney(neededNow - available, whole: true)} daha gerekiyor.',
              style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 12),
          SoftButton(
            key: const Key('lease_sign_button'),
            label: assessment.approved ? 'Sözleşmeyi İmzala ve Taşın' : 'Ev Sahibi Teklifi Reddetti',
            icon: Icons.description_outlined,
            busy: _busy,
            onPressed: _busy || !assessment.approved || insufficient ? null : _submit,
            expand: true,
          ),
          const SizedBox(height: 6),
          const Text(
            'İmzalanınca depozito ödenir, eski sözleşme tazminatıyla kapatılır ve dükkân yeni adrese taşınır.',
            style: AppText.small,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
