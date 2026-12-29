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
import '../modules/reports_screen.dart';
import '../modules/saves_screen.dart';
import '../shared/soft_widgets.dart';
import 'daily_report_sheet.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  // 0 Yaşam, 1 Şirket, 2 Pazar, 3 Finans, 4 Sohbet
  int _tab = 0;
  final ValueNotifier<int> _companyView = ValueNotifier(0); // 0 özet, 1 modüller
  final ValueNotifier<int> _chatMode = ValueNotifier(0); // 0 sohbet, 1 bildirimler

  @override
  void dispose() {
    _companyView.dispose();
    _chatMode.dispose();
    super.dispose();
  }

  void _goTab(int index) {
    if (_tab == index) return;
    setState(() => _tab = index);
  }

  void _openInbox() {
    _chatMode.value = 1;
    _goTab(4);
  }

  void _openTarget(String target) {
    switch (target) {
      case 'market':
        _goTab(2);
      case 'finance':
        _goTab(3);
      case 'inbox':
        _openInbox();
      case 'chat':
        _chatMode.value = 0;
        _goTab(4);
      case 'modules':
        _companyView.value = 1;
        _goTab(1);
      case 'companies':
        _push(const CompaniesScreen());
      case 'personnel':
        _push(const EmployeesScreen());
      case 'buildings':
        _push(const BuildingsScreen());
      case 'contracts':
        _push(const ContractsScreen());
      case 'management':
        _push(const ManagementScreen());
      case 'reports':
        _push(const ReportsScreen());
      case 'saves':
        _push(const SavesScreen());
    }
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _advance() async {
    if (widget.session.busy) return;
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
      _openInbox();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final unread = s.state.inbox.where((m) => !m.read).length + s.state.social.totalUnreadMessages;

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
                    index: _tab,
                    children: [
                      LifeScreen(session: s),
                      CompanyScreen(
                        session: s,
                        onOpenInbox: _openInbox,
                        onOpenTarget: _openTarget,
                        viewNotifier: _companyView,
                      ),
                      MarketScreen(session: s),
                      FinanceScreen(session: s),
                      ChatScreen(session: s, onOpenTarget: _openTarget, modeNotifier: _chatMode),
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
                          child: _SoftBottomNav(
                            index: _tab,
                            unreadCount: unread,
                            onChanged: _goTab,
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

class _NavSpec {
  const _NavSpec(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

const _navSpecs = [
  _NavSpec('Yaşam', Icons.favorite_border_rounded, Icons.favorite_rounded),
  _NavSpec('Şirket', Icons.apartment_outlined, Icons.apartment_rounded),
  _NavSpec('Pazar', Icons.storefront_outlined, Icons.storefront_rounded),
  _NavSpec('Finans', Icons.bar_chart_outlined, Icons.bar_chart_rounded),
  _NavSpec('Sohbet', Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded),
];

class _SoftBottomNav extends StatelessWidget {
  const _SoftBottomNav({required this.index, required this.onChanged, required this.unreadCount});

  final int index;
  final ValueChanged<int> onChanged;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [
          BoxShadow(color: Color(0x24506B8F), blurRadius: 30, offset: Offset(0, 12)),
          BoxShadow(color: Color(0x14FFFFFF), blurRadius: 2, offset: Offset(0, -1)),
        ],
      ),
      child: Row(
        children: List.generate(_navSpecs.length, (i) {
          final spec = _navSpecs[i];
          final selected = i == index;
          return Expanded(
            child: GestureDetector(
              key: Key('nav_$i'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(i),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    width: 42,
                    height: 34,
                    decoration: BoxDecoration(
                      color: selected ? AppColors.primarySoft : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Icon(selected ? spec.activeIcon : spec.icon, size: 22, color: selected ? AppColors.primary : AppColors.textSecondary),
                        if (i == 4 && unreadCount > 0)
                          Positioned(
                            right: 4,
                            top: 3,
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(99), border: Border.all(color: AppColors.surface, width: 1.5)),
                              child: Text(
                                unreadCount > 9 ? '9+' : '$unreadCount',
                                style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white, height: 1.0),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    spec.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? AppColors.primary : AppColors.textSecondary,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
