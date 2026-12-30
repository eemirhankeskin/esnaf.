import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/game_clock.dart';
import '../../core/theme/app_theme.dart';

class _CalEvent {
  const _CalEvent({required this.title, this.subtitle, this.appId, this.icon = Icons.event_note_rounded, this.color = AppColors.primary});
  final String title;
  final String? subtitle;
  final String? appId;
  final IconData icon;
  final Color color;
}

/// iOS Takvim benzeri uygulama: ay ızgarası, olay noktaları ve günün etkinlik listesi.
/// Etkinlikler oyun durumundan deterministik olarak türetilir (ödeme günü, taksit, sözleşme, doğum günü, teslimat, not).
class CalendarAppScreen extends StatefulWidget {
  const CalendarAppScreen({super.key, required this.session, required this.onOpenApp});

  final GameSession session;
  final ValueChanged<String> onOpenApp;

  @override
  State<CalendarAppScreen> createState() => _CalendarAppScreenState();
}

class _CalendarAppScreenState extends State<CalendarAppScreen> {
  int _monthOffset = 0;
  DateTime? _selected;

  DateTime _today() => widget.session.clock.dateForUpcoming(widget.session.state.day);

  DateTime _visibleMonth() {
    final today = _today();
    return DateTime.utc(today.year, today.month + _monthOffset, 1);
  }

  DateTime _selectedDate() {
    final selected = _selected;
    if (selected != null) return selected;
    return _today();
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  List<_CalEvent> _eventsFor(DateTime date) {
    final session = widget.session;
    final s = session.state;
    final c = session.content;
    final clock = session.clock;
    final events = <_CalEvent>[];

    if (date.day == c.balance.payDay) {
      events.add(const _CalEvent(
        title: 'Maaş, kira ve fatura günü',
        subtitle: 'Ödeme günü',
        appId: 'bank_tarim',
        icon: Icons.payments_outlined,
        color: Color(0xFF0E8F7A),
      ));
    }
    for (final loan in s.finance.loans) {
      if (loan.nextDueDay > 0 && _sameDay(clock.dateForDayNumber(loan.nextDueDay), date)) {
        events.add(_CalEvent(
          title: '${c.bankName(loan.bankId)} kredi taksiti',
          subtitle: 'Kalan ${loan.remainingInstallments} taksit',
          appId: loan.bankId,
          icon: Icons.account_balance_outlined,
          color: const Color(0xFFE08A00),
        ));
      }
    }
    final lease = s.contracts.activeLease;
    if (lease != null) {
      if (lease.nextIncreaseDay > 0 && _sameDay(clock.dateForDayNumber(lease.nextIncreaseDay), date)) {
        events.add(_CalEvent(title: 'Kira artışı', subtitle: lease.propertyName, appId: 'classifieds', icon: Icons.trending_up_rounded, color: const Color(0xFFD64545)));
      }
      if (lease.endDay > 0 && _sameDay(clock.dateForDayNumber(lease.endDay), date)) {
        events.add(_CalEvent(title: 'Kira sözleşmesi yenileniyor', subtitle: lease.propertyName, appId: 'classifieds', icon: Icons.description_outlined, color: const Color(0xFFD64545)));
      }
      if (_sameDay(clock.dateForDayNumber(lease.startDay), date)) {
        events.add(_CalEvent(title: 'Kira sözleşmesi başlangıcı', subtitle: lease.propertyName, appId: 'classifieds', icon: Icons.description_outlined, color: const Color(0xFFD64545)));
      }
    }
    for (final order in s.orders) {
      if (order.arrivalDay > 0 && _sameDay(clock.dateForDayNumber(order.arrivalDay), date)) {
        events.add(_CalEvent(
          title: 'Teslimat: ${c.productName(order.productId)}',
          subtitle: '${order.quantity} adet · ${c.supplierName(order.supplierId)}',
          appId: 'market',
          icon: Icons.local_shipping_outlined,
          color: const Color(0xFFD97A0B),
        ));
      }
    }
    for (final def in c.npcs) {
      if (def.hasBirthday && date.month == def.birthdayMonth && date.day == def.birthdayDay) {
        events.add(_CalEvent(
          title: '${def.name} doğum günü',
          subtitle: def.role,
          appId: 'whatsapp',
          icon: Icons.cake_outlined,
          color: const Color(0xFFD14D8E),
        ));
      }
    }
    for (final note in s.phone.notes) {
      final noteDay = note.day;
      if (noteDay > 0 && _sameDay(clock.dateForDayNumber(noteDay), date)) {
        events.add(_CalEvent(
          title: 'Not: ${note.title}',
          subtitle: note.body.isEmpty ? 'Notlar uygulaması' : note.body,
          appId: 'notlar',
          icon: Icons.sticky_note_2_outlined,
          color: const Color(0xFF9A7400),
        ));
      }
    }
    return events;
  }

  void _changeMonth(int delta) {
    final nextMonth = DateTime.utc(_visibleMonth().year, _visibleMonth().month + delta, 1);
    setState(() {
      _monthOffset += delta;
      _selected = nextMonth;
    });
  }

  @override
  Widget build(BuildContext context) {
    final month = _visibleMonth();
    final today = _today();
    final selected = _selectedDate();
    final daysInMonth = DateTime.utc(month.year, month.month + 1, 0).day;
    final leading = month.weekday - 1;
    final rows = ((leading + daysInMonth + 6) ~/ 7);
    final selectedEvents = _eventsFor(selected);
    final clock = widget.session.clock;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 30),
      children: [
        Row(
          children: [
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                clock.monthLabel(month),
                style: AppText.cardTitle.copyWith(fontSize: 21),
              ),
            ),
            IconButton(
              key: const Key('cal_prev'),
              onPressed: () => _changeMonth(-1),
              icon: const Icon(Icons.chevron_left_rounded, color: Color(0xFFD93025)),
            ),
            IconButton(
              key: const Key('cal_next'),
              onPressed: () => _changeMonth(1),
              icon: const Icon(Icons.chevron_right_rounded, color: Color(0xFFD93025)),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            for (final w in const ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'])
              Expanded(
                child: Center(
                  child: Text(w, style: AppText.small.copyWith(color: w == 'Pzt' || w == 'Paz' ? const Color(0xFFD93025) : AppColors.textSecondary, fontWeight: FontWeight.w700)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: rows * 48.0,
          child: GridView.builder(
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: leading + daysInMonth,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisExtent: 46),
            itemBuilder: (context, index) {
              if (index < leading) return const SizedBox.shrink();
              final day = index - leading + 1;
              final date = DateTime.utc(month.year, month.month, day);
              final isToday = _sameDay(date, today);
              final isSelected = _sameDay(date, selected);
              final hasEvents = _eventsFor(date).isNotEmpty;
              return GestureDetector(
                key: Key('cal_day_$day'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _selected = date),
                child: Center(
                  child: Container(
                    width: 36,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFFD93025) : (isToday ? const Color(0xFFFFE7E5) : Colors.transparent),
                      shape: BoxShape.circle,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$day',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isToday || isSelected ? FontWeight.w800 : FontWeight.w600,
                            color: isSelected ? Colors.white : (isToday ? const Color(0xFFD93025) : AppColors.text),
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: hasEvents ? (isSelected ? Colors.white : const Color(0xFFD93025)) : Colors.transparent,
                            shape: BoxShape.circle,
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
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x14506B8F), blurRadius: 16, offset: Offset(0, 7))]),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${selected.day} ${GameClock.monthNames[selected.month - 1]} ${selected.year} · ${GameClock.weekdayNames[selected.weekday - 1]}',
                      style: AppText.bodyStrong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (selectedEvents.isNotEmpty)
                    Text('${selectedEvents.length} etkinlik', style: AppText.small.copyWith(color: const Color(0xFFD93025), fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 8),
              if (selectedEvents.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text('Bu gün için planlı etkinlik yok.', style: AppText.meta),
                )
              else
                for (final event in selectedEvents) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: event.appId == null ? null : () => widget.onOpenApp(event.appId!),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(color: event.color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
                            child: Icon(event.icon, size: 17, color: event.color),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(event.title, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                                if (event.subtitle != null) Text(event.subtitle!, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          if (event.appId != null) const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
                        ],
                      ),
                    ),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}
