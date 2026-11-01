// 批次 C（人類指示 2026-11-01）— 外觀設定（草案，待人類設計定稿）。
// 主題種子色、字型匯入、聊天室背景由 AppSettings (sqflite) 儲存。
import 'dart:io';
import 'dart:io';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_settings.dart';

class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({super.key});

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  String? _seedColor;
  String? _fontPath;
  bool _loading = true;

  static const _presetColors = <String, Color>{
    '蜜桃（預設）': Color(0xFFFFBD9F),
    '薄荷': Color(0xFF9FE7C8),
    '薰衣草': Color(0xFFC9B6E4),
    '天空': Color(0xFF9FC9E7),
    '玫瑰': Color(0xFFE79FC9),
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _seedColor = await AppSettings.get('theme_seed_color');
    _fontPath = await AppSettings.get('font_path');
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _setSeedColor(String hex) async {
    await AppSettings.set('theme_seed_color', hex);
    setState(() => _seedColor = hex);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('種子色已更新；重啟 App 後生效')), // 草案文案
      );
    }
  }

  Future<void> _importFont() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['ttf', 'otf'],
    );
    if (result.isEmpty || result.first.path == null) return;
    final path = result.first.path!;
    await AppSettings.set('font_path', path);
    setState(() => _fontPath = path);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('字型已匯入；重啟 App 後生效')), // 草案文案
      );
    }
  }

  Future<void> _clearFont() async {
    await AppSettings.remove('font_path');
    setState(() => _fontPath = null);
  }

  Future<void> _importSticker() async {
    final result = await FilePicker.pickFiles(
      type: FileType.image,
    );
    if (result.isEmpty) return;
    for (final f in result) {
      if (f.path != null) {
        await AppSettings.addSticker(f.path!, name: f.name);
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已匯入 ${result.length} 張貼圖')), // 草案文案
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('外觀設定')), // 草案文案
      body: ListView(
        children: [
          const ListTile(title: Text('主題種子色', style: TextStyle(fontWeight: FontWeight.bold))),
          for (final entry in _presetColors.entries)
            RadioListTile<String>(
              title: Text(entry.key),
              value: entry.value.value.toRadixString(16).padLeft(8, '0'),
              groupValue: _seedColor ?? 'ffffbd9f',
              onChanged: (v) => v == null ? null : _setSeedColor(v),
            ),
          const Divider(),
          const ListTile(title: Text('字型', style: TextStyle(fontWeight: FontWeight.bold))),
          ListTile(
            title: Text(_fontPath == null ? '未匯入字型' : '已匯入：${_fontPath!.split('/').last}'),
            trailing: _fontPath == null
                ? FilledButton(onPressed: _importFont, child: const Text('匯入 ttf/otf'))
                : TextButton(onPressed: _clearFont, child: const Text('清除')),
          ),
          const Divider(),
          ListTile(title: Text('貼圖', style: TextStyle(fontWeight: FontWeight.bold))),
          ListTile(
            title: const Text('匯入貼圖圖片'),
            subtitle: const Text('從相簿／檔案選取圖片作為貼圖包（Phase 3 草案）'),
            trailing: FilledButton(onPressed: _importSticker, child: const Text('匯入')),
          ),
          const Divider(),
          const ListTile(
            title: Text('聊天室背景', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('在聊天室長按可設定背景色／圖片（草案）'),
          ),
        ],
      ),
    );
  }
}
