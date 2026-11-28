import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/arabic.dart';
import '../../content/journal.dart';
import '../../core/platform_services.dart';
import '../../core/vault.dart';
import '../../theme/theme.dart';
import '../../ui/components.dart';
import '../companion/companion_store.dart';
import 'journal_store.dart';

/*
  «مذكّرتي» — نظير JournalPage في frontend/src/features/companion/JournalPage.tsx، بالنصوص نفسها.
  مشفّرة على الجهاز ولا تصل لأي خادم. الشاشة محمية من اللقطات (أندرويد) ومغطّاة عند ترك التطبيق (iOS).
  للتدوين والخواطر فقط: كتابات بعنوان اختياري، مرتّبة بالشهر، مع بحث. لا مقاييس ولا رسوم.
*/

const _weekdays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

/// «الأربعاء ١٤» — كـ shortDayLabel في الويب.
String shortDayLabel(String day) {
  final p = day.split('-').map(int.parse).toList();
  final d = DateTime(p[0], p[1], p[2]);
  return '${_weekdays[d.weekday - 1]} ${arNum(d.day)}';
}

class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key});

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> with WidgetsBindingObserver {
  late final _privacy = ref.read(privacyPlatformProvider);
  bool covered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _privacy.setSecure(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _privacy.setSecure(false);
    super.dispose();
  }

  // iOS لا يمنع اللقطات، فنغطّي المذكّرة قبل أن يلتقط النظام صورة المهام الأخيرة
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => setState(() => covered = s != AppLifecycleState.resumed);

  @override
  Widget build(BuildContext context) {
    final j = ref.watch(journalProvider);
    final notifier = ref.read(journalProvider.notifier);
    final t = context.t;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (j.unlocked)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: OutlinedButton(onPressed: notifier.lock, child: const Text('🔒 قفل')),
            ),
        ],
      ),
      body: Stack(
        children: [
          Listener(
            onPointerDown: (_) => notifier.touch(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              children: [
                const PageHeader(
                  title: 'مذكّرتي',
                  subtitle: 'خواطرك وكتاباتك في مكان واحد. مشفّرة على جهازك فقط — لا نراها نحن ولا أحد غيرك.',
                ),
                if (j.unlocked) _JournalBody(data: j.data!) else const _LockScreen(),
              ],
            ),
          ),
          if (covered) Positioned.fill(child: ColoredBox(color: t.bg)),
        ],
      ),
    );
  }
}

class _LockScreen extends ConsumerStatefulWidget {
  const _LockScreen();

  @override
  ConsumerState<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<_LockScreen> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // كالويب: إن فُعّلت البصمة تُطلب فور فتح المذكّرة
    if (ref.read(journalProvider).hasBio) WidgetsBinding.instance.addPostFrameCallback((_) => _run(ref.read(journalProvider.notifier).unlockBio));
  }

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } on WrongPinError {
      if (mounted) setState(() => error = 'الرمز غير صحيح.');
    } catch (e) {
      if (mounted) setState(() => error = e is StateError ? e.message : 'تعذّر الفتح.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _submit(bool exists) {
    final notifier = ref.read(journalProvider.notifier);
    if (!exists) {
      if (_pin.text.length < 4) return setState(() => error = 'الرمز ٤ خانات على الأقل.');
      if (_pin.text != _confirm.text) return setState(() => error = 'الرمزان غير متطابقين.');
      _run(() => notifier.create(_pin.text));
    } else {
      _run(() => notifier.unlockPin(_pin.text));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final j = ref.watch(journalProvider);
    final exists = j.exists;
    return SanadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ExcludeSemantics(
              child: Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: t.sky, shape: BoxShape.circle),
                child: const Text('🔐', style: TextStyle(fontSize: 24)),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(exists ? 'افتح مذكّرتك' : 'أنشئ مذكّرتك الخاصة', textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            exists
                ? 'أدخل رمزك، أو استخدم بصمتك إن فعّلتها.'
                : 'اختر رمزاً من ٤ أرقام أو أكثر. تُشفَّر المذكّرة به على جهازك. لا يمكن استرجاعها إن نسيته — هذا ثمن ألا يملك مفتاحها أحد غيرك.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 2, color: t.muted),
          ),
          const SizedBox(height: 20),
          _PinField(key: const ValueKey('pin'), label: 'الرمز', controller: _pin, onSubmitted: exists ? (_) => _submit(exists) : null),
          if (!exists) ...[
            const SizedBox(height: 12),
            _PinField(key: const ValueKey('pin2'), label: 'أعد كتابة الرمز', controller: _confirm, onSubmitted: (_) => _submit(exists)),
          ],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(liveRegion: true, child: Text(error!, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.danger))),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy ? null : () => _submit(exists),
            child: busy
                ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, color: t.primaryContrast))
                : Text(exists ? 'فتح' : 'إنشاء المذكّرة'),
          ),
          if (exists && j.hasBio) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: busy ? null : () => _run(ref.read(journalProvider.notifier).unlockBio), child: const Text('فتح بالبصمة / الوجه')),
          ],
        ],
      ),
    );
  }
}

class _PinField extends StatelessWidget {
  const _PinField({super.key, required this.label, required this.controller, this.onSubmitted});
  final String label;
  final TextEditingController controller;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(letterSpacing: 8, fontSize: 18),
            onSubmitted: onSubmitted,
            decoration: _inputDecoration(context),
          ),
        ],
      );
}

InputDecoration _inputDecoration(BuildContext context, {String? hint}) {
  final t = context.t;
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: t.muted),
    filled: true,
    fillColor: t.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.xl), borderSide: BorderSide(color: t.border)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.xl), borderSide: BorderSide(color: t.focus, width: 2)),
  );
}

const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

/// «الخميس ١٥ أكتوبر» بالتوقيت المحلي.
String entryDateLabel(String iso) {
  final d = DateTime.parse(iso).toLocal();
  return '${_weekdays[d.weekday - 1]} ${arNum(d.day)} ${_months[d.month - 1]}';
}

/// «أكتوبر ٢٠٢٦» — عنوان مجموعة الشهر.
String _monthLabel(DateTime d) => '${_months[d.month - 1]} ${arNum(d.year)}';

/// القائمة أو صفحة الكتابة، داخل المذكّرة نفسها (فيشملها القفل التلقائي والتغطية).
class _JournalBody extends ConsumerStatefulWidget {
  const _JournalBody({required this.data});
  final JournalData data;

  @override
  ConsumerState<_JournalBody> createState() => _JournalBodyState();
}

class _JournalBodyState extends ConsumerState<_JournalBody> {
  /// null: القائمة. وإلا: صفحة الكتابة (خاطرة جديدة إن كان المعرّف فارغاً).
  ({JournalEntry? entry})? editing;
  String query = '';

  @override
  Widget build(BuildContext context) {
    if (editing != null) {
      return _EntryEditor(key: ValueKey(editing!.entry?.id ?? 'new'), entry: editing!.entry, onDone: () => setState(() => editing = null));
    }
    final t = context.t;
    final sorted = [...widget.data.entries]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final q = query.trim();
    final shown = q.isEmpty ? sorted : [for (final e in sorted) if ('${e.title ?? ''} ${e.text}'.contains(q)) e];
    final groups = <String, List<JournalEntry>>{};
    for (final e in shown) {
      (groups[_monthLabel(DateTime.parse(e.createdAt).toLocal())] ??= []).add(e);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const ValueKey('new-entry'),
          onPressed: () => setState(() => editing = (entry: null)),
          icon: const Icon(Icons.edit_rounded, size: 20),
          label: const Text('اكتب خاطرة جديدة'),
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
        ),
        if (sorted.length > 3) ...[
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('entry-search'),
            onChanged: (v) => setState(() => query = v),
            decoration: _inputDecoration(context, hint: 'ابحث في كتاباتك').copyWith(prefixIcon: Icon(Icons.search_rounded, color: t.muted)),
          ),
        ],
        const SizedBox(height: 20),
        if (sorted.isEmpty)
          SanadCard(
            child: Column(
              children: [
                const Text('✍️', style: TextStyle(fontSize: 30)),
                const SizedBox(height: 10),
                const Text('صفحتك الأولى تنتظرك', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  'اكتب ما في قلبك: دعاءً، أو شكراً، أو خاطرة مرّت بك. تبقى هنا لك وحدك.',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.8, color: t.muted),
                ),
              ],
            ),
          )
        else if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('لا كتابات بهذه الكلمة.', textAlign: TextAlign.center, style: TextStyle(color: t.muted)),
          )
        else
          for (final g in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10, top: 4),
              child: Semantics(header: true, child: Text(g.key, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.muted))),
            ),
            for (final e in g.value)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _EntryCard(entry: e, onTap: () => setState(() => editing = (entry: e))),
              ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 16),
        _JournalSettings(data: widget.data),
      ],
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry, required this.onTap});
  final JournalEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Material(
      color: t.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.x2l), side: BorderSide(color: t.border)),
      child: InkWell(
        key: ValueKey('entry-${entry.id}'),
        borderRadius: BorderRadius.circular(Radii.x2l),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entryDateLabel(entry.createdAt), style: TextStyle(fontSize: 12, color: t.muted)),
              if (entry.title != null) ...[
                const SizedBox(height: 4),
                Text(entry.title!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.5)),
              ],
              const SizedBox(height: 6),
              Text(entry.text, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.8, color: t.text)),
            ],
          ),
        ),
      ),
    );
  }
}

/// صفحة الكتابة: عنوان اختياري ونص طويل، حفظ وحذف.
class _EntryEditor extends ConsumerStatefulWidget {
  const _EntryEditor({super.key, required this.entry, required this.onDone});
  final JournalEntry? entry;
  final VoidCallback onDone;

  @override
  ConsumerState<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends ConsumerState<_EntryEditor> {
  late final _title = TextEditingController(text: widget.entry?.title ?? '');
  late final _text = TextEditingController(text: widget.entry?.text ?? '');
  bool confirmDelete = false;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_text.text.trim().isEmpty) return;
    await ref.read(journalProvider.notifier).saveEntry(id: widget.entry?.id, title: _title.text, text: _text.text);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('حُفظت مشفّرة على جهازك ✓')));
    widget.onDone();
  }

  Future<void> _delete() async {
    await ref.read(journalProvider.notifier).deleteEntry(widget.entry!.id);
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final plain = InputDecoration(border: InputBorder.none, isDense: true, hintStyle: TextStyle(color: t.muted));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            TextButton(onPressed: widget.onDone, child: const Text('→ كتاباتي')),
            const Spacer(),
            Text(entryDateLabel(widget.entry?.createdAt ?? DateTime.now().toUtc().toIso8601String()), style: TextStyle(fontSize: 13, color: t.muted)),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(Radii.x3l), border: Border.all(color: t.border)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('entry-title'),
                controller: _title,
                maxLength: 80,
                textInputAction: TextInputAction.next,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                decoration: plain.copyWith(hintText: 'العنوان (اختياري)', counterText: ''),
              ),
              Divider(color: t.border, height: 24),
              TextField(
                key: const ValueKey('entry-text'),
                controller: _text,
                autofocus: widget.entry == null,
                minLines: 10,
                maxLines: null,
                maxLength: 10000,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(fontSize: 16, height: 2),
                decoration: plain.copyWith(hintText: 'اكتب هنا ما في قلبك…', counterText: ''),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const ValueKey('save-entry'),
          onPressed: _text.text.trim().isEmpty ? null : _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
          child: const Text('حفظ'),
        ),
        if (widget.entry != null) ...[
          const SizedBox(height: 8),
          if (!confirmDelete)
            TextButton(onPressed: () => setState(() => confirmDelete = true), style: TextButton.styleFrom(foregroundColor: t.danger), child: const Text('حذف هذه الخاطرة'))
          else
            TextButton(
              key: const ValueKey('confirm-delete-entry'),
              onPressed: _delete,
              style: TextButton.styleFrom(foregroundColor: t.danger),
              child: const Text('تأكيد الحذف — لا يمكن التراجع'),
            ),
        ],
        const SizedBox(height: 8),
        Text('لا يقرؤها أحد غيرك.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: t.muted)),
      ],
    );
  }
}

class _JournalSettings extends ConsumerStatefulWidget {
  const _JournalSettings({required this.data});
  final JournalData data;

  @override
  ConsumerState<_JournalSettings> createState() => _JournalSettingsState();
}

class _JournalSettingsState extends ConsumerState<_JournalSettings> {
  bool bioSupported = false;
  String? msg;
  final _newPin = TextEditingController();
  bool confirmWipe = false;

  @override
  void initState() {
    super.initState();
    ref.read(biometricKeyStoreProvider).available().then((v) {
      if (mounted) setState(() => bioSupported = v);
    });
  }

  @override
  void dispose() {
    _newPin.dispose();
    super.dispose();
  }

  Future<void> _try(Future<void> Function() fn, String ok, String fail) async {
    try {
      await fn();
      if (mounted) setState(() => msg = ok);
    } catch (_) {
      if (mounted) setState(() => msg = fail);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final j = ref.watch(journalProvider);
    final notifier = ref.read(journalProvider.notifier);
    const h = TextStyle(fontWeight: FontWeight.w600);
    final muted = TextStyle(fontSize: 14, color: t.muted);
    return SanadCard(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: const ValueKey('journal-settings'),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(top: 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          title: const Text('الخصوصية والقفل', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          children: [
            if (msg != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(Radii.xl)),
                child: Semantics(liveRegion: true, child: Text(msg!, style: const TextStyle(fontSize: 14))),
              ),
            const Text('البصمة / بصمة الوجه', style: h),
            const SizedBox(height: 4),
            Text('تفتح المذكّرة بمفتاح جهازك نفسه — البصمة لا تغادر جهازك ولا نراها.', style: muted),
            const SizedBox(height: 8),
            if (!bioSupported)
              Text('غير متاحة على هذا الجهاز.', style: muted)
            else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  onPressed: j.hasBio
                      ? () => _try(notifier.disableBio, 'أُلغي الفتح بالبصمة.', 'تعذّر الإلغاء.')
                      : () => _try(notifier.enableBio, 'فُعّل الفتح بالبصمة ✓', 'تعذّر التفعيل.'),
                  child: Text(j.hasBio ? 'إلغاء البصمة' : 'فعّل الفتح بالبصمة'),
                ),
              ),
            const SizedBox(height: 20),
            const Text('تغيير الرمز', style: h),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 160,
                  child: TextField(
                    key: const ValueKey('new-pin'),
                    controller: _newPin,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textDirection: TextDirection.ltr,
                    onChanged: (_) => setState(() {}),
                    decoration: _inputDecoration(context).copyWith(labelText: 'الرمز الجديد', floatingLabelBehavior: FloatingLabelBehavior.never),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _newPin.text.length < 4
                      ? null
                      : () async {
                          await notifier.changePin(_newPin.text);
                          _newPin.clear();
                          if (mounted) setState(() => msg = 'تغيّر الرمز ✓');
                        },
                  child: const Text('تغيير'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('بياناتك ملكك', style: h),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => ref.read(outboundProvider).shareFile(
                        utf8.encode(const JsonEncoder.withIndent('  ').convert(widget.data.toJson())),
                        name: 'sanad-journal-${ref.read(todayProvider)}.json',
                        mimeType: 'application/json',
                      ),
                  child: const Text('تنزيل نسخة (غير مشفّرة)'),
                ),
                if (!confirmWipe)
                  TextButton(
                    onPressed: () => setState(() => confirmWipe = true),
                    style: TextButton.styleFrom(foregroundColor: t.danger),
                    child: const Text('حذف المذكّرة نهائياً'),
                  )
                else
                  FilledButton(
                    onPressed: notifier.wipe,
                    style: FilledButton.styleFrom(backgroundColor: t.danger, foregroundColor: t.primaryContrast),
                    child: const Text('تأكيد الحذف — لا يمكن التراجع'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
