import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../core/audio.dart' show serverless;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/arabic.dart' show arNum;
import '../../core/api.dart';
import '../../core/platform_services.dart';
import '../../core/session.dart';
import '../../core/format.dart' show formatDate;
import '../../theme/palette.dart';
import '../../ui/components.dart' show EmptyState, ErrorState, Loading;
import '../../ui/v2.dart';
import '../account/auth.dart' show meProvider;
import '../account/settings_sheet.dart' show SignInReason, showSignInSheet;
import 'khatma_models.dart';
import 'khatma_store.dart';

/*
  الختمة (فردية وجماعية): ثلاثون جزءاً، والنقر على الجزء يسجّل قراءته أو يلغيها. في الجماعية الجزء المتاح يصير لمن قرأه،
  والمنشئ يوزّع المتاح ويدعو برمز. النيّة لا يراها إلا الأعضاء، ولا تظهر في الدعوة ولا في الإشعارات.
  البيانات من الخادم، وآخر نسخة تُحفظ على الجهاز للقراءة دون اتصال.
*/

String _members(int n) => n == 1 ? 'عضو واحد' : (n == 2 ? 'عضوان' : '${arNum(n)} ${n % 100 >= 3 && n % 100 <= 10 ? 'أعضاء' : 'عضواً'}');
String _ajza(int n) => n == 1 ? 'جزء واحد' : (n == 2 ? 'جزءان' : '${arNum(n)} ${n >= 3 && n <= 10 ? 'أجزاء' : 'جزءاً'}');

void _back(BuildContext context) => context.canPop() ? context.pop() : context.go('/ruqyah');

Future<bool> _confirm(BuildContext context, String text, {String yes = 'تأكيد'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(text, style: const TextStyle(height: 1.7)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(key: const ValueKey('confirm-yes'), onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

/// قشرة الشاشات: رأس رجوع وقائمة بحشوة موحّدة.
class _Frame extends StatelessWidget {
  const _Frame({required this.title, required this.children, this.onRefresh});
  final String title;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 40),
      children: [BackHeader(title: title, onBack: () => _back(context)), const SizedBox(height: 22), ...children],
    );
    return Scaffold(
      backgroundColor: context.p.paper,
      body: SafeArea(child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list)),
    );
  }
}

// ═══ قائمة الختمات ═══════════════════════════════════════════════════════════
class KhatmaListScreen extends ConsumerWidget {
  const KhatmaListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.p;
    final signedIn = ref.watch(signedInProvider);
    if (!signedIn) {
      return _Frame(
        title: 'الختمة',
        children: [
          const DisplayTitle('الختمة', sub: 'اختم القرآن وحدك، أو مع أسرتك وأصدقائك: لكلٍّ أجزاؤه، والوردة تكتمل بالجميع.'),
          const SizedBox(height: 22),
          PaperList(
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(serverless ? 'الختمة الجماعية قادمة' : 'الختمة تحتاج حساباً', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink)),
                    const SizedBox(height: 8),
                    Text(serverless ? 'ستتوفر الختمة الجماعية في تحديث قادم. بقية سند تعمل بلا حساب.' : 'ليرى أعضاؤك أجزاءك وتراها على كل أجهزتك. بقية سند تعمل بلا حساب.', style: TextStyle(height: 1.7, color: p.muted)),
                    const SizedBox(height: 16),
                    if (!serverless)
                    GoldButton(
                      key: const ValueKey('khatma-sign-in'),
                      label: 'ادخل بحسابك',
                      icon: Icons.login_rounded,
                      expand: true,
                      onPressed: () => showSignInSheet(context, reason: SignInReason.khatma),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    }

    final list = ref.watch(khatmaListProvider);
    return _Frame(
      title: 'الختمة',
      onRefresh: () async => ref.refresh(khatmaListProvider.future),
      children: [
        const DisplayTitle('ختماتي', sub: 'ختمة جماعية بدعوة، أو فردية لك وحدك.'),
        const SizedBox(height: 18),
        GoldButton(key: const ValueKey('new-khatma'), label: 'ختمة جديدة', icon: Icons.add_rounded, expand: true, onPressed: () => context.push('/khatma/new')),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const ValueKey('join-khatma'),
          onPressed: () => context.push('/khatma/join'),
          icon: const Icon(Icons.key_rounded),
          label: const Text('لدي رمز دعوة'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: p.ink, side: BorderSide(color: p.line)),
        ),
        const SizedBox(height: 22),
        list.when(
          loading: () => const Loading(),
          error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(khatmaListProvider)),
          data: (r) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (r.stale) const _StaleNote(),
              if (r.value.isEmpty)
                const EmptyState(title: 'لا ختمات بعد', child: Text('ابدأ ختمة جديدة، أو انضم بدعوة من أسرتك.'))
              else
                PaperList(children: [for (final k in r.value) _KhatmaRow(k)]),
            ],
          ),
        ),
      ],
    );
  }
}

class _StaleNote extends StatelessWidget {
  const _StaleNote();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Semantics(
          liveRegion: true,
          child: Text('لا اتصال الآن — هذه آخر نسخة محفوظة على جهازك، للقراءة فقط.', style: TextStyle(fontSize: 13, height: 1.6, color: context.p.muted)),
        ),
      );
}

class _KhatmaRow extends StatelessWidget {
  const _KhatmaRow(this.k);
  final Khatma k;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListTile(
      key: ValueKey('khatma-${k.id}'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      minTileHeight: 72,
      leading: SizedBox.square(dimension: 44, child: CustomPaint(painter: _RosettePainter(k, p, petals: 12))),
      title: Text(k.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      subtitle: Text(
        k.isComplete ? 'تمّت — ${k.isGroup ? _members(k.members.length) : 'فردية'}' : '${arNum(k.doneCount)} من ${arNum(juzCount)} · ${k.isGroup ? _members(k.members.length) : 'فردية'}',
        style: TextStyle(color: p.muted, fontSize: 13),
      ),
      trailing: Icon(Icons.chevron_left_rounded, color: p.muted),
      onTap: () => context.push('/khatma/${k.id}'),
    );
  }
}

// ═══ ختمة جديدة ═════════════════════════════════════════════════════════════
String _suggestedTitle(String? t) {
  final v = t?.trim() ?? '';
  return v.isEmpty || v.length > 60 ? 'ختمة الأسرة' : v;
}

class NewKhatmaScreen extends ConsumerStatefulWidget {
  const NewKhatmaScreen({super.key, this.title});

  /// عنوان مقترح (من بطاقة الموسم: «ختمة رمضان»).
  final String? title;

  @override
  ConsumerState<NewKhatmaScreen> createState() => _NewKhatmaScreenState();
}

class _NewKhatmaScreenState extends ConsumerState<NewKhatmaScreen> {
  bool group = true;
  late final _title = TextEditingController(text: _suggestedTitle(widget.title));
  final _intention = TextEditingController();
  final _name = TextEditingController();
  DateTime? target;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    unawaited(_prefillName(_name, ref).then((_) => mounted ? setState(() {}) : null));
  }

  @override
  void dispose() {
    _title.dispose();
    _intention.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: target ?? now.add(const Duration(days: 30)), firstDate: now, lastDate: now.add(const Duration(days: 730)));
    if (d != null && mounted) setState(() => target = d);
  }

  Future<void> _submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final iso = target == null ? null : '${target!.year.toString().padLeft(4, '0')}-${target!.month.toString().padLeft(2, '0')}-${target!.day.toString().padLeft(2, '0')}';
      final k = await ref.read(khatmaRepositoryProvider).create(
            group: group,
            title: _title.text.trim(),
            intention: _intention.text.trim().isEmpty ? null : _intention.text.trim(),
            targetDate: iso,
            displayName: _name.text.trim(),
          );
      ref.invalidate(khatmaListProvider);
      if (mounted) context.pushReplacement('/khatma/${k.id}');
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.friendly);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ready = _title.text.trim().isNotEmpty && _name.text.trim().isNotEmpty;
    return _Frame(
      title: 'ختمة جديدة',
      children: [
        Wrap(
          spacing: 8,
          children: [
            PillChip(key: const ValueKey('mode-group'), label: 'جماعية', selected: group, onTap: () => setState(() => group = true)),
            PillChip(key: const ValueKey('mode-solo'), label: 'فردية', selected: !group, onTap: () => setState(() => group = false)),
          ],
        ),
        const SizedBox(height: 18),
        _Field(controller: _title, label: 'عنوان الختمة', maxLength: 80, fieldKey: const ValueKey('khatma-title'), onChanged: (_) => setState(() {})),
        if (group) ...[
          _Field(
            controller: _intention,
            label: 'النيّة (اختيارية)',
            hint: 'يراها أعضاء الختمة فقط، ولا تظهر في الدعوة ولا في الإشعارات.',
            maxLength: 200,
            fieldKey: const ValueKey('khatma-intention'),
          ),
          _Field(controller: _name, label: 'اسمك كما يراه الأعضاء', maxLength: 40, fieldKey: const ValueKey('khatma-name'), onChanged: (_) => setState(() {})),
        ] else
          _Field(controller: _name, label: 'اسمك', maxLength: 40, fieldKey: const ValueKey('khatma-name'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          key: const ValueKey('khatma-date'),
          onPressed: _pickDate,
          icon: const Icon(Icons.event_rounded),
          label: Text(target == null ? 'نختم قبل (اختياري)' : 'نختم قبل ${formatDate(target!.toIso8601String())}'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: p.ink, side: BorderSide(color: p.line)),
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: p.danger))),
        ],
        const SizedBox(height: 22),
        GoldButton(key: const ValueKey('create-khatma'), label: busy ? 'لحظة…' : 'أنشئ الختمة', icon: Icons.check_rounded, expand: true, onPressed: ready && !busy ? _submit : () {}),
      ],
    );
  }
}

Future<void> _prefillName(TextEditingController c, WidgetRef ref) async {
  try {
    final me = await ref.read(meProvider.future);
    if (c.text.isEmpty && me != null) c.text = me.displayName;
  } catch (_) {/* الاسم يُكتب يدوياً */}
}

class _Field extends StatelessWidget {
  const _Field({required this.controller, required this.label, required this.fieldKey, this.hint, this.maxLength, this.onChanged});
  final TextEditingController controller;
  final String label;
  final String? hint;
  final int? maxLength;
  final Key fieldKey;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          key: fieldKey,
          controller: controller,
          maxLength: maxLength,
          onChanged: onChanged,
          decoration: InputDecoration(labelText: label, helperText: hint, helperMaxLines: 3, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16))),
        ),
      );
}

// ═══ الانضمام برمز ══════════════════════════════════════════════════════════
class JoinKhatmaScreen extends ConsumerStatefulWidget {
  const JoinKhatmaScreen({super.key, this.code});
  final String? code;

  @override
  ConsumerState<JoinKhatmaScreen> createState() => _JoinKhatmaScreenState();
}

class _JoinKhatmaScreenState extends ConsumerState<JoinKhatmaScreen> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  InvitePreview? preview;
  String? checked; // الرمز الذي عُيّنت معاينته
  String? clipboardCode;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    unawaited(_prefillName(_name, ref).then((_) => mounted ? setState(() {}) : null));
    final c = widget.code == null ? null : extractInviteCode(widget.code!);
    if (c != null) {
      _code.text = c;
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    } else {
      unawaited(_peekClipboard());
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  /// رسالة دعوة نسخها المستخدم للتوّ: نعرض زراً صريحاً لاستعمالها بدل قراءة صامتة لما يكتبه.
  Future<void> _peekClipboard() async {
    try {
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      final c = text == null ? null : extractInviteCode(text);
      if (c != null && mounted) setState(() => clipboardCode = c);
    } catch (_) {/* لا حافظة */}
  }

  Future<void> _check() async {
    final code = extractInviteCode(_code.text);
    if (code == null) {
      setState(() => error = 'الرمز من عشرة أحرف وأرقام. تأكد منه أو الصق رسالة الدعوة كاملة.');
      return;
    }
    if (!ref.read(signedInProvider) && !await showSignInSheet(context, reason: SignInReason.khatma)) return;
    setState(() {
      busy = true;
      error = null;
      preview = null;
    });
    try {
      final p = await ref.read(khatmaRepositoryProvider).preview(code);
      if (!mounted) return;
      if (p.alreadyMember && p.khatmaId != null) {
        context.pushReplacement('/khatma/${p.khatmaId}');
        return;
      }
      setState(() {
        preview = p;
        checked = code;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.status == 404 ? 'رمز الدعوة غير صالح أو جُدّد. اطلب رمزاً جديداً.' : e.friendly);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _join() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final k = await ref.read(khatmaRepositoryProvider).join(checked!, _name.text.trim());
      ref.invalidate(khatmaListProvider);
      if (mounted) context.pushReplacement('/khatma/${k.id}');
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.friendly);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return _Frame(
      title: 'الانضمام إلى ختمة',
      children: [
        if (clipboardCode != null && preview == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: ActionChip(
              key: const ValueKey('use-clipboard-code'),
              avatar: const Icon(Icons.content_paste_rounded, size: 18),
              label: Text('استعمل الرمز المنسوخ: $clipboardCode'),
              onPressed: () {
                _code.text = clipboardCode!;
                _check();
              },
            ),
          ),
        _Field(controller: _code, label: 'رمز الدعوة', hint: 'أو الصق رسالة الدعوة كاملة', fieldKey: const ValueKey('invite-code'), onChanged: (_) => setState(() => preview = null)),
        if (preview == null)
          GoldButton(key: const ValueKey('check-invite'), label: busy ? 'لحظة…' : 'تحقق من الدعوة', icon: Icons.search_rounded, expand: true, onPressed: busy ? () {} : _check)
        else ...[
          PaperList(
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(preview!.title, key: const ValueKey('preview-title'), style: TextStyle(fontFamily: 'Amiri', fontSize: 24, fontWeight: FontWeight.w700, color: p.ink)),
                    const SizedBox(height: 6),
                    Text(
                      'فيها ${_members(preview!.memberCount)}، ${preview!.doneCount == 0 ? 'ولم يُقرأ منها شيء بعد' : 'وقُرئ منها ${_ajza(preview!.doneCount)}'}.',
                      style: TextStyle(height: 1.7, color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Field(controller: _name, label: 'اسمك كما يراه الأعضاء', maxLength: 40, fieldKey: const ValueKey('join-name'), onChanged: (_) => setState(() {})),
          GoldButton(key: const ValueKey('join-submit'), label: busy ? 'لحظة…' : 'انضم إلى الختمة', icon: Icons.group_add_rounded, expand: true, onPressed: busy || _name.text.trim().isEmpty ? () {} : _join),
        ],
        if (error != null) ...[
          const SizedBox(height: 12),
          Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: p.danger))),
        ],
      ],
    );
  }
}

// ═══ شاشة الختمة ════════════════════════════════════════════════════════════
class KhatmaScreen extends ConsumerStatefulWidget {
  const KhatmaScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<KhatmaScreen> createState() => _KhatmaScreenState();
}

class _KhatmaScreenState extends ConsumerState<KhatmaScreen> with WidgetsBindingObserver {
  Khatma? k;
  bool stale = false;
  bool busy = false;
  String? error;
  String? notice;
  int? justDone;
  Timer? _poll;

  KhatmaRepository get _repo => ref.read(khatmaRepositoryProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
    // تحديث كل عشرين ثانية والشاشة ظاهرة، وعند العودة من الخلفية — لا اتصال لحظي ولا تتبّع
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  /// [keepError]: بعد فشل فعل نعيد القراءة لنُظهر الحال الصحيح دون أن نمحو سبب الفشل.
  Future<void> _refresh({bool keepError = false}) async {
    if (busy) return;
    try {
      final r = await _repo.get(widget.id);
      if (mounted) {
        setState(() {
          k = r.value;
          stale = r.stale;
          if (!keepError) error = null;
        });
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.status == 404) await _repo.forget(widget.id);
      setState(() {
        if (e.status == 404) k = null;
        error = e.status == 404 ? 'هذه الختمة لم تعد متاحة لك.' : e.friendly;
      });
    }
  }

  Future<void> _act(KhatmaAction a, {List<int>? juz, String? memberKey}) async {
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      final was = k?.doneCount ?? 0;
      final next = await _repo.act(widget.id, a, juz: juz, memberKey: memberKey);
      if (a == KhatmaAction.leave) {
        await _repo.forget(widget.id);
        ref.invalidate(khatmaListProvider);
        if (mounted) _back(context);
        return;
      }
      if (!mounted) return;
      setState(() {
        k = next;
        stale = false;
        error = null;
        justDone = a == KhatmaAction.markDone ? juz?.first : null;
        if (next.isComplete && was < juzCount) notice = 'تمّت الختمة بحمد الله. تقبّل الله منكم.';
      });
      ref.invalidate(khatmaListProvider);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          error = e.friendly;
          busy = false; // _refresh تتجاهل الطلب أثناء انشغال
        });
      }
      unawaited(_refresh(keepError: true));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _toggle(KhatmaJuz j) {
    if (busy || stale) return;
    if (j.isMine && j.done) {
      _act(KhatmaAction.markUndone, juz: [j.index]);
    } else if (j.isMine || j.isFree) {
      _act(KhatmaAction.markDone, juz: [j.index]);
    } else {
      final who = k!.ownerNameOf(j);
      setState(() => notice = who == null ? 'هذا الجزء لغيرك.' : 'هذا الجزء لـ$who.');
    }
  }

  Future<void> _share(Khatma k) async {
    final code = k.inviteCode;
    if (code == null) return;
    // الرسالة لا تحمل النيّة ولا أسماء الأعضاء. الرابط صفحة ويب تفتح التطبيق (وإن لم يكن مثبّتاً تعرض الرمز وطريقة الانضمام)
    await ref.read(outboundProvider).shareText('انضم إلى «${k.title}» في سند:\n${inviteLink(code)}\nأو أدخل رمز الدعوة في التطبيق: $code');
  }

  Future<void> _delete() async {
    if (!await _confirm(context, 'حذف الختمة نهائياً لك ولكل أعضائها؟', yes: 'احذف')) return;
    try {
      await _repo.delete(widget.id);
      ref.invalidate(khatmaListProvider);
      if (mounted) _back(context);
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.friendly);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final k = this.k;
    if (k == null) {
      return _Frame(
        title: 'الختمة',
        children: [
          if (error == null) const Loading() else Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: p.muted, height: 1.7))),
        ],
      );
    }
    final mine = k.mine;
    return _Frame(
      title: k.isGroup ? 'ختمة الأسرة' : 'ختمتي',
      onRefresh: _refresh,
      children: [
        Semantics(header: true, child: Text(k.title, style: TextStyle(fontFamily: 'Amiri', fontSize: 30, height: 1.3, fontWeight: FontWeight.w700, color: p.ink))),
        if (k.intention != null) ...[
          const SizedBox(height: 6),
          Text(k.intention!, style: TextStyle(height: 1.7, color: p.muted)),
        ],
        if (k.targetDate != null && !k.isComplete) ...[
          const SizedBox(height: 6),
          Text('نختم قبل ${formatDate(k.targetDate!)}', style: TextStyle(fontSize: 13, color: p.muted)),
        ],
        const SizedBox(height: 16),
        if (stale) const _StaleNote(),
        Center(
          child: Semantics(
            label: 'قُرئ ${_ajza(k.doneCount)} من ثلاثين',
            child: ExcludeSemantics(
              child: SizedBox.square(
                dimension: 230,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(size: const Size.square(230), painter: _RosettePainter(k, p)),
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(arNum(k.doneCount), style: TextStyle(fontFamily: 'Amiri', fontSize: 44, fontWeight: FontWeight.w700, color: p.ink)),
                      Text('من ${arNum(juzCount)}', style: TextStyle(fontSize: 13, color: p.muted)),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (k.isGroup) const _Legend(),
        const SizedBox(height: 14),
        _JuzGrid(khatma: k, onTap: _toggle, justDone: justDone),
        const SizedBox(height: 10),
        Text(
          k.isGroup ? 'اضغط جزءك حين تقرؤه، أو جزءاً متاحاً فيصير لك.' : 'اضغط الجزء حين تقرؤه، واضغطه ثانية لتلغي.',
          style: TextStyle(fontSize: 13, height: 1.6, color: p.muted),
        ),
        if (error != null) ...[
          const SizedBox(height: 10),
          Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: p.danger))),
        ],
        if (notice != null) ...[
          const SizedBox(height: 10),
          Semantics(liveRegion: true, child: Text(notice!, key: const ValueKey('khatma-notice'), style: TextStyle(color: p.ink, fontWeight: FontWeight.w600))),
        ],
        if (k.isComplete) ...[
          const SizedBox(height: 18),
          PaperList(children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text('تمّت الختمة بحمد الله وتوفيقه. نسأل الله أن يتقبّل منا ومنكم.', key: const ValueKey('khatma-complete'), style: TextStyle(fontFamily: 'Amiri', fontSize: 20, height: 1.8, color: p.ink)),
            ),
          ]),
          if (k.isOwner) ...[
            const SizedBox(height: 10),
            TextButton(key: const ValueKey('new-round'), onPressed: busy ? null : () => _act(KhatmaAction.newRound), child: Text(k.isGroup ? 'ابدأ ختمة جديدة مع الأعضاء أنفسهم' : 'ابدأ ختمة جديدة')),
          ],
        ] else if (k.isGroup)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${mine.isEmpty ? 'لم تقرأ جزءاً بعد.' : 'لك ${_ajza(mine.length)}، قرأت منها ${arNum(mine.where((j) => j.done).length)}.'} ${k.freeCount > 0 ? 'متاح ${_ajza(k.freeCount)}.' : ''}',
              style: TextStyle(height: 1.7, color: p.ink2),
            ),
          ),
        if (k.isGroup) ...[
          const SizedBox(height: 22),
          const SectionLabel('الأعضاء'),
          PaperList(radius: 24, children: [for (final m in k.members) _MemberRow(member: m, owner: k.isOwner, busy: busy, onRemove: () async {
            if (await _confirm(context, 'إزالة ${m.displayName} من الختمة؟', yes: 'أزِل')) _act(KhatmaAction.removeMember, memberKey: m.memberKey);
          })]),
          if (k.isOwner && k.inviteCode != null) ...[
            const SizedBox(height: 22),
            const SectionLabel('ادعُ أسرتك'),
            PaperList(radius: 24, children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Text('رمز الدعوة', style: TextStyle(color: p.muted)),
                    const Spacer(),
                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: SelectableText(k.inviteCode!, key: const ValueKey('invite-code-text'), style: TextStyle(fontFamily: 'monospace', fontSize: 20, letterSpacing: 2, fontWeight: FontWeight.w700, color: p.ink)))),
                  ]),
                  const SizedBox(height: 14),
                  GoldButton(key: const ValueKey('share-invite'), label: 'ادعُ أسرتك للختمة', icon: Icons.share_rounded, expand: true, onPressed: () => _share(k)),
                ]),
              ),
            ]),
          ],
          const SizedBox(height: 18),
          Wrap(spacing: 4, runSpacing: 4, children: [
            if (k.isOwner) ...[
              if (k.freeCount > 0) TextButton(key: const ValueKey('distribute'), onPressed: busy ? null : () => _act(KhatmaAction.distribute), child: const Text('وزّع الأجزاء المتاحة على الأعضاء')),
              if (k.inviteCode != null)
                TextButton(
                  key: const ValueKey('rotate-invite'),
                  onPressed: busy ? null : () async {
                    if (await _confirm(context, 'تجديد الرمز يُبطل الرمز القديم. متابعة؟')) _act(KhatmaAction.rotateInvite);
                  },
                  child: const Text('جدّد رمز الدعوة'),
                ),
              TextButton(key: const ValueKey('delete-khatma'), onPressed: busy ? null : _delete, child: Text('احذف الختمة', style: TextStyle(color: p.danger))),
            ] else
              TextButton(
                key: const ValueKey('leave-khatma'),
                onPressed: busy ? null : () async {
                  if (await _confirm(context, 'مغادرة الختمة؟ أجزاؤك غير المقروءة تعود متاحة لغيرك.', yes: 'غادر')) _act(KhatmaAction.leave);
                },
                child: const Text('غادر الختمة'),
              ),
          ]),
        ] else ...[
          const SizedBox(height: 18),
          TextButton(key: const ValueKey('delete-khatma'), onPressed: busy ? null : _delete, child: Text('احذف الختمة', style: TextStyle(color: p.danger))),
        ],
        const SizedBox(height: 18),
        if (k.isGroup)
          Text('النيّة لا يراها إلا أعضاء الختمة، ولا تظهر في الدعوة ولا في الإشعارات. يصلك إشعار واحد عند اكتمال الختمة.', style: TextStyle(fontSize: 12.5, height: 1.7, color: p.muted)),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    Widget dot(Color c, String t, {bool outline = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: outline ? null : c, shape: BoxShape.circle, border: Border.all(color: c, width: 1.5))),
          const SizedBox(width: 6),
          Text(t, style: TextStyle(fontSize: 12.5, color: p.muted)),
        ]);
    return Wrap(spacing: 16, runSpacing: 6, alignment: WrapAlignment.center, children: [
      dot(p.gold, 'أجزائي'),
      dot(p.sage, 'قرأها غيري'),
      dot(p.faint, 'متاح', outline: true),
    ]);
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.owner, required this.busy, required this.onRemove});
  final KhatmaMember member;
  final bool owner;
  final bool busy;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListTile(
      minTileHeight: 56,
      title: Text('${member.isMe ? 'أنت' : member.displayName}${member.isOwner ? ' — المنشئ' : ''}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      subtitle: Text(member.assignedJuz == 0 ? 'لم يقرأ بعد' : '${arNum(member.doneJuz)} من ${_ajza(member.assignedJuz)}', style: TextStyle(color: p.muted, fontSize: 13)),
      trailing: owner && !member.isMe
          ? IconButton(key: ValueKey('remove-${member.memberKey}'), tooltip: 'أزِل ${member.displayName}', onPressed: busy ? null : onRemove, icon: Icon(Icons.person_remove_rounded, color: p.muted))
          : null,
    );
  }
}

/// الأجزاء الثلاثون أزراراً: هي واجهة اللمس (والوردة للعرض)، فكل جزء له تسمية يقرؤها قارئ الشاشة وهدف لمس كافٍ.
class _JuzGrid extends StatelessWidget {
  const _JuzGrid({required this.khatma, required this.onTap, required this.justDone});
  final Khatma khatma;
  final void Function(KhatmaJuz) onTap;
  final int? justDone;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return LayoutBuilder(builder: (context, c) {
      const gap = 8.0;
      final cols = c.maxWidth >= 360 ? 6 : 5;
      final size = math.max(48.0, (c.maxWidth - gap * (cols - 1)) / cols);
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final j in khatma.juz)
            _JuzButton(
              key: ValueKey('juz-${j.index}'),
              juz: j,
              owner: khatma.ownerNameOf(j),
              group: khatma.isGroup,
              size: size,
              p: p,
              flash: justDone == j.index,
              onTap: () => onTap(j),
            ),
        ],
      );
    });
  }
}

class _JuzButton extends StatelessWidget {
  const _JuzButton({super.key, required this.juz, required this.owner, required this.group, required this.size, required this.p, required this.flash, required this.onTap});
  final KhatmaJuz juz;
  final String? owner;
  final bool group;
  final double size;
  final Pal p;
  final bool flash;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (fill, border, fg) = juz.done
        ? (juz.isMine ? p.gold : p.sage, juz.isMine ? p.gold : p.sage, juz.isMine ? p.onGold : p.sageInk)
        : juz.isMine
            ? (Colors.transparent, p.gold, p.ink)
            : juz.isFree
                ? (Colors.transparent, p.faint, p.muted)
                : (p.sand, p.sand, p.muted);
    final state = juz.done ? (juz.isMine ? 'قرأتَه، اضغط لتلغي' : 'قرأه ${owner ?? 'غيرك'}') : juz.isMine ? 'لك، لم تقرأه' : juz.isFree ? 'متاح' : 'لـ${owner ?? 'غيرك'}';
    return Semantics(
      button: true,
      enabled: juz.isMine || juz.isFree,
      label: 'الجزء ${arNum(juz.index)}، $state',
      excludeSemantics: true,
      child: AnimatedScale(
        scale: flash ? 1.08 : 1,
        duration: const Duration(milliseconds: 180),
        child: Material(
          color: fill,
          shape: CircleBorder(side: BorderSide(color: border, width: 1.5)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox.square(
              dimension: size,
              child: Center(child: juz.done ? Icon(Icons.check_rounded, color: fg, size: 22) : Text(arNum(juz.index), style: TextStyle(fontWeight: FontWeight.w700, color: fg))),
            ),
          ),
        ),
      ),
    );
  }
}

/// وردة الختمة: ثلاثون بتلة (أو 12 مصغّرة) تبدأ من الأعلى وتدور عكس عقارب الساعة؛ تتذهّب البتلة حين يُقرأ الجزء.
class _RosettePainter extends CustomPainter {
  _RosettePainter(this.k, this.p, {this.petals = juzCount});
  final Khatma k;
  final Pal p;
  final int petals;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    for (var i = 0; i < petals; i++) {
      // المصغّرة: تُجمَّع الأجزاء على بتلاتها بالتناسب
      final from = (i * juzCount / petals).floor();
      final to = ((i + 1) * juzCount / petals).floor();
      final group = k.juz.sublist(from, math.max(from + 1, to));
      final allDone = group.every((j) => j.done);
      final anyMine = group.any((j) => j.isMine);
      final anyOther = group.any((j) => j.memberKey != null && !j.isMine);
      final angle = -math.pi / 2 - i * 2 * math.pi / petals;
      final len = r * 0.42;
      final w = (2 * math.pi * r * 0.7 / petals) * 0.78;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      final rect = Rect.fromCenter(center: Offset(r * 0.72, 0), width: len, height: w);
      final path = Path()..addOval(rect);
      final color = allDone ? (anyMine || !k.isGroup ? p.gold : p.sage) : (anyMine ? p.gold : (anyOther ? p.sage : p.faint));
      if (allDone) {
        canvas.drawPath(path, Paint()..color = color);
      } else {
        canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.10));
        canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = size.shortestSide > 100 ? 1.4 : 1..color = color.withValues(alpha: 0.75));
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_RosettePainter old) => old.k != k || old.p != p;
}
