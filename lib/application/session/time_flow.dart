/// Zaman akışı: hiçbir şey yapılmazken 1:1 (1 gerçek saniye = 1 oyun saniyesi),
/// bir eylem (yolculuk, uyku, vardiya vb.) sırasında 60× (1 gerçek dakika =
/// 1 oyun saati). Saf veri; yalnızca geçen süreye göre hesap yapar.
class TimeFlowState {
  const TimeFlowState({
    this.speed = idleSpeed,
    this.actionLabel,
    this.remainingGameSeconds = 0,
  });

  const TimeFlowState.action({
    required this.actionLabel,
    required this.remainingGameSeconds,
    this.speed = actionSpeed,
  });

  static const int idleSpeed = 1;
  static const int actionSpeed = 60;

  final int speed;
  final String? actionLabel;
  final int remainingGameSeconds;

  bool get isAction => actionLabel != null;

  /// Kalan eylem süresi (oyun dakikası, yukarı yuvarlanır).
  int get remainingMinutes => (remainingGameSeconds + 59) ~/ 60;

  TimeFlowState copyWith({
    int? speed,
    String? actionLabel,
    int? remainingGameSeconds,
  }) =>
      TimeFlowState(
        speed: speed ?? this.speed,
        actionLabel: actionLabel ?? this.actionLabel,
        remainingGameSeconds: remainingGameSeconds ?? this.remainingGameSeconds,
      );
}

class TimeTickResult {
  const TimeTickResult({
    required this.flow,
    required this.gameSeconds,
    required this.finished,
  });

  final TimeFlowState flow;

  /// Bu adımda ilerleyen oyun saniyesi (hız çarpanı uygulanmış).
  final int gameSeconds;

  /// Bir eylem bu adımda tamamlandıysa true.
  final bool finished;
}

abstract final class TimeFlowMath {
  static TimeTickResult advance(TimeFlowState flow, Duration realElapsed) {
    if (realElapsed <= Duration.zero) {
      return TimeTickResult(flow: flow, gameSeconds: 0, finished: false);
    }
    final speed = flow.isAction ? flow.speed : TimeFlowState.idleSpeed;
    final gameSeconds = realElapsed.inMilliseconds * speed ~/ 1000;
    if (!flow.isAction) {
      return TimeTickResult(flow: flow, gameSeconds: gameSeconds, finished: false);
    }
    final remaining = flow.remainingGameSeconds - gameSeconds;
    if (remaining <= 0) {
      return TimeTickResult(
        flow: const TimeFlowState(),
        gameSeconds: gameSeconds,
        finished: true,
      );
    }
    return TimeTickResult(
      flow: flow.copyWith(remainingGameSeconds: remaining),
      gameSeconds: gameSeconds,
      finished: false,
    );
  }
}
