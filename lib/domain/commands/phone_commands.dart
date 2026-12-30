import '../../core/game_exception.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/phone.dart';
import '../finance/ledger.dart';
import 'command_outcome.dart';

/// Telefon OS tercihleri ve Notlar uygulaması komutları.
abstract final class PhoneCommands {
  static CommandOutcome setWallpaper({
    required GameState base,
    required GameContent content,
    required String wallpaperId,
  }) {
    if (!phoneWallpaperIds.contains(wallpaperId)) throw const GameException('Duvar kâğıdı bulunamadı.');
    final state = nextRevisionState(base);
    state.phone.wallpaperId = wallpaperId;
    return CommandOutcome(state: state, journal: const [], message: 'Duvar kâğıdı değiştirildi.');
  }

  static CommandOutcome saveNote({
    required GameState base,
    required GameContent content,
    String? noteId,
    required String title,
    required String body,
  }) {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty && cleanBody.isEmpty) {
      throw const GameException('Boş not kaydedilemez; bir başlık veya metin yaz.');
    }
    if (cleanTitle.length > 80 || cleanBody.length > 2000) {
      throw const GameException('Not çok uzun (başlık en fazla 80, metin en fazla 2000 karakter).');
    }
    final state = nextRevisionState(base);
    final day = state.currentDayNumber;
    if (noteId == null) {
      final note = PhoneNote(
        id: state.allocateId('note'),
        title: cleanTitle.isEmpty ? 'Yeni Not' : cleanTitle,
        body: cleanBody,
        day: day,
        updatedDay: day,
      );
      state.phone.notes.add(note);
      LedgerMath.assertBalanced(state);
      return CommandOutcome(state: state, journal: const [], message: 'Not kaydedildi.');
    }
    final index = state.phone.notes.indexWhere((n) => n.id == noteId);
    if (index < 0) throw const GameException('Not bulunamadı.');
    final note = state.phone.notes[index];
    note.title = cleanTitle.isEmpty ? 'Yeni Not' : cleanTitle;
    note.body = cleanBody;
    note.updatedDay = day;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Not güncellendi.');
  }

  static CommandOutcome deleteNote({
    required GameState base,
    required GameContent content,
    required String noteId,
  }) {
    if (!base.phone.notes.any((n) => n.id == noteId)) throw const GameException('Not bulunamadı.');
    final state = nextRevisionState(base);
    state.phone.notes.removeWhere((n) => n.id == noteId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Not silindi.');
  }

  static CommandOutcome markNotificationRead({
    required GameState base,
    required GameContent content,
    required String notificationId,
  }) {
    final index = base.phone.notifications.indexWhere((n) => n.id == notificationId);
    if (index < 0 || base.phone.notifications[index].read) {
      return CommandOutcome(state: base.deepCopy(), journal: const [], message: '');
    }
    final state = nextRevisionState(base);
    state.phone.notifications[index].read = true;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: '');
  }

  static CommandOutcome markAllNotificationsRead({
    required GameState base,
    required GameContent content,
  }) {
    if (!base.phone.notifications.any((n) => !n.read)) {
      return CommandOutcome(state: base.deepCopy(), journal: const [], message: '');
    }
    final state = nextRevisionState(base);
    for (final n in state.phone.notifications) {
      n.read = true;
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Tüm bildirimler okundu.');
  }

  static CommandOutcome recordCall({
    required GameState base,
    required GameContent content,
    required String npcId,
    required int durationSeconds,
  }) {
    if (content.npcsById[npcId] == null) throw const GameException('Kişi bulunamadı.');
    final state = nextRevisionState(base);
    final seconds = durationSeconds < 1 ? 1 : durationSeconds;
    state.phone.calls.add(
      PhoneCall(
        id: state.allocateId('call'),
        npcId: npcId,
        day: state.currentDayNumber,
        durationSeconds: seconds,
      ),
    );
    if (state.phone.calls.length > 60) {
      state.phone.calls.removeRange(0, state.phone.calls.length - 60);
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Arama kaydedildi.');
  }

  /// Gelen aramayı yanıtlandı olarak işaretler; cevapsız bildirimi günceller.
  static CommandOutcome answerIncomingCall({
    required GameState base,
    required GameContent content,
    required String callId,
  }) {
    final idx = base.phone.calls.indexWhere((c) => c.id == callId);
    if (idx < 0) throw const GameException('Arama kaydı bulunamadı.');
    final call = base.phone.calls[idx];
    final npc = content.npcsById[call.npcId];
    final state = nextRevisionState(base);
    final updated = state.phone.calls.firstWhere((c) => c.id == callId);
    updated.missed = false;
    updated.durationSeconds = 0;
    if (npc != null) {
      for (final n in state.phone.notifications) {
        if (n.appId == 'phone' && n.title == npc.name && n.day == call.day && n.body.contains('Cevapsız arama')) {
          n.read = true;
          n.body = 'Gelen arama · cevaplandı.';
        }
      }
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Arama açıldı.');
  }

  /// Yanıtlanan gelen aramanın süresini kaydeder.
  static CommandOutcome finishIncomingCall({
    required GameState base,
    required GameContent content,
    required String callId,
    required int durationSeconds,
  }) {
    final idx = base.phone.calls.indexWhere((c) => c.id == callId);
    if (idx < 0) throw const GameException('Arama kaydı bulunamadı.');
    final state = nextRevisionState(base);
    final call = state.phone.calls[idx];
    call.missed = false;
    call.durationSeconds = durationSeconds < 1 ? 1 : durationSeconds;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Görüşme kaydedildi.');
  }

  static CommandOutcome addPhoto({
    required GameState base,
    required GameContent content,
    required String label,
    required String scene,
  }) {
    final state = nextRevisionState(base);
    final day = state.currentDayNumber;
    state.phone.photos.insert(
      0,
      PhonePhoto(
        id: state.allocateId('photo'),
        label: label.trim().isEmpty ? 'Fotoğraf' : label.trim(),
        scene: scene,
        day: day,
      ),
    );
    if (state.phone.photos.length > 60) {
      state.phone.photos.removeRange(60, state.phone.photos.length);
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Fotoğraf galeriye kaydedildi.');
  }

  static CommandOutcome removePhoto({
    required GameState base,
    required GameContent content,
    required String photoId,
  }) {
    if (!base.phone.photos.any((p) => p.id == photoId)) throw const GameException('Fotoğraf bulunamadı.');
    final state = nextRevisionState(base);
    state.phone.photos.removeWhere((p) => p.id == photoId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Fotoğraf silindi.');
  }

  static CommandOutcome togglePinNote({
    required GameState base,
    required GameContent content,
    required String noteId,
  }) {
    final index = base.phone.notes.indexWhere((n) => n.id == noteId);
    if (index < 0) throw const GameException('Not bulunamadı.');
    final state = nextRevisionState(base);
    final note = state.phone.notes[index];
    note.pinned = !note.pinned;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: note.pinned ? 'Not sabitlendi.' : 'Not sabitlemesi kaldırıldı.');
  }
}
