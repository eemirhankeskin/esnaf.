import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../banking/bank_app_screen.dart';
import '../banking/tarim_bank_app_screen.dart';
import '../chat/chat_screen.dart';
import '../company/company_screen.dart';
import '../contracts/contracts_screen.dart';
import '../life/life_screen.dart';
import '../market/market_screen.dart';
import '../modules/buildings_screen.dart';
import '../modules/companies_screen.dart';
import '../modules/employees_screen.dart';
import '../modules/management_screen.dart';
import '../../domain/entities/game_state.dart';
import '../../domain/entities/phone.dart';
import '../../domain/finance/mail_payment.dart';
import '../../domain/social/social_ops.dart';
import '../os/app_market_screen.dart';
import '../os/borsa_app_screen.dart';
import '../os/calendar_app_screen.dart';
import '../os/call_screen.dart';
import '../os/garage_app_screen.dart';
import '../os/harita_app_screen.dart';
import '../os/health_app_screen.dart';
import '../os/istanbulkart_app_screen.dart';
import '../os/kamera_app_screen.dart';
import '../os/mail_app_screen.dart';
import '../os/my_job_screen.dart';
import '../os/network_app_screen.dart';
import '../os/notes_app_screen.dart';
import '../modules/reports_screen.dart';
import '../os/notification_center.dart';
import '../os/notification_delivery.dart';
import '../os/os_app_registry.dart';
import '../os/os_banner.dart';
import '../os/os_home_screen.dart';
import '../os/os_router.dart';
import '../os/phone_app_frame.dart';
import '../os/phone_app_screen.dart';
import '../os/safari_app_screen.dart';
import '../os/settings_app_screen.dart';
import '../os/taksigo_app_screen.dart';
import '../os/tube_app_screen.dart';
import '../phone/edevlet_screen.dart';
import '../shared/soft_widgets.dart';

/// Yeni nesil telefon OS kabuğu: iOS tarzı ana ekran, sayfalar arası yatay kaydırma,
/// sabit dock, bildirim merkezi ve her biri tam ekran açılan uygulamalar.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  final ValueNotifier<int> _companyView = ValueNotifier(0);
  Timer? _clockTimer;
  late final NotificationDelivery _delivery = NotificationDelivery(
    onNotice: (notice) => _showBannerFor(notice.appId, notice.title, notice.body, chatNpcId: notice.chatNpcId),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    OsRouter.register(_openAppFromAnywhere);
    // Sürekli oyun saati: saniyede bir ilerler (boşta 1:1, eylemde 60×).
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      ref.read(gameSessionProvider.notifier).tickTime(const Duration(seconds: 1));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(ref.read(gameSessionProvider.notifier).flushClock());
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _delivery.cancel();
    OsRouter.unregister(_openAppFromAnywhere);
    _companyView.dispose();
    super.dispose();
  }

  /// Başka bir uygulamadan (örn. Sahibi.com "Mesaj at") uygulama değiştirme.
  /// Açık sayfaları kapatır, ana ekrana döner ve hedef uygulamayı açar.
  void _openAppFromAnywhere(String id, {String? chatNpcId}) {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    _openApp(id, chatNpcId: chatNpcId);
  }

  void _openApp(String id, {String? chatNpcId}) {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (id == 'bank') {
      id = 'bank_tarim';
    }
    final routedId = id;
    final initialNpc = chatNpcId;
    final transfer = OsRouter.takePendingTransfer(routedId);
    navigator.push(_OsAppRoute(
      builder: (_) => _LiveApp(builder: (s) => _buildApp(s, routedId, chatNpcId: initialNpc, transfer: transfer)),
    ));
  }

  void _openMail({int mode = 0}) {
    if (!mounted) return;
    Navigator.of(context).push(_OsAppRoute(builder: (_) => _LiveApp(builder: _mailApp)));
  }

  void _openTarget(String target) {
    switch (target) {
      case 'market':
        _openApp('market');
      case 'finance':
        _openApp('bank_tarim');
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
        _openReports();
      case 'saves':
        _openApp('settings');
      case 'companies':
        _push(const CompaniesScreen());
      case 'buildings':
        _push(const BuildingsScreen());
      case 'management':
        _push(const ManagementScreen());
      default:
        _openApp(target);
    }
  }

  void _push(Widget page) {
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  /// Raporlar Şirketim uygulamasının Modüller bölümünden açılır.
  void _openReports() {
    if (!mounted) return;
    Navigator.of(context).push(
      _OsAppRoute(
        builder: (_) => PhoneAppFrame(
          title: 'Raporlar',
          headerColor: const Color(0xFF5B5BD6),
          onOpenNotifications: _openNotifications,
          body: const ReportsScreen(embedded: true, hideHeader: true),
        ),
      ),
    );
  }

  void _openNotifications() {
    openNotificationCenter(
      context,
      session: widget.session,
      onOpenApp: (appId, {String? chatNpcId}) {
        if (chatNpcId != null) {
          _openApp('whatsapp', chatNpcId: chatNpcId);
        } else {
          _openTarget(appId);
        }
      },
    );
  }

  PhoneCall? _newIncomingCall(GameState before, GameState after) {
    for (final call in after.phone.calls) {
      if (call.outgoing || call.day != after.day) continue;
      if (before.phone.calls.any((c) => c.id == call.id)) continue;
      return call;
    }
    return null;
  }

  void _showIncomingCall(GameSession session, PhoneCall call) {
    final npc = session.content.npcsById[call.npcId];
    if (npc == null) return;
    showIncomingCallBanner(
      context,
      callerName: npc.name,
      roleLabel: '${npc.role} · ${SocialOps.categoryLabel(npc.category)}',
      onReject: () {},
      onAccept: () => _acceptIncomingCall(call, npc.name),
    );
  }

  Future<void> _acceptIncomingCall(PhoneCall call, String callerName) async {
    if (!mounted) return;
    // Cevapsız arama balonu planlandıysa artık gösterme.
    _delivery.dropWhere((n) => n.appId == 'phone' && n.title == callerName && n.body.contains('Cevapsız arama'));
    final result = await ref.read(gameSessionProvider.notifier).answerIncomingCall(call.id);
    if (!mounted) return;
    if (!result.ok) {
      showAppSnack(context, result.message, error: true);
      return;
    }
    final summary = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => CallScreen(npcId: call.npcId, incomingCallId: call.id)),
    );
    if (!mounted) return;
    if (summary != null) showAppSnack(context, summary, error: !summary.contains('görüşüldü'));
  }

  void _showBannerFor(String appId, String title, String body, {String? chatNpcId}) {
    if (!mounted) return;
    final app = osAppById(appId);
    showOsBanner(
      context,
      icon: app?.icon ?? Icons.notifications_rounded,
      foreground: app?.foreground ?? AppColors.primary,
      background: app?.background ?? AppColors.surfaceMuted,
      title: title,
      body: body,
      onTap: () {
        if (chatNpcId != null) {
          _openApp('whatsapp', chatNpcId: chatNpcId);
        } else {
          _openTarget(appId);
        }
      },
    );
  }

  /// Yeni banka bildirimi, inisiyatif mesajı veya mail geldiğinde, ana ekranda
  /// veya bir uygulama açıkken üstten kısa süreli bildirim balonu gösterir.
  /// Yeni güne geçildiğinde o gün oluşan tüm bildirimler hemen değil, 2 dakika
  /// içinde rastgele zamanlarda sırayla gelir.
  void _onSessionChanged(GameSession? previous, GameSession? next) {
    if (!mounted || previous == null || next == null) return;
    final sameRun = next.slotId == previous.slotId && next.state.seed == previous.state.seed;
    if (!sameRun) {
      _delivery.cancel();
      return;
    }
    if (next.state.day > previous.state.day) {
      final notices = collectNewDayNotices(before: previous.state, after: next.state, content: next.content);
      _delivery.scheduleAll(notices);
      final incoming = _newIncomingCall(previous.state, next.state);
      if (incoming != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showIncomingCall(next, incoming);
        });
      }
      return;
    }
    final prevNotifs = previous.state.phone.notifications;
    final nextNotifs = next.state.phone.notifications;
    if (nextNotifs.isNotEmpty && (prevNotifs.isEmpty || nextNotifs.first.id != prevNotifs.first.id)) {
      final n = nextNotifs.first;
      _showBannerFor(n.appId, n.title, n.body);
      return;
    }
    final prevMsgs = previous.state.social.messages;
    final nextMsgs = next.state.social.messages;
    if (nextMsgs.length > prevMsgs.length) {
      final m = nextMsgs.last;
      if (!m.fromPlayer && m.proactive && !m.read) {
        final npc = next.content.npcOrUniverse(m.npcId);
        if (npc != null) {
          _showBannerFor('whatsapp', npc.name, m.text, chatNpcId: m.npcId);
          return;
        }
      }
    }
    final prevInbox = previous.state.inbox;
    final nextInbox = next.state.inbox;
    if (nextInbox.isNotEmpty && (prevInbox.isEmpty || nextInbox.first.id != prevInbox.first.id)) {
      _showBannerFor('mail', nextInbox.first.title, nextInbox.first.body);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    ref.listen<AsyncValue<GameSession?>>(gameSessionProvider, (previous, next) {
      _onSessionChanged(previous?.valueOrNull, next.valueOrNull);
    });
    return Scaffold(
      backgroundColor: AppColors.bgTop,
      resizeToAvoidBottomInset: true,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: OsHomeScreen(
            session: session,
            onOpenApp: _openApp,
            onOpenNotifications: _openNotifications,
          ),
        ),
      ),
    );
  }

  Widget _mailApp(GameSession s) => PhoneAppFrame(
        title: 'Mail',
        headerColor: const Color(0xFF2F6FED),
        onOpenNotifications: _openNotifications,
        body: MailAppScreen(session: s, onOpenTarget: _openTarget),
      );

  Widget _buildApp(GameSession s, String id, {String? chatNpcId, PendingBankTransfer? transfer}) {
    switch (id) {
      case 'phone':
        return PhoneAppFrame(
          title: 'Telefon',
          headerColor: const Color(0xFF2BB24C),
          onOpenNotifications: _openNotifications,
          body: PhoneAppScreen(session: s),
        );
      case 'safari':
        return PhoneAppFrame(
          title: 'Safari',
          headerColor: const Color(0xFFF2F3F7),
          headerForeground: AppColors.text,
          onOpenNotifications: _openNotifications,
          body: SafariAppScreen(session: s, onOpenApp: _openApp),
        );
      case 'mail':
        return _mailApp(s);
      case 'settings':
        return PhoneAppFrame(
          title: 'Ayarlar',
          headerColor: const Color(0xFFF2F3F7),
          headerForeground: AppColors.text,
          onOpenNotifications: _openNotifications,
          body: SettingsAppScreen(session: s),
        );
      case 'whatsapp':
        return PhoneAppFrame(
          title: 'WhattApp',
          headerColor: const Color(0xFF128C4A),
          onOpenNotifications: _openNotifications,
          backgroundColor: const Color(0xFFF4F6F2),
          body: OsAppScope(
            appId: 'whatsapp',
            child: ChatScreen(session: s, initialNpcId: chatNpcId),
          ),
        );
      case 'classifieds':
        return PhoneAppFrame(
          title: 'Sahibi.com',
          headerColor: const Color(0xFFFFD84D),
          headerForeground: const Color(0xFF3A2C00),
          backgroundColor: const Color(0xFFFFF8E1),
          onOpenNotifications: _openNotifications,
          body: const ContractsScreen(embedded: true),
        );
      case 'bank_tarim':
      case 'bank_netpara':
      case 'bank_emek':
        final color = id == 'bank_tarim'
            ? tarimRed
            : id == 'bank_netpara'
                ? const Color(0xFF146EF5)
                : const Color(0xFF7A1F2B);
        return PhoneAppFrame(
          title: s.content.bankName(id),
          headerColor: color,
          onOpenNotifications: _openNotifications,
          body: id == 'bank_tarim'
              ? TarimBankAppScreen(session: s, initialTransfer: transfer)
              : BankAppScreen(session: s, bankId: id, initialTransfer: transfer),
        );
      case 'borsa':
        return PhoneAppFrame(
          title: 'Borsa',
          headerColor: const Color(0xFF23262F),
          onOpenNotifications: _openNotifications,
          body: BorsaAppScreen(session: s),
        );
      case 'tube':
        return PhoneAppFrame(
          title: 'Tube',
          headerColor: const Color(0xFF0D0D10),
          backgroundColor: const Color(0xFF0D0D10),
          onOpenNotifications: _openNotifications,
          body: TubeAppScreen(session: s),
        );
      case 'garage':
        return PhoneAppFrame(
          title: 'Garaj',
          headerColor: const Color(0xFF10151F),
          backgroundColor: const Color(0xFF10151F),
          onOpenNotifications: _openNotifications,
          body: GarageAppScreen(session: s),
        );
      case 'appmarket':
        return PhoneAppFrame(
          title: 'AppMarket',
          headerColor: const Color(0xFF6C4CF5),
          backgroundColor: const Color(0xFFF5F3FF),
          onOpenNotifications: _openNotifications,
          body: const AppMarketScreen(),
        );
      case 'saglik':
        return PhoneAppFrame(
          title: 'Sağlık',
          headerColor: const Color(0xFF120E16),
          backgroundColor: const Color(0xFF120E16),
          onOpenNotifications: _openNotifications,
          body: HealthAppScreen(session: s),
        );
      case 'network':
        return PhoneAppFrame(
          title: 'NetWork.',
          headerColor: const Color(0xFF0A66C2),
          backgroundColor: const Color(0xFFF2F5F9),
          onOpenNotifications: _openNotifications,
          body: NetworkAppScreen(session: s),
        );
      case 'isim':
        return PhoneAppFrame(
          title: 'İşim',
          headerColor: const Color(0xFF0F766E),
          backgroundColor: const Color(0xFFF1F8F6),
          onOpenNotifications: _openNotifications,
          body: MyJobScreen(session: s),
        );
      case 'harita':
        return PhoneAppFrame(
          title: 'Harita',
          headerColor: const Color(0xFF1C8F7A),
          backgroundColor: const Color(0xFFA9D6F5),
          onOpenNotifications: _openNotifications,
          body: HaritaAppScreen(session: s),
        );
      case 'istanbulkart':
        return PhoneAppFrame(
          title: 'İstanbulkart',
          headerColor: const Color(0xFFD32F2F),
          backgroundColor: const Color(0xFFF7F5F2),
          onOpenNotifications: _openNotifications,
          body: IstanbulkartAppScreen(session: s),
        );
      case 'taksigo':
        return PhoneAppFrame(
          title: 'TaksiGO',
          headerColor: const Color(0xFF14171C),
          backgroundColor: const Color(0xFFF3F5F8),
          onOpenNotifications: _openNotifications,
          body: TaksigoAppScreen(session: s),
        );
      case 'kamera':
        return PhoneAppFrame(
          title: 'Kamera',
          headerColor: const Color(0xFF0C0D10),
          backgroundColor: const Color(0xFF0C0D10),
          onOpenNotifications: _openNotifications,
          body: KameraAppScreen(session: s),
        );
      case 'takvim':
        return PhoneAppFrame(
          title: 'Takvim',
          headerColor: Colors.white,
          headerForeground: const Color(0xFFD93025),
          backgroundColor: const Color(0xFFF7F7FA),
          onOpenNotifications: _openNotifications,
          body: CalendarAppScreen(session: s, onOpenApp: _openApp),
        );
      case 'notlar':
        return PhoneAppFrame(
          title: 'Notlar',
          headerColor: const Color(0xFFFFF4CC),
          headerForeground: const Color(0xFF6B5200),
          backgroundColor: const Color(0xFFFBF7EA),
          onOpenNotifications: _openNotifications,
          body: NotesAppScreen(session: s),
        );
      case 'company':
        return PhoneAppFrame(
          title: 'Şirketim',
          headerColor: const Color(0xFF5B5BD6),
          onOpenNotifications: _openNotifications,
          body: CompanyScreen(
            session: s,
            onOpenInbox: () => _openMail(mode: 0),
            onOpenTarget: _openTarget,
            viewNotifier: _companyView,
          ),
        );
      case 'market':
        return PhoneAppFrame(
          title: 'Pazar',
          headerColor: const Color(0xFFD97A0B),
          onOpenNotifications: _openNotifications,
          body: MarketScreen(session: s),
        );
      case 'employees':
        return PhoneAppFrame(
          title: 'Çalışanlar',
          headerColor: const Color(0xFF8E44AD),
          onOpenNotifications: _openNotifications,
          body: const EmployeesScreen(embedded: true),
        );
      case 'life':
        return PhoneAppFrame(
          title: 'Yaşam',
          headerColor: const Color(0xFFD14D8E),
          onOpenNotifications: _openNotifications,
          body: LifeScreen(session: s),
        );
      case 'edevlet':
        return PhoneAppFrame(
          title: 'e-Devlet',
          headerColor: const Color(0xFF2B5F9E),
          onOpenNotifications: _openNotifications,
          body: EDevletScreen(session: s, onOpenApp: _openApp),
        );
      default:
        return PhoneAppFrame(
          title: 'Uygulama',
          headerColor: AppColors.primary,
          onOpenNotifications: _openNotifications,
          body: const Center(child: Text('Bu uygulama bulunamadı.', style: AppText.meta)),
        );
    }
  }
}

/// Açık uygulamanın oturum değişikliklerini canlı takip etmesini sağlar.
class _LiveApp extends ConsumerWidget {
  const _LiveApp({required this.builder});

  final Widget Function(GameSession session) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) {
      return const Scaffold(body: Center(child: Text('Oturum kapandı.', style: AppText.meta)));
    }
    return builder(session);
  }
}

/// iOS tarzı yumuşak ölçek + belirme geçişiyle açılan uygulama rotası.
class _OsAppRoute extends PageRouteBuilder<void> {
  _OsAppRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: const Duration(milliseconds: 260),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (context, _, _) => builder(context),
          transitionsBuilder: (context, animation, _, child) {
            final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
            return FadeTransition(
              opacity: curved,
              child: ScaleTransition(scale: Tween<double>(begin: 0.96, end: 1).animate(curved), child: child),
            );
          },
        );
}
