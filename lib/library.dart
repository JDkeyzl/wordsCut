import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

const purposes = ['方法步骤', '观点结论', '事实数据', '参考素材', '灵感碎片'];
const capture = MethodChannel('words_cut/capture');

class Clip {
  Clip(Map<String, Object?> row)
    : id = row['id'] as String,
      body = row['body'] as String,
      date = DateTime.fromMillisecondsSinceEpoch(row['created'] as int),
      draft = row['draft'] == 1,
      category = row['category'] as String?,
      tags = (jsonDecode(row['tags'] as String) as List).cast<String>();

  final String id, body;
  final DateTime date;
  final bool draft;
  final String? category;
  final List<String> tags;

  String get title => body.trim().split('\n').first;
}

class Library {
  Library(this.db);
  final Database db;
  static Future<Library> open() async {
    final path = await capture.invokeMethod<String>('database');
    return Library(await openDatabase(path!));
  }

  Future<List<Clip>> all() async =>
      (await db.query('clips', orderBy: 'created DESC')).map(Clip.new).toList();

  Future<void> setCategory(String id, String? value) => db.update(
    'clips',
    {'category': value, 'pending': 0},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> setTags(String id, List<String> values) => db.update(
    'clips',
    {'tags': jsonEncode(values)},
    where: 'id = ?',
    whereArgs: [id],
  );

  bool _classifying = false;
  Future<void> classifyPending(void Function() changed) async {
    const endpoint = String.fromEnvironment('CLASSIFIER_URL');
    if (endpoint.isEmpty || _classifying) return;
    _classifying = true;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final rows = await db.query('clips', where: 'draft = 0 AND pending = 1');
      for (final row in rows) {
        final req = await client.postUrl(Uri.parse(endpoint));
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode({'text': row['body']}));
        final res = await req.close().timeout(const Duration(seconds: 20));
        final data = await utf8.decoder
            .bind(res)
            .join()
            .timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) return;
        final result = jsonDecode(data);
        if (result is! Map || !result.containsKey('category')) continue;
        final value = result['category'];
        if (value != null && !purposes.contains(value)) continue;
        final count = await db.update(
          'clips',
          {'category': value, 'pending': 0},
          where: 'id = ? AND pending = 1 AND body = ? AND draft = 0',
          whereArgs: [row['id'], row['body']],
        );
        if (count > 0) changed();
      }
    } on Exception {
      // A later launch or resume retries. Offline cards stay available.
    } finally {
      client.close(force: true);
      _classifying = false;
    }
  }
}
