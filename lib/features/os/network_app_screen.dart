import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../domain/career/career_rules.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/career.dart';
import '../shared/soft_widgets.dart';

const _netBlue = Color(0xFF0A66C2);
const _netDark = Color(0xFF172337);
const _netBg = Color(0xFFF2F5F9);

/// NetWork.: LinkedIn tarzı profesyonel ağ; profil, iş ilanları, başvurular,
/// maaş hesabı ve günlük vardiya çalışma.
class NetworkAppScreen extends ConsumerStatefulWidget {
  const NetworkAppScreen({super.key, required this.session});
  final GameSession session;

  @override
  ConsumerState<NetworkAppScreen> createState() => _NetworkAppScreenState();
}

class _NetworkAppScreenState extends ConsumerState<NetworkAppScreen> {
  int _tab = 0;
  static const _tabs = ['İlanlar', 'Başvurular', 'Profil'];

  Future<void> _run(Future<dynamic> Function() action) async {
    final result = await action();
    if (!mounted) return;
    final ok = result.ok as bool;
    final message = result.message as String;
    if (message.isNotEmpty) showAppSnack(context, message, error: !ok);
  }

  Future<void> _editProfile(GameSession session) async {
    final c = session.state.career;
    final nameCtrl = TextEditingController(text: c.fullName);
    final headCtrl = TextEditingController(text: c.headline);
    final aboutCtrl = TextEditingController(text: c.about);
    final eduCtrl = TextEditingController(text: c.education);
    await showSoftSheet<void>(
      context: context,
      builder: (sheetContext) => SoftSheetBody(
        title: 'Profili Düzenle',
        subtitle: 'İşverenler NetWork. profilin üzerinden seni değerlendirir.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(key: const Key('network_profile_name'), controller: nameCtrl, decoration: const InputDecoration(labelText: 'Ad soyad')),
            const SizedBox(height: 8),
            TextField(key: const Key('network_profile_headline'), controller: headCtrl, decoration: const InputDecoration(labelText: 'Başlık (ör. Satış danışmanı adayı)')),
            const SizedBox(height: 8),
            TextField(key: const Key('network_profile_about'), controller: aboutCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Hakkında')),
            const SizedBox(height: 8),
            TextField(key: const Key('network_profile_education'), controller: eduCtrl, decoration: const InputDecoration(labelText: 'Eğitim')),
            const SizedBox(height: 14),
            SoftButton(
              key: const Key('network_profile_save'),
              label: 'Kaydet',
              icon: Icons.save_rounded,
              onPressed: () async {
                final result = await ref.read(gameSessionProvider.notifier).updateCareerProfile(
                      fullName: nameCtrl.text,
                      headline: headCtrl.text,
                      about: aboutCtrl.text,
                      education: eduCtrl.text,
                    );
                if (!sheetContext.mounted) return;
                if (result.ok) {
                  Navigator.of(sheetContext).pop();
                  if (mounted) showAppSnack(context, result.message);
                } else {
                  showAppSnack(sheetContext, result.message, error: true);
                }
              },
              expand: true,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    final content = session.content;
    final state = session.state;
    final career = state.career;
    final openedBanks = content.banks.where((b) => state.banking.hasAccount(b.id)).toList();
    final salaryOk = career.salaryBankId != null &&
        content.banksById.containsKey(career.salaryBankId) &&
        state.banking.hasAccount(career.salaryBankId!);

    return ColoredBox(
      color: _netBg,
      child: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0A66C2), Color(0xFF084C93)]),
            ),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
                      child: const Text('N', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _netBlue)),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('NetWork.', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.4))),
                    Container(
                      constraints: const BoxConstraints(maxWidth: 136),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
                      child: Text(
                        career.employed
                            ? (content.jobsById[career.employedJobId]?.title ?? 'Çalışıyor')
                            : 'İş arıyor',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: GestureDetector(
                            key: Key('network_tab_$i'),
                            onTap: () => setState(() => _tab = i),
                            child: Container(
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _tab == i ? Colors.white : Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(_tabs[i], style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _tab == i ? _netBlue : Colors.white)),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_tab) {
              1 => _applicationsTab(session, content, career),
              2 => _profileTab(session, content, career),
              _ => _jobsTab(session, content, career, openedBanks, salaryOk),
            },
          ),
        ],
      ),
    );
  }

  Widget _salaryAccountCard(GameSession session, GameContent content, CareerState career, List<BankDef> openedBanks, bool salaryOk) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: salaryOk ? Colors.white : const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: salaryOk ? const Color(0xFFDCE6F2) : const Color(0xFFF2C48A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet_rounded, size: 18, color: salaryOk ? _netBlue : const Color(0xFFB26B00)),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  salaryOk ? 'Maaş hesabı: ${content.bankName(career.salaryBankId!)}' : 'Maaş hesabı seçilmedi',
                  key: const Key('network_salary_status'),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: salaryOk ? _netDark : const Color(0xFF8A5200)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            salaryOk
                ? 'Vardiya ücretin bu bankanın vadesiz hesabına yatırılır.'
                : 'Maaşını alabilmek için önce AppMarket’ten bir banka uygulaması indirip vadesiz hesap açmalısın. Hesabı sen açtıktan sonra buradan seçebilirsin.',
            style: TextStyle(fontSize: 10.5, height: 1.35, color: salaryOk ? const Color(0xFF5B6B7F) : const Color(0xFF8A5200)),
          ),
          if (openedBanks.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Henüz vadesiz hesabın yok. AppMarket → banka uygulaması → hesap aç.', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFB26B00))),
            )
          else ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final bank in openedBanks)
                  GestureDetector(
                    key: Key('network_salary_bank_${bank.id}'),
                    onTap: () => _run(() => ref.read(gameSessionProvider.notifier).setSalaryBank(bank.id)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: career.salaryBankId == bank.id ? _netBlue : Colors.white,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: career.salaryBankId == bank.id ? _netBlue : const Color(0xFFCBD8E8)),
                      ),
                      child: Text(
                        '${bank.name} · ${formatMoney(session.state.banking.demandOf(bank.id), whole: true)}',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: career.salaryBankId == bank.id ? Colors.white : _netDark),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _jobsTab(GameSession session, GameContent content, CareerState career, List<BankDef> openedBanks, bool salaryOk) {
    final job = career.employedJobId == null ? null : content.jobsById[career.employedJobId];
    final player = session.state.social.player;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 26),
      children: [
        _salaryAccountCard(session, content, career, openedBanks, salaryOk),
        if (job != null) ...[
          Container(
            key: const Key('network_current_job'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: _netDark, borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ÇALIŞTIĞIN İŞ', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white60, letterSpacing: 0.8)),
                const SizedBox(height: 4),
                Text(job.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
                Text('${job.employer} · ${job.sector}', style: const TextStyle(fontSize: 11, color: Color(0xFFB8C7DA))),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _NetStat(label: 'Günlük ücret', value: formatMoney(job.dailyWageKurus, whole: true))),
                    Expanded(child: _NetStat(label: 'Vardiya', value: '${job.dailyBlocks} blok · ${job.energyCost} enerji')),
                    Expanded(child: _NetStat(label: 'Kalan blok', value: '${player.timeSlotsLeft}')),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('network_work_shift'),
                        onPressed: session.busy || session.state.time.isAction
                            ? null
                            : () => _run(() => ref.read(gameSessionProvider.notifier).workShift()),
                        icon: const Icon(Icons.work_history_rounded, size: 17),
                        label: Text(
                          session.state.time.activeActionId == 'work_shift' ? 'Vardiya sürüyor…' : 'Vardiya Çalış',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2BB24C), foregroundColor: Colors.white, minimumSize: const Size(0, 38)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      key: const Key('network_quit_job'),
                      onPressed: session.busy ? null : () => _run(() => ref.read(gameSessionProvider.notifier).quitJob()),
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFFB4B4), side: const BorderSide(color: Color(0x66FFB4B4)), minimumSize: const Size(0, 38)),
                      child: const Text('Ayrıl', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        const Text('İş İlanları', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _netDark)),
        const SizedBox(height: 6),
        for (final jobDef in content.jobs) ...[
          _JobCard(
            job: jobDef,
            career: career,
            isCurrent: career.employedJobId == jobDef.id,
            pending: career.applications.any((a) => a.jobId == jobDef.id && a.status == 'pending'),
            accepted: career.applications.any((a) => a.jobId == jobDef.id && a.status == 'accepted'),
            onApply: () => _run(() => ref.read(gameSessionProvider.notifier).applyJob(jobDef.id)),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _applicationsTab(GameSession session, GameContent content, CareerState career) {
    final apps = [...career.applications]..sort((a, b) => b.day.compareTo(a.day));
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 26),
      children: [
        Text('Başvurularım · ${apps.length}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _netDark)),
        const SizedBox(height: 8),
        if (apps.isEmpty)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: const Column(
              children: [
                Icon(Icons.assignment_outlined, color: _netBlue, size: 36),
                SizedBox(height: 8),
                Text('Henüz başvurun yok', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _netDark)),
                SizedBox(height: 4),
                Text('İlanlar sekmesinden uygun bir işe başvur; sonuç bir sonraki gün belli olur.', style: TextStyle(fontSize: 11.5, color: Color(0xFF68788C), height: 1.35), textAlign: TextAlign.center),
              ],
            ),
          )
        else
          for (final app in apps) ...[
            Builder(builder: (context) {
              final job = content.jobsById[app.jobId];
              if (job == null) return const SizedBox.shrink();
              final (label, color) = switch (app.status) {
                'pending' => ('Bekliyor', const Color(0xFFB26B00)),
                'accepted' => ('Kabul edildi', const Color(0xFF1C8F62)),
                'rejected' => ('Reddedildi', const Color(0xFFD64545)),
                _ => ('Geri çekildi', const Color(0xFF68788C)),
              };
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDCE6F2))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(job.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _netDark))),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                          child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('${job.employer} · ${formatMoney(job.monthlySalaryKurus, whole: true)} / ay', style: const TextStyle(fontSize: 10.5, color: Color(0xFF68788C))),
                    if (app.note.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(app.note, style: const TextStyle(fontSize: 10.5, color: Color(0xFF45566A), height: 1.3)),
                    ],
                    if (app.status == 'accepted' || app.status == 'pending') ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (app.status == 'accepted')
                            Expanded(
                              child: FilledButton(
                                key: Key('network_accept_${app.id}'),
                                onPressed: session.busy ? null : () => _run(() => ref.read(gameSessionProvider.notifier).acceptJob(app.id)),
                                style: FilledButton.styleFrom(backgroundColor: _netBlue, foregroundColor: Colors.white, minimumSize: const Size(0, 32)),
                                child: const Text('İşi Kabul Et', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                              ),
                            ),
                          if (app.status == 'pending')
                            Expanded(
                              child: OutlinedButton(
                                key: Key('network_withdraw_${app.id}'),
                                onPressed: session.busy ? null : () => _run(() => ref.read(gameSessionProvider.notifier).withdrawJobApplication(app.id)),
                                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF68788C), minimumSize: const Size(0, 32)),
                                child: const Text('Geri Çek', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
      ],
    );
  }

  Widget _profileTab(GameSession session, GameContent content, CareerState career) {
    final skills = career.skills.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 26),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFDCE6F2))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: _netBlue, shape: BoxShape.circle),
                    child: Text(
                      career.fullName.trim().isEmpty ? '?' : career.fullName.trim().substring(0, 1).toUpperCase(),
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(career.fullName, key: const Key('network_profile_display_name'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _netDark)),
                        Text(career.headline.isEmpty ? 'Başlık eklenmedi' : career.headline, style: const TextStyle(fontSize: 11.5, color: Color(0xFF68788C))),
                        if (session.state.businessStarted)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text('Şirket kurucusu · ${session.state.company.name}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: _netBlue)),
                          ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    key: const Key('network_edit_profile'),
                    onPressed: () => _editProfile(session),
                    style: OutlinedButton.styleFrom(foregroundColor: _netBlue, side: const BorderSide(color: _netBlue), minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 10)),
                    child: const Text('Düzenle', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _NetStat(label: 'Deneyim', value: '${career.experienceDays} gün', dark: false)),
                  Expanded(child: _NetStat(label: 'Vardiya', value: '${career.shiftsWorked}', dark: false)),
                  Expanded(child: _NetStat(label: 'Toplam kazanç', value: formatMoney(career.totalEarnedKurus, whole: true), dark: false)),
                ],
              ),
              const SizedBox(height: 8),
              Text('Profil puanı: ${CareerRules.profileScore(career)}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: _netBlue)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _ProfileSection(
          title: 'Hakkında',
          child: Text(career.about.isEmpty ? 'Henüz bir açıklama eklemedin.' : career.about, style: const TextStyle(fontSize: 11.5, color: Color(0xFF45566A), height: 1.4)),
        ),
        const SizedBox(height: 8),
        _ProfileSection(
          title: 'Eğitim',
          child: Text(career.education.isEmpty ? 'Eğitim bilgisi eklenmedi.' : career.education, style: const TextStyle(fontSize: 11.5, color: Color(0xFF45566A), height: 1.4)),
        ),
        const SizedBox(height: 8),
        _ProfileSection(
          title: 'Beceriler',
          child: skills.isEmpty
              ? const Text('Çalıştıkça becerilerin gelişir.', style: TextStyle(fontSize: 11.5, color: Color(0xFF68788C)))
              : Column(
                  children: [
                    for (final e in skills) ...[
                      Row(
                        children: [
                          SizedBox(width: 86, child: Text(_skillLabel(e.key), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _netDark))),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(value: (e.value / 100).clamp(0.0, 1.0), minHeight: 6, backgroundColor: const Color(0xFFE4ECF5), valueColor: const AlwaysStoppedAnimation<Color>(_netBlue)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('${e.value}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _netBlue)),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 8),
        _ProfileSection(
          title: 'İş Geçmişi',
          child: career.history.isEmpty
              ? const Text('Henüz çalışma geçmişin yok.', style: TextStyle(fontSize: 11.5, color: Color(0xFF68788C)))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final h in career.history.reversed) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(h.active ? Icons.work_rounded : Icons.history_rounded, size: 16, color: h.active ? const Color(0xFF1C8F62) : const Color(0xFF68788C)),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${h.title} · ${h.employer}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _netDark)),
                                  Text(h.active ? 'Devam ediyor' : '${h.startDay}. gün – ${h.endDay}. gün', style: const TextStyle(fontSize: 10, color: Color(0xFF68788C))),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  static String _skillLabel(String key) {
    switch (key) {
      case 'iletisim':
        return 'İletişim';
      case 'lojistik':
        return 'Lojistik';
      case 'surus':
        return 'Sürüş';
      case 'satis':
        return 'Satış';
      case 'muhasebe':
        return 'Muhasebe';
      case 'tasarim':
        return 'Tasarım';
      case 'yonetim':
        return 'Yönetim';
      case 'yazilim':
        return 'Yazılım';
      default:
        return key;
    }
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.career,
    required this.isCurrent,
    required this.pending,
    required this.accepted,
    required this.onApply,
  });
  final JobDef job;
  final CareerState career;
  final bool isCurrent;
  final bool pending;
  final bool accepted;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final eligible = CareerRules.meets(job, career);
    return Container(
      key: Key('network_job_${job.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDCE6F2))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0xFFE1EEFA), borderRadius: BorderRadius.circular(11)),
                child: const Icon(Icons.business_center_rounded, color: _netBlue, size: 20),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(job.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _netDark)),
                    Text('${job.employer} · ${job.sector} · Sv.${job.level}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF68788C))),
                  ],
                ),
              ),
              Text(formatMoney(job.monthlySalaryKurus, whole: true), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF1C8F62))),
            ],
          ),
          const SizedBox(height: 6),
          Text(job.description, style: const TextStyle(fontSize: 10.5, color: Color(0xFF45566A), height: 1.35)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              _Tag('Günlük ${formatMoney(job.dailyWageKurus, whole: true)}'),
              _Tag('${job.dailyBlocks} zaman bloğu'),
              _Tag('${job.skillName} ≥ ${job.minSkill}'),
              _Tag('${job.minExperienceDays} gün deneyim'),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  isCurrent
                      ? 'Şu an bu işte çalışıyorsun'
                      : eligible
                          ? 'Şartları karşılıyorsun'
                          : CareerRules.rejectionReason(job, career),
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: isCurrent ? const Color(0xFF1C8F62) : (eligible ? const Color(0xFF1C8F62) : const Color(0xFFB26B00))),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: Key('network_apply_${job.id}'),
                onPressed: isCurrent || pending || accepted ? null : onApply,
                style: FilledButton.styleFrom(
                  backgroundColor: _netBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFD7E2EF),
                  disabledForegroundColor: const Color(0xFF68788C),
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: Text(
                  isCurrent ? 'Çalışıyorsun' : pending ? 'Başvuruldu' : accepted ? 'Teklif var' : 'Başvur',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: const Color(0xFFF0F4F8), borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: Color(0xFF45566A))),
    );
  }
}

class _NetStat extends StatelessWidget {
  const _NetStat({required this.label, required this.value, this.dark = true});
  final String label;
  final String value;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 9.5, color: dark ? Colors.white60 : const Color(0xFF68788C))),
        Text(value, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: dark ? Colors.white : _netDark), maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDCE6F2))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _netDark)),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}
