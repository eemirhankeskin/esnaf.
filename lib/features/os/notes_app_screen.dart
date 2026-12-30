import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/phone.dart';
import '../shared/soft_widgets.dart';

/// iOS Notlar benzeri uygulama: not listesi, yeni not, düzenleme, sabitleme ve silme.
class NotesAppScreen extends ConsumerWidget {
  const NotesAppScreen({super.key, required this.session});

  final GameSession session;

  Future<void> _openEditor(BuildContext context, {PhoneNote? note}) {
    return showSoftSheet<void>(context: context, builder: (_) => _NoteEditorSheet(note: note));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = [...session.state.phone.notes]..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        final aDay = a.updatedDay > 0 ? a.updatedDay : a.day;
        final bDay = b.updatedDay > 0 ? b.updatedDay : b.day;
        return bDay.compareTo(aDay);
      });
    final clock = session.clock;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(
          children: [
            Expanded(child: Text('${notes.length} not', style: AppText.meta)),
            SoftButton(
              key: const Key('new_note_button'),
              label: 'Yeni Not',
              icon: Icons.edit_note_rounded,
              dense: true,
              onPressed: () => _openEditor(context),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (notes.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(20)),
            child: const Column(
              children: [
                Icon(Icons.sticky_note_2_outlined, size: 40, color: AppColors.textMuted),
                SizedBox(height: 10),
                Text('Henüz not yok', style: AppText.cardTitle),
                SizedBox(height: 5),
                Text('Alışveriş listesi, hatırlatma veya fikirlerini buraya yazabilirsin.', style: AppText.meta, textAlign: TextAlign.center),
              ],
            ),
          )
        else
          for (final note in notes) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [BoxShadow(color: Color(0x14506B8F), blurRadius: 14, offset: Offset(0, 6))],
              ),
              child: InkWell(
                key: Key('note_item_${note.id}'),
                borderRadius: BorderRadius.circular(16),
                onTap: () => _openEditor(context, note: note),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (note.pinned) const Padding(padding: EdgeInsets.only(right: 5), child: Icon(Icons.push_pin_rounded, size: 14, color: Color(0xFF9A7400))),
                                Expanded(
                                  child: Text(note.title, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                                ),
                              ],
                            ),
                            if (note.body.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(note.body, style: AppText.small.copyWith(height: 1.35), maxLines: 2, overflow: TextOverflow.ellipsis),
                            ],
                            const SizedBox(height: 5),
                            Text(
                              '${clock.shortDateForDayNumber((note.updatedDay > 0 ? note.updatedDay : note.day).clamp(1, 99999))} · ${note.body.isEmpty ? 'Boş not' : '${note.body.length} karakter'}',
                              style: AppText.small.copyWith(color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: Key('pin_note_${note.id}'),
                        tooltip: note.pinned ? 'Sabitlemeyi kaldır' : 'Sabitle',
                        onPressed: () => ref.read(gameSessionProvider.notifier).togglePinNote(note.id),
                        icon: Icon(note.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined, size: 19, color: note.pinned ? const Color(0xFF9A7400) : AppColors.textMuted),
                      ),
                      IconButton(
                        key: Key('delete_note_${note.id}'),
                        tooltip: 'Sil',
                        onPressed: () async {
                          final ok = await showConfirmDialog(
                            context,
                            title: 'Not silinsin mi?',
                            body: '"${note.title}" kalıcı olarak silinecek.',
                            confirmLabel: 'Sil',
                            danger: true,
                          );
                          if (ok) {
                            await ref.read(gameSessionProvider.notifier).deleteNote(note.id);
                          }
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 19, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
      ],
    );
  }
}

class _NoteEditorSheet extends ConsumerStatefulWidget {
  const _NoteEditorSheet({this.note});

  final PhoneNote? note;

  @override
  ConsumerState<_NoteEditorSheet> createState() => _NoteEditorSheetState();
}

class _NoteEditorSheetState extends ConsumerState<_NoteEditorSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.note?.title ?? '');
    _bodyCtrl = TextEditingController(text: widget.note?.body ?? '');
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).saveNote(
          noteId: widget.note?.id,
          title: _titleCtrl.text,
          body: _bodyCtrl.text,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.ok) {
      showAppSnack(context, result.message);
      Navigator.of(context).pop();
    } else {
      await showMessageDialog(context, title: 'Not kaydedilemedi', body: result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.note != null;
    return SoftSheetBody(
      title: editing ? 'Notu Düzenle' : 'Yeni Not',
      subtitle: editing ? 'Değişiklikler kayda işlenir.' : 'Başlık veya metinden birini yazman yeterli.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('note_title_field'),
            controller: _titleCtrl,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(hintText: 'Başlık'),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('note_body_field'),
            controller: _bodyCtrl,
            maxLines: 6,
            decoration: const InputDecoration(hintText: 'Notunu yaz…', alignLabelWithHint: true),
          ),
          const SizedBox(height: 14),
          SoftButton(
            key: const Key('note_save_button'),
            label: editing ? 'Notu Güncelle' : 'Notu Kaydet',
            icon: Icons.check_rounded,
            busy: _busy,
            onPressed: _busy ? null : _save,
            expand: true,
          ),
          const SizedBox(height: 6),
          SoftButton(
            label: 'Vazgeç',
            variant: SoftButtonVariant.ghost,
            dense: true,
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            expand: true,
          ),
        ],
      ),
    );
  }
}
