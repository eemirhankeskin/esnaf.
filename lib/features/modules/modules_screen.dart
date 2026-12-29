import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/theme/app_theme.dart';
import '../shared/goals.dart';
import '../shared/soft_widgets.dart';

class ModulesScreen extends StatefulWidget {
  const ModulesScreen({super.key, required this.session, required this.onOpen});

  final GameSession session;
  final ValueChanged<String> onOpen;

  @override
  State<ModulesScreen> createState() => _ModulesScreenState();
}

class _ModulesScreenState extends State<ModulesScreen> {
  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session.state;
    final goalsDone = completedGoalCount(widget.session);
    final modules = <_ModuleData>[
      _ModuleData(key: 'companies', title: 'Şirketlerim', subtitle: '1 şirket · 1 mağaza', icon: Icons.store_mall_directory_rounded),
      _ModuleData(key: 'personnel', title: 'Personel', subtitle: '${s.employees.length} çalışan', icon: Icons.groups_rounded),
      _ModuleData(key: 'buildings', title: 'Binalar', subtitle: s.store.name, icon: Icons.apartment_rounded),
      _ModuleData(key: 'management', title: 'Yönetim', subtitle: '$goalsDone / ${buildGoals(widget.session).length} hedef', icon: Icons.flag_rounded),
      _ModuleData(key: 'reports', title: 'Raporlar', subtitle: s.day == 0 ? 'Henüz rapor yok' : 'Haftalık · Aylık', icon: Icons.insert_chart_outlined_rounded),
      _ModuleData(key: 'saves', title: 'Kayıtlar', subtitle: '${widget.session.name} · ${widget.session.clock.upcomingShortDate(s.day)}', icon: Icons.folder_open_rounded),
      _ModuleData(
        key: 'contracts',
        title: 'Sözleşmeler',
        subtitle: s.store.owned ? 'Dükkân sahibi · kira yok' : 'Kira · satın alma · taşınma',
        icon: Icons.description_outlined,
      ),
    ];
    final q = _query.trim().toLowerCase();
    final visible = q.isEmpty
        ? modules
        : modules.where((m) => m.title.toLowerCase().contains(q) || m.subtitle.toLowerCase().contains(q)).toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 170),
      children: [
        PageHeader(
          title: 'Modüller',
          trailing: InitialsAvatar(name: s.company.name, size: 46),
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Ara: personel, bina, rapor…',
                  prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary, size: 20),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                const SoftCard(
                  child: SoftEmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Modül bulunamadı',
                    body: 'Arama terimini kısaltmayı deneyebilirsin.',
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: visible.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 132,
                  ),
                  itemBuilder: (context, index) {
                    final m = visible[index];
                    return _ModuleCard(data: m, onTap: () => widget.onOpen(m.key));
                  },
                ),
              const SizedBox(height: 18),
              SoftCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.lightbulb_outline_rounded, color: AppColors.primary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'İpucu: Günü ilerletmeden önce Pazar ekranında stoğunu ve fiyatlarını kontrol et. “Devam Et” her işlemden sonra oyunu otomatik kaydeder.',
                        style: AppText.small.copyWith(height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ModuleData {
  const _ModuleData({required this.key, required this.title, required this.subtitle, required this.icon});
  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.data, required this.onTap});

  final _ModuleData data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: AppColors.primarySoft.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(14)),
            child: Icon(data.icon, color: AppColors.primary, size: 20),
          ),
          const Spacer(),
          Text(data.title, style: AppText.cardTitle.copyWith(fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 3),
          Text(data.subtitle, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
