import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';

// ===================== وصف المنتج: HTML ↔ نص بسيط =====================
// كل سطر = فقرة. «## » عنوان، «### » عنوان صغير، «- » نقطة، «1. » ترقيم، **نص** = عريض.
// وصف من محرر الويب فيه تنسيق غير هذا (صور، ألوان، محاذاة، روابط، فيديو) ← null: لا يُحوَّل حتى لا يضيع تنسيقه.

final _tag = RegExp(r'<(/?)([a-zA-Z][a-zA-Z0-9]*)([^>]*)>');

String? _decode(String s) {
  var ok = true;
  final out = s.replaceAllMapped(RegExp(r'&(#?\w+);'), (m) {
    final e = m[1]!;
    if (e.startsWith('#')) {
      final n = e.startsWith('#x') ? int.tryParse(e.substring(2), radix: 16) : int.tryParse(e.substring(1));
      if (n != null) return String.fromCharCode(n);
    }
    final v = const {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' '}[e];
    if (v == null) ok = false;
    return v ?? m[0]!;
  });
  return ok ? out : null;
}

String _encode(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// null = فيه تنسيق متقدم لا يُمثَّل بالنص البسيط
String? descriptionToText(String? html) {
  final h = (html ?? '').trim();
  if (h.isEmpty) return '';
  final lines = <String>[];
  String? cur; // السطر المفتوح
  String? list; // ul | ol
  var n = 0, bold = false, pos = 0;

  bool text(String raw) {
    final t = _decode(raw.replaceAll(RegExp(r'\s+'), ' '));
    if (t == null || t.contains('**')) return false;
    if (cur == null) {
      if (t.trim().isEmpty) return true;
      cur = '';
    }
    cur = cur! + t;
    return true;
  }

  void close() {
    if (cur != null) lines.add(cur!.trim());
    cur = null;
  }

  for (final m in _tag.allMatches(h)) {
    if (!text(h.substring(pos, m.start))) return null;
    pos = m.end;
    final end = m[1] == '/', tag = m[2]!.toLowerCase(), attr = m[3]!.trim();
    if (attr.isNotEmpty && attr != '/') return null;
    switch (tag) {
      case 'p' || 'h2' || 'h3':
        if (list != null || bold) return null;
        close();
        if (!end) cur = tag == 'p' ? '' : (tag == 'h2' ? '## ' : '### ');
      case 'br':
        if (list != null || bold) return null;
        // <p><br></p> = سطر فارغ
        if (cur != null && cur!.trim().isNotEmpty) {
          if (cur!.startsWith('## ') || cur!.startsWith('### ')) return null;
          close();
          cur = '';
        }
      case 'strong' || 'b':
        if (end != bold) return null;
        bold = !end;
        cur = '${cur ?? ''}**';
      case 'ul' || 'ol':
        if ((!end && list != null) || bold) return null; // قائمة داخل قائمة
        close();
        list = end ? null : tag;
        n = 0;
      case 'li':
        if (list == null || bold) return null;
        close();
        if (!end) cur = list == 'ul' ? '- ' : '${++n}. ';
      default:
        return null;
    }
  }
  if (h.substring(pos).contains('<') || !text(h.substring(pos))) return null;
  close();
  return lines.join('\n').trim();
}

String textToDescription(String text) {
  final out = StringBuffer();
  String? list;
  void setList(String? l) {
    if (list == l) return;
    if (list != null) out.write('</$list>');
    if (l != null) out.write('<$l>');
    list = l;
  }

  String inline(String s) => _encode(s.trim()).replaceAllMapped(RegExp(r'\*\*(.+?)\*\*'), (m) => '<strong>${m[1]}</strong>');
  for (final raw in text.trim().split('\n')) {
    final l = raw.trim();
    final num = RegExp(r'^[0-9٠-٩]+[.)-]\s+(.+)$').firstMatch(l);
    final dot = RegExp(r'^[-•*]\s+(.+)$').firstMatch(l);
    if (dot != null) {
      setList('ul');
      out.write('<li>${inline(dot[1]!)}</li>');
    } else if (num != null) {
      setList('ol');
      out.write('<li>${inline(num[1]!)}</li>');
    } else {
      setList(null);
      if (l.startsWith('### ')) {
        out.write('<h3>${inline(l.substring(4))}</h3>');
      } else if (l.startsWith('## ')) {
        out.write('<h2>${inline(l.substring(3))}</h2>');
      } else if (l.isEmpty) {
        out.write('<p><br></p>');
      } else {
        out.write('<p>${inline(l)}</p>');
      }
    }
  }
  setList(null);
  return text.trim().isEmpty ? '' : out.toString();
}

/// نص للقراءة فقط (بدون وسوم)
String plainDescription(String? html) {
  final t = (html ?? '').replaceAll(RegExp(r'<(br|/p|/h\d|/li)[^>]*>'), '\n').replaceAll(RegExp(r'<[^>]*>'), '');
  return t
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\n\s*\n+'), '\n')
      .trim();
}

/// محرر وصف المنتج ← يرجع HTML الجديد، أو null بدون تغيير
class DescriptionScreen extends StatefulWidget {
  const DescriptionScreen({super.key, this.html});

  final String? html;

  @override
  State<DescriptionScreen> createState() => _DescriptionScreenState();
}

class _DescriptionScreenState extends State<DescriptionScreen> {
  late final String? initial = descriptionToText(widget.html);

  /// simple = تعديل كامل، append = إضافة في آخر وصف منسّق من الويب، replace = وصف جديد مكانه
  late String mode = initial == null ? 'locked' : 'simple';
  late final ctl = TextEditingController(text: initial ?? '');

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  bool get dirty => mode == 'simple' ? ctl.text.trim() != initial : (mode != 'locked' && ctl.text.trim().isNotEmpty);

  void _done() {
    if (!dirty) return Navigator.pop(context);
    final html = textToDescription(ctl.text);
    Navigator.pop(context, mode == 'append' ? '${widget.html}$html' : html);
  }

  /// بداية السطر الحالي (عنوان/نقطة) أو حول التحديد (عريض)
  void _mark(String m) {
    final t = ctl.text;
    final sel = ctl.selection.isValid ? ctl.selection : TextSelection.collapsed(offset: t.length);
    if (m == '**') {
      final inside = sel.textInside(t);
      ctl.value = TextEditingValue(
        text: '${sel.textBefore(t)}**$inside**${sel.textAfter(t)}',
        selection: TextSelection.collapsed(offset: sel.start + 2 + inside.length + (inside.isEmpty ? 0 : 2)),
      );
      return;
    }
    final start = sel.start == 0 ? 0 : t.lastIndexOf('\n', sel.start - 1) + 1;
    final has = t.startsWith(m, start);
    ctl.value = TextEditingValue(
      text: has ? t.replaceRange(start, start + m.length, '') : t.replaceRange(start, start, m),
      selection: TextSelection.collapsed(offset: (sel.start + (has ? -m.length : m.length)).clamp(0, t.length + m.length)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        if (!dirty || await confirm(context, 'تخرج بدون حفظ الوصف؟', ok: 'خروج', danger: true)) {
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('وصف المنتج'),
          actions: [if (mode != 'locked') TextButton(key: const Key('ds_done'), onPressed: _done, child: const Text('تم'))],
        ),
        body: mode == 'locked'
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'هذا الوصف مكتوب من لوحة الويب وفيه تنسيق (صور أو ألوان أو محاذاة أو روابط). تعديله من هنا يضيّع التنسيق، فاختر:',
                    style: TextStyle(height: 1.6, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(key: const Key('ds_append'), onPressed: () => setState(() => mode = 'append'), icon: const Icon(Icons.playlist_add_rounded), label: const Text('أضف نص في آخره')),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('ds_replace'),
                    onPressed: () async {
                      if (await confirm(context, 'تكتب وصف جديد مكان الحالي؟ صوره وألوانه وتنسيقه بتروح بعد ما تحفظ المنتج.', ok: 'وصف جديد', danger: true)) setState(() => mode = 'replace');
                    },
                    icon: const Icon(Icons.edit_note_rounded),
                    label: const Text('اكتب وصف جديد مكانه'),
                  ),
                  const Divider(height: 30),
                  SelectableText(plainDescription(widget.html), style: const TextStyle(height: 1.6)),
                ],
              )
            : Column(
                children: [
                  SizedBox(
                    height: 48,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      children: [
                        for (final (m, label, icon) in const [('## ', 'عنوان', Icons.title_rounded), ('**', 'عريض', Icons.format_bold_rounded), ('- ', 'نقطة', Icons.format_list_bulleted_rounded)])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ActionChip(key: Key('ds_${m.trim()}'), avatar: Icon(icon, size: 18), label: Text(label), onPressed: () => _mark(m)),
                          ),
                      ],
                    ),
                  ),
                  if (mode == 'append')
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text('ينضاف في آخر الوصف الحالي، والحالي يبقى مثل ما هو.', style: TextStyle(color: cs.outline, fontSize: 12.5)),
                    ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: TextField(
                        key: const Key('ds_text'),
                        controller: ctl,
                        expands: true,
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        decoration: const InputDecoration(hintText: 'اكتب الوصف… كل سطر فقرة', alignLabelWithHint: true),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ===================== المميزات والمواصفات =====================

/// أهم المميزات (حد 12، كل واحدة 160 حرف)
class HighlightsEditor extends StatefulWidget {
  const HighlightsEditor({super.key, required this.initial, required this.onChanged});

  final List<dynamic> initial;
  final ValueChanged<List<String>> onChanged;

  @override
  State<HighlightsEditor> createState() => _HighlightsEditorState();
}

class _HighlightsEditorState extends State<HighlightsEditor> {
  late final rows = [for (final h in widget.initial) TextEditingController(text: '$h')];

  @override
  void dispose() {
    for (final c in rows) {
      c.dispose();
    }
    super.dispose();
  }

  void _emit() => widget.onChanged([
    for (final c in rows)
      if (c.text.trim().isNotEmpty) c.text.trim(),
  ]);

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'أهم المميزات (${rows.length}/12)',
    icon: Icons.checklist_rounded,
    trailing: rows.length >= 12
        ? null
        : TextButton.icon(key: const Key('hl_add'), onPressed: () => setState(() => rows.add(TextEditingController())), icon: const Icon(Icons.add_rounded), label: const Text('إضافة')),
    child: rows.isEmpty
        ? Text('نقاط قصيرة تظهر بجانب المنتج.', style: TextStyle(color: Theme.of(context).colorScheme.outline))
        : Column(
            children: [
              for (final (i, c) in rows.indexed)
                Row(
                  key: ObjectKey(c),
                  children: [
                    Expanded(
                      child: TextField(
                        key: Key('hl_$i'),
                        controller: c,
                        maxLength: 160,
                        onChanged: (_) => _emit(),
                        decoration: InputDecoration(hintText: 'ميزة ${i + 1}', counterText: ''),
                      ),
                    ),
                    IconButton(
                      key: Key('hl_del_$i'),
                      tooltip: 'حذف',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        setState(() => rows.removeAt(i));
                        _emit();
                      },
                    ),
                  ],
                ),
            ],
          ),
  );
}

/// جدول المواصفات (حد 60): صف محفوظ يبقى بأيقونته، والجديد يختار الخادم أيقونته
class SpecsEditor extends StatefulWidget {
  const SpecsEditor({super.key, required this.initial, required this.onChanged});

  final List<dynamic> initial;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<SpecsEditor> createState() => _SpecsEditorState();
}

class _SpecsEditorState extends State<SpecsEditor> {
  late final rows = [for (final s in widget.initial.whereType<Map>()) _row(Map<String, dynamic>.from(s))];

  (Map<String, dynamic>, TextEditingController, TextEditingController) _row(Map<String, dynamic> m) =>
      (m, TextEditingController(text: '${m['k'] ?? ''}'), TextEditingController(text: '${m['v'] ?? ''}'));

  @override
  void dispose() {
    for (final r in rows) {
      r.$2.dispose();
      r.$3.dispose();
    }
    super.dispose();
  }

  void _emit() => widget.onChanged([
    for (final r in rows) {...r.$1, 'k': r.$2.text.trim(), 'v': r.$3.text.trim()},
  ]);

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'المواصفات (${rows.length})',
    icon: Icons.table_rows_rounded,
    trailing: rows.length >= 60
        ? null
        : TextButton.icon(key: const Key('sp_add'), onPressed: () => setState(() => rows.add(_row({}))), icon: const Icon(Icons.add_rounded), label: const Text('إضافة')),
    child: rows.isEmpty
        ? Text('مثال: الشاشة — 6.7 بوصة', style: TextStyle(color: Theme.of(context).colorScheme.outline))
        : Column(
            children: [
              for (final (i, r) in rows.indexed)
                Row(
                  key: ObjectKey(r.$2),
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        key: Key('sp_k_$i'),
                        controller: r.$2,
                        maxLength: 80,
                        onChanged: (_) => _emit(),
                        decoration: const InputDecoration(hintText: 'الخاصية', counterText: ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: TextField(
                        key: Key('sp_v_$i'),
                        controller: r.$3,
                        maxLength: 300,
                        onChanged: (_) => _emit(),
                        decoration: const InputDecoration(hintText: 'القيمة', counterText: ''),
                      ),
                    ),
                    IconButton(
                      key: Key('sp_del_$i'),
                      tooltip: 'حذف',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        setState(() => rows.removeAt(i));
                        _emit();
                      },
                    ),
                  ],
                ),
            ],
          ),
  );
}
