import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'library.dart';

const paper = Color(0xfffaf8f2);
const ink = Color(0xff282c29);
const accent = Color(0xff8e4939);

void main() => runApp(const CutApp());

class CutApp extends StatelessWidget {
  const CutApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '剪报笔记',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: accent, surface: paper),
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        foregroundColor: ink,
      ),
    ),
    home: const Shelf(),
  );
}

class Shelf extends StatefulWidget {
  const Shelf({super.key, this.openLibrary = Library.open});
  final Future<Library> Function() openLibrary;
  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> with WidgetsBindingObserver {
  late final Future<Library> store;
  List<Clip> clips = [];
  String? selected, error;
  String query = '';
  bool searching = false;
  int refresh = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store = widget.openLibrary();
    capture.setMethodCallHandler((call) async {
      if (call.method == 'changed') await reload();
    });
    reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    capture.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
  }

  Future<void> reload() async {
    final token = ++refresh;
    try {
      final library = await store;
      final values = await library.all();
      if (!mounted || token != refresh) return;
      setState(() {
        clips = values;
        error = null;
      });
      unawaited(library.classifyPending(reload));
    } catch (_) {
      if (mounted) setState(() => error = '暂时无法读取本机剪报');
    }
  }

  Future<void> edit([String? id]) async {
    try {
      await capture.invokeMethod('edit', id);
      await reload();
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message ?? '无法打开摘录')));
      }
    }
  }

  Future<void> category(Clip clip) async {
    final value = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final label in [...purposes, '清除分类'])
              ListTile(
                title: Text(label),
                trailing: clip.category == label
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(ctx, label),
              ),
          ],
        ),
      ),
    );
    if (value == null) return;
    await (await store).setCategory(
      clip.id,
      purposes.contains(value) ? value : null,
    );
    await reload();
  }

  Future<void> detail(Clip clip) async {
    if (clip.draft) return edit(clip.id);
    final library = await store;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Reader(clip: clip, library: library),
      ),
    );
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = clips
        .where(
          (c) =>
              (selected == null || c.category == selected) &&
              c.body.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    String day(DateTime d) => '${d.year} 年 ${d.month} 月 ${d.day} 日';
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '剪报笔记',
          style: TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: '搜索正文',
            icon: Icon(searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              searching = !searching;
              query = '';
            }),
          ),
          IconButton(
            tooltip: '导入摘录',
            icon: const Icon(Icons.note_add_outlined),
            onPressed: edit,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (searching)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  autofocus: true,
                  decoration: const InputDecoration(hintText: '搜索正文'),
                  onChanged: (v) => setState(() => query = v),
                ),
              ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  for (final label in [null, ...purposes])
                    Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: ChoiceChip(
                        showCheckmark: false,
                        label: Text(label ?? '全部剪报'),
                        selected: selected == label,
                        onSelected: (_) => setState(() => selected = label),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: error != null
                  ? Center(
                      child: TextButton(onPressed: reload, child: Text(error!)),
                    )
                  : filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          query.isNotEmpty
                              ? '没有匹配的摘录'
                              : selected != null
                              ? '这个分类还没有剪报'
                              : '从系统分享菜单选择「剪报笔记」，\n或点右上角导入第一段摘录。',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            height: 1.8,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(22, 8, 22, 32),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final c = filtered[index];
                        final lines = c.body.trim().split('\n');
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (index == 0 ||
                                day(c.date) != day(filtered[index - 1].date))
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 18,
                                  bottom: 4,
                                ),
                                child: Text(
                                  day(c.date),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: accent,
                                  ),
                                ),
                              ),
                            InkWell(
                              onTap: () => detail(c),
                              onLongPress: c.draft ? null : () => category(c),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      c.title.isEmpty ? '截图草稿' : c.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: 'serif',
                                      ),
                                    ),
                                    if (lines.length > 1)
                                      Text(
                                        lines.skip(1).join('\n').trimLeft(),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          height: 1.6,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    if (c.draft ||
                                        c.category != null ||
                                        c.tags.isNotEmpty)
                                      Text(
                                        [
                                          if (c.draft) '草稿',
                                          if (c.category != null) c.category!,
                                          ...c.tags.map((s) => '#$s'),
                                        ].join('  ·  '),
                                        style: const TextStyle(
                                          color: accent,
                                          fontSize: 12,
                                          height: 2,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const Divider(height: 1),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class Reader extends StatefulWidget {
  const Reader({super.key, required this.clip, required this.library});
  final Clip clip;
  final Library library;
  @override
  State<Reader> createState() => _ReaderState();
}

class _ReaderState extends State<Reader> {
  late List<String> tags = [...widget.clip.tags];
  Future<void> tag() async {
    String input = tags.join('，');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('手动标签'),
        content: TextFormField(
          initialValue: input,
          onChanged: (v) => input = v,
          decoration: const InputDecoration(hintText: '多个标签用逗号分隔'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, input),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result == null) return;
    final next = result
        .split(RegExp('[,，]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    await widget.library.setTags(widget.clip.id, next);
    if (mounted) setState(() => tags = next);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.clip;
    final paragraphs = c.body.trim().split('\n');
    return Scaffold(
      appBar: AppBar(
        title: const Text('摘录'),
        actions: [
          IconButton(
            onPressed: tag,
            tooltip: '编辑标签',
            icon: const Icon(Icons.sell_outlined),
          ),
        ],
      ),
      body: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 48),
          children: [
            if (c.category != null || tags.isNotEmpty)
              Text(
                [
                  if (c.category != null) c.category!,
                  ...tags.map((s) => '#$s'),
                ].join('  ·  '),
                style: const TextStyle(color: accent),
              ),
            for (var i = 0; i < paragraphs.length; i++)
              if (paragraphs[i].isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 12 : 7),
                  child: Text(
                    paragraphs[i],
                    style: i == 0 && paragraphs[i].length <= 28
                        ? const TextStyle(
                            fontFamily: 'serif',
                            fontSize: 26,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                          )
                        : const TextStyle(fontSize: 17, height: 1.8),
                  ),
                ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: c.body));
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('已复制正文')));
            }
          },
          icon: const Icon(Icons.copy_outlined),
          label: const Text('复制正文'),
        ),
      ),
    );
  }
}
