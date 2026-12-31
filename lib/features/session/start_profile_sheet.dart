import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../shared/soft_widgets.dart';

/// Yeni oyun başlarken oyuncudan alınan ve sonradan değiştirilemeyen kimlik.
class StartProfile {
  const StartProfile({required this.firstName, required this.lastName, required this.birthDate});

  final String firstName;
  final String lastName;
  final DateTime birthDate;

  String get fullName => '$firstName $lastName';

  String get birthDateIso {
    final y = birthDate.year.toString().padLeft(4, '0');
    final m = birthDate.month.toString().padLeft(2, '0');
    final d = birthDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

/// "GG.AA.YYYY" veya "GG/AA/YYYY" biçimindeki doğum tarihini ayrıştırır.
DateTime? parseBirthDateInput(String raw) {
  final match = RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})$').firstMatch(raw.trim());
  if (match == null) return null;
  final d = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  final y = int.parse(match.group(3)!);
  final date = DateTime.utc(y, m, d);
  if (date.year != y || date.month != m || date.day != d) return null;
  return date;
}

/// Doğum tarihinden [onDate] itibarıyla yaş (tam yıl).
int ageOnDate(DateTime birthDate, DateTime onDate) {
  var age = onDate.year - birthDate.year;
  if (onDate.month < birthDate.month || (onDate.month == birthDate.month && onDate.day < birthDate.day)) age--;
  return age;
}

Future<StartProfile?> showStartProfileSheet({
  required BuildContext context,
  required DateTime gameStartDate,
}) {
  return showSoftSheet<StartProfile>(
    context: context,
    builder: (_) => _StartProfileForm(gameStartDate: gameStartDate),
  );
}

class _StartProfileForm extends StatefulWidget {
  const _StartProfileForm({required this.gameStartDate});
  final DateTime gameStartDate;

  @override
  State<_StartProfileForm> createState() => _StartProfileFormState();
}

class _StartProfileFormState extends State<_StartProfileForm> {
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _birthDate = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _birthDate.dispose();
    super.dispose();
  }

  void _submit() {
    final fn = _firstName.text.trim();
    final ln = _lastName.text.trim();
    if (fn.length < 2) {
      setState(() => _error = 'Lütfen adını gir (en az 2 harf).');
      return;
    }
    if (ln.length < 2) {
      setState(() => _error = 'Lütfen soyadını gir (en az 2 harf).');
      return;
    }
    final birth = parseBirthDateInput(_birthDate.text);
    if (birth == null) {
      setState(() => _error = 'Doğum tarihini GG.AA.YYYY biçiminde gir (ör. 15.03.1992).');
      return;
    }
    final age = ageOnDate(birth, widget.gameStartDate);
    if (age < 18) {
      setState(() => _error = 'Oyuna başlamak için en az 18 yaşında olmalısın.');
      return;
    }
    if (age > 100) {
      setState(() => _error = 'Geçerli bir doğum tarihi gir.');
      return;
    }
    setState(() => _error = null);
    Navigator.of(context).pop(StartProfile(firstName: fn, lastName: ln, birthDate: birth));
  }

  InputDecoration _decoration(String label, String hint) => InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: AppColors.surfaceMuted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.primary, width: 1.4)),
      );

  @override
  Widget build(BuildContext context) {
    return SoftSheetBody(
      title: 'Sen kimsin?',
      subtitle: 'Adın, soyadın ve doğum tarihin oyuna başlarken bir kez alınır; sonradan değiştirilemez.',
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('start_first_name'),
              controller: _firstName,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              maxLength: 30,
              decoration: _decoration('Ad', 'ör. Deniz').copyWith(counterText: ''),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('start_last_name'),
              controller: _lastName,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              maxLength: 30,
              decoration: _decoration('Soyad', 'ör. Yılmaz').copyWith(counterText: ''),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('start_birth_date'),
              controller: _birthDate,
              keyboardType: TextInputType.datetime,
              textInputAction: TextInputAction.done,
              maxLength: 10,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9./-]')),
                LengthLimitingTextInputFormatter(10),
              ],
              onSubmitted: (_) => _submit(),
              decoration: _decoration('Doğum tarihi', 'GG.AA.YYYY').copyWith(counterText: ''),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Bu bilgiler oyun boyunca sabit kalır.',
                    style: AppText.small.copyWith(color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  _error!,
                  key: const Key('start_profile_error'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.danger, height: 1.35),
                ),
              ),
            ],
            const SizedBox(height: 16),
            SoftButton(
              key: const Key('start_submit'),
              label: 'Oyunu Başlat',
              icon: Icons.arrow_forward_rounded,
              onPressed: _submit,
              expand: true,
            ),
          ],
        ),
      ),
    );
  }
}
