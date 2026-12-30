import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/engine/market_math.dart';
import '../../domain/entities/operations.dart';
import '../shared/soft_widgets.dart';

class EmployeesScreen extends ConsumerWidget {
  const EmployeesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final s = session.state;
    final c = session.content;
    final maxEmployees = c.balance.maxEmployees;
    final payroll = s.employees.fold<int>(0, (a, e) => a + e.salaryKurus);

    return SubPageScaffold(
      embedded: embedded,
      hideHeader: embedded,
      title: 'Personel',
      eyebrow: 'Ekip ve maaş yönetimi',
      trailing: SoftPill('${s.employees.length} / $maxEmployees'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Aylık maaş yükü', style: AppText.label),
                          const SizedBox(height: 4),
                          Text(formatMoney(payroll, whole: true), style: AppText.numberCard),
                        ],
                      ),
                    ),
                    SoftPill('Piyasa maaşı ${formatMoney(MarketMath.marketSalary(s, c), whole: true)}', icon: Icons.payments_outlined),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Maaşlar her gün tahakkuk eder ve ayın 5’inde ödenir. Piyasa maaşı enflasyonla yükselir; zam yapmazsan memnuniyet zamanla düşer.',
                  style: AppText.small,
                ),
                const SizedBox(height: 14),
                SoftButton(
                  label: s.employees.length >= maxEmployees ? 'Ekip dolu ($maxEmployees / $maxEmployees)' : 'Yeni Çalışan Al',
                  icon: Icons.person_add_alt_1_rounded,
                  dense: true,
                  variant: SoftButtonVariant.secondary,
                  onPressed: s.employees.length >= maxEmployees || session.busy
                      ? null
                      : () => showSoftSheet<void>(context: context, builder: (_) => const _HireSheet()),
                  expand: true,
                ),
              ],
            ),
          ),
          const SectionHeader(title: 'Ekip'),
          if (s.employees.isEmpty)
            const SoftCard(
              child: SoftEmptyState(
                icon: Icons.groups_outlined,
                title: 'Mağazada personel yok',
                body: 'Hizmet kalitesi düşer ve müşteri memnuniyeti azalır. Yeni bir çalışan işe alabilirsin.',
              ),
            )
          else
            for (final e in s.employees) ...[
              _EmployeeCard(
                employee: e,
                onTap: () => showSoftSheet<void>(context: context, builder: (_) => _EmployeeSheet(employeeId: e.id)),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _EmployeeCard extends StatelessWidget {
  const _EmployeeCard({required this.employee, required this.onTap});

  final Employee employee;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
      child: Column(
        children: [
          Row(
            children: [
              InitialsAvatar(name: employee.name, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(employee.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text('${employee.role}  ·  Yetenek ${employee.skill}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(formatMoney(employee.salaryKurus, whole: true), style: AppText.bodyStrong),
                  const SizedBox(height: 2),
                  Text('aylık maaş', style: AppText.small.copyWith(color: AppColors.textMuted)),
                ],
              ),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: ProgressStat(label: 'Memnuniyet', progress: employee.satisfaction / 100)),
              const SizedBox(width: 14),
              Expanded(child: ProgressStat(label: 'Sadakat', progress: employee.loyalty / 100)),
            ],
          ),
        ],
      ),
    );
  }
}

class _HireSheet extends ConsumerStatefulWidget {
  const _HireSheet();

  @override
  ConsumerState<_HireSheet> createState() => _HireSheetState();
}

class _HireSheetState extends ConsumerState<_HireSheet> {
  bool _busy = false;

  Future<void> _hire() async {
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).hireEmployee();
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'İşe alım yapılamadı', body: result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final s = session.state;
    final c = session.content;
    final maxEmployees = c.balance.maxEmployees;
    final salary = MarketMath.marketSalary(s, c);

    if (s.employees.length >= maxEmployees) {
      return SoftSheetBody(
        title: 'Yeni Çalışan Al',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SoftCard(
              padding: const EdgeInsets.all(16),
              child: SoftEmptyState(
                icon: Icons.groups_rounded,
                title: 'Ekip dolu',
                body: 'Bu mağaza için en fazla $maxEmployees çalışan istihdam edebilirsin.',
              ),
            ),
            SoftButton(label: 'Kapat', variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(context).pop(), expand: true),
          ],
        ),
      );
    }

    return SoftSheetBody(
      title: 'Yeni Çalışan Al',
      subtitle: 'Piyasa koşullarına uygun bir mağaza çalışanı işe alınır.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftCard(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
            child: Column(
              children: [
                ValueRow(label: 'Aylık maaş', value: formatMoney(salary, whole: true), bold: true),
                const SoftRowDivider(vertical: 0),
                ValueRow(label: 'İşe giriş', value: session.clock.shortDateForDayNumber(s.day + 1)),
                const SoftRowDivider(vertical: 0),
                ValueRow(label: 'Ekip', value: '${s.employees.length + 1} / $maxEmployees'),
                const SoftRowDivider(vertical: 0),
                const ValueRow(label: 'İşe alım ücreti', value: 'Yok'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Çalışanın yeteneği ve memnuniyeti hizmet kalitesini etkiler. İşe aldıktan sonra Personel ekranından maaşını düzenleyebilir veya işten çıkarabilirsin. İlk maaş bir sonraki günden itibaren tahakkuk eder.',
            style: AppText.small,
          ),
          const SizedBox(height: 16),
          SoftButton(
            label: 'İşe Al',
            icon: Icons.person_add_alt_1_rounded,
            busy: _busy,
            onPressed: _busy ? null : _hire,
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _EmployeeSheet extends ConsumerStatefulWidget {
  const _EmployeeSheet({required this.employeeId});

  final String employeeId;

  @override
  ConsumerState<_EmployeeSheet> createState() => _EmployeeSheetState();
}

class _EmployeeSheetState extends ConsumerState<_EmployeeSheet> {
  bool _busy = false;

  Future<void> _setSalary(int newSalary) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).setSalary(widget.employeeId, newSalary);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'Maaş güncellenemedi', body: result.message);
    }
  }

  Future<void> _fire(Employee employee) async {
    if (_busy) return;
    final severance = (employee.salaryKurus * ref.read(gameSessionProvider).valueOrNull!.content.balance.severanceMonths / 10).round() * 10;
    final ok = await showConfirmDialog(
      context,
      title: 'İşten çıkarılsın mı?',
      body: '${employee.name} için ${formatMoney(severance, whole: true)} kıdem tazminatı kasandan ödenecek. Bu işlem geri alınamaz.',
      confirmLabel: 'İşten Çıkar',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).fireEmployee(employee.id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'Çalışan çıkarılamadı', body: result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final employee = session.state.employees.where((e) => e.id == widget.employeeId).firstOrNull;
    if (employee == null) {
      return SoftSheetBody(
        title: 'Çalışan bulunamadı',
        child: SoftButton(label: 'Kapat', variant: SoftButtonVariant.secondary, onPressed: () => Navigator.of(context).pop(), expand: true),
      );
    }
    final c = session.content;
    final marketSalary = MarketMath.marketSalary(session.state, c);
    final ratio = marketSalary <= 0 ? 1.0 : employee.salaryKurus / marketSalary;
    final next5 = (employee.salaryKurus * 105 / 100).round();
    final next10 = (employee.salaryKurus * 110 / 100).round();
    final next20 = (employee.salaryKurus * 120 / 100).round();

    return SoftSheetBody(
      title: employee.name,
      subtitle: '${employee.role}  ·  ${employee.age} yaş  ·  İşe giriş: ${session.clock.shortDateForDayNumber(employee.hiredDay)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _MiniStat(label: 'Yetenek', value: '${employee.skill}', suffix: '/100')),
              const SizedBox(width: 8),
              Expanded(child: _MiniStat(label: 'Memnuniyet', value: '${employee.satisfaction}', suffix: '%')),
              const SizedBox(width: 8),
              Expanded(child: _MiniStat(label: 'Sadakat', value: '${employee.loyalty}', suffix: '%')),
            ],
          ),
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
                ValueRow(label: 'Aylık maaş', value: formatMoney(employee.salaryKurus, whole: true), bold: true),
                const SoftRowDivider(vertical: 0),
                ValueRow(label: 'Piyasa maaşı', value: formatMoney(marketSalary, whole: true)),
                const SoftRowDivider(vertical: 0),
                ValueRow(
                  label: 'Piyasa oranı',
                  value: '%${(ratio * 100).toStringAsFixed(0)}',
                  valueColor: ratio < 0.9 ? AppColors.warning : (ratio > 1.1 ? AppColors.success : AppColors.text),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            ratio < 0.9
                ? 'Maaş piyasanın altında kaldı; memnuniyet düşüyor. Zam yapmayı düşün.'
                : (ratio > 1.15 ? 'Maaş piyasanın üzerinde; çalışan memnun, maliyet yüksek.' : 'Maaş piyasa düzeyine yakın.'),
            style: AppText.small,
          ),
          const SizedBox(height: 16),
          const Text('Maaş düzenle', style: AppText.cardTitle),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SoftButton(label: '+%5', dense: true, variant: SoftButtonVariant.secondary, onPressed: _busy ? null : () => _setSalary(next5)),
              SoftButton(label: '+%10', dense: true, variant: SoftButtonVariant.secondary, onPressed: _busy ? null : () => _setSalary(next10)),
              SoftButton(label: '+%20', dense: true, variant: SoftButtonVariant.secondary, onPressed: _busy ? null : () => _setSalary(next20)),
              SoftButton(
                label: 'Piyasa düzeyi',
                dense: true,
                variant: SoftButtonVariant.secondary,
                onPressed: _busy || employee.salaryKurus == marketSalary ? null : () => _setSalary(marketSalary),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SoftButton(
            label: 'İşten Çıkar',
            icon: Icons.person_remove_outlined,
            dense: true,
            variant: SoftButtonVariant.danger,
            busy: _busy,
            onPressed: _busy ? null : () => _fire(employee),
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, required this.suffix});

  final String label;
  final String value;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(18)),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: value, style: AppText.numberCard.copyWith(fontSize: 22)),
                  TextSpan(text: suffix, style: AppText.small.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
