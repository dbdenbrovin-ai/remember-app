import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

class MessengerUpdater {
  static const _native=MethodChannel('app.remember/updater');
  static Future<void> check(BuildContext context,{bool force=false}) async {
    if(!Platform.isAndroid)return;
    try {
      final client=HttpClient()..connectionTimeout=const Duration(seconds:12);
      final req=await client.getUrl(Uri.parse('https://api.github.com/repos/dbdenbrovin-ai/remember-app/releases?per_page=100'));
      req.headers..set('Accept','application/vnd.github+json')..set('User-Agent','Remember-msg-Updater');
      final resp=await req.close().timeout(const Duration(seconds:18));
      if(resp.statusCode!=200){client.close(force:true);return;}
      final data=jsonDecode(await resp.transform(utf8.decoder).join()) as List;
      client.close(force:true);
      final releases=data.whereType<Map<String,dynamic>>().where((r)=>(r['tag_name'] as String? ?? '').startsWith('messenger-v')).toList();
      if(releases.isEmpty)return;
      releases.sort((a,b)=>_compare((b['tag_name'] as String).replaceFirst('messenger-v',''),(a['tag_name'] as String).replaceFirst('messenger-v','')));
      final release=releases.first, tag=(release['tag_name'] as String).replaceFirst('messenger-v','');
      final current=(await PackageInfo.fromPlatform()).version;
      if(_compare(tag,current)<=0)return;
      if(!context.mounted)return;
      final ok=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(title:const Text('Доступно обновление'),content:Text('Remember msg! $tag\n\n${release['body'] ?? 'Исправления и улучшения.'}'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('Позже')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('Обновить'))]));
      if(ok!=true||!context.mounted)return;
      final assets=(release['assets'] as List? ?? const []).whereType<Map<String,dynamic>>();
      final apkMatches=assets.where((a)=>a['name']=='Remember-msg-Android.apk').toList();
      if(apkMatches.isEmpty)throw Exception('В релизе не найден APK');
      final apk=apkMatches.first;
      final canInstall=await _native.invokeMethod<bool>('canInstall')??false;
      if(!canInstall){await _native.invokeMethod<void>('openInstallSettings');return;}
      final cache=await _native.invokeMethod<String>('cacheDir');
      final path='$cache/Remember-msg-update.apk';
      final download=HttpClient();final request=await download.getUrl(Uri.parse(apk['browser_download_url'] as String));
      final response=await request.close();if(response.statusCode!=200)throw Exception('Не удалось скачать APK');
      final file=File(path);await file.writeAsBytes(await response.fold<List<int>>(<int>[],(a,b)=>a..addAll(b)),flush:true);download.close(force:true);
      await _native.invokeMethod<void>('install',{'path':path});
    }catch(e){if(force&&context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Обновление не удалось: $e')));}
  }
  static int _compare(String a,String b){final x=a.split('.').map((v)=>int.tryParse(v)??0).toList(),y=b.split('.').map((v)=>int.tryParse(v)??0).toList();for(var i=0;i<3;i++){final c=(i<x.length?x[i]:0).compareTo(i<y.length?y[i]:0);if(c!=0)return c;}return 0;}
}
