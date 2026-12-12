import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'pos_core.dart';

const repeatLabels = {'none': 'مرة واحدة', 'weekly': 'أسبوعي', 'monthly': 'شهري', 'yearly': 'سنوي'};

/// المصروفات: مدفوعة/مستحقة/متأخرة، إضافة وتعديل ودفع، التصنيفات والميزانية
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  String status = '', q = '';
  late final ctl = PagedController((page) => Pos.get(context, 'expenses', {'status': status, 'q': q, 'page': page}), key: 'expenses');

  @override
  void initState() {
    super.initState();
    ctl.refresh();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('المصروفات'),
      actions: [IconButton(tooltip: 'التصنيفات', onPressed: () => push(context, const ExpenseCategoriesScreen()), icon: const Icon(Icons.category_rounded))],
    ),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('add_expense'),
      onPressed: () async {
        if (await editExpense(context, null)) ctl.refresh();
      },
      icon: const Icon(Icons.add_rounded),
      label: const Text('مصروف'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SearchField(
            hint: 'ابحث في المصروفات',
            onChanged: (v) {
              q = v;
              ctl.refresh();
            },
          ),
        ),
        FilterChips(
          options: const [('', 'الكل', null), ('paid', 'مدفوعة', null), ('due', 'مستحقة', null), ('overdue', 'متأخرة', null)],
          value: status,
          onChanged: (v) {
            setState(() => status = v);
            ctl.refresh();
          },
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: ctl,
            builder: (context, _) {
              final due = mapOf(ctl.meta['due']);
              return PagedList(
                controller: ctl,
                emptyIcon: Icons.money_off_rounded,
                header: ctl.meta.isEmpty
                    ? null
                    : StatGrid([
                        StatBox('المجموع', money(ctl.meta['sum']), icon: Icons.summarize_rounded, color: Brand.teal),
                        StatBox('مستحق', money(due['total']), icon: Icons.schedule_rounded, color: Brand.amber),
                        StatBox('متأخر', money(due['overdue']), icon: Icons.warning_amber_rounded, color: Brand.red),
                      ], columns: 3),
                itemBuilder: (context, e) => Card(
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: ListTile(
                    key: Key('exp_${e['id']}'),
                    leading: IconBox(
                      e['status'] == 'paid' ? Icons.check_circle_rounded : Icons.schedule_rounded,
                      color: e['overdue'] == true ? Brand.red : (e['status'] == 'paid' ? Brand.green : Brand.amber),
                    ),
                    title: Text(e['title'].toString()),
                    subtitle: Text(
                      [
                        e['category'] ?? 'بدون تصنيف',
                        e['status'] == 'paid' ? Fmt.date(e['spent_on'], time: false) : 'يستحق ${Fmt.date(e['due_date'] ?? e['spent_on'], time: false)}',
                        if (e['repeat'] != null && e['repeat'] != 'none') e['repeat_label'],
                      ].join(' · '),
                    ),
                    trailing: Text(money(e['amount']), style: const TextStyle(fontWeight: FontWeight.w800)),
                    onTap: () => _open(e),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );

  Future<void> _open(Map<String, dynamic> e) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(e['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${e['number'] ?? ''} · ${e['note'] ?? ''}'),
            ),
            if (e['status'] != 'paid') ListTile(key: const Key('exp_pay'), leading: const Icon(Icons.payments_rounded), title: const Text('دفع'), onTap: () => Navigator.pop(c, 'pay')),
            ListTile(leading: const Icon(Icons.edit_rounded), title: const Text('تعديل'), onTap: () => Navigator.pop(c, 'edit')),
            if (e['image'] != null) ListTile(leading: const Icon(Icons.image_rounded), title: const Text('صورة الفاتورة'), onTap: () => Navigator.pop(c, 'image')),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Brand.red),
              title: const Text('حذف', style: TextStyle(color: Brand.red)),
              onTap: () => Navigator.pop(c, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || v == null) return;
    final api = apiOf(context);
    if (v == 'image') {
      Pos.open(api.absolute(e['image'].toString()));
    } else if (v == 'edit') {
      if (await editExpense(context, e)) ctl.refresh();
    } else if (v == 'pay') {
      if (await payExpense(context, e)) ctl.refresh();
    } else if (v == 'delete' && await confirm(context, 'حذف المصروف؟', ok: 'حذف', danger: true)) {
      if (!mounted) return;
      if (await Pos.run(context, Pos.delete(context, 'expenses/${e['id']}')) != null) ctl.refresh();
    }
  }
}

Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _lists(BuildContext context) async {
  try {
    final r = await Future.wait([Pos.get(context, 'expense-categories'), Pos.get(context, 'accounts')]);
    return (listOf(r[0]['categories']).where((c) => c['is_active'] != false).toList(), listOf(r[1]['accounts']).where((a) => a['is_active'] != false).toList());
  } on ApiException catch (e) {
    toast(e.message, error: true);
    return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
  }
}

Future<bool> editExpense(BuildContext context, Map<String, dynamic>? e) async {
  final (cats, accounts) = await _lists(context);
  if (!context.mounted) return false;
  final title = TextEditingController(text: e?['title']?.toString() ?? '');
  final amount = TextEditingController(text: e == null ? '' : '${e['amount']}');
  final note = TextEditingController(text: e?['note']?.toString() ?? '');
  int? cat = e?['category_id'] == null ? null : n(e!['category_id']).toInt();
  int? account = e?['account_id'] == null ? (accounts.isEmpty ? null : n(accounts.first['id']).toInt()) : n(e!['account_id']).toInt();
  var status = e?['status']?.toString() ?? 'paid';
  var repeat = e?['repeat']?.toString() ?? 'none';
  var spent = e?['spent_on']?.toString() ?? today();
  String? due = e?['due_date']?.toString();
  final ok = await sheet<bool>(
    context,
    title: e == null ? 'مصروف جديد' : 'تعديل المصروف',
    builder: (c, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Field(title, 'البند (إيجار، رواتب، كهرباء…)'),
        Field(amount, 'المبلغ', number: true),
        DropdownButtonFormField<int?>(
          initialValue: cats.any((x) => n(x['id']).toInt() == cat) ? cat : null,
          decoration: const InputDecoration(labelText: 'التصنيف'),
          items: [
            const DropdownMenuItem(value: null, child: Text('بدون تصنيف')),
            for (final x in cats) DropdownMenuItem(value: n(x['id']).toInt(), child: Text(x['name'].toString())),
          ],
          onChanged: (v) => set(() => cat = v),
        ),
        const SizedBox(height: 12),
        Choice<String>(options: const [('paid', 'مدفوع', Icons.check_rounded), ('due', 'مستحق (يُدفع لاحقاً)', Icons.schedule_rounded)], value: status, onChanged: (v) => set(() => status = v)),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_rounded),
          title: Text('التاريخ: $spent'),
          onTap: () async {
            final d = await pickDate(c, spent);
            if (d != null) set(() => spent = d);
          },
        ),
        if (status == 'due')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_available_rounded),
            title: Text('موعد الدفع: ${due ?? 'اختر'}'),
            onTap: () async {
              final d = await pickDate(c, due);
              if (d != null) set(() => due = d);
            },
          ),
        if (status == 'paid' && accounts.isNotEmpty)
          DropdownButtonFormField<int?>(
            initialValue: accounts.any((x) => n(x['id']).toInt() == account) ? account : null,
            decoration: const InputDecoration(labelText: 'دُفع من حساب'),
            items: [for (final a in accounts) DropdownMenuItem(value: n(a['id']).toInt(), child: Text('${a['name']} (${moneyShort(a['balance'])})'))],
            onChanged: (v) => set(() => account = v),
          ),
        const SizedBox(height: 12),
        const Text('التكرار'),
        const SizedBox(height: 6),
        Choice<String>(options: [for (final r in repeatLabels.entries) (r.key, r.value, null)], value: repeat, onChanged: (v) => set(() => repeat = v)),
        const SizedBox(height: 12),
        Field(note, 'ملاحظة', lines: 2),
        FilledButton(key: const Key('exp_save'), onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final body = {
    'title': title.text.trim(),
    'amount': dbl(amount.text) ?? 0,
    'category_id': cat,
    'spent_on': spent,
    'status': status,
    'due_date': status == 'due' ? (due ?? spent) : null,
    'account_id': status == 'paid' ? account : null,
    'repeat': repeat,
    'note': note.text.trim(),
  };
  return await Pos.run(context, Pos.post(context, e == null ? 'expenses' : 'expenses/${e['id']}', body)) != null;
}

Future<bool> payExpense(BuildContext context, Map<String, dynamic> e) async {
  final (_, accounts) = await _lists(context);
  if (!context.mounted) return false;
  if (accounts.isEmpty) {
    toast('لا توجد حسابات (الصندوق/البنك). أضفها من لوحة التحكم.', error: true);
    return false;
  }
  var account = n(accounts.first['id']).toInt();
  var date = today();
  final amount = TextEditingController(text: '${e['amount']}');
  final ok = await sheet<bool>(
    context,
    title: 'دفع: ${e['title']}',
    builder: (c, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<int>(
          initialValue: account,
          decoration: const InputDecoration(labelText: 'من حساب'),
          items: [for (final a in accounts) DropdownMenuItem(value: n(a['id']).toInt(), child: Text('${a['name']} (${moneyShort(a['balance'])})'))],
          onChanged: (v) => set(() => account = v ?? account),
        ),
        const SizedBox(height: 12),
        Field(amount, 'المبلغ', number: true),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_rounded),
          title: Text('تاريخ الدفع: $date'),
          onTap: () async {
            final d = await pickDate(c, date);
            if (d != null) set(() => date = d);
          },
        ),
        FilledButton(key: const Key('exp_pay_ok'), onPressed: () => Navigator.pop(c, true), child: const Text('دفع')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  return await Pos.run(context, Pos.post(context, 'expenses/${e['id']}/pay', {'account_id': account, 'paid_on': date, 'amount': dbl(amount.text)})) != null;
}

/// تصنيفات المصروفات مع ميزانية الشهر
class ExpenseCategoriesScreen extends StatefulWidget {
  const ExpenseCategoriesScreen({super.key});

  @override
  State<ExpenseCategoriesScreen> createState() => _ExpenseCategoriesScreenState();
}

class _ExpenseCategoriesScreenState extends State<ExpenseCategoriesScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'expense-categories');

  Future<void> _edit(Map<String, dynamic>? c) async {
    final name = TextEditingController(text: c?['name']?.toString() ?? '');
    final budget = TextEditingController(text: c?['monthly_budget'] == null ? '' : '${c!['monthly_budget']}');
    var active = c?['is_active'] != false;
    final ok = await sheet<bool>(
      context,
      title: c == null ? 'تصنيف جديد' : 'تعديل التصنيف',
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Field(name, 'الاسم'),
          Field(budget, 'الميزانية الشهرية (اختياري)', number: true),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: active, onChanged: (v) => set(() => active = v), title: const Text('نشط')),
          FilledButton(key: const Key('cat_save'), onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await Pos.run(context, Pos.post(context, 'expense-categories', {'id': ?c?['id'], 'name': name.text.trim(), 'monthly_budget': dbl(budget.text), 'is_active': active}));
    if (r != null) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تصنيفات المصروفات')),
    floatingActionButton: FloatingActionButton(onPressed: () => _edit(null), child: const Icon(Icons.add_rounded)),
    body: body((d) {
      final cats = listOf(d['categories']);
      return ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 90),
        children: [
          StatGrid([
            StatBox('مصروف الشهر ${d['month'] ?? ''}', money(d['spent']), icon: Icons.payments_rounded, color: Brand.teal),
            StatBox('الميزانية', money(d['budget']), icon: Icons.savings_rounded, color: Brand.blue),
          ]),
          for (final c in cats)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: ListTile(
                title: Text(c['name'].toString()),
                subtitle: c['monthly_budget'] == null
                    ? Text('صرف ${money(c['spent'])}')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('صرف ${money(c['spent'])} من ${money(c['monthly_budget'])}'),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                            value: (n(c['used_pct']) / 100).clamp(0, 1).toDouble(),
                            color: c['over'] == true ? Brand.red : Brand.green,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ),
                trailing: c['is_active'] == false ? const Text('موقوف') : null,
                onTap: () => _edit(c),
              ),
            ),
        ],
      );
    }),
  );
}
