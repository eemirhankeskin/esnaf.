import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/content/json_content_repository.dart';
import '../../domain/content/content_models.dart';
import '../../domain/repositories/game_repositories.dart';
import 'game_session.dart';
import 'game_session_controller.dart';
import 'time_flow.dart';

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

/// Sürekli zaman akışı (boşta 1×, eylemde 60×) ve aktif eylem bilgisi.
final timeFlowProvider = StateProvider<TimeFlowState>((ref) => const TimeFlowState());
