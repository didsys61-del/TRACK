import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const url = String.fromEnvironment('SUPABASE_URL');
const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: url, publishableKey: key);
  runApp(const TrackApp());
}
final db = Supabase.instance.client;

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
  @override State<LoginPage> createState()=>_LoginPageState();
}
class _LoginPageState extends State<LoginPage> {
  final email=TextEditingController(), password=TextEditingController();
  bool register=false, busy=false; String? error;
  Future<void> submit() async {
    setState(()=>{busy=true,error=null});
    try {
      if(register) {
        await db.auth.signUp(email:email.text.trim(),password:password.text);
      } else {
        await db.auth.signInWithPassword(email:email.text.trim(),password:password.text);
      }
    } on AuthException catch(e){error=e.message;}
    catch(e){error='تعذر الاتصال. تحقق من الإنترنت وحاول مجدداً.';}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){email.dispose();password.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(
    body:SafeArea(child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(
      constraints:const BoxConstraints(maxWidth:420),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Icon(Icons.local_shipping_rounded,size:68,color:Color(0xFF246BFD)),
        const Text('TRACK',textAlign:TextAlign.center,style:TextStyle(fontSize:34,fontWeight:FontWeight.w900)),
        const SizedBox(height:28),
        Text(register?'إنشاء حساب جديد':'مرحباً بعودتك',style:const TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
        const SizedBox(height:16),
        TextField(controller:email,keyboardType:TextInputType.emailAddress,decoration:const InputDecoration(labelText:'البريد الإلكتروني',border:OutlineInputBorder())),
        const SizedBox(height:12),
        TextField(controller:password,obscureText:true,decoration:const InputDecoration(labelText:'كلمة المرور',border:OutlineInputBorder())),
        if(error!=null) Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:const TextStyle(color:Colors.red))),
        const SizedBox(height:16),
        FilledButton(onPressed:busy?null:submit,child:Text(busy?'يرجى الانتظار':register?'إنشاء الحساب':'تسجيل الدخول')),
        TextButton(onPressed:()=>setState(()=>register=!register),child:Text(register?'لديك حساب؟ تسجيل الدخول':'مستخدم جديد؟ إنشاء حساب')),
      ]),
    )))),
  );
}
class DeliveriesPage extends StatefulWidget {
  const DeliveriesPage({super.key});
  @override State<DeliveriesPage> createState()=>_DeliveriesPageState();
}
class _DeliveriesPageState extends State<DeliveriesPage> {
  late final stream=db.from('deliveries').stream(primaryKey:['id']).order('created_at',ascending:false);
  Future<void> signOut()=>db.auth.signOut();
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('TRACK • التوصيل'),actions:[IconButton(onPressed:signOut,icon:const Icon(Icons.logout))]),
    floatingActionButton:FloatingActionButton.extended(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const NewDeliveryPage())),icon:const Icon(Icons.add),label:const Text('طلب توصيل')),
    body:StreamBuilder<List<Map<String,dynamic>>>(stream:stream,builder:(context,s){
      if(s.hasError)return Center(child:Text('تعذر تحميل الطلبات: ${s.error}'));
      if(!s.hasData)return const Center(child:CircularProgressIndicator());
      final rows=s.data!;
      if(rows.isEmpty)return const Center(child:Text('لا توجد طلبات توصيل حتى الآن'));
      return ListView.builder(padding:const EdgeInsets.all(12),itemCount:rows.length,itemBuilder:(context,i){
        final d=rows[i]; return Card(child:ListTile(
          leading:const CircleAvatar(child:Icon(Icons.local_shipping_outlined)),
          title:Text(d['tracking_number']?.toString()??'طلب توصيل'),
          subtitle:Text('${d['dropoff_address']??''}\nالحالة: ${d['status']??'pending'}'),
          isThreeLine:true,
        ));
      });
    }),
  );
}
class NewDeliveryPage extends StatefulWidget {
  const NewDeliveryPage({super.key});
  @override State<NewDeliveryPage> createState()=>_NewDeliveryPageState();
}
class _NewDeliveryPageState extends State<NewDeliveryPage>{
  final recipient=TextEditingController(),phone=TextEditingController(),pickup=TextEditingController(),dropoff=TextEditingController();
  String? company; bool busy=false; String? error;
  Future<List<Map<String,dynamic>>> getCompanies()=>db.from('companies').select('id,name').eq('is_active',true).order('name');
  Future<void> save() async{
    if(company==null||[recipient.text,phone.text,pickup.text,dropoff.text].any((x)=>x.trim().isEmpty)){setState(()=>error='يرجى إكمال جميع الحقول واختيار شركة');return;}
    setState(()=>{busy=true,error=null});
    try{
      await db.from('deliveries').insert({
        'tracking_number':'TRK${DateTime.now().millisecondsSinceEpoch}',
        'company_id':company,'customer_id':db.auth.currentUser!.id,
        'recipient_name':recipient.text.trim(),'recipient_phone':phone.text.trim(),
        'pickup_address':pickup.text.trim(),'dropoff_address':dropoff.text.trim(),
      });
      if(mounted)Navigator.pop(context);
    }on PostgrestException catch(e){setState(()=>error=e.message);}
    catch(e){setState(()=>error='تعذر إنشاء الطلب. حاول مجدداً.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){recipient.dispose();phone.dispose();pickup.dispose();dropoff.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('طلب توصيل جديد')),
    body:FutureBuilder<List<Map<String,dynamic>>>(future:getCompanies(),builder:(context,s){
      if(!s.hasData)return const Center(child:CircularProgressIndicator());
      final list=s.data!;
      return ListView(padding:const EdgeInsets.all(18),children:[
        DropdownButtonFormField<String>(value:company,decoration:const InputDecoration(labelText:'شركة التوصيل'),items:list.map((c)=>DropdownMenuItem(value:c['id'].toString(),child:Text(c['name'].toString()))).toList(),onChanged:(v)=>setState(()=>company=v)),
        const SizedBox(height:12),
        for(final item in <(TextEditingController,String)>[(recipient,'اسم المستلم'),(phone,'رقم الهاتف'),(pickup,'عنوان الاستلام'),(dropoff,'عنوان التسليم')]) ...[
          TextField(controller:item.$1,decoration:InputDecoration(labelText:item.$2,border:const OutlineInputBorder())),
          const SizedBox(height:12),
        ],
        if(error!=null)Text(error!,style:const TextStyle(color:Colors.red)),
        FilledButton(onPressed:busy||list.isEmpty?null:save,child:Text(busy?'جارٍ الحفظ':'إرسال الطلب')),
        if(list.isEmpty)const Text('لا توجد شركات نشطة بعد.'),
      ]);
    }),
  );
}
