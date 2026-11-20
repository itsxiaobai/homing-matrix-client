// 第八十六批：無障礙服務畫面（OCR/TTS/STT；本機處理、保護隱私）。
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../a11y_services.dart';
import '../l10n/app_strings.dart';

class A11yServicesScreen extends StatefulWidget {
  const A11yServicesScreen({super.key});

  @override
  State<A11yServicesScreen> createState() => _A11yServicesScreenState();
}

class _A11yServicesScreenState extends State<A11yServicesScreen> {
  String _result = '';
  bool _busy = false;

  Future<void> _ocr() async {
    final picked = await FilePicker.pickFiles(type: FileType.image);
    if (picked.isEmpty || picked.first.path == null) return;
    setState(() => _busy = true);
    final text = await A11yOcr.recognize(picked.first.path!);
    if (!mounted) return;
    setState(() {
      _result = text.isEmpty ? S.t('未辨識到文字') : text;
      _busy = false;
    });
    if (text.isNotEmpty) await A11yTts.speak(text);
  }

  Future<void> _stt() async {
    setState(() => _busy = true);
    final text = await A11yStt.listenOnce();
    if (!mounted) return;
    setState(() {
      _result = text.isEmpty ? S.t('未辨識到語音') : text;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.t('無障礙服務'))),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              S.t('所有辨識皆在本機處理，不送雲端、保護隱私'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _busy ? null : _ocr,
              icon: const Icon(Icons.image),
              label: Text(S.t('圖片轉文字（OCR）')),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _busy ? null : _stt,
              icon: const Icon(Icons.mic),
              label: Text(S.t('語音轉文字（STT）')),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _result.isEmpty ? null : () => unawaited(A11yTts.speak(_result)),
              icon: const Icon(Icons.volume_up),
              label: Text(S.t('朗讀結果（TTS）')),
            ),
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 16),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: Theme.of(context).dividerColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(child: Text(_result)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
