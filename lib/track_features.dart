import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _dbx=Supabase.instance.client;
const _baghdad=LatLng(33.3152,44.3661);
Future<Map<String,dynamic>> _member() async {
 final uid=_dbx.auth.currentUser?.id;if(uid==null)throw Exception('سجّل الدخول أولاً.');
 final rows=await _dbx.from('company_members').select('company_id,role').eq('user_id',uid).eq('is_active',true).limit(1);
 if(rows.isEmpty)throw Exception('لا يوجد ارتباط نشط بشركة.');return Map<String,dynamic>.from(rows.first);
}
bool _manager(String r)=>const {'owner','admin','dispatcher'}.contains(r);
double _km(double a,double b,double c,double d){const r=6371.0;final x=(c-a)*math.pi/180,y=(d-b)*math.pi/180;final h=math.sin(x/2)*math.sin(x/2)+math.cos(a*math.pi/180)*math.cos(c*math.pi/180)*math.sin(y/2)*math.sin(y/2);return r*2*math.atan2(math.sqrt(h),math.sqrt(1-h));}
List<LatLng> _points(Map<String,dynamic> z){final raw=z['polygon'];if(raw is! List)return [];return raw.map((v){final m=Map<String,dynamic>.from(v as Map);return LatLng((m['lat'] as num).toDouble(),(m['lng'] as num).toDouble());}).toList();}
bool _inside(LatLng p,List<LatLng> poly){var yes=false;if(poly.length<3)return false;var j=poly.length-1;for(var i=0;i<poly.length;i++){final a=poly[i],b=poly[j];if(((a.latitude>p.latitude)!=(b.latitude>p.latitude))&&p.longitude<(b.longitude-a.longitude)*(p.latitude-a.latitude)/(b.latitude-a.latitude==0?0.0000001:b.latitude-a.latitude)+a.longitude)yes=!yes;j=i;}return yes;}

class TrackFeatureMenu extends StatelessWidget{
 const TrackFeatureMenu({super.key});
 @override Widget build(BuildContext context)=>PopupMenuButton<String>(icon:const Icon(Icons.dashboard_customize_outlined),tooltip:'أدوات TRACK',onSelected:(v){
  final Widget page=switch(v){'map'=>const TrackMapPage(),'chat'=>const TrackChatPage(),'score'=>const TrackPerformancePage(),'zones'=>const TrackZonesPage(),_=>const TrackDispatchPage()};
  Navigator.push(context,MaterialPageRoute(builder:(_)=>page));
 },itemBuilder:(_)=>const [
  PopupMenuItem(value:'map',child:Text('الخريطة والتتبع المباشر')),
  PopupMenuItem(value:'chat',child:Text('المحادثة الداخلية')),
  PopupMenuItem(value:'score',child:Text('تقييم الأداء الذكي')),
  PopupMenuItem(value:'dispatch',child:Text('التوزيع الذكي للطلبات')),
  PopupMenuItem(value:'zones',child:Text('المناطق الجغرافية')),
 ]);
}

class TrackMapPage extends StatefulWidget{const TrackMapPage({super.key});@override State<TrackMapPage> createState()=>_TrackMapPageState();}
class _TrackMapPageState extends State<TrackMapPage>{
 String? company,error;String role='';bool loading=true;Position? pos;StreamSubscription<Position>? sub;DateTime? lastWrite;List<Map<String,dynamic>> zones=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{try{final m=await _member();company=m['company_id'].toString();role=m['role'].toString();zones=List<Map<String,dynamic>>.from(await _dbx.from('track_delivery_zones').select().eq('company_id',company!).eq('is_active',true));if(role=='courier')await startGps();}catch(e){error=e.toString().replaceFirst('Exception: ','');}finally{if(mounted)setState(()=>loading=false);}}
 Future<void> startGps()async{
  if(!await Geolocator.isLocationServiceEnabled())throw Exception('فعّل GPS في الهاتف.');
  var p=await Geolocator.checkPermission();if(p==LocationPermission.denied)p=await Geolocator.requestPermission();
  if(p==LocationPermission.denied||p==LocationPermission.deniedForever)throw Exception('اسمح لـ TRACK باستخدام الموقع أثناء الاستخدام.');
  const settings=LocationSettings(accuracy:LocationAccuracy.high,distanceFilter:12);
  await handle(await Geolocator.getCurrentPosition(locationSettings:settings));
  sub=Geolocator.getPositionStream(locationSettings:settings).listen(handle);
 }
 Future<void> handle(Position p)async{
  if(!mounted)return;setState(()=>pos=p);
  if(lastWrite==null||DateTime.now().difference(lastWrite!).inSeconds>=10){lastWrite=DateTime.now();try{await _dbx.from('courier_locations').insert({'company_id':company,'courier_id':_dbx.auth.currentUser!.id,'latitude':p.latitude,'longitude':p.longitude,'heading':p.heading,'speed_mps':p.speed<0?0:p.speed});}catch(_){}}
  final prefs=await SharedPreferences.getInstance();
  for(final z in zones){final id=z['id'].toString(),key='track_zone_state_'+id;final now=_inside(LatLng(p.latitude,p.longitude),_points(z)),before=prefs.getBool(key);
   if((before==null&&now)||(before!=null&&before!=now)){try{await _dbx.from('track_zone_events').insert({'company_id':company,'zone_id':id,'courier_id':_dbx.auth.currentUser!.id,'event_type':now?'entered':'exited','latitude':p.latitude,'longitude':p.longitude});}catch(_){}}
   await prefs.setBool(key,now);
  }
 }
 @override void dispose(){sub?.cancel();super.dispose();}
 List<Polygon> polys()=>zones.map((z)=>Polygon(points:_points(z),color:Colors.blue.withValues(alpha:.12),borderColor:Colors.blue,borderStrokeWidth:2,label:z['name'].toString())).toList();
 Widget map(List<Marker> markers)=>FlutterMap(options:MapOptions(initialCenter:pos==null?_baghdad:LatLng(pos!.latitude,pos!.longitude),initialZoom:13),children:[TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png',userAgentPackageName:'com.track.app'),PolygonLayer(polygons:polys()),MarkerLayer(markers:markers),RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')])]);
 @override Widget build(BuildContext context){
  if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));
  if(error!=null)return Scaffold(appBar:AppBar(title:const Text('الخريطة')),body:Center(child:Padding(padding:const EdgeInsets.all(20),child:Text(error!,textAlign:TextAlign.center))));
  if(role=='courier'){final ms=<Marker>[];if(pos!=null)ms.add(Marker(point:LatLng(pos!.latitude,pos!.longitude),width:100,height:50,child:const Column(children:[Icon(Icons.delivery_dining,color:Colors.red,size:32),Text('موقعي الآن',style:TextStyle(backgroundColor:Colors.white,fontSize:11))])));return Scaffold(appBar:AppBar(title:const Text('موقعي المباشر')),body:Column(children:[Expanded(child:map(ms)),if(pos!=null)Padding(padding:const EdgeInsets.all(8),child:Text('GPS يعمل: '+pos!.latitude.toStringAsFixed(5)+', '+pos!.longitude.toStringAsFixed(5)))]));}
  return Scaffold(appBar:AppBar(title:const Text('خريطة السائقين')),body:StreamBuilder<List<Map<String,dynamic>>>(stream:_dbx.from('courier_locations').stream(primaryKey:['id']).eq('company_id',company!).order('recorded_at',ascending:false),builder:(c,s){
   if(!s.hasData)return const Center(child:CircularProgressIndicator());final latest=<String,Map<String,dynamic>>{};for(final r in s.data!)latest.putIfAbsent(r['courier_id'].toString(),()=>r);
   final ms=latest.values.map((r){final id=r['courier_id'].toString();return Marker(point:LatLng((r['latitude'] as num).toDouble(),(r['longitude'] as num).toDouble()),width:110,height:48,child:Column(children:[const Icon(Icons.delivery_dining,color:Colors.red,size:30),Container(color:Colors.white,padding:const EdgeInsets.all(2),child:Text('سائق '+id.substring(0,6),style:const TextStyle(fontSize:10)))]));}).toList();
   return Column(children:[Expanded(child:map(ms)),Padding(padding:const EdgeInsets.all(8),child:Text('السائقون الظاهرون: '+ms.length.toString()))]);
  }));
 }
}

class TrackChatPage extends StatefulWidget{const TrackChatPage({super.key});@override State<TrackChatPage> createState()=>_TrackChatPageState();}
class _TrackChatPageState extends State<TrackChatPage>{
 final ctl=TextEditingController();String? company,name,error;bool loading=true,sending=false;
 @override void initState(){super.initState();load();}
 Future<void> load()async{try{final m=await _member();company=m['company_id'].toString();final p=await _dbx.from('profiles').select('full_name,username').eq('id',_dbx.auth.currentUser!.id).maybeSingle();name=(p?['full_name'] as String?)?.trim();if(name==null||name!.isEmpty)name=p?['username']?.toString()??'مستخدم TRACK';}catch(e){error=e.toString();}finally{if(mounted)setState(()=>loading=false);}}
 Future<void> send()async{final msg=ctl.text.trim();if(msg.isEmpty||sending)return;setState(()=>sending=true);try{await _dbx.from('track_chat_messages').insert({'company_id':company,'sender_id':_dbx.auth.currentUser!.id,'sender_name':name??'مستخدم TRACK','message':msg});ctl.clear();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الإرسال: '+e.toString())));}finally{if(mounted)setState(()=>sending=false);}}
 @override void dispose(){ctl.dispose();super.dispose();}
 @override Widget build(BuildContext context){if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));if(error!=null)return Scaffold(appBar:AppBar(title:const Text('المحادثة')),body:Center(child:Text(error!)));
  return Scaffold(appBar:AppBar(title:const Text('محادثة فريق الشركة')),body:Column(children:[
   Expanded(child:StreamBuilder<List<Map<String,dynamic>>>(stream:_dbx.from('track_chat_messages').stream(primaryKey:['id']).eq('company_id',company!).order('created_at'),builder:(c,s){
    if(!s.hasData)return const Center(child:CircularProgressIndicator());if(s.data!.isEmpty)return const Center(child:Text('ابدأ المحادثة مع فريق التوصيل.'));
    return ListView(
      padding: const EdgeInsets.all(12),
      children: s.data!.map((m) {
        final mine = m['sender_id'] == _dbx.auth.currentUser!.id;
        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Card(
            color: mine ? Theme.of(context).colorScheme.primaryContainer : null,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(mine ? 'أنا' : m['sender_name'].toString(),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(m['message'].toString()),
                  Text(m['created_at'].toString(),
                    style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
   })),
   SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[Expanded(child:TextField(controller:ctl,minLines:1,maxLines:4,decoration:const InputDecoration(hintText:'اكتب رسالة للفريق...',border:OutlineInputBorder()),onSubmitted:(_)=>send())),IconButton.filled(onPressed:sending?null:send,icon:const Icon(Icons.send))])))
  ]));
 }
}

class TrackPerformancePage extends StatefulWidget{const TrackPerformancePage({super.key});@override State<TrackPerformancePage> createState()=>_TrackPerformancePageState();}
class _TrackPerformancePageState extends State<TrackPerformancePage>{
 bool loading=true;String? error;List<Map<String,dynamic>> rows=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{try{final m=await _member();rows=List<Map<String,dynamic>>.from(await _dbx.from('track_courier_performance').select().eq('company_id',m['company_id']).order('completion_rate',ascending:false));rows.sort((a,b)=>score(b).compareTo(score(a)));}catch(e){error=e.toString();}finally{if(mounted)setState(()=>loading=false);}}
 double score(Map<String,dynamic> r){final total=(r['total_deliveries'] as num?)?.toInt()??0;if(total==0)return 0;return ((r['completion_rate'] as num?)?.toDouble()??0)*.65+((r['on_time_rate'] as num?)?.toDouble()??0)*.35;}
 @override Widget build(BuildContext context){if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));if(error!=null)return Scaffold(appBar:AppBar(title:const Text('تقييم الأداء')),body:Center(child:Text(error!)));
  return Scaffold(appBar:AppBar(title:const Text('تقييم الأداء الذكي')),body:RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(12),children:[
   const Text('النتيجة من 100: 65% نسبة إكمال الطلبات و35% الالتزام بوقت الوصول المتوقع.'),
   ...rows.asMap().entries.map((e){final r=e.value,s=score(e.value);return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(children:[CircleAvatar(child:Text((e.key+1).toString())),const SizedBox(width:10),Expanded(child:Text(r['courier_name'].toString(),style:const TextStyle(fontWeight:FontWeight.bold))),Text(s.toStringAsFixed(0)+'/100')]),
    const SizedBox(height:8),LinearProgressIndicator(value:s/100),const SizedBox(height:8),
    Wrap(spacing:14,children:[Text('منجز: '+r['delivered_count'].toString()),Text('فاشل: '+r['failed_count'].toString()),Text('نشط: '+r['active_count'].toString()),Text('بالوقت: '+(r['on_time_rate']??'—').toString()+'%')])
   ])));})
  ])));
 }
}

class TrackDispatchPage extends StatefulWidget{const TrackDispatchPage({super.key});@override State<TrackDispatchPage> createState()=>_TrackDispatchPageState();}
class _TrackDispatchPageState extends State<TrackDispatchPage>{
 String? company,error;String role='';bool loading=true,busy=false;List<Map<String,dynamic>> jobs=[],drivers=[];Map<String,dynamic>? selected;
 @override void initState(){super.initState();load();}
 Future<void> load()async{try{
  final m=await _member();company=m['company_id'].toString();role=m['role'].toString();if(!_manager(role))throw Exception('التوزيع الذكي متاح للمدير وموظف التوزيع فقط.');
  jobs=List<Map<String,dynamic>>.from(await _dbx.from('deliveries').select().eq('company_id',company!).eq('status','pending').isFilter('courier_id',null).order('created_at'));
  if(selected!=null){for(final j in jobs){if(j['id']==selected!['id']){selected=j;break;}}}if(selected==null&&jobs.isNotEmpty)selected=jobs.first;
  final members=List<Map<String,dynamic>>.from(await _dbx.from('company_members').select('user_id').eq('company_id',company!).eq('role','courier').eq('is_active',true));
  final locs=List<Map<String,dynamic>>.from(await _dbx.from('courier_locations').select('courier_id,latitude,longitude,recorded_at').eq('company_id',company!).order('recorded_at',ascending:false).limit(500));
  final tasks=List<Map<String,dynamic>>.from(await _dbx.from('deliveries').select('courier_id').eq('company_id',company!).inFilter('status',['pending','accepted','picked_up','in_transit']));
  final latest=<String,Map<String,dynamic>>{};for(final l in locs){latest.putIfAbsent(l['courier_id'].toString(),()=>l);}
  final counts=<String,int>{};for(final t in tasks){final id=t['courier_id']?.toString();if(id!=null)counts[id]=(counts[id]??0)+1;}
  drivers=members.map((m){final id=m['user_id'].toString(),l=latest[id],dt=DateTime.tryParse(l?['recorded_at']?.toString()??'');final fresh=dt!=null&&DateTime.now().toUtc().difference(dt.toUtc()).inMinutes<=15;return {'id':id,'loc':fresh?l:null,'jobs':counts[id]??0};}).where((d)=>d['loc']!=null).toList();rank();
 }catch(e){error=e.toString().replaceFirst('Exception: ','');}finally{if(mounted)setState(()=>loading=false);}}
 void rank(){if(selected==null)return;final lat=(selected!['pickup_latitude']??selected!['dropoff_latitude']) as num?,lng=(selected!['pickup_longitude']??selected!['dropoff_longitude']) as num?;for(final d in drivers){final l=d['loc'] as Map<String,dynamic>;final distance=lat==null||lng==null?0.0:_km(lat.toDouble(),lng.toDouble(),(l['latitude'] as num).toDouble(),(l['longitude'] as num).toDouble());d['distance']=distance;d['rank']=distance+(d['jobs'] as int)*2.5;}drivers.sort((a,b)=>(a['rank'] as num).compareTo(b['rank'] as num));}
 Future<void> assign(Map<String,dynamic> d)async{if(selected==null||busy)return;setState(()=>busy=true);try{await _dbx.from('deliveries').update({'courier_id':d['id']}).eq('id',selected!['id']);if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم إسناد الطلب للسائق.')));selected=null;await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الإسناد: '+e.toString())));}finally{if(mounted)setState(()=>busy=false);}}
 @override Widget build(BuildContext context){if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));if(error!=null)return Scaffold(appBar:AppBar(title:const Text('التوزيع الذكي')),body:Center(child:Text(error!)));
  return Scaffold(appBar:AppBar(title:const Text('التوزيع الذكي')),body:RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(14),children:[
   const Text('يعتمد الاقتراح على أقرب موقع GPS حديث وعدد الطلبات النشطة لكل سائق.'),
   if(jobs.isEmpty)const Padding(padding:EdgeInsets.all(20),child:Text('لا توجد طلبات معلقة غير مسندة.'))
   else DropdownButtonFormField<Map<String,dynamic>>(value:selected,isExpanded:true,decoration:const InputDecoration(labelText:'الطلب',border:OutlineInputBorder()),items:jobs.map((j)=>DropdownMenuItem(value:j,child:Text(j['tracking_number'].toString()+' • '+j['dropoff_address'].toString(),overflow:TextOverflow.ellipsis))).toList(),onChanged:(v)=>setState((){selected=v;rank();})),
   const SizedBox(height:14),const Text('السائقون المقترحون',style:TextStyle(fontWeight:FontWeight.bold,fontSize:17)),
   if(drivers.isEmpty)const Text('لا يوجد سائق لديه موقع حديث خلال آخر 15 دقيقة.'),
   ...drivers.asMap().entries.map((e){final d=e.value,id=d['id'].toString();return Card(child:ListTile(leading:CircleAvatar(child:Text((e.key+1).toString())),title:Text('سائق '+id.substring(0,6)),subtitle:Text('طلبات نشطة: '+d['jobs'].toString()+' • المسافة: '+(d['distance'] as num).toStringAsFixed(1)+' كم'),trailing:FilledButton(onPressed:busy?null:()=>assign(d),child:const Text('إسناد'))));})
  ])));
 }
}

class TrackZonesPage extends StatefulWidget{const TrackZonesPage({super.key});@override State<TrackZonesPage> createState()=>_TrackZonesPageState();}
class _TrackZonesPageState extends State<TrackZonesPage>{
 final nameCtl=TextEditingController();String? company,error;String role='';bool loading=true,saving=false;List<Map<String,dynamic>> zones=[];List<LatLng> draft=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{try{final m=await _member();company=m['company_id'].toString();role=m['role'].toString();zones=List<Map<String,dynamic>>.from(await _dbx.from('track_delivery_zones').select().eq('company_id',company!).order('created_at',ascending:false));}catch(e){error=e.toString();}finally{if(mounted)setState(()=>loading=false);}}
 Future<void> save()async{if(nameCtl.text.trim().length<2||draft.length<3||saving)return;setState(()=>saving=true);try{await _dbx.from('track_delivery_zones').insert({'company_id':company,'name':nameCtl.text.trim(),'created_by':_dbx.auth.currentUser!.id,'polygon':draft.map((p)=>{'lat':p.latitude,'lng':p.longitude}).toList()});nameCtl.clear();draft.clear();await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الحفظ: '+e.toString())));}finally{if(mounted)setState(()=>saving=false);}}
 @override void dispose(){nameCtl.dispose();super.dispose();}
 @override Widget build(BuildContext context){if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));if(error!=null)return Scaffold(appBar:AppBar(title:const Text('المناطق')),body:Center(child:Text(error!)));final can=_manager(role);
  final polys=zones.map((z)=>Polygon(points:_points(z),color:Colors.blue.withValues(alpha:.12),borderColor:Colors.blue,borderStrokeWidth:2,label:z['name'].toString())).toList();if(draft.length>=3)polys.add(Polygon(points:draft,color:Colors.orange.withValues(alpha:.15),borderColor:Colors.deepOrange,borderStrokeWidth:3));
  return Scaffold(appBar:AppBar(title:const Text('المناطق الجغرافية')),body:ListView(padding:const EdgeInsets.all(12),children:[
   if(can)...[const Text('اضغط على الخريطة لتحديد نقاط حدود المنطقة (3 نقاط أو أكثر).'),SizedBox(height:280,child:FlutterMap(options:MapOptions(initialCenter:_baghdad,initialZoom:11,onTap:(_,p)=>setState(()=>draft.add(p))),children:[TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png',userAgentPackageName:'com.track.app'),PolygonLayer(polygons:polys),MarkerLayer(markers:draft.map((p)=>Marker(point:p,width:22,height:22,child:const Icon(Icons.location_on,color:Colors.deepOrange))).toList()),RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')])])),TextField(controller:nameCtl,decoration:const InputDecoration(labelText:'اسم المنطقة',border:OutlineInputBorder())),Row(children:[TextButton(onPressed:draft.isEmpty?null:()=>setState(()=>draft.removeLast()),child:const Text('تراجع')),TextButton(onPressed:()=>setState(()=>draft.clear()),child:const Text('مسح الرسم'))]),FilledButton(onPressed:saving||draft.length<3?null:save,child:Text(saving?'جارٍ الحفظ':'حفظ المنطقة'))]
   else const Text('يمكنك مشاهدة مناطق شركتك. الإدارة متاحة للمدير وموظف التوزيع.'),
   const SizedBox(height:12),const Text('مناطق العمل المسجلة',style:TextStyle(fontWeight:FontWeight.bold,fontSize:17)),
   ...zones.map((z)=>SwitchListTile(title:Text(z['name'].toString()),subtitle:Text(z['is_active']==true?'فعالة':'متوقفة'),value:z['is_active']==true,onChanged:can?(v)async{await _dbx.from('track_delivery_zones').update({'is_active':v}).eq('id',z['id']);await load();}:null)),
   const SizedBox(height:12),const Text('تنبيهات دخول وخروج السائقين',style:TextStyle(fontWeight:FontWeight.bold,fontSize:17)),
   SizedBox(height:220,child:StreamBuilder<List<Map<String,dynamic>>>(stream:_dbx.from('track_zone_events').stream(primaryKey:['id']).eq('company_id',company!).order('recorded_at',ascending:false),builder:(c,s){if(!s.hasData)return const Center(child:Text('جارٍ تحميل التنبيهات...'));final events=s.data!.take(30).toList();if(events.isEmpty)return const Center(child:Text('لا توجد تنبيهات حتى الآن.'));return ListView(children:events.map((e)=>ListTile(dense:true,leading:Icon(e['event_type']=='entered'?Icons.login:Icons.logout),title:Text('سائق '+e['courier_id'].toString().substring(0,6)+(e['event_type']=='entered'?' دخل المنطقة':' خرج من المنطقة')),subtitle:Text(e['recorded_at'].toString()))).toList());}))
  ]));
 }
}
