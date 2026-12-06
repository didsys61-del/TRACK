import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

const apiUrl = String.fromEnvironment('TRACK_API_URL');
const storage = FlutterSecureStorage();
const tokenKey = 'track_access_token';

class TrackAuth extends ChangeNotifier {
  String? token;
  Map<String,dynamic>? user;
  bool ready = false;
  Future<void> initialize() async {
    token = await storage.read(key: tokenKey);
    if (token != null) {
      try {
        final r = await http.get(Uri.parse('$apiUrl/api/auth/me'), headers: {'authorization':'Bearer $token'});
        if (r.statusCode == 200) user = Map<String,dynamic>.from(jsonDecode(r.body)['user']);
        else { await storage.delete(key: tokenKey); token = null; }
      } catch (_) {}
    }
    ready = true; notifyListeners();
  }
  Future<String?> login(String name,String password) async {
    try {
      final r = await http.post(Uri.parse('$apiUrl/api/auth/login'),headers:{'content-type':'application/json'},
        body:jsonEncode({'username':name.trim().toLowerCase(),'password':password}));
      final d = jsonDecode(r.body) as Map<String,dynamic>;
      if(r.statusCode != 200) return d['error']?.toString() ?? 'تعذر تسجيل الدخول';
      token = d['token']?.toString(); user = Map<String,dynamic>.from(d['user']);
      if(token == null) return 'استجابة الخادم غير مكتملة';
      await storage.write(key:tokenKey,value:token); notifyListeners(); return null;
    } catch (_) { return 'تعذر الاتصال بالخادم. تحقق من الإنترنت.'; }
  }
  Future<void> logout() async {
    final old = token; token=null; user=null; await storage.delete(key:tokenKey);
    if(old!=null) { try { await http.post(Uri.parse('$apiUrl/api/auth/logout'),headers:{'authorization':'Bearer $old'}); } catch (_) {} }
    notifyListeners();
  }
  Map<String,String> get headers => {'content-type':'application/json',if(token!=null)'authorization':'Bearer $token'};
}
final auth=TrackAuth();

Future<Map<String,dynamic>> apiGet(String path) async {
  final r=await http.get(Uri.parse('$apiUrl$path'),headers:auth.headers);
  final d=jsonDecode(r.body) as Map<String,dynamic>;
  if(r.statusCode!=200) throw Exception(d['error']??'تعذر جلب البيانات');
  return d;
}
Future<Map<String,dynamic>> apiPost(String path,Map<String,dynamic> body) async {
  final r=await http.post(Uri.parse('$apiUrl$path'),headers:auth.headers,body:jsonEncode(body));
  final d=jsonDecode(r.body) as Map<String,dynamic>;
  if(r.statusCode<200||r.statusCode>=300) throw Exception(d['error']??'تعذر تنفيذ العملية');
  return d;
}
Future<void> main() async { WidgetsFlutterBinding.ensureInitialized(); await auth.initialize(); runApp(const TrackApp()); }

class TrackApp extends StatelessWidget {
  const TrackApp({super.key});
  @override Widget build(BuildContext context)=>MaterialApp(title:'TRACK',debugShowCheckedModeBanner:false,
    theme:ThemeData(useMaterial3:true,colorSchemeSeed:const Color(0xFF246BFD)),home:const Gate());
}
class Gate extends StatelessWidget {
  const Gate({super.key});
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:auth,builder:(context,_){
    if(!auth.ready)return const Scaffold(body:Center(child:CircularProgressIndicator()));
    return auth.user==null?const LoginPage():const DeliveriesPage();
  });
}
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override State<LoginPage> createState()=>_LoginPageState();
}
class _LoginPageState extends State<LoginPage> {
  final username=TextEditingController(),password=TextEditingController(); bool busy=false; String? error;
  Future<void> submit() async {
    final name=username.text.trim().toLowerCase();
    if(!RegExp(r'^[a-z0-9][a-z0-9._-]{2,31}$').hasMatch(name)){setState(()=>error='أدخل اسم مستخدم صحيحاً (3 إلى 32 حرفاً).');return;}
    setState(() { busy = true; error = null; });
    final result=await auth.login(name,password.text);
    if(mounted)setState(() { busy = false; error = result; });
  }
  @override void dispose(){username.dispose();password.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(
    constraints:const BoxConstraints(maxWidth:420),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const Icon(Icons.local_shipping_rounded,size:68,color:Color(0xFF246BFD)),
      const Text('TRACK',textAlign:TextAlign.center,style:TextStyle(fontSize:34,fontWeight:FontWeight.w900)),
      const SizedBox(height:28),const Text('تسجيل الدخول',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),const Text('استخدم اسم المستخدم وكلمة المرور اللذين سلّمهما لك مسؤول النظام.'),
      const SizedBox(height:18),TextField(controller:username,autocorrect:false,decoration:const InputDecoration(labelText:'اسم المستخدم',border:OutlineInputBorder())),
      const SizedBox(height:12),TextField(controller:password,obscureText:true,decoration:const InputDecoration(labelText:'كلمة المرور',border:OutlineInputBorder())),
      if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:const TextStyle(color:Colors.red))),
      const SizedBox(height:16),FilledButton(onPressed:busy?null:submit,child:Text(busy?'يرجى الانتظار':'تسجيل الدخول')),
    ]))))));
}
class DeliveriesPage extends StatefulWidget {
  const DeliveriesPage({super.key});
  @override State<DeliveriesPage> createState()=>_DeliveriesPageState();
}
class _DeliveriesPageState extends State<DeliveriesPage> {
  late Future<List<Map<String,dynamic>>> deliveries=load();
  Future<List<Map<String,dynamic>>> load() async {final d=await apiGet('/api/deliveries');return List<Map<String,dynamic>>.from(d['deliveries']??[]);}
  Future<void> refresh() async {final f=load();setState(()=>deliveries=f);await f;}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('TRACK • التوصيل'),actions:[
    if(auth.user?['role']=='platform_admin')IconButton(tooltip:'إضافة شركة',icon:const Icon(Icons.add_business),
      onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const CreateCompanyPage())).then((_)=>refresh())),
    if(auth.user?['role']=='platform_admin')IconButton(tooltip:'إنشاء حساب موظف',icon:const Icon(Icons.person_add_alt_1),
      onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const CreateStaffPage())).then((_)=>refresh())),
    IconButton(onPressed:refresh,icon:const Icon(Icons.refresh)),IconButton(onPressed:auth.logout,icon:const Icon(Icons.logout)),
  ]),body:FutureBuilder<List<Map<String,dynamic>>>(future:deliveries,builder:(context,s){
    if(s.hasError)return Center(child:Padding(padding:const EdgeInsets.all(24),child:Text('تعذر تحميل الطلبات: '+s.error.toString())));
    if(!s.hasData)return const Center(child:CircularProgressIndicator());
    final rows=s.data!;if(rows.isEmpty)return const Center(child:Text('لا توجد طلبات توصيل حتى الآن'));
    return RefreshIndicator(onRefresh:refresh,child:ListView.builder(padding:const EdgeInsets.all(12),itemCount:rows.length,itemBuilder:(context,i){
      final d=rows[i];return Card(child:ListTile(leading:const CircleAvatar(child:Icon(Icons.local_shipping_outlined)),
        title:Text(d['tracking_number']?.toString()??'طلب توصيل'),
        subtitle:Text((d['dropoff_address']??'').toString()+'\nالحالة: '+(d['status']??'pending').toString()),isThreeLine:true));
    }));
  }));
}
class CreateStaffPage extends StatefulWidget {
  const CreateStaffPage({super.key});
  @override State<CreateStaffPage> createState()=>_CreateStaffPageState();
}
class _CreateStaffPageState extends State<CreateStaffPage> {
  final username=TextEditingController(),password=TextEditingController();String role='courier';String? companyId,error;bool busy=false;
  late Future<List<Map<String,dynamic>>> companies=loadCompanies();
  Future<List<Map<String,dynamic>>> loadCompanies() async {final d=await apiGet('/api/companies');return List<Map<String,dynamic>>.from(d['companies']??[]);}
  Future<void> create() async {
    final name=username.text.trim().toLowerCase(),pass=password.text;
    if(!RegExp(r'^[a-z0-9][a-z0-9._-]{2,31}$').hasMatch(name)){setState(()=>error='اسم المستخدم يجب أن يكون من 3 إلى 32 حرفاً.');return;}
    if(pass.length<10){setState(()=>error='كلمة المرور يجب ألا تقل عن 10 أحرف.');return;}
    if(companyId==null){setState(()=>error='اختر شركة التوصيل أولاً.');return;}
    setState(() { busy = true; error = null; });
    try {
      await apiPost('/admin/users',{'username':name,'password':pass,'role':role,'company_id':companyId});
      if(!mounted)return;
      await showDialog<void>(context:context,builder:(dc)=>AlertDialog(title:const Text('تم إنشاء الحساب'),
        content:SelectableText('اسم المستخدم: '+name+'\nكلمة المرور: '+pass+'\nالدور: '+(role=='courier'?'مندوب توصيل':'موظف')+'\n\nسلّم بيانات الدخول لصاحب الحساب بطريقة آمنة.'),
        actions:[
          TextButton(onPressed:(){Clipboard.setData(ClipboardData(text:'اسم المستخدم: '+name+'\nكلمة المرور: '+pass));Navigator.pop(dc);},child:const Text('نسخ بيانات الدخول')),
          TextButton(onPressed:()=>Navigator.pop(dc),child:const Text('إغلاق'))
        ]));
      if(mounted){username.clear();password.clear();}
    } catch(e) {if(mounted)setState(()=>error=e.toString().replaceFirst('Exception: ',''));}
    finally {if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){username.dispose();password.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('إنشاء حساب موظف أو مندوب')),
    body:FutureBuilder<List<Map<String,dynamic>>>(future:companies,builder:(context,s){
      if(s.hasError)return Center(child:Text('تعذر تحميل الشركات: '+s.error.toString()));
      if(!s.hasData)return const Center(child:CircularProgressIndicator());
      final list=s.data!;
      return ListView(padding:const EdgeInsets.all(18),children:[
        const Text('هذه الشاشة للمسؤول فقط. أنشئ بيانات الدخول ثم سلّمها للموظف أو المندوب.'),
        const SizedBox(height:16),TextField(controller:username,autocorrect:false,decoration:const InputDecoration(labelText:'اسم المستخدم',helperText:'3–32: أحرف إنجليزية وأرقام و . _ -',border:OutlineInputBorder())),
        const SizedBox(height:12),TextField(controller:password,obscureText:true,decoration:const InputDecoration(labelText:'كلمة المرور',helperText:'10 أحرف على الأقل',border:OutlineInputBorder())),
        const SizedBox(height:12),DropdownButtonFormField<String>(value:role,decoration:const InputDecoration(labelText:'نوع الحساب'),items:const[
          DropdownMenuItem(value:'courier',child:Text('مندوب توصيل')),DropdownMenuItem(value:'dispatcher',child:Text('موظف'))],
          onChanged:busy?null:(v){if(v!=null)setState(()=>role=v);}),
        const SizedBox(height:12),DropdownButtonFormField<String>(value:companyId,decoration:const InputDecoration(labelText:'شركة التوصيل'),
          items:list.map((c)=>DropdownMenuItem<String>(value:c['id'].toString(),child:Text(c['name'].toString()))).toList(),
          onChanged:busy?null:(v)=>setState(()=>companyId=v)),
        if(error!=null)Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(error!,style:const TextStyle(color:Colors.red))),
        const SizedBox(height:16),FilledButton(onPressed:busy||list.isEmpty?null:create,child:Text(busy?'جارٍ إنشاء الحساب...':'إنشاء الحساب')),
        if(list.isEmpty)const Text('لا توجد شركات نشطة. يجب إضافة الشركات إلى قاعدة البيانات أولاً.'),
      ]);
    }));
}

class CreateCompanyPage extends StatefulWidget {
  const CreateCompanyPage({super.key});
  @override State<CreateCompanyPage> createState()=>_CreateCompanyPageState();
}
class _CreateCompanyPageState extends State<CreateCompanyPage> {
  final name=TextEditingController(),phone=TextEditingController(),address=TextEditingController();
  bool busy=false;String? error;
  Future<void> save() async {
    if(name.text.trim().length<2){setState(()=>error='أدخل اسم الشركة (حرفان على الأقل).');return;}
    setState(() { busy = true; error = null; });
    try {
      await apiPost('/admin/companies',{'name':name.text.trim(),'phone':phone.text.trim(),'address':address.text.trim()});
      if(mounted)Navigator.pop(context);
    } catch(e) {if(mounted)setState(()=>error=e.toString().replaceFirst('Exception: ',''));}
    finally {if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){name.dispose();phone.dispose();address.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('إضافة شركة توصيل')),
    body:ListView(padding:const EdgeInsets.all(18),children:[
      TextField(controller:name,decoration:const InputDecoration(labelText:'اسم الشركة',border:OutlineInputBorder())),
      const SizedBox(height:12),TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'رقم الهاتف (اختياري)',border:OutlineInputBorder())),
      const SizedBox(height:12),TextField(controller:address,decoration:const InputDecoration(labelText:'العنوان (اختياري)',border:OutlineInputBorder())),
      if(error!=null)Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(error!,style:const TextStyle(color:Colors.red))),
      const SizedBox(height:16),FilledButton(onPressed:busy?null:save,child:Text(busy?'جارٍ الحفظ...':'حفظ الشركة')),
    ]));
}
