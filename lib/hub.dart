import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:crypto/crypto.dart';

class Profiles {
  final Map<String, String> items;
  bool automatic;
  Profiles([String? source]) : items = {}, automatic = false {
    try {
      final j = jsonDecode(source ?? '{}');
      automatic = j['auto'] == true;
      if (j['items'] is Map) items.addAll(Map<String, String>.from(j['items']));
    } catch (_) {}
  }
  String encode() => jsonEncode({'auto': automatic, 'items': items});
  String label(String value) =>
      items.entries.where((e) => e.value == value).firstOrNull?.key ??
      'Основной';
  void include(String value) {
    if (value.isEmpty || items.containsValue(value)) return;
    var name = 'Основной';
    for (int i = 2; items.containsKey(name); i++) {
      name = 'Профиль $i';
    }
    items[name] = value;
  }
}

class Hub {
  static const vault = FlutterSecureStorage();
  static Profiles keys = Profiles(), voices = Profiles();
  static SharedPreferences? prefs;
  static String selected = '';
  static Future<void> init(SharedPreferences p, String key) async {
    prefs = p;
    selected = key;
    keys = Profiles(await vault.read(key: 'router.profiles'))..include(key);
    voices = Profiles(p.getString('voice.profiles'))
      ..include(p.getString('voice') ?? '');
  }

  static Future<void> save(
    Profiles k,
    Profiles v,
    String key,
    String voice,
  ) async {
    k.include(key);
    v.include(voice);
    await vault.write(key: 'router.profiles', value: k.encode());
    await prefs?.setString('voice.profiles', v.encode());
    keys = k;
    voices = v;
    selected = key;
    cool.clear();
  }

  static final cool = <String, DateTime>{};
  static List<String> order(String key) {
    if (!keys.automatic || key.isEmpty || key != selected) return [key];
    final now = DateTime.now();
    final available = {
      key,
      ...keys.items.values,
    }.where((e) => e.isNotEmpty && !(cool[e]?.isAfter(now) ?? false)).toList();
    return available.isEmpty ? [key] : available;
  }

  static String id(String key) => 'usage.${sha256.convert(utf8.encode(key))}';
  static Map<String, dynamic> stats(String key) {
    final date = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    final j = jsonDecode(prefs?.getString(id(key)) ?? '{}');
    return j['date'] == date ? j : {'date': date};
  }

  static void log(
    String key,
    String kind, {
    Map? usage,
    int chars = 0,
    String? error,
    bool attempt = false,
  }) {
    if (prefs == null) return;
    final data = stats(key);
    void inc(String field, int n) {
      data[field] = (data[field] ?? 0) + n;
    }

    if (attempt) {
      inc(kind, 1);
      inc('requests', 1);
      inc('chars', chars);
    }
    if (usage != null) {
      inc('in', usage['prompt_tokens'] as int? ?? 0);
      inc('out', usage['completion_tokens'] as int? ?? 0);
    }
    if (error != null) {
      inc('errors', 1);
      data['error'] = error.replaceAll(
        RegExp(r'sk-or-[a-zA-Z0-9_-]+'),
        '[скрыто]',
      );
    }
    unawaited(prefs!.setString(id(key), jsonEncode(data)));
  }

  static Future<Map> quota(String key) async {
    if (key.isEmpty) throw 'Добавьте API-ключ.';
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 7);
    try {
      final req = await client.getUrl(
        Uri.https('openrouter.ai', '/api/v1/key'),
      );
      req.followRedirects = false;
      req.headers.set('Authorization', 'Bearer $key');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) throw failure('OpenRouter', res.statusCode);
      final data = jsonDecode(
        await res
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 10)),
      )['data'];
      return data['free_model_daily_requests'] as Map? ?? {};
    } finally {
      client.close(force: true);
    }
  }

  static String failure(String kind, int code, [int? wait]) {
    final reason = switch (code) {
      401 => 'API-ключ отклонён. Проверьте ключ.',
      402 => 'Проверьте лимиты аккаунта OpenRouter и баланс ключа.',
      403 => 'Нет доступа к модели. Проверьте ограничения ключа.',
      404 => 'Модель недоступна у провайдера.',
      429 =>
        wait != null && wait > 0
            ? 'Лимит запросов. Повторите через $wait с.'
            : 'Лимит запросов. Повторите позже.',
      502 || 503 || 504 => 'Провайдер временно недоступен.',
      _ => 'Ошибка OpenRouter.',
    };
    return '$kind · $code. $reason';
  }
}
