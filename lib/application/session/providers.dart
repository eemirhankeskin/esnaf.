import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/content/json_content_repository.dart';
import '../../domain/content/content_models.dart';
import '../../domain/repositories/game_repositories.dart';
import 'game_session.dart';
import 'game_session_controller.dart';

/// Bootstrap sırasında gerçek Hive deposuyla override edilir.
final gameRepositoryProvider = Provider<GameRepository>((ref) {
  throw StateError('gameRepositoryProvider bootstrap sırasında override edilmelidir.');
});

final contentRepositoryProvider = Provider<ContentRepository>((ref) => JsonContentRepository());

final gameContentProvider = FutureProvider<GameContent>((ref) {
  return ref.watch(contentRepositoryProvider).load();
});

final saveSlotsProvider = FutureProvider<List<SaveSlotSummary>>((ref) {
  return ref.watch(gameRepositoryProvider).listSlots();
});

final gameSessionProvider = AsyncNotifierProvider<GameSessionController, GameSession?>(GameSessionController.new);

/// Normal akış hız çarpanı (1× varsayılan; test/denge için hızlandırılabilir).
/// Eylemlerde bu çarpan 60× eylem hızıyla çarpılır.
final timeSpeedProvider = StateProvider<int>((ref) => 1);
