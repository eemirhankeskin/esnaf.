import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/game_clock.dart';
import '../../core/money.dart';
import '../../domain/career/career_attendance.dart';
import '../../domain/content/content_models.dart';
import '../../domain/health/sleep_math.dart';
import '../shared/soft_widgets.dart';
import 'os_router.dart';

const _jobTeal = Color(0xFF0F766E);
const _jobDark = Color(0xFF12332F);
const _jobBg = Color(0xFFF1F8F6);

/// İşim: çalışılan işin tüm detayları (maaş, çalışma saatleri, işe gidiş,
/// vardiya, zam talebi, haftalık izin tercihi, devam durumu).
class MyJobScreen extends ConsumerStatefulWidget {
  const MyJobScreen({super.key, required this.session});
  final GameSession session;

  @override
  ConsumerState<MyJobScreen> createState() => _MyJobScreenState();
}

class _MyJobScreenState extends ConsumerState<MyJobScreen> {
  Future<void> _run(Future<dynamic> Function() action) async {
    final result = await action();
    if (!mounted) return;
    final ok = result.ok as bool;
    final message = result.message as String;
    if (message.isNotEmpty) showAppSnack(context, message, error: !ok);
  }

  void _goToWork(JobDef job) {
    // Haritayı iş yeri hedefiyle açar; oyuncu yürüme / toplu taşıma / taksi seçer.
    OsRouter.openMap(MapOpenTarget(
      id: 'workplace_${job.id}',
      name: job.workplaceName,
      lat: job.workplaceLat,
      lon: job.workplaceLon,
      isBuilding: false,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final content = session.content;
    final state = session.state;
    final career = state.career;
    final job = career.employedJobId == null ? null : content.jobsById[career.employedJobId];

    if (job == null) {
      return ColoredBox(
        key: const Key('myjob_empty'),
        color: _jobBg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 26),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Column(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: const BoxDecoration(color: Color(0xFFDDF5F0), shape: BoxShape.circle),
                    child: const Icon(Icons.work_off_rounded, color: _jobTeal, size: 28),
                  ),
                  const SizedBox(height: 12),
                  const Text('Henüz bir işin yok', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: _jobDark)),
                  const SizedBox(height: 6),
                  const Text(
                    'NetWork. üzerinden iş ilanlarına başvur, teklifi kabul et. İşe başladıktan sonra maaşın, çalışma saatlerin, izin tercihin ve tüm iş detayların burada görünecek.',
                    style: TextStyle(fontSize: 12, height: 1.4, color: Color(0xFF526761)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const Key('myjob_open_network'),
                    onPressed: () => OsRouter.openApp('network'),
                    icon: const Icon(Icons.work_rounded, size: 18),
                    label: const Text('NetWork.’u Aç', style: TextStyle(fontWeight: FontWeight.w800)),
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0A66C2), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final now = state.time.minuteOfDay;
    final atWork = CareerAttendance.isAtWorkplace(state, job);
    final onLeave = CareerAttendance.isOnLeave(state, state.time.dayIndex);
    final commute = CareerAttendance.commuteQuote(state, job);
    final leaveByMinute = ((job.workStartMinute - commute.minutes) % 1440 + 1440) % 1440;
    final shiftReason = CareerAttendance.shiftBlockReason(state, content);
    final raiseReason = CareerAttendance.raiseBlockReason(state);
    final workAction = state.time.activeActionId == 'work_shift';
    final waitAction = state.time.activeActionId == 'wait_shift';
    final overtimeAction = state.time.activeActionId == 'work_overtime';
    final lateMinutes = now - job.workStartMinute;
    final hasOvertimeOffer = career.overtimeOfferDay >= 0 &&
        career.overtimeOfferJobId == job.id &&
        !career.overtimeAccepted;
    final overtimeReason = hasOvertimeOffer ? CareerAttendance.overtimeBlockReason(state, content) : null;
    final monthly = job.monthlySalaryWithRaiseBps(career.salaryRaiseBps);
    final daily = job.dailyWageWithRaiseBps(career.salaryRaiseBps);
    final raisePct = career.salaryRaiseBps ~/ 100;
    final openedBanks = content.banks.where((b) => state.banking.hasAccount(b.id)).toList();
    final salaryOk = career.salaryBankId != null &&
        content.banksById.containsKey(career.salaryBankId) &&
        state.banking.hasAccount(career.salaryBankId!);
    final startLabel = GameClock.formatMinuteOfDay(job.workStartMinute);
    final endLabel = GameClock.formatMinuteOfDay(job.workEndMinute);
    final leaveLabel = GameClock.weekdayNames[career.weeklyLeaveDay.clamp(1, 7) - 1];
    final sleepBps = SleepMath.efficiencyBpsFor(state.social.player.lastSleepMinutes);
    final sleepPct = sleepBps ~/ 100;

    String workStatus;
    if (waitAction) {
      workStatus = 'Vardiya saati bekleniyor · kalan ${state.time.remainingActionLabel}';
    } else if (overtimeAction) {
      workStatus = 'Ek mesai sürüyor · kalan ${state.time.remainingActionLabel}';
    } else if (workAction) {
      workStatus = 'Vardiya sürüyor · kalan ${state.time.remainingActionLabel}';
    } else if (onLeave) {
      workStatus = 'Bugün haftalık izin günün · $leaveLabel';
    } else if (!atWork) {
      workStatus = now < job.workStartMinute
          ? 'İş yerinde değilsin · en geç ${GameClock.formatMinuteOfDay(leaveByMinute)} evden çık'
          : 'İşe geç kaldın! İş yerinde olman gerekiyordu.';
    } else if (now < job.workStartMinute) {
      workStatus = 'İş yerindesin · mesai $startLabel’da başlıyor; “Vardiyaya Bekle” ile otomatik başlat';
    } else if (lateMinutes > CareerAttendance.maxLateMinutes) {
      workStatus = 'İş yerindesin · en fazla 2 saat geç başlayabilirsin';
    } else if (lateMinutes > 0) {
      workStatus = 'İş yerindesin · $lateMinutes dk geç kaldın ama vardiyayı başlatabilirsin';
    } else {
      workStatus = 'İş yerindesin · vardiyayı başlatabilirsin';
    }
    final canWaitShift = atWork && now < job.workStartMinute;

    return ColoredBox(
      key: const Key('myjob_screen'),
      color: _jobBg,
      child: ListView(
        key: const Key('myjob_list'),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 26),
        children: [
          Container(
            key: const Key('myjob_current_job'),
            padding: const EdgeInsets.all(15),
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_jobTeal, Color(0xFF145E57)]),
              borderRadius: BorderRadius.all(Radius.circular(18)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('ÇALIŞTIĞIN İŞ', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white70, letterSpacing: 0.8)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
                      child: Text(
                        onLeave ? 'İzin günü' : (atWork ? 'İş yerinde' : 'Mesai dışı'),
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(job.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white)),
                const SizedBox(height: 2),
                Text('${job.employer} · ${job.sector}', style: const TextStyle(fontSize: 11.5, color: Color(0xFFCFE9E4))),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _Stat(label: 'Aylık maaş', value: formatMoney(monthly, whole: true))),
                    Expanded(child: _Stat(label: 'Günlük ücret', value: formatMoney(daily, whole: true))),
                    Expanded(child: _Stat(label: 'Vardiya', value: job.shiftLabel)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'İşe başlangıç: ${session.clock.longDateForDayNumber(career.employedSinceDay == 0 ? 1 : career.employedSinceDay)}',
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFFCFE9E4)),
                ),
              ],
            ),
          ),
          if (hasOvertimeOffer) ...[
            const SizedBox(height: 10),
            _Card(
              title: 'Ek Mesai Teklifi',
              icon: Icons.more_time_rounded,
              children: [
                Text(
                  '${job.employer} bugün ${career.overtimeOfferMinutes} dk ek mesai teklif ediyor. '
                  'Ek ücret (1,5× mesai): ${formatMoney(career.overtimeOfferPayKurus, whole: true)}. İstersen kabul edebilirsin.',
                  style: const TextStyle(fontSize: 11.5, height: 1.4, color: _jobDark),
                ),
                if (overtimeReason != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    overtimeReason,
                    key: const Key('myjob_overtime_reason'),
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFB26B00), height: 1.35),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('myjob_overtime_accept'),
                        onPressed: session.busy || overtimeReason != null
                            ? null
                            : () => _run(() => ref.read(gameSessionProvider.notifier).acceptOvertime()),
                        icon: const Icon(Icons.check_rounded, size: 17),
                        label: const Text('Kabul Et', style: TextStyle(fontWeight: FontWeight.w800)),
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white, minimumSize: const Size(0, 42)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('myjob_overtime_reject'),
                        onPressed: session.busy || state.time.isAction
                            ? null
                            : () => _run(() => ref.read(gameSessionProvider.notifier).rejectOvertime()),
                        icon: const Icon(Icons.close_rounded, size: 17),
                        label: const Text('Reddet', style: TextStyle(fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          _Card(
            title: 'Maaş ve Ödeme',
            icon: Icons.payments_rounded,
            children: [
              _InfoRow(label: 'Aylık maaş', value: formatMoney(monthly, whole: true)),
              _InfoRow(label: 'Günlük ücret', value: formatMoney(daily, whole: true)),
              if (raisePct > 0) _InfoRow(label: 'Zam oranı', value: '+%$raisePct'),
              _InfoRow(label: 'Toplam kazanç', value: formatMoney(career.totalEarnedKurus, whole: true)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.account_balance_wallet_rounded, size: 17, color: salaryOk ? _jobTeal : const Color(0xFFB26B00)),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      salaryOk ? 'Maaş hesabı: ${content.bankName(career.salaryBankId!)}' : 'Maaş hesabı seçilmedi',
                      key: const Key('myjob_salary_status'),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: salaryOk ? _jobDark : const Color(0xFF8A5200)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                salaryOk
                    ? 'Vardiya ücretin bu bankanın vadesiz hesabına yatırılır.'
                    : 'Maaşını alabilmek için önce AppMarket’ten bir banka uygulaması indirip vadesiz hesap açmalısın.',
                style: TextStyle(fontSize: 10.5, height: 1.35, color: salaryOk ? const Color(0xFF5B6B7F) : const Color(0xFF8A5200)),
              ),
              if (openedBanks.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final bank in openedBanks)
                      GestureDetector(
                        key: Key('myjob_salary_bank_${bank.id}'),
                        onTap: session.busy ? null : () => _run(() => ref.read(gameSessionProvider.notifier).setSalaryBank(bank.id)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: career.salaryBankId == bank.id ? _jobTeal : Colors.white,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: career.salaryBankId == bank.id ? _jobTeal : const Color(0xFFC5DCD7)),
                          ),
                          child: Text(
                            '${bank.name} · ${formatMoney(state.banking.demandOf(bank.id), whole: true)}',
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: career.salaryBankId == bank.id ? Colors.white : _jobDark),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          _Card(
            title: 'Çalışma Saatleri ve İşe Gidiş',
            icon: Icons.schedule_rounded,
            children: [
              _InfoRow(label: 'Çalışma saatleri', value: '$startLabel–$endLabel', valueKey: const Key('myjob_work_hours')),
              _InfoRow(label: 'Vardiya süresi', value: '${job.shiftLabel} · ${job.dailyBlocks} blok'),
              _InfoRow(label: 'İş yeri', value: job.workplaceName),
              _InfoRow(
                label: 'Ulaşım',
                value: atWork ? 'İş yerindesin' : '${commute.distanceKm.toStringAsFixed(1)} km · yürüyüş ~${commute.minutes} dk',
                valueKey: const Key('myjob_commute_info'),
              ),
              _InfoRow(
                label: 'Çıkış son saati',
                value: GameClock.formatMinuteOfDay(leaveByMinute),
                valueKey: const Key('myjob_leave_by'),
              ),
              _InfoRow(
                label: 'Uyku verimi',
                value: '%$sleepPct · ${SleepMath.durationLabel(state.social.player.lastSleepMinutes)}',
                valueKey: const Key('myjob_sleep_efficiency'),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: onLeave ? const Color(0xFFE3F4E8) : const Color(0xFFF1F7F5), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      onLeave ? Icons.beach_access_rounded : (session.state.career.lateCount > 0 ? Icons.warning_amber_rounded : Icons.directions_walk_rounded),
                      size: 17,
                      color: onLeave ? const Color(0xFF1C8F62) : _jobTeal,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        workStatus,
                        key: const Key('myjob_work_status'),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _jobDark, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('myjob_go_to_work'),
                      onPressed: session.busy || state.time.isAction || atWork ? null : () => _goToWork(job),
                      icon: const Icon(Icons.map_outlined, size: 17),
                      label: Text(atWork ? 'İş yerindesin' : 'İşe Git · Haritadan Ulaşım Seç', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                    ),
                  ),
                ],
              ),
              if (shiftReason != null) ...[
                const SizedBox(height: 6),
                Text(shiftReason, key: const Key('myjob_shift_reason'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFB26B00), height: 1.35)),
              ] else ...[
                const SizedBox(height: 6),
                const Text('Vardiyayı başlatabilirsin.', key: Key('myjob_shift_reason'), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF1C8F62))),
              ],
              if (canWaitShift) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('myjob_wait_shift'),
                  onPressed: session.busy || state.time.isAction
                      ? null
                      : () => _run(() => ref.read(gameSessionProvider.notifier).waitForShift()),
                  icon: Icon(waitAction ? Icons.hourglass_top_rounded : Icons.hourglass_empty_rounded, size: 18),
                  label: Text(
                    waitAction
                        ? 'Vardiya bekleniyor · kalan ${state.time.remainingActionLabel}'
                        : 'Vardiyaya Bekle · $startLabel',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                ),
              ],
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('myjob_work_shift'),
                onPressed: session.busy || state.time.isAction || shiftReason != null
                    ? null
                    : () => _run(() => ref.read(gameSessionProvider.notifier).workShift()),
                icon: const Icon(Icons.work_history_rounded, size: 18),
                label: Text(
                  waitAction
                      ? 'Vardiya bekleniyor…'
                      : workAction
                          ? 'Vardiya sürüyor…'
                          : 'Vardiyayı Başlat',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2BB24C), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Card(
            title: 'Zam Talebi',
            icon: Icons.trending_up_rounded,
            children: [
              const Text(
                'En az ${CareerAttendance.raiseMinShifts} vardiya çalıştıktan sonra maaş artışı isteyebilirsin. Her talepten sonra ${CareerAttendance.raiseCooldownDays} gün bekleme süresi başlar.',
                style: TextStyle(fontSize: 10.5, height: 1.35, color: Color(0xFF5B6B7F)),
              ),
              const SizedBox(height: 8),
              Text(
                raiseReason ?? 'Zam talebi gönderebilirsin; kabul edilirse maaşın %10 artar.',
                key: const Key('myjob_raise_status'),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: raiseReason == null ? const Color(0xFF1C8F62) : const Color(0xFFB26B00), height: 1.35),
              ),
              if (career.raiseRequests > 0) ...[
                const SizedBox(height: 5),
                Text(
                  'Toplam zam talebi: ${career.raiseRequests}'
                  '${career.lastRaiseRequestDay >= 0 ? ' · Son talep: ${session.clock.shortDateForDayNumber(career.lastRaiseRequestDay)}' : ''}',
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF68788C)),
                ),
              ],
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('myjob_request_raise'),
                onPressed: session.busy || raiseReason != null
                    ? null
                    : () => _run(() => ref.read(gameSessionProvider.notifier).requestRaise()),
                icon: const Icon(Icons.trending_up_rounded, size: 18),
                label: const Text('Zam Talep Et', style: TextStyle(fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(backgroundColor: _jobTeal, foregroundColor: Colors.white, minimumSize: const Size(0, 42)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Card(
            title: 'Haftalık İzin Tercihi',
            icon: Icons.event_available_rounded,
            children: [
              const Text(
                'Seçtiğin günde işe gelmediğin için azar işitmezsin.',
                style: TextStyle(fontSize: 10.5, height: 1.35, color: Color(0xFF5B6B7F)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var day = 1; day <= 7; day++)
                    GestureDetector(
                      key: Key('myjob_leave_$day'),
                      onTap: session.busy ? null : () => _run(() => ref.read(gameSessionProvider.notifier).setWeeklyLeaveDay(day)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                        decoration: BoxDecoration(
                          color: career.weeklyLeaveDay == day ? _jobTeal : Colors.white,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: career.weeklyLeaveDay == day ? _jobTeal : const Color(0xFFC5DCD7)),
                        ),
                        child: Text(
                          GameClock.weekdayShort[day - 1],
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: career.weeklyLeaveDay == day ? Colors.white : _jobDark),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Seçili izin günü: $leaveLabel',
                key: const Key('myjob_leave_selected'),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _jobDark),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Card(
            title: 'Devam Durumu',
            icon: Icons.fact_check_rounded,
            children: [
              _InfoRow(label: 'Çalışılan vardiya', value: '${career.shiftsWorked}'),
              if (career.overtimeShiftsWorked > 0)
                _InfoRow(label: 'Ek mesai', value: '${career.overtimeShiftsWorked} · ${formatMoney(career.overtimeEarnedKurus, whole: true)}'),
              _InfoRow(label: 'İşe geç kalma (azar)', value: '${career.lateCount}', valueKey: const Key('myjob_late_count')),
              _InfoRow(
                label: 'Son azar',
                value: career.lastLateDay >= 0 ? session.clock.shortDateForDayNumber(career.lastLateDay + 1) : 'Yok',
              ),
              const SizedBox(height: 4),
              const Text(
                'İşe zamanında gelmezsen işveren seni azarlar, moralin düşer ve gelen kutusuna uyarı düşer. Mesai başlamadan evden çıkmalısın.',
                style: TextStyle(fontSize: 10.5, height: 1.35, color: Color(0xFF5B6B7F)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('myjob_quit_job'),
            onPressed: session.busy || state.time.isAction
                ? null
                : () => _run(() => ref.read(gameSessionProvider.notifier).quitJob()),
            icon: const Icon(Icons.logout_rounded, size: 17),
            label: const Text('İşten Ayrıl', style: TextStyle(fontWeight: FontWeight.w800)),
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB03333), side: const BorderSide(color: Color(0xFFE3B5B5)), minimumSize: const Size(0, 42)),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.icon, required this.children});

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: _jobTeal),
              const SizedBox(width: 7),
              Expanded(
                child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _jobDark)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: Colors.white70)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.valueKey});

  final String label;
  final String value;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 118, child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF68788C)))),
          Expanded(
            child: Text(
              value,
              key: valueKey,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _jobDark, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}
