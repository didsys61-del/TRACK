import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

const url = String.fromEnvironment('SUPABASE_URL');
const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const apiUrl = String.fromEnvironment('TRACK_API_URL');
final db = Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!url.startsWith('https://')) {
    throw StateError(
      'SUPABASE_URL must use HTTPS',
    );
  }
  if (key.isEmpty) {
    throw StateError(
      'SUPABASE_PUBLISHABLE_KEY is required',
    );
  }
  await Supabase.initialize(url: url, publishableKey: key);
  runApp(const TrackApp());
}

class TrackApp extends StatelessWidget {
  const TrackApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TRACK', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF246BFD)),
    home: const Gate(),
  );
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
    stream: db.auth.onAuthStateChange,
    builder: (context, _) => db.auth.currentSession == null ? const LoginPage() : const DeliveriesPage(),
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override State<LoginPage> createState() => _LoginPageState();
}
class _LoginPageState extends State<LoginPage> {
  final username = TextEditingController(), password = TextEditingController();
  bool busy = false; String? error;
  Future<void> submit() async {
    final name = username.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{2,31}$').hasMatch(name)) {
      setState(() => error = 'أدخل اسم مستخدم صحيحاً (3 إلى 32 حرفاً).'); return;
    }
    setState(() { busy = true; error = null; });
    try {
      await db.auth.signInWithPassword(email: '$name@users.track.invalid', password: password.text);
    } on AuthException catch (e) { setState(() => error = e.message); }
    catch (_) { setState(() => error = 'تعذر الاتصال. تحقق من الإنترنت وحاول مجدداً.'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override void dispose() { username.dispose(); password.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Icon(Icons.local_shipping_rounded, size: 68, color: Color(0xFF246BFD)),
        const Text('TRACK', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
        const SizedBox(height: 28),
        const Text('تسجيل الدخول', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('استخدم اسم المستخدم وكلمة المرور اللذين سلّمهما لك مسؤول النظام.'),
        const SizedBox(height: 18),
        TextField(controller: username, autocorrect: false, decoration: const InputDecoration(labelText: 'اسم المستخدم', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور', border: OutlineInputBorder())),
        if (error != null) Padding(padding: const EdgeInsets.all(8), child: Text(error!, style: const TextStyle(color: Colors.red))),
        const SizedBox(height: 16),
        FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'يرجى الانتظار' : 'تسجيل الدخول')),
      ]),
    )))),
  );
}

class DeliveriesPage extends StatelessWidget {
  const DeliveriesPage({super.key});
  Future<void> signOut() => db.auth.signOut();
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('TRACK • التوصيل'), actions: [
      FutureBuilder<dynamic>(future: db.rpc('is_track_platform_admin'), builder: (context, snap) {
        if (snap.data == true) return IconButton(tooltip: 'إنشاء حساب موظف', icon: const Icon(Icons.person_add_alt_1), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateStaffPage())));
        return const SizedBox.shrink();
      }),
      IconButton(onPressed: signOut, icon: const Icon(Icons.logout)),
    ]),
    body: StreamBuilder<List<Map<String, dynamic>>>(
      stream: db.from('deliveries').stream(primaryKey: ['id']).order('created_at', ascending: false),
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('تعذر تحميل الطلبات: ${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final rows = s.data!;
        if (rows.isEmpty) return const Center(child: Text('لا توجد طلبات توصيل حتى الآن'));
        return ListView.builder(padding: const EdgeInsets.all(12), itemCount: rows.length, itemBuilder: (context, i) {
          final d = rows[i];
          return Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.local_shipping_outlined)),
            title: Text(d['tracking_number']?.toString() ?? 'طلب توصيل'),
            subtitle: Text('${d['dropoff_address'] ?? ''}\nالحالة: ${d['status'] ?? 'pending'}'), isThreeLine: true));
        });
      },
    ),
  );
}

class CreateStaffPage extends StatefulWidget {
  const CreateStaffPage({super.key});
  @override State<CreateStaffPage> createState() => _CreateStaffPageState();
}
class _CreateStaffPageState extends State<CreateStaffPage> {
  final username = TextEditingController(), password = TextEditingController();
  String role = 'courier'; String? companyId, error; bool busy = false;
  late Future<List<Map<String,dynamic>>> companies = db.from('companies').select('id,name').eq('is_active', true).order('name');
  Future<void> create() async {
    final name = username.text.trim().toLowerCase(), pass = password.text;
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{2,31}$').hasMatch(name)) { setState(() => error = 'اسم المستخدم يجب أن يكون من 3 إلى 32 حرفاً إنجليزياً أو رقماً.'); return; }
    if (pass.length < 10) { setState(() => error = 'كلمة المرور يجب ألا تقل عن 10 أحرف.'); return; }
    if (companyId == null) { setState(() => error = 'اختر شركة التوصيل أولاً.'); return; }
    setState(() { busy = true; error = null; });
    try {
      final session = db.auth.currentSession;
      if (session == null) throw Exception('انتهت جلسة المسؤول، سجّل الدخول مجدداً.');
      final response = await http.post(Uri.parse('$apiUrl/admin/users'),
        headers: {'content-type':'application/json','authorization':'Bearer ${session.accessToken}'},
        body: jsonEncode({'username':name,'password':pass,'role':role,'company_id':companyId}));
      final data = jsonDecode(response.body) as Map<String,dynamic>;
      if (response.statusCode != 201) throw Exception(data['error'] ?? 'تعذر إنشاء الحساب.');
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
        title: const Text('تم إنشاء الحساب'),
        content: SelectableText('اسم المستخدم: $name\nكلمة المرور: $pass\nالدور: ${role == 'courier' ? 'مندوب توصيل' : 'موظف'}\n\nسلّم بيانات الدخول لصاحب الحساب بطريقة آمنة.'),
        actions: [TextButton(onPressed: () { Clipboard.setData(ClipboardData(text: 'اسم المستخدم: $name\nكلمة المرور: $pass')); Navigator.pop(dialogContext); }, child: const Text('نسخ بيانات الدخول')),
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
      ));
      if (mounted) { username.clear(); password.clear(); }
    } catch (e) { if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', '')); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override void dispose() { username.dispose(); password.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إنشاء حساب موظف أو مندوب')),
    body: FutureBuilder<List<Map<String,dynamic>>>(future: companies, builder: (context, snap) {
      if (snap.hasError) return Center(child: Text('تعذر تحميل الشركات: ${snap.error}'));
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      final list = snap.data!;
      return ListView(padding: const EdgeInsets.all(18), children: [
        const Text('هذه الشاشة للمسؤول فقط. أنشئ بيانات الدخول ثم سلّمها للموظف أو المندوب.'),
        const SizedBox(height: 16),
        TextField(controller: username, autocorrect: false, decoration: const InputDecoration(labelText: 'اسم المستخدم', helperText: '3–32: أحرف إنجليزية وأرقام و . _ -', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور', helperText: '10 أحرف على الأقل', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: role, decoration: const InputDecoration(labelText: 'نوع الحساب'), items: const [
          DropdownMenuItem(value: 'courier', child: Text('مندوب توصيل')),
          DropdownMenuItem(value: 'dispatcher', child: Text('موظف')),
        ], onChanged: busy ? null : (v) { if (v != null) setState(() => role = v); }),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: companyId, decoration: const InputDecoration(labelText: 'شركة التوصيل'), items: list.map((c) => DropdownMenuItem<String>(value: c['id'].toString(), child: Text(c['name'].toString()))).toList(), onChanged: busy ? null : (v) => setState(() => companyId = v)),
        if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(error!, style: const TextStyle(color: Colors.red))),
        const SizedBox(height: 16),
        FilledButton(onPressed: busy || list.isEmpty ? null : create, child: Text(busy ? 'جارٍ إنشاء الحساب...' : 'إنشاء الحساب')),
        if (list.isEmpty) const Text('لا توجد شركات نشطة. أنشئ أو فعّل شركة أولاً.'),
      ]);
    }),
  );
}
