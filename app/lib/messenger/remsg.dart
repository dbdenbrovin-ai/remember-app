import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'features.dart';

const bg = Color(0xff080809), card = Color(0xff17171a), accent = Color(0xffe3183f), muted = Color(0xff929298);
final db = Supabase.instance.client;

class MessengerEntry extends StatefulWidget {
  const MessengerEntry({super.key});
  @override
  State<MessengerEntry> createState() => _MessengerEntryState();
}

class _MessengerEntryState extends State<MessengerEntry> {
  static const termsVersion = '2026-11-29-v1';
  late Future<bool> accepted = _hasAccepted();

  Future<bool> _hasAccepted() async {
    final uid = db.auth.currentUser?.id;
    if (uid == null) return false;
    final row = await db.from('messenger_terms_acceptances')
        .select('terms_version').eq('user_id', uid).maybeSingle();
    return row != null && row['terms_version'] == termsVersion;
  }

  Future<void> _accept() async {
    final uid = db.auth.currentUser?.id;
    if (uid == null) return;
    await db.from('messenger_terms_acceptances').upsert({
      'user_id': uid, 'terms_version': termsVersion,
    }, onConflict: 'user_id');
    if (mounted) setState(() => accepted = Future.value(true));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: accepted,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(title: const Text('REMsg')),
          body: Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Не удалось проверить принятие условий. Проверьте подключение.'),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => setState(() => accepted = _hasAccepted()), child: const Text('Повторить')),
            ]),
          )),
        );
      }
      if (!snapshot.hasData) return const Scaffold(
        backgroundColor: bg, body: Center(child: CircularProgressIndicator(color: accent)),
      );
      return snapshot.data! ? const RememberMsg() : _TermsAcceptance(onAccept: _accept);
    },
  );
}

class _TermsAcceptance extends StatefulWidget {
  const _TermsAcceptance({required this.onAccept});
  final Future<void> Function() onAccept;
  @override State<_TermsAcceptance> createState() => _TermsAcceptanceState();
}

class _TermsAcceptanceState extends State<_TermsAcceptance> {
  bool checked = false, busy = false;
  String? error;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: bg,
    appBar: AppBar(backgroundColor: bg, title: const Text('REMsg · перед началом')),
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 20), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.forum_rounded, color: accent, size: 48),
          const SizedBox(height: 12),
          const Text('Добро пожаловать в REMsg', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text('Перед использованием прочитайте условия. Они применяются ко всем функциям мессенджера.',
            textAlign: TextAlign.center, style: TextStyle(color: muted)),
          const SizedBox(height: 18),
          Expanded(child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white10)),
            child: const SingleChildScrollView(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('1. О проекте', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                SizedBox(height: 6),
                Text('Remember! / REMsg — независимый некоммерческий проект, созданный для общения и тестирования. Это не коммерческая организация и не профессиональный оператор связи. На данный момент сервис предоставляется без оплаты и без обещания непрерывной доступности.'),
                SizedBox(height: 14),
                Text('2. Отсутствие гарантий', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                SizedBox(height: 6),
                Text('Сервис предоставляется «как есть» и «по мере доступности». Возможны ошибки, перерывы, потеря или задержка данных, технические сбои и прекращение работы отдельных функций. Пользователь самостоятельно оценивает пригодность сервиса для своих целей и хранит важные копии информации.'),
                SizedBox(height: 14),
                Text('3. Ответственность', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                SizedBox(height: 6),
                Text('Команда проекта не контролирует действия пользователей и не отвечает за содержание их сообщений, файлов, ссылки, договорённости или последствия общения между пользователями. В максимально допустимой законом степени команда не несёт ответственности за косвенные убытки, упущенную выгоду, потерю данных и недоступность сервиса. Ничто в этих условиях не исключает ответственность, которую нельзя исключить по применимому законодательству.'),
                SizedBox(height: 14),
                Text('4. Правила общения', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                SizedBox(height: 6),
                Text('Запрещено использовать REMsg для незаконной деятельности, угроз, преследования, мошенничества, распространения вредоносных файлов, нарушения чужих прав и публикации материалов, на которые у вас нет прав. Вы отвечаете за отправляемый контент и законность его использования.'),
                SizedBox(height: 14),
                Text('5. Данные и приватность', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                SizedBox(height: 6),
                Text('Для работы мессенджера обрабатываются данные аккаунта, профиля, контактов, переписки и загруженных файлов. Данные хранятся в инфраструктуре Supabase, используемой проектом. Сообщения доступны участникам соответствующих чатов и технически могут обрабатываться для доставки, хранения, защиты и поддержки сервиса. Не отправляйте через сервис пароли, платёжные данные и иную информацию, которую не готовы передавать через интернет.'),
                SizedBox(height: 14),
                Text('6. Изменения и прекращение доступа', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                SizedBox(height: 6),
                Text('Функции, правила и условия могут изменяться. Доступ может быть временно ограничен для обслуживания, защиты пользователей или устранения злоупотреблений. При существенном изменении условий может потребоваться повторное согласие.'),
              ],
            )),
          )),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: checked, onChanged: busy ? null : (v) => setState(() => checked = v ?? false),
            activeColor: accent, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Я прочитал(а) и принимаю Пользовательское соглашение и Условия использования REMsg.',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          if (error != null) Text(error!, style: const TextStyle(color: Colors.redAccent)),
          const SizedBox(height: 6),
          SizedBox(height: 52, child: FilledButton(
            onPressed: !checked || busy ? null : () async {
              setState(() { busy = true; error = null; });
              try { await widget.onAccept(); }
              catch (_) { if (mounted) setState(() => error = 'Не удалось сохранить согласие. Проверьте подключение и повторите.'); }
              finally { if (mounted) setState(() => busy = false); }
            },
            style: FilledButton.styleFrom(backgroundColor: accent),
            child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Принять и продолжить', style: TextStyle(fontWeight: FontWeight.w800)),
          )),
        ],
      )),
    ))),
  );
}

class RememberMsg extends StatelessWidget {
  const RememberMsg({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    title: 'REMsg', debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: accent, surface: card),
      appBarTheme: const AppBarTheme(backgroundColor: bg, foregroundColor: Colors.white),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: card,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none)),
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {const HomePage({super.key});@override State<HomePage> createState()=>_HomePageState();}
class _HomePageState extends State<HomePage>{int tab=0; static const titles=['Чаты','Контакты','Истории','Профиль'];
@override void initState(){super.initState();}
@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:Text(titles[tab],style:const TextStyle(fontWeight:FontWeight.w800)),actions:[if(tab==0)IconButton(tooltip:'Папки чатов',onPressed:()=>showModalBottomSheet(context:c,isScrollControlled:true,builder:(_)=>const FolderSheet()),icon:const Icon(Icons.folder_outlined)),if(tab==0||tab==1)IconButton(tooltip:'Новый чат',onPressed:()=>_newChat(c),icon:const Icon(Icons.edit_square))]),body:IndexedStack(index:tab,children:[const ChatsTab(),const ContactsTab(),const StoriesTab(),const ProfileTab()]),bottomNavigationBar:Padding(padding:const EdgeInsets.fromLTRB(16,0,16,12),child:ClipRRect(borderRadius:BorderRadius.circular(28),child:NavigationBar(height:66,backgroundColor:card,indicatorColor:accent.withValues(alpha:.18),selectedIndex:tab,onDestinationSelected:(i)=>setState(()=>tab=i),destinations:const[NavigationDestination(icon:Icon(Icons.chat_bubble_outline),selectedIcon:Icon(Icons.chat_bubble),label:'Чаты'),NavigationDestination(icon:Icon(Icons.people_outline),selectedIcon:Icon(Icons.people),label:'Контакты'),NavigationDestination(icon:Icon(Icons.circle_outlined),selectedIcon:Icon(Icons.circle),label:'Истории'),NavigationDestination(icon:Icon(Icons.person_outline),selectedIcon:Icon(Icons.person),label:'Профиль')]))));
Future<void> _newChat(BuildContext c)async {final ctl=TextEditingController(); final title=TextEditingController(); final type=ValueNotifier('group'); await showDialog(context:c,builder:(d)=>AlertDialog(title:const Text('Новый чат'),content:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField(value:'group',items:const[DropdownMenuItem(value:'direct',child:Text('Личный чат')) ,DropdownMenuItem(value:'group',child:Text('Группа')) ,DropdownMenuItem(value:'channel',child:Text('Канал'))],onChanged:(v)=>type.value=v??'group'),TextField(controller:title,decoration:const InputDecoration(labelText:'Название')),TextField(controller:ctl,decoration:const InputDecoration(labelText:'Код друга (5 цифр)'))]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Отмена')),FilledButton(onPressed:()async{try{final p=await db.from('messenger_profiles').select('id').eq('friend_code',ctl.text.trim()).maybeSingle();final id=await db.rpc('messenger_create_conversation',params:{'p_kind':type.value,'p_title':title.text,'p_members':p==null?[]:[p['id']]});if(c.mounted){Navigator.pop(d);Navigator.push(c,MaterialPageRoute(builder:(_)=>ChatPage(conversationId:id.toString(),title:title.text.isEmpty?'Новый чат':title.text)));}}catch(e){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text('$e')));}},child:const Text('Создать'))])); }
}

class ChatsTab extends StatefulWidget {const ChatsTab({super.key});@override State<ChatsTab> createState()=>_ChatsTabState();}
class _ChatsTabState extends State<ChatsTab>{String? selectedFolder;List<String>? selectedIds;String query='';final Map<String,Future<List<Map<String,dynamic>>>> latest={};
@override Widget build(BuildContext c)=>Column(children:[Padding(padding:const EdgeInsets.fromLTRB(16,4,16,8),child:TextField(decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'Поиск по чатам',filled:true,fillColor:card,contentPadding:const EdgeInsets.symmetric(vertical:0),border:OutlineInputBorder(borderRadius:BorderRadius.circular(22),borderSide:BorderSide.none)),onChanged:(value)=>setState(()=>query=value))),ChatFolderStrip(selectedId:selectedFolder,onSelected:(id,ids)=>setState((){selectedFolder=id;selectedIds=ids;})),Expanded(child:FutureBuilder<List<dynamic>>(future:db.from('messenger_members').select('conversation_id, messenger_conversations(id,title,kind,updated_at)').eq('user_id',db.auth.currentUser!.id),builder:(c,s){if(s.hasError)return _error(s.error);if(!s.hasData)return const Center(child:CircularProgressIndicator(color:accent));final rows=s.data!;final folderRows=selectedFolder==null?rows:rows.where((r)=>selectedIds!.contains(r['conversation_id'].toString())).toList();final visible=folderRows.where((r){final conv=(r['messenger_conversations'] as Map?)??{};return (conv['title']??'').toString().toLowerCase().contains(query.toLowerCase());}).toList();if(visible.isEmpty)return Center(child:Padding(padding:const EdgeInsets.all(32),child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(rows.isEmpty?Icons.forum_outlined:Icons.search_off,size:46,color:muted),const SizedBox(height:12),Text(rows.isEmpty?'Пока нет чатов':'Ничего не найдено',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w600)),const SizedBox(height:6),Text(rows.isEmpty?'Найди друга по коду или создай группу':'Попробуй изменить запрос',style:const TextStyle(color:muted),textAlign:TextAlign.center),if(rows.isEmpty)Padding(padding:const EdgeInsets.only(top:16),child:FilledButton.icon(onPressed:()=>Navigator.of(c).push(MaterialPageRoute(builder:(_)=>const ContactsTab())),icon:const Icon(Icons.person_search),label:const Text('Найти друзей')))])));return ListView.separated(padding:const EdgeInsets.only(top:4,bottom:16),itemCount:visible.length,separatorBuilder:(_,__)=>const Divider(height:1,indent:76,color:Color(0xff202024)),itemBuilder:(c,i){final r=visible[i];final conv=(r['messenger_conversations'] as Map?)??{};final kind=conv['kind'];final title=(conv['title']??'Без названия').toString();final id=r['conversation_id'].toString();return ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:18,vertical:4),leading:CircleAvatar(radius:27,backgroundColor:const Color(0xff21151a),child:Icon(kind=='channel'?Icons.campaign_outlined:kind=='group'?Icons.groups_outlined:Icons.person_outline,color:accent)),title:Text(title,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w600)),subtitle:FutureBuilder<List<Map<String,dynamic>>>(future:latest.putIfAbsent(id,()=>db.from('messenger_messages').select('body,attachment_path').eq('conversation_id',id).order('created_at',ascending:false).limit(1)),builder:(c,m){if(!m.hasData||m.data!.isEmpty)return Text(_kind(kind),style:const TextStyle(color:muted));final body=(m.data!.first['body']??'').toString();return Text(body.startsWith('::sticker::')?'Стикер':m.data!.first['attachment_path']!=null?'Фото':body,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:muted));}),trailing:const Icon(Icons.chevron_right,color:muted),onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>ChatPage(conversationId:id,title:title))));});}))]);}
String _kind(dynamic k)=>k=='channel'?'Канал':k=='group'?'Группа':'Личный чат';

class ChatPage extends StatefulWidget {const ChatPage({super.key,required this.conversationId,required this.title});final String conversationId,title;@override State<ChatPage> createState()=>_ChatPageState();}
class _ChatPageState extends State<ChatPage>{final input=TextEditingController();late final stream=db.from('messenger_messages').stream(primaryKey:['id']).eq('conversation_id',widget.conversationId).order('created_at');
Future<void> send() async {final text=input.text.trim();if(text.isEmpty)return;input.clear();try{await db.from('messenger_messages').insert({'conversation_id':widget.conversationId,'sender_id':db.auth.currentUser!.id,'body':text});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}
Future<void> sendSticker(String path,String name)async{try{await db.from('messenger_messages').insert({'conversation_id':widget.conversationId,'sender_id':db.auth.currentUser!.id,'body':'::sticker::$path'});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}
Future<void> attach()async{final f=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:90);if(f==null)return;final crop=await ImageCropper().cropImage(sourcePath:f.path,uiSettings:[AndroidUiSettings(toolbarTitle:'Обрезать фото',toolbarColor:accent,toolbarWidgetColor:Colors.white),IOSUiSettings(title:'Обрезать фото')]);if(crop==null)return;final bytes=await crop.readAsBytes();if(bytes.length>3*1024*1024){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Файл больше 3 МБ')));return;}try{final path='${widget.conversationId}/${DateTime.now().millisecondsSinceEpoch}_${f.name}';await db.storage.from('messenger-media').uploadBinary(path,bytes);await db.from('messenger_messages').insert({'conversation_id':widget.conversationId,'sender_id':db.auth.currentUser!.id,'body':'Фото','attachment_path':path,'attachment_bytes':bytes.length});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}
@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:Text(widget.title),actions:[IconButton(onPressed:()=>showModalBottomSheet(context:c,isScrollControlled:true,builder:(_)=>FolderSheet(conversationId:widget.conversationId)),icon:const Icon(Icons.folder_outlined))]),body:Column(children:[Expanded(child:StreamBuilder<List<Map<String,dynamic>>>(stream:stream,builder:(c,s){if(s.hasError)return _error(s.error);if(!s.hasData)return const Center(child:CircularProgressIndicator(color:accent));return ListView(padding:const EdgeInsets.all(12),children:s.data!.map((m){final own=m['sender_id']==db.auth.currentUser!.id;final body=(m['body']??'').toString();return Align(alignment:own?Alignment.centerRight:Alignment.centerLeft,child:Container(margin:const EdgeInsets.symmetric(vertical:5),padding:const EdgeInsets.symmetric(horizontal:15,vertical:11),constraints:const BoxConstraints(maxWidth:300),decoration:BoxDecoration(color:own?const Color(0xff88192e):card,borderRadius:BorderRadius.circular(19)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[if(body.startsWith('::sticker::'))FutureBuilder<String>(future:db.storage.from('messenger-media').createSignedUrl(body.substring(11),1800),builder:(c,u)=>u.hasData?Image.network(u.data!,width:170,height:170,fit:BoxFit.contain):const SizedBox(width:170,height:170,child:Center(child:CircularProgressIndicator(strokeWidth:2))))else Text(body),if(m['attachment_path']!=null)FutureBuilder<String>(future:db.storage.from('messenger-media').createSignedUrl(m['attachment_path'],1800),builder:(c,u)=>u.hasData?Image.network(u.data!,width:210):const SizedBox())])));}).toList());})),SafeArea(top:false,child:Padding(padding:const EdgeInsets.fromLTRB(8,6,8,9),child:Row(children:[IconButton(onPressed:attach,icon:const Icon(Icons.attach_file,color:muted)),IconButton(onPressed:()=>showModalBottomSheet(context:c,isScrollControlled:true,builder:(_)=>MessagePackSheet(onEmoji:(emoji){input.text+='${input.text.isEmpty?'':' '}$emoji';input.selection=TextSelection.collapsed(offset:input.text.length);Navigator.pop(c);},onSticker:(path,name){Navigator.pop(c);sendSticker(path,name);})),icon:const Icon(Icons.emoji_emotions_outlined,color:muted)),Expanded(child:TextField(controller:input,onSubmitted:(_)=>send(),decoration:const InputDecoration(hintText:'Сообщение…',contentPadding:EdgeInsets.symmetric(horizontal:16,vertical:12)))),IconButton(onPressed:send,icon:const Icon(Icons.send,color:accent))])))])); }

class ContactsTab extends StatefulWidget{const ContactsTab({super.key});@override State<ContactsTab> createState()=>_ContactsTabState();}
class _ContactsTabState extends State<ContactsTab>{final code=TextEditingController();List<dynamic> users=[];bool loading=false,submitted=false;String? error;String get ownId=>db.auth.currentUser!.id;
Future<void> find()async{final q=code.text.trim();if(!RegExp(r'^\d{5}$').hasMatch(q)){setState(()=>error='Код должен состоять из пяти цифр');return;}setState((){loading=true;error=null;submitted=true;});try{final x=await db.from('messenger_profiles').select('id,username,display_name,verified,friend_code').eq('friend_code',q).neq('id',ownId);if(mounted)setState(()=>users=x);}catch(e){if(mounted)setState(()=>error='Не удалось выполнить поиск. Попробуй ещё раз.');}finally{if(mounted)setState(()=>loading=false);}}
String invite(Map p)=>'Привет!  приглашаю тебя вместе пользоватся Remember! \nмой код друга: ${p['friend_code']}';
Future<void> copyInvite(Map p)async{await Clipboard.setData(ClipboardData(text:invite(p)));if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Приглашение скопировано')));}
Future<void> shareInvite(Map p)async{await SharePlus.instance.share(ShareParams(text:invite(p)));}
@override Widget build(BuildContext c)=>ListView(padding:const EdgeInsets.fromLTRB(16,6,16,24),children:[FutureBuilder<Map<String,dynamic>>(future:db.from('messenger_profiles').select('friend_code').eq('id',ownId).single(),builder:(c,s){if(!s.hasData)return const SizedBox.shrink();final p=s.data!;return Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(color:card,borderRadius:BorderRadius.circular(24)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Пригласи друзей',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),const SizedBox(height:5),const Text('Поделись кодом — по нему тебя найдут в Remember!',style:TextStyle(color:muted)),const SizedBox(height:14),Row(children:[Text(p['friend_code'].toString(),style:const TextStyle(fontSize:28,fontWeight:FontWeight.w800,letterSpacing:5,color:accent)),const Spacer(),IconButton.filledTonal(onPressed:()=>copyInvite(p),icon:const Icon(Icons.copy)),const SizedBox(width:8),IconButton.filled(onPressed:()=>shareInvite(p),icon:const Icon(Icons.share))])]));}),const SizedBox(height:22),const Text('Найти по коду',style:TextStyle(fontSize:20,fontWeight:FontWeight.w700)),const SizedBox(height:10),TextField(controller:code,keyboardType:TextInputType.number,maxLength:5,onSubmitted:(_)=>find(),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'Пятизначный код друга',counterText:'',suffixIcon:IconButton(onPressed:loading?null:find,icon:const Icon(Icons.arrow_forward,color:accent)))),if(error!=null)Padding(padding:const EdgeInsets.only(top:8),child:Text(error!,style:const TextStyle(color:Colors.redAccent))),if(loading)const Padding(padding:EdgeInsets.all(24),child:Center(child:CircularProgressIndicator(color:accent))),if(!loading&&submitted&&users.isEmpty&&error==null)const Padding(padding:EdgeInsets.all(24),child:Text('Пользователь с таким кодом не найден',textAlign:TextAlign.center,style:TextStyle(color:muted))),...users.map((u)=>Container(margin:const EdgeInsets.only(top:12),decoration:BoxDecoration(color:card,borderRadius:BorderRadius.circular(22)),child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:6),leading:const CircleAvatar(radius:25,backgroundColor:Color(0xff28151b),child:Icon(Icons.person,color:accent)),title:Row(children:[Flexible(child:Text(u['display_name']??u['username'],overflow:TextOverflow.ellipsis)),if(u['verified']==true)const Padding(padding:EdgeInsets.only(left:5),child:Icon(Icons.verified,color:Colors.lightBlue,size:18))]),subtitle:Text('@${u['username']}  ·  код ${u['friend_code']}',style:const TextStyle(color:muted)),trailing:IconButton.filled(onPressed:()async{try{await db.from('messenger_contacts').upsert({'owner_id':ownId,'contact_id':u['id']});final id=await db.rpc('messenger_create_conversation',params:{'p_kind':'direct','p_title':u['display_name']??u['username'],'p_members':[u['id']]});if(c.mounted)Navigator.push(c,MaterialPageRoute(builder:(_)=>ChatPage(conversationId:id.toString(),title:u['display_name']??u['username'])));}catch(e){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text('Не удалось начать чат: $e')));}},icon:const Icon(Icons.chat_bubble_outline)),onTap:()=>copyInvite(u))))]); }

class StoriesTab extends StatefulWidget{const StoriesTab({super.key});@override State<StoriesTab> createState()=>_StoriesTabState();}
class _StoriesTabState extends State<StoriesTab>{Future<void> add()async{final f=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:90);if(f==null)return;final crop=await ImageCropper().cropImage(sourcePath:f.path,uiSettings:[AndroidUiSettings(toolbarTitle:'История',toolbarColor:accent,toolbarWidgetColor:Colors.white),IOSUiSettings(title:'История')]);if(crop==null)return;final b=await crop.readAsBytes();final uid=db.auth.currentUser!.id;final path='$uid/${DateTime.now().millisecondsSinceEpoch}_${f.name}';try{await db.storage.from('messenger-stories').uploadBinary(path,b);await db.rpc('messenger_create_story',params:{'p_media_path':path,'p_caption':''});if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('История опубликована на 24 часа')));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}
@override Widget build(BuildContext c)=>Column(children:[ListTile(leading:const CircleAvatar(backgroundColor:accent,child:Icon(Icons.add)),title:const Text('Добавить историю'),subtitle:const Text('Бесплатно: до 2 историй в день'),onTap:add),Expanded(child:FutureBuilder<List<dynamic>>(future:db.from('messenger_stories').select('id,user_id,media_path,caption,created_at').gt('expires_at',DateTime.now().toUtc().toIso8601String()).order('created_at',ascending:false),builder:(c,s){if(!s.hasData)return const SizedBox();return ListView(children:s.data!.map((x)=>ListTile(leading:const CircleAvatar(backgroundColor:card,child:Icon(Icons.circle,color:accent)),title:Text(x['caption'].toString().isEmpty?'История':x['caption']),subtitle:Text(x['user_id']==db.auth.currentUser!.id?'Ваша история':'История друга'))).toList());}))]); }

class ProfileTab extends StatefulWidget{const ProfileTab({super.key});@override State<ProfileTab> createState()=>_ProfileTabState();}
class _ProfileTabState extends State<ProfileTab>{late Future<Map<String,dynamic>> profile;@override void initState(){super.initState();_reload();}void _reload(){profile=db.from('messenger_profiles').select().eq('id',db.auth.currentUser!.id).single();}
@override Widget build(BuildContext c)=>FutureBuilder<Map<String,dynamic>>(future:profile,builder:(c,s){if(s.hasError)return _error(s.error);if(!s.hasData)return const Center(child:CircularProgressIndicator(color:accent));final p=s.data!;final premium=p['premium_until']!=null&&DateTime.parse(p['premium_until']).isAfter(DateTime.now().toUtc());final uid=db.auth.currentUser!.id;return ListView(padding:const EdgeInsets.fromLTRB(16,8,16,24),children:[Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:card,borderRadius:BorderRadius.circular(26)),child:Column(children:[FutureBuilder<String?>(future:p['avatar_url']==null?Future.value(null):db.storage.from('messenger-media').createSignedUrl(p['avatar_url'],604800),builder:(c,a)=>Stack(alignment:Alignment.bottomRight,children:[CircleAvatar(radius:45,backgroundColor:const Color(0xff28151b),backgroundImage:a.hasData&&a.data!=null?NetworkImage(a.data!):null,child:a.data==null?const Icon(Icons.person,size:42,color:accent):null),IconButton.filled(icon:const Icon(Icons.camera_alt,size:17),onPressed:()=>_setAvatar(c))])),const SizedBox(height:12),Row(mainAxisAlignment:MainAxisAlignment.center,children:[Flexible(child:Text(p['display_name']??'',style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold),overflow:TextOverflow.ellipsis)),if(p['verified']==true)const Padding(padding:EdgeInsets.only(left:6),child:Icon(Icons.verified,color:Colors.lightBlue,size:20))]),const SizedBox(height:4),Text('@${p['username']}',style:const TextStyle(color:muted,fontSize:15)),const SizedBox(height:14),OutlinedButton.icon(onPressed:()=>_editProfile(c,p),icon:const Icon(Icons.edit_outlined),label:const Text('Редактировать профиль'))])),const SizedBox(height:14),Container(padding:const EdgeInsets.fromLTRB(18,16,10,14),decoration:BoxDecoration(color:card,borderRadius:BorderRadius.circular(22)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Твой код друга',style:TextStyle(color:muted)),const SizedBox(height:6),Row(children:[Text(p['friend_code'],style:const TextStyle(fontSize:29,fontWeight:FontWeight.w800,letterSpacing:6,color:accent)),const Spacer(),IconButton(tooltip:'Скопировать приглашение',onPressed:()async{await Clipboard.setData(ClipboardData(text:'Привет!  приглашаю тебя вместе пользоватся Remember! \nмой код друга: ${p['friend_code']}'));if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('Приглашение скопировано')));},icon:const Icon(Icons.copy)),IconButton(tooltip:'Поделиться',onPressed:()=>_share(c,'Привет!  приглашаю тебя вместе пользоватся Remember! \nмой код друга: ${p['friend_code']}'),icon:const Icon(Icons.share))])])),const SizedBox(height:12),Container(decoration:BoxDecoration(color:card,borderRadius:BorderRadius.circular(22)),child:Column(children:[ListTile(leading:const Icon(Icons.workspace_premium,color:accent),title:Text(premium?'Premium активен':'Бесплатный аккаунт'),subtitle:Text(p['verified']==true?'Подтверждённый профиль':'Истории: 2 в день')),const Divider(height:1,indent:56),ListTile(leading:const Icon(Icons.smart_toy_outlined),title:const Text('Создать бота'),trailing:const Icon(Icons.chevron_right),onTap:()=>_createBot(c)),if(premium)...[const Divider(height:1,indent:56),ListTile(leading:const Icon(Icons.emoji_emotions_outlined),title:const Text('Создать набор эмодзи'),trailing:const Icon(Icons.chevron_right),onTap:()=>PackCreator.open(c,ownerId:uid,stickers:false)),const Divider(height:1,indent:56),ListTile(leading:const Icon(Icons.sticky_note_2_outlined),title:const Text('Создать набор стикеров'),trailing:const Icon(Icons.chevron_right),onTap:()=>PackCreator.open(c,ownerId:uid,stickers:true))],FutureBuilder<List<dynamic>>(future:db.from('messenger_roles').select('role').eq('user_id',uid),builder:(c,r)=>r.hasData&&r.data!.any((x)=>x['role']=='admin')?Column(children:[const Divider(height:1,indent:56),ListTile(leading:const Icon(Icons.verified,color:Colors.lightBlue),title:const Text('Выдать Premium'),trailing:const Icon(Icons.chevron_right),onTap:()=>_grantPremium(c))]):const SizedBox.shrink())])),const SizedBox(height:18),FilledButton.tonalIcon(onPressed:()=>db.auth.signOut(),icon:const Icon(Icons.logout),label:const Text('Выйти'))]);});
Future<void> _editProfile(BuildContext c,Map<String,dynamic> p)async{final nick=TextEditingController(text:p['display_name']?.toString()??'');final username=TextEditingController(text:'@${p['username']}');await showModalBottomSheet<void>(context:c,isScrollControlled:true,backgroundColor:card,builder:(sheet)=>Padding(padding:EdgeInsets.fromLTRB(20,20,20,20+MediaQuery.viewInsetsOf(sheet).bottom),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Text('Редактировать профиль',style:TextStyle(fontSize:20,fontWeight:FontWeight.w700)),const SizedBox(height:16),TextField(controller:nick,decoration:const InputDecoration(labelText:'Имя')),const SizedBox(height:10),TextField(controller:username,decoration:const InputDecoration(labelText:'Username',prefixText:'@')),const SizedBox(height:18),FilledButton(onPressed:()async{final clean=username.text.trim().replaceFirst(RegExp(r'^@'), '').toLowerCase();if(nick.text.trim().isEmpty||!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(clean)){ScaffoldMessenger.of(sheet).showSnackBar(const SnackBar(content:Text('Укажи имя и username от 3 до 24 символов')));return;}try{await db.from('messenger_profiles').update({'display_name':nick.text.trim(),'username':clean}).eq('id',db.auth.currentUser!.id);if(sheet.mounted)Navigator.pop(sheet);if(mounted)setState(_reload);if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('Профиль обновлён')));}catch(e){if(sheet.mounted)ScaffoldMessenger.of(sheet).showSnackBar(const SnackBar(content:Text('Этот username занят или не удалось сохранить профиль')));}},child:const Text('Сохранить'))])));}
}
Future<void> _share(BuildContext c,String msg)async{await SharePlus.instance.share(ShareParams(text:msg));}
Future<void> _setAvatar(BuildContext c)async{final f=await ImagePicker().pickImage(source:ImageSource.gallery);if(f==null)return;final crop=await ImageCropper().cropImage(sourcePath:f.path,uiSettings:[AndroidUiSettings(toolbarTitle:'Аватар',toolbarColor:accent,toolbarWidgetColor:Colors.white),IOSUiSettings(title:'Аватар')]);if(crop==null)return;try{final uid=db.auth.currentUser!.id,path='$uid/avatar.jpg';await db.storage.from('messenger-media').uploadBinary(path,await crop.readAsBytes(),fileOptions:const FileOptions(upsert:true,contentType:'image/jpeg'));await db.from('messenger_profiles').update({'avatar_url':path}).eq('id',uid);if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('Аватар обновлён')));}catch(e){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text('$e')));}}
Future<void> _createBot(BuildContext c)async{final user=TextEditingController(),title=TextEditingController(),description=TextEditingController();await showDialog(context:c,builder:(d)=>AlertDialog(title:const Text('Новый бот'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:title,decoration:const InputDecoration(labelText:'Имя бота')),TextField(controller:user,decoration:const InputDecoration(labelText:'username_bot')),TextField(controller:description,decoration:const InputDecoration(labelText:'Описание'))]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Отмена')),FilledButton(onPressed:()async{try{final token=await db.rpc('messenger_create_bot',params:{'p_username':user.text.trim(),'p_display_name':title.text.trim(),'p_description':description.text.trim()});if(d.mounted){Navigator.pop(d);showDialog(context:c,builder:(t)=>AlertDialog(title:const Text('Токен бота — сохраните его'),content:SelectableText(token.toString()),actions:[TextButton(onPressed:()=>Navigator.pop(t),child:const Text('Готово'))]));}}catch(e){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text('$e')));}},child:const Text('Создать'))]));}
Future<void> _createPack(BuildContext c,String uid)async{final title=TextEditingController(),items=TextEditingController();await showDialog(context:c,builder:(d)=>AlertDialog(title:const Text('Набор эмодзи Premium'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:title,decoration:const InputDecoration(labelText:'Название набора')),TextField(controller:items,decoration:const InputDecoration(labelText:'Эмодзи через пробел'))]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Отмена')),FilledButton(onPressed:()async{try{await db.from('messenger_packs').insert({'owner_id':uid,'title':title.text.trim(),'kind':'emoji','items':items.text.trim().split(RegExp(r'\s+'))});if(d.mounted)Navigator.pop(d);}catch(e){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text('$e')));}},child:const Text('Сохранить'))]));}
Future<void> _grantPremium(BuildContext c)async{final code=TextEditingController();await showDialog(context:c,builder:(d)=>AlertDialog(title:const Text('Выдать Premium'),content:TextField(controller:code,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Пятизначный код пользователя')),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Отмена')),FilledButton(onPressed:()async{try{final p=await db.from('messenger_profiles').select('id').eq('friend_code',code.text.trim()).single();await db.rpc('messenger_grant_premium',params:{'p_user':p['id'],'p_days':30});if(d.mounted)Navigator.pop(d);}catch(e){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text('$e')));}},child:const Text('На 30 дней'))]));}
Widget _error(Object? e)=>Center(child:Padding(padding:const EdgeInsets.all(20),child:Text('Не удалось загрузить данные. Проверьте подключение.\n$e',style:const TextStyle(color:muted),textAlign:TextAlign.center)));
