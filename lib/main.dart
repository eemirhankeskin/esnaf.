import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import 'app/app.dart';
import 'application/session/providers.dart';
import 'data/save/hive_game_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFFE3E9F5),
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  await Hive.initFlutter();
  final repository = HiveGameRepository();
  await repository.open();
  runApp(
    ProviderScope(
      overrides: [gameRepositoryProvider.overrideWithValue(repository)],
      child: const IsletmeApp(),
    ),
  );
}
