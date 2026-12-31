import 'package:flutter/material.dart';

import '../../domain/commands/map_commands.dart';
import '../../domain/content/content_models.dart';
import '../../domain/entities/game_state.dart';

/// İstanbulkart ve TaksiGO uygulamalarında seçilebilen hedef.
class TravelDestination {
  const TravelDestination({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.lat,
    required this.lon,
    required this.icon,
  });

  final String id;
  final String name;
  final String subtitle;
  final double lat;
  final double lon;
  final IconData icon;
}

/// Oyuncunun gidebileceği popüler hedefler: mağaza, iş yeri, oyun içi
/// konumlar ve Kadıköy'ün bilinen noktaları.
List<TravelDestination> travelDestinations(GameState state, GameContent content) {
  final list = <TravelDestination>[
    TravelDestination(
      id: 'store',
      name: state.store.name,
      subtitle: 'Mağazam',
      lat: MapCommands.storeLat,
      lon: MapCommands.storeLon,
      icon: Icons.storefront_rounded,
    ),
  ];
  final jobId = state.career.employedJobId;
  final job = jobId == null ? null : content.jobsById[jobId];
  if (job != null) {
    list.add(TravelDestination(
      id: 'workplace_${job.id}',
      name: job.workplaceName,
      subtitle: 'İş yerim · ${job.title}',
      lat: job.workplaceLat,
      lon: job.workplaceLon,
      icon: Icons.work_rounded,
    ));
  }
  for (final loc in content.locations) {
    list.add(TravelDestination(
      id: loc.id,
      name: loc.name,
      subtitle: 'Kadıköy',
      lat: loc.lat,
      lon: loc.lon,
      icon: Icons.place_rounded,
    ));
  }
  list.addAll(const [
    TravelDestination(
      id: 'poi_kadikoy_iskele',
      name: 'Kadıköy İskelesi',
      subtitle: 'Vapur iskelesi',
      lat: 40.9903,
      lon: 29.0225,
      icon: Icons.directions_ferry_rounded,
    ),
    TravelDestination(
      id: 'poi_moda_sahili',
      name: 'Moda Sahili',
      subtitle: 'Sahil yürüyüşü',
      lat: 40.9810,
      lon: 29.0250,
      icon: Icons.park_rounded,
    ),
    TravelDestination(
      id: 'poi_caddebostan_sahili',
      name: 'Caddebostan Sahili',
      subtitle: 'Sahil parkı',
      lat: 40.9660,
      lon: 29.0640,
      icon: Icons.beach_access_rounded,
    ),
    TravelDestination(
      id: 'poi_bostanci_sahili',
      name: 'Bostancı Sahili',
      subtitle: 'Sahil ve marina',
      lat: 40.9520,
      lon: 29.0950,
      icon: Icons.sailing_rounded,
    ),
    TravelDestination(
      id: 'poi_kozyatagi',
      name: 'Kozyatağı',
      subtitle: 'İş ve alışveriş merkezi',
      lat: 40.9750,
      lon: 29.0980,
      icon: Icons.business_center_rounded,
    ),
  ]);
  return list;
}
