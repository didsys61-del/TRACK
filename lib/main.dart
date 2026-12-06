import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'track_features.dart';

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

class Gate extends StatefulWidget {
  const Gate({super.key});
  @override State<Gate> createState() => _GateState();
}
class _GateState extends State<Gate> {
  bool _checking = true, _unlocked = false;
  final _auth = LocalAuthentication();
  @override void initState() { super.initState(); _checkBiometricLock(); }
  Future<void> _checkBiometricLock() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool('track_biometric_enabled') ?? false;
    if (!enabled || db.auth.currentSession == null) {
      if (mounted) setState(() { _checking = false; _unlocked = true; });
      return;
    }
    if (mounted) setState(() => _checking = true);
    try {
      final supported = await _auth.isDeviceSupported();
      final available = await _auth.getAvailableBiometrics();
      final ok = supported && available.isNotEmpty && await _auth.authenticate(
        localizedReason: 'تحقق من هويتك لفتح تطبيق TRACK',
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
      if (mounted) setState(() { _unlocked = ok; _checking = false; });
    } catch (_) {
      if (mounted) setState(() { _unlocked = false; _checking = false; });
    }
  }
  @override Widget build(BuildContext context) => StreamBuilder<AuthState>(
    stream: db.auth.onAuthStateChange,
    builder: (context, _) {
      if (db.auth.currentSession == null) return const LoginPage();
      if (_checking) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      if (!_unlocked) return Scaffold(body: SafeArea(child: Center(child: Padding(
        padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.fingerprint, size: 64), const SizedBox(height: 12),
          const Text('التطبيق مقفل بالتحقق البيومتري', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16), FilledButton.icon(onPressed: _checkBiometricLock, icon: const Icon(Icons.lock_open), label: const Text('إعادة المحاولة')),
          TextButton(onPressed: () async { await db.auth.signOut(); }, child: const Text('تسجيل الخروج')),
        ]),
      ))));
      return const DeliveriesPage();
    },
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
      IconButton(tooltip: 'إعدادات الدخول', icon: const Icon(Icons.security), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SecuritySettingsPage()))),
      const TrackFeatureMenu(),
      FutureBuilder<dynamic>(future: db.rpc('is_track_platform_admin'), builder: (context, snap) {
        if (snap.data != true) return const SizedBox.shrink();
        return Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'إنشاء شركة', icon: const Icon(Icons.business_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateCompanyPage()))),
          IconButton(tooltip: 'إنشاء حساب موظف', icon: const Icon(Icons.person_add_alt_1), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateStaffPage()))),
        ]);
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

class SecuritySettingsPage extends StatefulWidget {
  const SecuritySettingsPage({super.key});
  @override State<SecuritySettingsPage> createState() => _SecuritySettingsPageState();
}
class _SecuritySettingsPageState extends State<SecuritySettingsPage> {
  final _auth = LocalAuthentication();
  bool _enabled = false, _loading = true, _supported = false;
  String _methodLabel = 'بصمة الإصبع أو التعرف على الوجه حسب دعم الهاتف';
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    bool supported = false; List<BiometricType> types = [];
    try { supported = await _auth.isDeviceSupported(); types = await _auth.getAvailableBiometrics(); } catch (_) {}
    if (!mounted) return;
    setState(() {
      _enabled = prefs.getBool('track_biometric_enabled') ?? false;
      _supported = supported && types.isNotEmpty;
      if (types.contains(BiometricType.face)) _methodLabel = 'التعرف على الوجه';
      else if (types.contains(BiometricType.fingerprint)) _methodLabel = 'بصمة الإصبع';
      else if (types.contains(BiometricType.strong)) _methodLabel = 'التحقق البيومتري الآمن';
      _loading = false;
    });
  }
  Future<void> _setEnabled(bool value) async {
    if (value) {
      try {
        final ok = await _auth.authenticate(
          localizedReason: 'تحقق من هويتك لتفعيل الدخول بالبصمة أو الوجه',
          options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
        );
        if (!ok) return;
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر استخدام التحقق البيومتري على هذا الهاتف.')));
        return;
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('track_biometric_enabled', value);
    if (mounted) setState(() => _enabled = value);
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الأمان وتسجيل الدخول')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(18), children: [
      Card(child: SwitchListTile(
        secondary: Icon(_methodLabel.contains('وجه') ? Icons.face : Icons.fingerprint, size: 32),
        title: const Text('الدخول بالبصمة أو الوجه'),
        subtitle: Text(_supported ? 'متاح على هذا الهاتف: $_methodLabel' : 'هذا الهاتف لا يوفر تحققاً بيومترياً متاحاً داخل التطبيق.'),
        value: _enabled && _supported,
        onChanged: _supported ? _setEnabled : null,
      )),
      const SizedBox(height: 12),
      const ListTile(leading: Icon(Icons.verified_user_outlined), title: Text('تسجيل الدخول لمرة واحدة'), subtitle: Text('تبقى جلسة حسابك محفوظة على هذا الجهاز عند إغلاق التطبيق وفتحه مجدداً. لن تحتاج إلى كلمة المرور كل مرة ما دامت الجلسة صالحة ولم تسجل الخروج.')),
      const ListTile(leading: Icon(Icons.lock_outline), title: Text('حماية الحساب'), subtitle: Text('عند تفعيل التحقق البيومتري سيُطلب إثبات الهوية عند فتح التطبيق. يمكنك تعطيله من هذه الصفحة بعد فتح التطبيق.')),
    ]),
  );
}


class CreateCompanyPage extends StatefulWidget {
  const CreateCompanyPage({super.key});
  @override State<CreateCompanyPage> createState() => _CreateCompanyPageState();
}
class _CreateCompanyPageState extends State<CreateCompanyPage> {
  final name = TextEditingController(), address = TextEditingController(), phone = TextEditingController();
  bool busy = false;
  String? error;
  Future<void> create() async {
    final companyName = name.text.trim();
    if (companyName.length < 2) { setState(() => error = 'أدخل اسم الشركة.'); return; }
    setState(() { busy = true; error = null; });
    try {
      final user = db.auth.currentUser;
      if (user == null) throw Exception('انتهت جلسة الدخول.');
      final existing = await db.from('profiles').select('id').eq('id', user.id).maybeSingle();
      if (existing == null) {
        final metadata = user.userMetadata ?? <String, dynamic>{};
        final username = (metadata['username'] ?? user.email?.split('@').first ?? 'admin').toString();
        final fullName = (metadata['full_name'] ?? username).toString();
        await db.from('profiles').insert({'id': user.id, 'username': username, 'full_name': fullName});
      }
      final slug = 'track-' + DateTime.now().millisecondsSinceEpoch.toString();
      final company = await db.from('companies').insert({
        'name': companyName,
        'slug': slug,
        'address': address.text.trim().isEmpty ? null : address.text.trim(),
        'support_phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
        'is_active': true,
      }).select('id').single();
      await db.from('company_members').insert({
        'company_id': company['id'],
        'user_id': user.id,
        'role': 'owner',
        'is_active': true,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء الشركة وربط حسابك كمالك لها.')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override void dispose() { name.dispose(); address.dispose(); phone.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إنشاء شركة توصيل')),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      const Text('أنشئ الشركة الأولى، وسيتم ربط حساب المدير الحالي بها كمالك. لن يتم تعديل أو حذف أي شركة أو بيانات موجودة.'),
      const SizedBox(height: 16),
      TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الشركة', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: address, decoration: const InputDecoration(labelText: 'العنوان (اختياري)', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف (اختياري)', border: OutlineInputBorder())),
      if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(error!, style: const TextStyle(color: Colors.red))),
      const SizedBox(height: 16),
      FilledButton(onPressed: busy ? null : create, child: Text(busy ? 'جارٍ إنشاء الشركة...' : 'إنشاء الشركة وربط حسابي')),
    ]),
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
