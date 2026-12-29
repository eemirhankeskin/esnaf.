import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../shared/soft_widgets.dart';

Future<void> showRenameStoreSheet(BuildContext context, {required String storeId}) {
  return showSoftSheet<void>(context: context, builder: (_) => _RenameStoreSheet(storeId: storeId));
}

class _RenameStoreSheet extends ConsumerStatefulWidget {
  const _RenameStoreSheet({required this.storeId});

  final String storeId;

  @override
  ConsumerState<_RenameStoreSheet> createState() => _RenameStoreSheetState();
}

class _RenameStoreSheetState extends ConsumerState<_RenameStoreSheet> {
  late final TextEditingController _nameCtrl;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final store = ref.read(gameSessionProvider).valueOrNull?.state.store;
    _nameCtrl = TextEditingController(text: store?.name ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(gameSessionProvider.notifier).renameStore(widget.storeId, _nameCtrl.text);
    if (!mounted) return;
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SoftSheetBody(
      title: 'Dükkânın adı',
      subtitle: 'Bu ad ana panelde, Pazar ekranında ve kayıtlarında görünür. Her dükkânın kendi adı olabilir.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameCtrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            maxLength: 30,
            inputFormatters: [LengthLimitingTextInputFormatter(30)],
            onSubmitted: (_) => _save(),
            style: AppText.bodyStrong.copyWith(fontSize: 17),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.storefront_rounded, color: AppColors.textSecondary, size: 21),
              hintText: 'Örn: Yıldız Market',
              counterText: '',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 8),
          const Text('2–30 karakter. Türkçe karakterler ve boşluk kullanabilirsin.', style: AppText.small),
          const SizedBox(height: 16),
          SoftButton(
            label: 'Adı Kaydet',
            icon: Icons.check_rounded,
            busy: _busy,
            onPressed: _busy ? null : _save,
            expand: true,
          ),
        ],
      ),
    );
  }
}
