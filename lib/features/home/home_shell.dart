import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../chat/chat_screen.dart';
import '../company/company_screen.dart';
import '../contracts/contracts_screen.dart';
import '../finance/finance_screen.dart';
import '../life/life_screen.dart';
import '../market/market_screen.dart';
import '../modules/buildings_screen.dart';
import '../modules/companies_screen.dart';
import '../modules/employees_screen.dart';
import '../modules/management_screen.dart';
import '../modules/saves_screen.dart';
import '../phone/app_registry.dart';
import '../phone/edevlet_screen.dart';
import '../phone/mail_screen.dart';
import '../phone/phone_dock.dart';
import '../phone/phone_home_screen.dart';
import '../shared/soft_widgets.dart';
import 'daily_report_sheet.dart';

/// Telefon kabuğu: ana ekran + uygulamalar + alt dock.
/// Uygulama adları/ikonları [phoneApps] kaydından gelir; ekran mantığı buradan bağımsızdır.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  /// null = telefon ana ekranı; aksi halde açık uygulamanın kimliği.
  String? _appId;
  final ValueNotifier<int> _companyView = ValueNotifier(0); // 0 özet, 1 modüller
  final ValueNotifier<int> _mailMode = ValueNotifier(0); // 0 bildirimler, 1 raporlar

  /// IndexedStack içindeki uygulama sırası (0 = telefon ana ekranı).
  static const _indexedAppIds = [
    'whatsapp',
    'mail',
    'bank',
    'company',
    'market',
    'employees',
    'classifieds',
    'edevlet',
    'life',
    'settings',
  ];

  @override
  void dispose() {
    _companyView.dispose();
    _mailMode.dispose();
    super.dispose();
  }

  void _openApp(String id) {
    if (_appId == id) return;
    setState(() => _appId = id);
  }

  void _goHome() {
    if (_appId == null) return;
    setState(() => _appId = null);
  }

  void _openMail({int mode = 0}) {
    _mailMode.value = mode;
    _openApp('mail');
  }

  void _openTarget(String target) {
    switch (target) {
      case 'market':
        _openApp('market');
      case 'finance':
        _openApp('bank');
      case 'inbox':
        _openMail(mode: 0);
      case 'chat':
        _openApp('whatsapp');
      case 'life':
        _openApp('life');
      case 'modules':
        _companyView.value = 1;
        _openApp('company');
      case 'contracts':
        _openApp('classifieds');
      case 'personnel':
        _openApp('employees');
      case 'reports':
        _openMail(mode: 1);
      case 'saves':
        _openApp('settings');
      case 'companies':
        _push(const CompaniesScreen());
      case 'buildings':
        _push(const BuildingsScreen());
      case 'management':
        _push(const ManagementScreen());
    }
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _advance() async {
    if (widget.session.busy) return;
    if (widget.session.state.finance.bankrupt) {
      showAppSnack(context, 'İşletme iflas etti. Ayarlar’dan yeni bir oyun başlatabilirsin.', error: true);
      return;
    }
    final result = await ref.read(gameSessionProvider.notifier).advanceDay();
    if (!mounted) return;
    if (!result.ok) {
      showAppSnack(context, result.message, error: true);
      return;
    }
    final updated = ref.read(gameSessionProvider).valueOrNull;
    final report = updated?.state.lastReport;
    if (updated == null || report == null) return;
    final goInbox = await showDailyReportSheet(context, session: updated, report: report);
    if (goInbox == true && mounted) {
      _openMail(mode: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final inboxUnread = s.state.inbox.where((m) => !m.read).length;
    final socialUnread = s.state.social.totalUnreadMessages;
    final bankAlerts = s.state.finance.loans.where((l) => l.wasLate || l.nextDueDay <= s.state.day + 1).length;
    final badges = <String, int>{
      'mail': inboxUnread,
      'whatsapp': socialUnread,
      'bank': bankAlerts,
    };
    final rawIndex = _appId == null ? -1 : _indexedAppIds.indexOf(_appId!);
    final stackIndex = _appId == null || rawIndex < 0 ? 0 : rawIndex + 1;

    return Scaffold(
      backgroundColor: AppColors.bgTop,
      resizeToAvoidBottomInset: true,
      body: SoftGradient(
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: IndexedStack(
                    index: stackIndex,
                    children: [
                      PhoneHomeScreen(session: s, onOpenApp: _openApp, badges: badges),
                      ChatScreen(session: s),
                      MailScreen(session: s, onOpenTarget: _openTarget, modeNotifier: _mailMode),
                      FinanceScreen(session: s),
                      CompanyScreen(
                        session: s,
                        onOpenInbox: () => _openMail(mode: 0),
                        onOpenTarget: _openTarget,
                        viewNotifier: _companyView,
                      ),
                      MarketScreen(session: s),
                      const EmployeesScreen(embedded: true),
                      const ContractsScreen(embedded: true),
                      EDevletScreen(session: s, onOpenApp: _openApp),
                      LifeScreen(session: s),
                      const SavesScreen(embedded: true),
                    ],
                  ),
                ),
              ),
              if (!keyboardOpen)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 20, left: 20),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                boxShadow: [
                                  BoxShadow(color: AppColors.primary.withValues(alpha: s.busy ? 0.12 : 0.32), blurRadius: 24, offset: const Offset(0, 10)),
                                ],
                              ),
                              child: SoftButton(
                                key: const Key('advance_day_button'),
                                label: 'Devam Et',
                                icon: Icons.play_arrow_rounded,
                                busy: s.busy,
                                onPressed: s.busy ? null : _advance,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: PhoneDock(
                            activeAppId: _appId,
                            onOpenApp: _openApp,
                            onHome: _goHome,
                            badges: badges,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
