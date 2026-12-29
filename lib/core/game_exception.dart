/// Kullanıcıya gösterilebilir iş kuralı / doğrulama hatası.
class GameException implements Exception {
  const GameException(this.message);

  final String message;

  @override
  String toString() => message;
}
